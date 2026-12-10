//// The quantum canary: a bounty that only a signature under `pk` can claim, marked by a token.
////
//// `pk` is a 32-byte BIP-340 (x-only secp256k1) key. For the real canary it is a
//// nothing-up-my-sleeve key that nobody holds: the first SHA-256 of a public tag that lands on
//// the curve (offchain/bip340.py). Claiming it means solving a discrete logarithm, which is
//// what a large quantum computer would do first.
////
//// The token (policy = this script, empty name) is minted once, by spending `seed`, into this
//// script's address. Any spend from the address must burn it, so it can never leave: while a
//// transaction can show it as a reference input, the canary is unclaimed.

use aiken/builtin
use aiken/collection/dict
use aiken/collection/list
use canary_vectors.{nums_pk, test_msg, test_pk, test_sig}
use cardano/address.{Script, from_script, from_verification_key}
use cardano/assets.{PolicyId, from_asset, from_lovelace, merge, zero}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, placeholder,
}
use claim.{claim_message}

validator canary(pk: ByteArray, seed: OutputReference) {
  mint(_redeemer: Data, policy_id: PolicyId, self: Transaction) {
    when dict.to_pairs(assets.tokens(self.mint, policy_id)) is {
      [Pair(name, quantity)] ->
        if quantity == 1 {
          and {
            name == "",
            // Once only: the seed can be spent once.
            list.any(self.inputs, fn(i) { i.output_reference == seed }),
            // Straight into the canary's own address.
            list.any(
              self.outputs,
              fn(o) {
                o.address.payment_credential == Script(policy_id) && assets.quantity_of(
                  o.value,
                  policy_id,
                  "",
                ) == 1
              },
            ),
          }
        } else {
          // Burning: the token only sits at the canary's address, and spending from there runs
          // `spend` below, which checks the signature.
          name == "" && quantity == -1
        }
      _ -> False
    }
  }

  spend(
    _datum: Option<Data>,
    signature: ByteArray,
    own_ref: OutputReference,
    self: Transaction,
  ) {
    expect Some(own) = transaction.find_input(self.inputs, own_ref)
    expect Script(own_hash) = own.output.address.payment_credential
    and {
      // Every spend from the address burns the token, so a claim can't keep it alive.
      assets.quantity_of(self.mint, own_hash, "") == -1,
      builtin.verify_schnorr_secp256k1_signature(
        pk,
        claim_message(own_ref, self.outputs),
        signature,
      ),
    }
  }

  else(_) {
    fail
  }
}

// ## Tests
//
// The TEST key, message and signature come from offchain/vectors.py (off-chain encoding through
// offchain/pqv.py, the vault's encoder). The message test checks that both sides agree.

const canary_hash = #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

const claimant = #"cccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

fn ref_of(n: Int) -> OutputReference {
  OutputReference {
    transaction_id: #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    output_index: n,
  }
}

fn pay(key: ByteArray, lovelace: Int) -> Output {
  Output {
    address: from_verification_key(key),
    value: from_lovelace(lovelace),
    datum: NoDatum,
    reference_script: None,
  }
}

fn at_canary(n: Int, with_token: Bool) -> Input {
  Input {
    output_reference: ref_of(n),
    output: Output {
      address: from_script(canary_hash),
      value: if with_token {
        merge(from_lovelace(10_000_000), from_asset(canary_hash, "", 1))
      } else {
        from_lovelace(3_000_000)
      },
      datum: NoDatum,
      reference_script: None,
    },
  }
}

fn claim_tx(
  inputs: List<Input>,
  outputs: List<Output>,
  burn: Int,
) -> Transaction {
  Transaction {
    ..placeholder,
    inputs,
    outputs,
    mint: if burn == 0 {
      zero
    } else {
      from_asset(canary_hash, "", burn)
    },
  }
}

test message_matches_offchain() {
  claim_message(ref_of(0), [pay(claimant, 5_000_000)]) == test_msg
}

test claim_with_signature_and_burn() {
  canary.spend(
    test_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(0),
    claim_tx([at_canary(0, True)], [pay(claimant, 5_000_000)], -1),
  )
}

test claim_without_burn_refused() {
  !canary.spend(
    test_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(0),
    claim_tx([at_canary(0, True)], [pay(claimant, 5_000_000)], 0),
  )
}

test copied_signature_cannot_redirect() {
  // Someone copies the claimant's signature from the mempool and pays themselves instead.
  !canary.spend(
    test_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(0),
    claim_tx(
      [at_canary(0, True)],
      [
        pay(
          #"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
          5_000_000,
        ),
      ],
      -1,
    ),
  )
}

test signature_for_another_utxo_refused() {
  !canary.spend(
    test_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(1),
    claim_tx([at_canary(1, True)], [pay(claimant, 5_000_000)], -1),
  )
}

test nums_canary_refuses_the_test_signature() {
  !canary.spend(
    nums_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(0),
    claim_tx([at_canary(0, True)], [pay(claimant, 5_000_000)], -1),
  )
}

test donation_needs_the_same_claim() {
  // A UTxO someone sent to the canary address without the token: spending it still burns the token.
  !canary.spend(
    test_pk,
    ref_of(9),
    None,
    test_sig,
    ref_of(0),
    claim_tx([at_canary(0, False)], [pay(claimant, 5_000_000)], 0),
  )
}

fn mint_tx(
  seed_spent: Bool,
  to: Output,
  amount: Int,
  name: ByteArray,
) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: if seed_spent {
      [Input { output_reference: ref_of(9), output: pay(claimant, 50_000_000) }]
    } else {
      [Input { output_reference: ref_of(8), output: pay(claimant, 50_000_000) }]
    },
    outputs: [to],
    mint: from_asset(canary_hash, name, amount),
  }
}

fn canary_output(amount: Int) -> Output {
  Output {
    address: from_script(canary_hash),
    value: merge(from_lovelace(10_000_000), from_asset(canary_hash, "", amount)),
    datum: NoDatum,
    reference_script: None,
  }
}

test mint_once_into_the_canary() {
  canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    mint_tx(True, canary_output(1), 1, ""),
  )
}

test mint_without_the_seed_refused() {
  !canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    mint_tx(False, canary_output(1), 1, ""),
  )
}

test mint_to_another_address_refused() {
  let elsewhere =
    Output {
      ..pay(claimant, 10_000_000),
      value: merge(from_lovelace(10_000_000), from_asset(canary_hash, "", 1)),
    }
  !canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    mint_tx(True, elsewhere, 1, ""),
  )
}

test mint_two_refused() {
  !canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    mint_tx(True, canary_output(2), 2, ""),
  )
}

test mint_other_name_refused() {
  !canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    mint_tx(True, canary_output(1), 1, "x"),
  )
}

test burn_allowed() {
  canary.mint(
    test_pk,
    ref_of(9),
    Void,
    canary_hash,
    claim_tx([at_canary(0, True)], [pay(claimant, 5_000_000)], -1),
  )
}
