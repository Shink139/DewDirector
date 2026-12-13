"""Stage a clean Godot project so even the UID cache excludes local files."""
import json
import shutil
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
stage = Path(sys.argv[1]).resolve()
stage.mkdir(parents=True, exist_ok=False)
files = json.loads((root / "tests/release_files.json").read_text())
for name in files + ["export_presets.cfg"]:
    path = root / name
    target = stage / name
    target.parent.mkdir(exist_ok=True, parents=True)
    shutil.copyfile(path, target)
    suffix = {".gd": ".uid", ".png": ".import"}.get(path.suffix)
    if suffix and Path(str(path)+suffix).is_file():
        shutil.copyfile(str(path)+suffix, str(target)+suffix)
