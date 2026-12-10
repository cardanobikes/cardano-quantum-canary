"""Quantum canary helper (preprod). Standard library only; uses bip340.py and pqv.py from this directory.

  python3 cn.py nums                       the real canary's key (nothing up my sleeve) and its counter
  python3 cn.py testkey                    make keys/test.sk once (mode 600) and print the TEST canary key
  python3 cn.py claim TX REF OUT           sign a claim of canary UTxO REF (txid#ix) for draft TX with the
                                           TEST key; writes the redeemer (64-byte signature) as CBOR to OUT
  python3 cn.py verify TX REF RFILE        recompute the claim message from TX and check the signature in RFILE
  python3 cn.py message TX REF             print the claim message for TX
The message is blake2b_256("cardanochest/quantum-canary/v1" || serialise([REF]) || serialise(outputs)),
as validators/canary.ak computes it. The outputs are signed, so a copied signature can't move the bounty."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bip340, pqv

DOMAIN = b"cardanochest/quantum-canary/v1"
KEY = os.path.join(HERE, "keys", "test.sk")


def ref_of(s):
    txid, ix = s.split("#")
    return bytes.fromhex(txid), int(ix)


def message(tx, ref):
    _, outs = pqv.read_tx(tx)
    return pqv.intent_of([ref_of(ref)], outs, domain=DOMAIN)


def test_sk():
    return open(KEY, "rb").read()


def main(a):
    if a[:1] == ["nums"]:
        c, pk = bip340.nums_key()
        print("counter", c, "key", pk.hex())
    elif a[:1] == ["testkey"]:
        if not os.path.exists(KEY):
            os.makedirs(os.path.dirname(KEY), exist_ok=True)
            fd = os.open(KEY, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            os.write(fd, os.urandom(32)); os.close(fd)
        print(bip340.pubkey(test_sk()).hex())
    elif a[:1] == ["message"] and len(a) == 3:
        print(message(a[1], a[2]).hex())
    elif a[:1] == ["claim"] and len(a) == 4:
        m = message(a[1], a[2])
        sig = bip340.sign(test_sk(), m)
        open(a[3], "wb").write(pqv.encode(sig))
        print("message", m.hex()); print("signature", sig.hex())
    elif a[:1] == ["verify"] and len(a) == 4:
        m = message(a[1], a[2])
        sig, _ = pqv._cdec(open(a[3], "rb").read(), 0)
        ok = bip340.verify(bip340.pubkey(test_sk()), m, sig)
        print("OK" if ok else "BAD", m.hex())
        sys.exit(0 if ok else 1)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
