# Preprod run, 9 Dec 2026

**v2 (10 December 2026)** ran the same steps with the v2 scripts in this directory (`scripts.json`), from `~/preprod/bikes/canary2` on the same node: `v2-setup-ed.sh` (setup with an extra 30 tADA output to the SLH-DSA v3 wallet, then both Ed25519 gate spends) and `v2-claim.sh` (the claim, then the two failed gate builds). The post-quantum gate spend was built with `cw3.py gate-pq` in post-quantum-cardano/preprod. The text below is the v1 run of 9 December; its scripts are `v1-*`.

On nate-7090-2, in `~/preprod/canary`, against the `cardano-node-preprod` node. Funding and collateral: the classical key in `../pqv/payment.*`. Gate owner: `keys/owner.*` (Ed25519, hash `abeb57c070befd1861a8208c7d8d90f6bad57d6c6efdf7845fb3dd37`). TEST canary secret: `keys/test.sk` (32 bytes, mode 600; TEST key `8203cac73b1c82b9f2626a1edef1fe50fa8015f7acbd02ad387896aff5c14c22`).

Seeds (plain UTxOs of the funding key): real canary `00f91638a6f7b90f677ed679237ade38b7da0a79b6f2d849f975edb44dd3bce9#2`, TEST canary `d972bb9da1fffb9ca5a68b7e702eb763b1754b7396543cdbf62813ec538e2d2d#0`. `offchain/apply.py` applies them with `aiken blueprint apply`.

## Setup: mint both tokens, fund the gates
```
cardano-cli conway transaction build --testnet-magic 1 --tx-in <real seed> --tx-in <TEST seed> --tx-in-collateral <key utxo> --mint "1 $R + 1 $T" --mint-script-file canary-real.plutus --mint-redeemer-value 0 --mint-script-file canary-test.plutus --mint-redeemer-value 0 --tx-out "$CR+10000000+1 $R" --tx-out "$CT+5000000+1 $T" --tx-out "$GR+10000000" --tx-out "$GT+10000000" --tx-out "$GT+10000000" --change-address $PAY --out-file setup.raw
```
`$R`/`$T`: canary policy ids; `$CR`/`$CT`/`$GR`/`$GT`: addresses from `scripts.json`. Outputs: #0 real canary, #1 TEST canary, #2 gate-real, #3 and #4 gate-test.

## Gate, Ed25519 path
```
cardano-cli conway transaction build --testnet-magic 1 --tx-in $S#2 --tx-in-script-file gate-real.plutus --tx-in-redeemer-value 0 --read-only-tx-in-reference $S#0 --required-signer-hash $OWNER --tx-in-collateral <key utxo> --change-address $PAY --out-file ed-real.raw
```
Sign with `keys/owner.skey` and the funding key. Same for gate-test with `$S#3` and the TEST canary `$S#1`.

## Claim the TEST canary
Draft with a 64-byte placeholder redeemer, fee from `calculate-min-fee`, output `5000000 - fee` to `$PAY`:
```
cardano-cli conway transaction build-raw --tx-in $S#1 --tx-in-script-file canary-test.plutus --tx-in-redeemer-cbor-file r-zero.cbor --tx-in-execution-units "(78868780,48726)" --mint "-1 $T" --mint-script-file canary-test.plutus --mint-redeemer-value 0 --mint-execution-units "(7746651,27432)" --tx-in-collateral <key utxo> --tx-out $PAY+<5000000-fee> --fee <fee> --protocol-params-file pparams.json --out-file claim.draft
```
```
python3 cn.py claim claim.draft $S#1 r-claim.cbor
```
Rebuild with `r-claim.cbor` into `claim.raw`, then `python3 cn.py verify claim.raw $S#1 r-claim.cbor`, sign with the funding key (collateral), check with `calculate-plutus-script-cost online`, submit. The units were measured on a first pass with a generous budget; the Schnorr check costs the same for every signature.

## After the claim
- With the claimed canary as reference input, `transaction build` stops: "The following tx input(s) were not present in the UTxO: c8e8…#1".
- Without it, the gate script fails ("The following scripts have execution failures").

## Gate, post-quantum path
```
cardano-cli conway transaction build-raw --tx-in $S#4 --tx-in-script-file gate-test.plutus --tx-in-redeemer-value 0 --tx-in-execution-units "(9481299,27375)" --tx-in <SLH-DSA wallet utxo> --spending-tx-in-reference <its reference script> --spending-plutus-script-v3 --spending-reference-tx-in-redeemer-cbor-file r-pq.cbor --spending-reference-tx-in-execution-units "(2200000000,2880000)" --tx-in-collateral <key utxo> --tx-out $PAY+<inputs-fee> --fee <fee> --protocol-params-file pparams.json --out-file pq.raw
```
The fee comes from `calculate-min-fee --reference-script-size 2722`; `python3 ../slhw/slhw.py sign pq.draft r-pq.cbor` signs every input reference and the output, then `slhw.py verify`. SLH-DSA's cost depends on the signature, so its budget is declared at 2.2B / 2.88M and checked before submit (this one used 2.12B / 2.81M).
