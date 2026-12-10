# cardano-quantum-canary

A quantum canary for Cardano, and a script whose cheap Ed25519 path closes once the canary is claimed.

- **The canary** is a UTxO holding a bounty and a one-off token. Only a BIP-340 Schnorr signature under its secp256k1 key can spend it. For the real canary that key is a nothing-up-my-sleeve point, the first SHA-256 of `cardanochest/quantum-canary/v1/nums || counter` that lies on the curve, so nobody holds its private key. Claiming it means solving a discrete logarithm, which is what a large quantum computer would do first.
- **The token** is minted once (by spending a seed UTxO), straight into the canary's address, and any spend from that address has to burn it. So it can never leave: while a transaction can show it as a reference input, the canary is unclaimed.
- **The gate** (`validators/gate.ak`) is a script with two ways to spend:
  - **Ed25519:** the owner signs and a reference input shows the canary's token. About 0.215 ADA per spend on preprod.
  - **Post-quantum:** the transaction also spends from a post-quantum wallet (here the SLH-DSA wallet), whose own script checks a signature over every input and output. About 0.92 ADA.

  After a claim the Ed25519 path is gone for good and only the post-quantum path works.

Unaudited. Preprod only.

## The claim message
`blake2b_256("cardanochest/quantum-canary/v1" || serialiseData([canary UTxO reference]) || serialiseData(outputs))`, the same shape as the cardanochest wallets' intent. Signing the outputs means a signature copied from the mempool can't send the bounty anywhere else.

## Ran on preprod (9 Dec 2026, blocks 5,510,253–5,510,259)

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

Scripts: 853 bytes (canary, with key and seed) and 557 bytes (gate, with owner, canary policy and the SLH-DSA wallet's hash `aa5b37da…`). `preprod/` holds them and the commands.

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
- The post-quantum path uses cardanochest's cardano-slh-dsa-wallet (cardanochest's plutus-slh-dsa verifier from the improve.blue challenge).
- Aiken and its stdlib; coincurve / libsecp256k1 for the cross-check.
- As in the other cardanochest repos: HarmonicLabs (winternitz-vault), Ryun1 and improve.blue.
- Built with Claude (Anthropic).

Apache-2.0.
