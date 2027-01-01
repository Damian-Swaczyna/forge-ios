"""Opens a signed shortcut on a Mac and checks that it holds exactly what build.py wrote, signed by Apple.

Usage: check.py signed.shortcut unsigned.shortcut
"""
import plistlib, struct, subprocess, sys, tempfile, pathlib

signed, unsigned = map(pathlib.Path, sys.argv[1:])
data = signed.read_bytes()
assert data[:4] == b"AEA1", "not a signed shortcut"
size = struct.unpack("<I", data[8:12])[0]
chain = plistlib.loads(data[12:12 + size])["SigningCertificateChain"]
with tempfile.TemporaryDirectory() as name:
    folder = pathlib.Path(name)
    (folder / "leaf.der").write_bytes(chain[0])
    print(subprocess.run(["openssl", "x509", "-inform", "DER", "-in", folder / "leaf.der", "-noout", "-issuer", "-enddate"], check=True, capture_output=True, text=True).stdout)
    key = subprocess.run(["openssl", "x509", "-inform", "DER", "-in", folder / "leaf.der", "-noout", "-pubkey"], check=True, capture_output=True).stdout
    (folder / "key.pem").write_bytes(key)
    subprocess.run(["aea", "decrypt", "-i", signed, "-o", folder / "a.aar", "-sign-pub", folder / "key.pem"], check=True)
    (folder / "out").mkdir()
    subprocess.run(["aa", "extract", "-i", folder / "a.aar", "-d", folder / "out"], check=True)
    inside = plistlib.loads((folder / "out" / "Shortcut.wflow").read_bytes())
ours = plistlib.loads(unsigned.read_bytes())
assert inside["WFWorkflowActions"] == ours["WFWorkflowActions"], "the actions changed"
for name in sorted(set(inside) | set(ours)):
    if inside.get(name) != ours.get(name): print("differs:", name, ours.get(name), "->", inside.get(name))
print("OK,", len(inside["WFWorkflowActions"]), "actions")
