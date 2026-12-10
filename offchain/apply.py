"""Apply the preprod parameters with `aiken blueprint apply` and write cardano-cli script files.
Usage: python3 offchain/apply.py <out-dir>   (run from the project root, after `aiken build`)"""
import json, os, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pqv

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
NUMS = bytes.fromhex("dd842e594dc4b93c4c1db24a649cc3fac319c9e9fee2a950caada56430bb1695")   # BIKES/quantum-canary/v2/nums
TEST = bytes.fromhex("ca56a8a70eb5e406ee8eff7ffd6160e31259eeecbf331ea51f9207bee877bd64")
# Seeds: plain UTxOs of this chat's funding key (no reference scripts on them).
SEEDS = {"canary-real": (bytes.fromhex("12ffe7910ae5863ea5f7540ea20410178b43066547e1a5cd0e35a2e7a9ff5e56"), 5),
         "canary-test": (bytes.fromhex("03501328c06656e1056e14aa67cf4bb87d42d5ccdb8aadd7aa3891caf0fef653"), 0)}
OWNER = bytes.fromhex("abeb57c070befd1861a8208c7d8d90f6bad57d6c6efdf7845fb3dd37")
PQ = bytes.fromhex("91ededb06a855f3975133203409fd766b2bcce8b1213d581696b4e54")   # SLH-DSA wallet v3 (BIKES) on preprod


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
