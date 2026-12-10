//// A canary-gated script: an Ed25519 path that works only while the canary is unclaimed, and a
//// post-quantum path that always works.
////
//// - Ed25519 path: `owner` signs the transaction, and a reference input shows the canary's
////   token (policy `canary`). Once someone claims the canary, the token is burned and this
////   path closes for good.
//// - Post-quantum path: the transaction also spends from `pq_wallet` (in the demo, the
////   SLH-DSA wallet), whose own script checks a post-quantum signature over every input
////   reference and output, this script's input included.

use aiken/collection/list
use aiken/crypto.{ScriptHash, VerificationKeyHash}
use cardano/address.{Script, from_script, from_verification_key}
use cardano/assets.{PolicyId, from_asset, from_lovelace, merge}
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, placeholder,
}

validator gate(
  owner: VerificationKeyHash,
  canary: PolicyId,
  pq_wallet: ScriptHash,
) {
  spend(
    _datum: Option<Data>,
    _redeemer: Data,
    _own_ref: OutputReference,
    self: Transaction,
  ) {
    or {
      and {
        list.has(self.extra_signatories, owner),
        list.any(
          self.reference_inputs,
          fn(i) { assets.quantity_of(i.output.value, canary, "") == 1 },
        ),
      },
      list.any(
        self.inputs,
        fn(i) { i.output.address.payment_credential == Script(pq_wallet) },
      ),
    }
  }

  else(_) {
    fail
  }
}

// ## Tests

const owner_key = #"11111111111111111111111111111111111111111111111111111111"

const canary_policy =
  #"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

const pq_hash = #"dddddddddddddddddddddddddddddddddddddddddddddddddddddddd"

const gate_hash = #"abababababababababababababababababababababababababababab"

fn ref_of(n: Int) -> OutputReference {
  OutputReference {
    transaction_id: #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    output_index: n,
  }
}

fn utxo(n: Int, out: Output) -> Input {
  Input { output_reference: ref_of(n), output: out }
}

fn plain(addr_script: Bool, hash: ByteArray) -> Output {
  Output {
    address: if addr_script {
      from_script(hash)
    } else {
      from_verification_key(hash)
    },
    value: from_lovelace(5_000_000),
    datum: NoDatum,
    reference_script: None,
  }
}

fn canary_utxo(policy: ByteArray) -> Input {
  utxo(
    7,
    Output {
      address: from_script(policy),
      value: merge(from_lovelace(10_000_000), from_asset(policy, "", 1)),
      datum: NoDatum,
      reference_script: None,
    },
  )
}

fn run(
  signers: List<ByteArray>,
  refs: List<Input>,
  extra_inputs: List<Input>,
) -> Bool {
  gate.spend(
    owner_key,
    canary_policy,
    pq_hash,
    None,
    Void,
    ref_of(0),
    Transaction {
      ..placeholder,
      inputs: [utxo(0, plain(True, gate_hash)), ..extra_inputs],
      reference_inputs: refs,
      extra_signatories: signers,
    },
  )
}

test ed25519_while_canary_unclaimed() {
  run([owner_key], [canary_utxo(canary_policy)], [])
}

test ed25519_after_claim_refused() {
  // The token is burned, so no reference input can show it.
  !run([owner_key], [], [])
}

test ed25519_needs_owner() {
  !run(
    [#"22222222222222222222222222222222222222222222222222222222"],
    [canary_utxo(canary_policy)],
    [],
  )
}

test fake_canary_refused() {
  !run(
    [owner_key],
    [canary_utxo(#"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee")],
    [],
  )
}

test pq_path_always_open() {
  run([], [], [utxo(1, plain(True, pq_hash))])
}

test pq_path_needs_the_pq_script() {
  !run(
    [],
    [],
    [
      utxo(
        1,
        plain(True, #"cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"),
      ),
    ],
  )
}
