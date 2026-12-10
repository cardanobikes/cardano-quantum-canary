#!/bin/bash
# Canary v2 (BIKES/quantum-canary/v2) on preprod: mint both canaries' tokens, fund the gates and an
# SLH-DSA v3 wallet UTxO (for the gate's post-quantum path), then the gate's Ed25519 path on each.
set -euo pipefail
export CARDANO_NODE_SOCKET_PATH=$HOME/preprod/node.socket; M="--testnet-magic 1"
PAY=$(cat $HOME/preprod/cc/fund.addr); FSK=$HOME/preprod/cc/fund.skey; OWN=$HOME/preprod/canary/keys
s() { python3 -c "import json;print(json.load(open('scripts.json'))['$1']['$2'])"; }
R=$(s canary-real hash); T=$(s canary-test hash); CR=$(s canary-real address); CT=$(s canary-test address); GR=$(s gate-real address); GT=$(s gate-test address)
SLH=$(cat slh3.addr); OWNER=$(cardano-cli conway address key-hash --payment-verification-key-file $OWN/owner.vkey)
COL=ab700168b53d0e9053b734e453908d2d53aa0116ab70fc426dd56f2fcd933016#1
wait_for() { for i in $(seq 1 60); do n=$(cardano-cli conway query utxo $M --tx-in "$1" --output-json | python3 -c 'import json,sys;print(len(json.load(sys.stdin)))'); [ "$n" = 1 ] && return 0; sleep 5; done; echo "timeout $1"; exit 1; }
if [ ! -f setup.signed ]; then
  cardano-cli conway transaction build $M --tx-in 12ffe7910ae5863ea5f7540ea20410178b43066547e1a5cd0e35a2e7a9ff5e56#5 --tx-in 03501328c06656e1056e14aa67cf4bb87d42d5ccdb8aadd7aa3891caf0fef653#0 --tx-in-collateral $COL --mint "1 $R + 1 $T" --mint-script-file canary-real.plutus --mint-redeemer-value 0 --mint-script-file canary-test.plutus --mint-redeemer-value 0 --tx-out "$CR+10000000+1 $R" --tx-out "$CT+5000000+1 $T" --tx-out "$GR+10000000" --tx-out "$GT+10000000" --tx-out "$GT+10000000" --tx-out "$SLH+30000000" --change-address $PAY --out-file setup.raw
  cardano-cli conway transaction sign --tx-body-file setup.raw --signing-key-file $FSK $M --out-file setup.signed
  cardano-cli conway transaction submit $M --tx-file setup.signed
fi
S=$(cardano-cli conway transaction txid --tx-file setup.signed --output-text); wait_for $S#6; echo "setup $S"
for g in real test; do
  i=$([ $g = real ] && echo 2 || echo 3); c=$([ $g = real ] && echo 0 || echo 1)
  if [ ! -f ed-$g.signed ]; then
    cardano-cli conway transaction build $M --tx-in $S#$i --tx-in-script-file gate-$g.plutus --tx-in-redeemer-value 0 --read-only-tx-in-reference $S#$c --required-signer-hash $OWNER --tx-in-collateral $COL --change-address $PAY --out-file ed-$g.raw
    cardano-cli conway transaction sign --tx-body-file ed-$g.raw --signing-key-file $OWN/owner.skey --signing-key-file $FSK $M --out-file ed-$g.signed
    cardano-cli conway transaction submit $M --tx-file ed-$g.signed
  fi
  E=$(cardano-cli conway transaction txid --tx-file ed-$g.signed --output-text); wait_for $E#0; echo "ed-$g $E"
done
