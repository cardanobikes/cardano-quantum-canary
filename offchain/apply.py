"""Apply the preprod parameters with `aiken blueprint apply` and write cardano-cli script files.
Usage: python3 offchain/apply.py <out-dir>   (run from the project root, after `aiken build`)"""
import json, os, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pqv

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
NUMS = bytes.fromhex("18546283d8ad315c3e13b88ec4da971d8a282880dbfb19162cd5bebfffe8d0cc")
TEST = bytes.fromhex("8203cac73b1c82b9f2626a1edef1fe50fa8015f7acbd02ad387896aff5c14c22")
# Seeds: plain UTxOs of this chat's funding key (no reference scripts on them).
SEEDS = {"canary-real": (bytes.fromhex("00f91638a6f7b90f677ed679237ade38b7da0a79b6f2d849f975edb44dd3bce9"), 2),
         "canary-test": (bytes.fromhex("d972bb9da1fffb9ca5a68b7e702eb763b1754b7396543cdbf62813ec538e2d2d"), 0)}
OWNER = bytes.fromhex("abeb57c070befd1861a8208c7d8d90f6bad57d6c6efdf7845fb3dd37")
PQ = bytes.fromhex("aa5b37dab4200b89e490871ca31910868bc26efb18fbe4884a3eb0e0")   # SLH-DSA wallet v1 on preprod


def apply(module, params):
    src = "plutus.json"
    for i, p in enumerate(params):
        dst = os.path.join(OUT, "tmp%d.json" % i)
        subprocess.run(["aiken", "blueprint", "apply", "-i", src, "-o", dst, "-m", module, "-v", module, pqv.encode(p).hex()],
                       check=True, capture_output=True)
        src = dst
    v = [x for x in json.load(open(src))["validators"] if x["title"] == "%s.%s.spend" % (module, module)][0]
    for i in range(len(params)): os.remove(os.path.join(OUT, "tmp%d.json" % i))
    assert not v.get("parameters"), "parameters left"
    return bytes.fromhex(v["compiledCode"]), v["hash"]


def write(name, code, h):
    n = len(code)   # a definite-length CBOR byte string, as cardano-cli writes script files
    head = bytes([0x40 + n]) if n < 24 else bytes([0x58, n]) if n < 256 else bytes([0x59]) + n.to_bytes(2, "big")
    env = {"type": "PlutusScriptV3", "description": name, "cborHex": (head + code).hex()}
    json.dump(env, open(os.path.join(OUT, name + ".plutus"), "w"), indent=4)
    addr = pqv.bech32("addr_test", bytes([0x70]) + bytes.fromhex(h))
    print("%-12s hash %s  %d bytes  %s" % (name, h, len(code), addr))
    return addr


res = {}
for name, pk in (("canary-real", NUMS), ("canary-test", TEST)):
    code, h = apply("canary", [pk, pqv.Constr(0, list(SEEDS[name]))])
    res[name] = (h, write(name, code, h))
for name, canary in (("gate-real", "canary-real"), ("gate-test", "canary-test")):
    code, h = apply("gate", [OWNER, bytes.fromhex(res[canary][0]), PQ])
    res[name] = (h, write(name, code, h))
json.dump({k: {"hash": v[0], "address": v[1]} for k, v in res.items()}, open(os.path.join(OUT, "scripts.json"), "w"), indent=1)
