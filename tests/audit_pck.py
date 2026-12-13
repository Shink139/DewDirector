"""Audit the unencrypted Godot 4.6 source or Windows release PCK."""
import hashlib
import re
import json
import struct
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
expected = set(json.loads((root / "tests/release_files.json").read_text()))
pack = Path(sys.argv[1]) if len(sys.argv)>1 else root.parent / "DewDirector.pck"
release = "--release" in sys.argv
if release:
    scripts = {name for name in expected if name.endswith(".gd")}
    expected -= scripts | {"project.godot","main.tscn","sample/ground.png"}
    expected.update(name+suffix for name in scripts for suffix in ("c",".remap"))
    expected.update({"project.binary","icudt_godot.dat","main.tscn.remap",
                     "assets/icon.png.import","sample/ground.png.import",
                     ".godot/global_script_class_cache.cfg",".godot/uid_cache.bin"})
    for name in ("assets/icon.png","sample/ground.png"):
        expected.add(re.search(r'path="res://([^"]+)"',(root/(name+".import")).read_text())[1])
data = pack.read_bytes()
assert data[:4] == b"GDPC" and struct.unpack_from("<I",data,4)[0]==3
base, index = struct.unpack_from("<QQ",data,24)
n, = struct.unpack_from("<I",data,index)
index += 4
seen = set()
for _ in range(n):
    length, = struct.unpack_from("<I",data,index)
    index += 4
    name = data[index:index+length].rstrip(b"\0").decode()
    index += length
    offset, size, digest, flags = struct.unpack_from("<QQ16sI",data,index)
    index += 36
    if release and re.fullmatch(r"\.godot/exported/\d+/export-[a-f0-9]{32}-main\.scn",name):
        assert not any(f.endswith(".scn") for f in expected)
        expected.add(name)
    assert name in expected and name not in seen and flags==0, name
    seen.add(name)
    raw = data[base+offset:base+offset+size]
    assert hashlib.md5(raw).digest()==digest , name
    if not release or name.endswith((".json",".tmx",".tsx",".png",".ico")):
        assert raw==(root/name).read_bytes(), name
    if not release and name.endswith((".png",".jpg",".webp",".ctex",".xnb")):
        assert name in ("sample/ground.png","assets/icon.png"), name
    assert all(marker not in raw for marker in (b"D:/",b"D:\\",b"C:/Users/",b"steamapps/common/",b"res://tests/",b"res://reference/")), name
assert seen==expected and index==len(data), (expected-seen,index,len(data))
if release: assert any(f.endswith(".scn") for f in seen)
print("PASS",n,"files verified against manifest and source")
