"""Set the Windows product version string before signing a separate-PCK build."""
import ctypes as win
import configparser
from pathlib import Path
from struct import pack, unpack_from

root = Path(__file__).resolve().parents[1]
exe = root.parent / "build/DewDirector.exe"
project = configparser.ConfigParser()
project.read_string("[engine]\n" + (root/"project.godot").read_text("utf8"))
app = project["application"]
name = app["config/name"].strip('"')
version = app["config/version"].strip('"')
numeric = version.split()[0]+".0"
a,b,c,d = map(int,numeric.split("."))
assert exe.stem == name and exe.with_suffix(".pck").is_file()
assert "binary_format/embed_pck=false" in (root/"export_presets.cfg").read_text()
icon = (root/"assets/icon.ico").read_bytes()
binary = exe.read_bytes()
for i in range(unpack_from("<H",icon,4)[0]):
    size, offset = unpack_from("<II", icon, 14+i*16)
    assert icon[offset:offset+size] in binary, "Icon mismatch"

def wide(s):
    return (s+"\0").encode("utf-16le")

def pad(x):
    return x + bytes(-len(x)%4)

def block(key, value=b"", children=(), text=True):
    data = pad(bytes(6)+wide(key)) + value
    for child in children:
        data = pad(data)+child
    return pack("<HHH",len(data),len(value)//(2 if text else 1),text)+data[6:]

strings = dict(ProductName=name, FileDescription=app["config/description"].strip('"'),
               InternalName=name, OriginalFilename=exe.name, ProductVersion=version, FileVersion=numeric)
table = block("040904B0",children=[block(k,wide(v)) for k,v in strings.items()])
fixed = pack("<13I",0xFEEF04BD,0x10000,a<<16|b,c<<16|d,a<<16|b,c<<16|d,63,
             2 if "Beta" in version else 0,0x40004,1,0,0,0)
translation = block("Translation",pack("<HH",0x409,1200),text=False)
resource = block("VS_VERSION_INFO",fixed,[block("StringFileInfo",children=[table]),
                 block("VarFileInfo",children=[translation])],False)
api = win.WinDLL("kernel32",use_last_error=True)
api.BeginUpdateResourceW.restype = win.c_void_p
handle = api.BeginUpdateResourceW(str(exe),0)
if not handle:
    raise win.WinError(win.get_last_error())
handle = win.c_void_p(handle)
if not api.UpdateResourceW(handle,win.c_void_p(16),win.c_void_p(1),0x409,resource,len(resource)):
    error = win.get_last_error()
    api.EndUpdateResourceW(handle,1)
    raise win.WinError(error)
if not api.EndUpdateResourceW(handle,0):
    raise win.WinError(win.get_last_error())
print(name,version,"icon verified")
