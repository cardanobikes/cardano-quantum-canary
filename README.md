# cardano-quantum-canary

A quantum canary for Cardano, and a script whose cheap Ed25519 path closes once the canary is claimed.

- **The canary** is a UTxO holding a bounty and a one-off token. Only a BIP-340 Schnorr signature under its secp256k1 key can spend it. For the real canary that key is a nothing-up-my-sleeve point, the first SHA-256 of `BIKES/quantum-canary/v2/nums || counter` that lies on the curve, so nobody holds its private key. Claiming it means solving a discrete logarithm, which is what a large quantum computer would do first.
- **The token** is minted once (by spending a seed UTxO), straight into the canary's address, and any spend from that address has to burn it. So it can never leave: while a transaction can show it as a reference input, the canary is unclaimed.
- **The gate** (`validators/gate.ak`) is a script with two ways to spend:
  - **Ed25519:** the owner signs and a reference input shows the canary's token. About 0.215 ADA per spend on preprod.
  - **Post-quantum:** the transaction also spends from a post-quantum wallet (here the SLH-DSA wallet's v3, the BIKES wallet), whose own script checks a signature over every input and output. About 0.92 ADA.

  After a claim the Ed25519 path is gone for good and only the post-quantum path works.

- **A wallet gated on it:** [cardano-lms-wallet](https://github.com/cardanobikes/cardano-lms-wallet#v4-gated-on-the-quantum-canary)'s v4 builds the same Ed25519 path into the wallet itself, gated on this canary (v2, real). On preprod a payment on that path cost 0.241 tADA against 0.470 on the wallet's LMS path (11 December 2026).
- **And another:** [cardano-slh-dsa-wallet](https://github.com/cardanobikes/cardano-slh-dsa-wallet#v4-gated-on-the-quantum-canary)'s v4, the same way: 0.243 tADA on the Ed25519 path against 0.910 on the SLH-DSA path (11 December 2026).
- **And another:** [cardano-falcon-wallet](https://github.com/cardanobikes/cardano-falcon-wallet#v4-gated-on-the-quantum-canary)'s v4: 0.268 tADA on the Ed25519 path against 1.019 on the Falcon path (11 December 2026).
- **A passkey wallet:** [cardano-passkey-wallet](https://github.com/cardanobikes/cardano-passkey-wallet#v4-gated-on-the-quantum-canary-with-a-post-quantum-recovery-key)'s v4 puts its P-256 passkey path behind this canary and adds a WOTS+C recovery key, which works after a claim. On preprod a passkey payment cost 0.714 tADA and the recovery sweep 0.474 (11 December 2026).
- **And the vault:** [cardano-pq-vault](https://github.com/cardanobikes/cardano-pq-vault)'s v5 gates its owner-key `Classic` path on this canary. On preprod that path cost 0.223 tADA against 0.397 on the WOTS+C path (11 December 2026).

Unaudited. Preprod only.

## The claim message
`blake2b_256("BIKES/quantum-canary/v2" || serialiseData([canary UTxO reference]) || serialiseData(outputs))`, the same shape as the cardanobikes wallets' intent. Signing the outputs means a signature copied from the mempool can't send the bounty anywhere else.

## Ran on preprod: v2, the BIKES canary (10 Dec 2026, blocks 5,513,500–5,513,514)

v2 is v1 with the BIKES tags: the claim message's `BIKES/quantum-canary/v2` and the nothing-up-my-sleeve key's `BIKES/quantum-canary/v2/nums` (counter 1, key `dd842e594dc4b93c4c1db24a649cc3fac319c9e9fee2a950caada56430bb1695`). The gate is unchanged; its post-quantum path is now the SLH-DSA wallet's v3. [Koios](https://preprod.koios.rest) reports every script as valid.

| Step | Transaction | Fee (tADA) | Scripts (CPU / memory) |
|---|---|---|---|
| Mint both canaries' tokens: real (NUMS key, 10 tADA) and TEST (known key, 5 tADA); fund the gates and an SLH-DSA v3 wallet UTxO | [1b057c27…](https://preprod.cardanoscan.io/transaction/1b057c2797508ae6794f9b7b1924f09b79d0c96694f4cabbc09ef185bacfb46c) | 0.2891 | two mints |
| Gate, Ed25519 path, real canary as reference input | [8b3ff9b3…](https://preprod.cardanoscan.io/transaction/8b3ff9b3a0226bd34a2649296dbb97317dd9c63a97fa217d141aaccb2f67c4e6) | 0.2152 | |
| Gate (TEST canary), Ed25519 path | [314b719b…](https://preprod.cardanoscan.io/transaction/314b719b477312564a249c1fac7558e4ccb6bb24a2f3d942b5b0e7ef316bf728) | 0.2152 | |
| Claim the TEST canary: Schnorr signature, token burned | [1b7d2304…](https://preprod.cardanoscan.io/transaction/1b7d23043f6d72b1a41325c0e8732d4f721400450656f8c0595aba4a8f5653e5) | 0.2243 | spend 78.86M / 48.7K (8,498); burn 7.75M / 27.4K (2,142) |
| Gate (TEST canary), Ed25519 path again | not built: the claimed canary is no longer in the UTxO set, and without it the gate script fails | | |
| Gate (TEST canary), post-quantum path with an SLH-DSA v3 wallet input | [849fca43…](https://preprod.cardanoscan.io/transaction/849fca43f2c9e0280bb517a066097c034265fd4d887f20659316e0882a6e9353) | 0.9303 | gate 13.04M / 34.3K (2,919); SLH-DSA v3 2.09B / 2.80M (311,903) |

The real v2 canary (`1b057c27…#0`, 10 tADA and its token) stays on chain.

| Script | Hash | Address (preprod) |
|---|---|---|
| canary, real (NUMS key `dd842e59…`) | 742cfbac4a859e04bb4cd2e5addc7118aca64efd603227151c84145c | addr_test1wp6ze7avf2zeup9mfnfwttwuwyv2efjwl4sryfc4rjzpghq5h6rdg |
| canary, TEST (claimed) | a11189553e974a7222e0c7332f652e57c46557801ef65eddf1c7520a | addr_test1wzs3rz2486t55u3zurrnxtm99etuge2hsq00vhka78r4yzsrkm29t |
| gate on the real canary | 1b4518c1b3227b0b83650903f1e825f654f8f2df0641c2c8706a8158 | addr_test1wqd52xxpkv38kzurv5ys8u0gyhm9f78jmuryrskgwp4gzkq4lk3z9 |
| gate on the TEST canary | 1c593254be8d428f4f75d2971f9da190115b03b8e11c88286c008924 | addr_test1wqw9jvj5h6x59r60whffw8ua5xgpzkcrhrs3ezpgdsqgjfqg7pzm6 |

The gate's parameters: owner `abeb57c0…`, its canary's policy, and the SLH-DSA v3 wallet's hash `91ededb0…`. `preprod/` holds the v2 scripts; v1's are `preprod/v1-*`. The post-quantum spend was built with `cw3.py gate-pq` in [post-quantum-cardano/preprod](https://github.com/cardanobikes/post-quantum-cardano/tree/main/preprod).

## Ran on preprod: v1 (9 Dec 2026, blocks 5,510,253–5,510,259)

v1 used the tags `cardanochest/quantum-canary/v1` and `cardanochest/quantum-canary/v1/nums`, and the SLH-DSA wallet's v1 for the post-quantum path.

| Step | Transaction | Fee (tADA) | Scripts (CPU / memory) |
|---|---|---|---|
| Mint both canaries' tokens: real (NUMS key, 10 tADA) and TEST (known key, 5 tADA); fund the gates | c8e8eb2e802d117a1a3670d59ad89a314c44992d6dda97cf5ce42650f087be2d | 0.2869 | two mints, 47.49M / 137.0K together |
| Gate, Ed25519 path, real canary as reference input | 5f459b4e15e13ef8d2b16f335aa4d62309f71d106cf09cf35ff6606c3dfe0770 | 0.2152 | 13.08M / 44.5K (3,511 lovelace) |
| Gate (TEST canary), Ed25519 path | 1003db7ff8a6aa2a9c01bd3ee0947c4de4f1af45e79d195a170332dcbf291060 | 0.2152 | 13.08M / 44.5K |
| Claim the TEST canary: Schnorr signature, token burned, 4.78 tADA paid out | 6914e9b7ca303fca8d7bf70b8877f158d7a42ce77054c127a2ecb79893e4c752 | 0.2216 | spend 78.87M / 48.7K (8,498); burn 7.75M / 27.4K (2,142) |
| Gate (TEST canary), Ed25519 path again | not built: the claimed canary is no longer in the UTxO set; without it the script fails | | |
| Gate (TEST canary), post-quantum path with an SLH-DSA wallet input | 70f9059d964b0aa4051e5cef4fb4e5d7c69135b4fbeceb99185ffd0c2d0c1af0 | 0.9214 | gate 9.48M / 27.4K (2,264); SLH-DSA 2.12B / 2.81M (315,321) |

The real canary (`c8e8eb2e…#0`, 10 tADA and its token) stays on chain.

| Script | Hash | Address (preprod) |
|---|---|---|
| canary, real (NUMS key `18546283d8ad315c3e13b88ec4da971d8a282880dbfb19162cd5bebfffe8d0cc`) | eef02425cb2081a61236dec7cd82eff4e413e118fc304b1d42104d13 | addr_test1wrh0qfp9evsgrfsjxm0v0nvzal6wgylprr7rqjcagggy6ycg50w37 |
| canary, TEST (claimed) | 9bd3b300ceb9be1567ce0e0dd0b026b9392d9738731c55acbfe1f054 | addr_test1wzda8vcqe6umu9t8ec8qm59sy6unjtvh8pe3c4dvhlslq4qfs0hez |
| gate on the real canary | 457e4acf879e5785910d281fe874c59d0a2378d689d3d82cdccb4db8 | addr_test1wpzhujk0s7090pv3p55pl6r5ckws5gmc66ya8kpvmn95mwqnulvw4 |
| gate on the TEST canary | bf452156c8c3d31a812b76d4b650ebf15f08616f090b51ac0a65c206 | addr_test1wzl52g2kerpaxx5p9dmdfdjsa0c47zrpduysk5dvpfjuypsy477cl |

Scripts: 853 bytes (canary, with key and seed) and 557 bytes (gate, with owner, canary policy and the SLH-DSA wallet's hash `aa5b37da…`). `preprod/v1-*` holds them.

## Checks
- `aiken check`: 19 tests. The claim message computed off chain (`offchain/pqv.py`) equals the script's; a TEST signature from `offchain/bip340.py` passes the Plutus builtin; a claim without the burn, a copied signature with other outputs, a signature for another UTxO, the TEST signature against the NUMS key, minting without the seed, to another address, twice or under another name are all refused; the gate refuses a missing canary, a fake canary token and a missing owner, and takes the post-quantum path.
- `offchain/bip340.py` (standard library) matches libsecp256k1 (coincurve) byte for byte on 20 random signatures with the same auxiliary randomness.
- The online evaluator on the preprod node gave the units above before each submit.

## Limits
- **A thief gains more by not claiming.** Whoever breaks the canary's key can likely break Ed25519 too, and staying quiet keeps every gate's Ed25519 path open. The canary only catches a breaker who would rather claim, or who doesn't know about the gates. Known from the prior work below.
- **It watches secp256k1, not Ed25519.** Both fall to the same algorithm (Shor's, on 256-bit curves) at similar sizes, so it's a proxy. An Ed25519 canary needs a key in the prime-order subgroup; secp256k1 has a Plutus builtin and no cofactor.
- **The bounty has to be worth claiming.** 10 tADA on preprod is a demo.
- **The Ed25519 path still exposes the owner's key** like any key spend (see the stake- and payment-key exposure work); the gate only makes sure the path closes once a break is public.
- The post-quantum path costs what the post-quantum wallet costs (0.92 ADA with SLH-DSA). Collateral stays Ed25519.

## Layout
- `validators/canary.ak`, `validators/gate.ak`, `lib/claim.ak` (the message), `lib/canary_vectors.ak` (TEST vectors)
- `offchain/bip340.py` (Schnorr and the NUMS key), `offchain/cn.py` (claim signing), `offchain/pqv.py` (Plutus Data encoding, from cardano-pq-vault), `offchain/apply.py` (parameters), `offchain/vectors.py`
- `preprod/` (scripts and commands)

## Credits
- Prior art for quantum canaries and bounties: arXiv 2303.06754 (appendix D), arXiv 2601.05534 (Ethereum trigger contract), QCAP (eprint 2026/618), the bitcoindev "Weak Quantum Bounty Ceremony" thread (May 2026), Project Eleven's bounty.
- BIP-340 (Schnorr signatures for secp256k1) and BIP-341's unspendable-key construction, which the NUMS key follows; CIP-49 for the secp256k1 builtins in Plutus.
- The post-quantum path uses cardanobikes' cardano-slh-dsa-wallet (cardanobikes' plutus-slh-dsa verifier from the improve.blue challenge).
- Aiken and its stdlib; coincurve / libsecp256k1 for the cross-check.
- As in the other cardanobikes repos: HarmonicLabs (winternitz-vault), Ryun1 and improve.blue.
- Built with Claude (Anthropic).

Apache-2.0.
