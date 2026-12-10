#!/bin/bash
# Claim the TEST canary (BIP-340 signature over the v2 claim message, token burned), then show that
# the TEST gate's Ed25519 path is closed.
set -euo pipefail
export CARDANO_NODE_SOCKET_PATH=$HOME/preprod/node.socket; M="--testnet-magic 1"
PAY=$(cat $HOME/preprod/cc/fund.addr); FSK=$HOME/preprod/cc/fund.skey; OWN=$HOME/preprod/canary/keys
T=$(python3 -c "import json;print(json.load(open('scripts.json'))['canary-test']['hash'])")
S=$(cardano-cli conway transaction txid --tx-file setup.signed --output-text)
COL=ab700168b53d0e9053b734e453908d2d53aa0116ab70fc426dd56f2fcd933016#1
cardano-cli conway query protocol-parameters $M --out-file pparams.json
python3 -c "open('r-zero.cbor','wb').write(bytes([0x58,64])+bytes(64))"
b() { cardano-cli conway transaction build-raw --tx-in $S#1 --tx-in-script-file canary-test.plutus --tx-in-redeemer-cbor-file $1 --tx-in-execution-units "(90000000,60000)" --mint "-1 $T" --mint-script-file canary-test.plutus --mint-redeemer-value 0 --mint-execution-units "(10000000,35000)" --tx-in-collateral $COL --tx-out $PAY+$((5000000 - $2)) --fee $2 --protocol-params-file pparams.json --out-file $3; }
if [ ! -f claim.signed ]; then
  b r-zero.cbor 400000 claim.draft
  FEE=$(( $(cardano-cli conway transaction calculate-min-fee --tx-body-file claim.draft --protocol-params-file pparams.json --witness-count 1 | python3 -c 'import json,sys;print(json.load(sys.stdin)["fee"])') + 1000 ))
  b r-zero.cbor $FEE claim.draft
  python3 cn.py claim claim.draft $S#1 r-claim.cbor
  b r-claim.cbor $FEE claim.raw
  python3 cn.py verify claim.raw $S#1 r-claim.cbor
  cardano-cli conway transaction sign --tx-body-file claim.raw --signing-key-file $FSK $M --out-file claim.signed
  cardano-cli conway transaction calculate-plutus-script-cost online $M --tx-file claim.signed | tee cost-claim.json
  cardano-cli conway transaction submit $M --tx-file claim.signed
fi
C=$(cardano-cli conway transaction txid --tx-file claim.signed --output-text)
for i in $(seq 1 60); do n=$(cardano-cli conway query utxo $M --tx-in $C#0 --output-json | python3 -c 'import json,sys;print(len(json.load(sys.stdin)))'); [ "$n" = 1 ] && break; sleep 5; done
echo "claim $C confirmed=$n"
OWNER=$(cardano-cli conway address key-hash --payment-verification-key-file $OWN/owner.vkey)
echo "--- gate-test, Ed25519 path after the claim (expected to fail):"
cardano-cli conway transaction build $M --tx-in $S#4 --tx-in-script-file gate-test.plutus --tx-in-redeemer-value 0 --read-only-tx-in-reference $S#1 --required-signer-hash $OWNER --tx-in-collateral $COL --change-address $PAY --out-file after-a.raw 2>&1 | head -3 || true
cardano-cli conway transaction build $M --tx-in $S#4 --tx-in-script-file gate-test.plutus --tx-in-redeemer-value 0 --required-signer-hash $OWNER --tx-in-collateral $COL --change-address $PAY --out-file after-b.raw 2>&1 | grep -m3 -iE 'fail|error|script' || true
