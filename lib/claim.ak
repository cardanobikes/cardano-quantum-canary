//// The message a claim signs, shared by the validator and its tests.

use aiken/cbor
use aiken/crypto.{blake2b_256}
use aiken/primitive/bytearray
use cardano/transaction.{Output, OutputReference}

/// Domain tag, so a canary signature can't be reused for anything else.
pub const domain = "cardanochest/quantum-canary/v1"

/// A claim signs the canary UTxO it spends and every output of the transaction, so a copied
/// signature can't send the bounty anywhere else. Same shape as the cardanochest wallets'
/// intent (blake2b_256(domain || serialise(input refs) || serialise(outputs))), with only the
/// canary's own reference in the list.
pub fn claim_message(
  own_ref: OutputReference,
  outputs: List<Output>,
) -> ByteArray {
  blake2b_256(
    bytearray.concat(
      domain,
      bytearray.concat(cbor.serialise([own_ref]), cbor.serialise(outputs)),
    ),
  )
}
