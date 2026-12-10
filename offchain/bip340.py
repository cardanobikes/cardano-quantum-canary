"""BIP-340 Schnorr signatures over secp256k1, standard library only, and the canary's nothing-up-my-sleeve key.

The canary key is the first x = SHA-256(TAG || counter) that is the x-coordinate of a curve point. Its
discrete logarithm is unknown to anyone (the same argument as BIP-341's unspendable key H): finding it
means solving the discrete logarithm problem, which is what a large quantum computer would do.
Plutus checks these signatures with the verifySchnorrSecp256k1Signature builtin."""
import hashlib, os

P = 2**256 - 2**32 - 977
N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
G = (0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798,
     0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8)
NUMS_TAG = b"cardanochest/quantum-canary/v1/nums"


def tagged(tag, msg):
    t = hashlib.sha256(tag.encode()).digest()
    return hashlib.sha256(t + t + msg).digest()


def add(a, b):
    if a is None: return b
    if b is None: return a
    if a[0] == b[0] and (a[1] + b[1]) % P == 0: return None
    if a == b: lam = 3 * a[0] * a[0] * pow(2 * a[1], P - 2, P) % P
    else: lam = (b[1] - a[1]) * pow(b[0] - a[0], P - 2, P) % P
    x = (lam * lam - a[0] - b[0]) % P
    return x, (lam * (a[0] - x) - a[1]) % P


def mul(k, pt=G):
    r = None
    while k:
        if k & 1: r = add(r, pt)
        pt = add(pt, pt); k >>= 1
    return r


def lift_x(x):
    if x >= P: return None
    c = (pow(x, 3, P) + 7) % P
    y = pow(c, (P + 1) // 4, P)
    if y * y % P != c: return None
    return x, y if y % 2 == 0 else P - y


def b32(i):
    return i.to_bytes(32, "big")


def pubkey(sk):
    return b32(mul(int.from_bytes(sk, "big"))[0])


def sign(sk, msg, aux=None):
    d0 = int.from_bytes(sk, "big")
    assert 1 <= d0 < N
    Pt = mul(d0)
    d = d0 if Pt[1] % 2 == 0 else N - d0
    aux = os.urandom(32) if aux is None else aux
    t = b32(d ^ int.from_bytes(tagged("BIP0340/aux", aux), "big"))
    k0 = int.from_bytes(tagged("BIP0340/nonce", t + b32(Pt[0]) + msg), "big") % N
    assert k0
    R = mul(k0)
    k = k0 if R[1] % 2 == 0 else N - k0
    e = int.from_bytes(tagged("BIP0340/challenge", b32(R[0]) + b32(Pt[0]) + msg), "big") % N
    sig = b32(R[0]) + b32((k + e * d) % N)
    assert verify(b32(Pt[0]), msg, sig)
    return sig


def verify(pk, msg, sig):
    Pt = lift_x(int.from_bytes(pk, "big"))
    r, s = int.from_bytes(sig[:32], "big"), int.from_bytes(sig[32:], "big")
    if Pt is None or r >= P or s >= N: return False
    e = int.from_bytes(tagged("BIP0340/challenge", sig[:32] + pk + msg), "big") % N
    R = add(mul(s), mul(N - e, Pt))
    return R is not None and R[1] % 2 == 0 and R[0] == r


def nums_key(tag=NUMS_TAG):
    """(counter, 32-byte x-only key): the first SHA-256(tag || counter) that lies on the curve."""
    for c in range(1 << 16):
        x = int.from_bytes(hashlib.sha256(tag + c.to_bytes(4, "big")).digest(), "big")
        if lift_x(x) is not None:
            return c, b32(x)
    raise SystemExit("no point found")


if __name__ == "__main__":
    c, pk = nums_key()
    print("nums counter", c, "key", pk.hex())
    sk = os.urandom(32)
    m = hashlib.sha256(b"selftest").digest()
    s = sign(sk, m)
    assert verify(pubkey(sk), m, s) and not verify(pubkey(sk), m[:-1] + bytes([m[-1] ^ 1]), s)
    print("selftest ok")
