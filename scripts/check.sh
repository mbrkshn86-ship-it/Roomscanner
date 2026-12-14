#!/usr/bin/env bash
# Local sanity check (the real compile + XCTest run happens in GitHub Actions on macOS).
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import yaml, pathlib, re, sys
for f in ["project.yml", ".github/workflows/build.yml"]:
    yaml.safe_load(open(f))
bad = 0
files = sorted(pathlib.Path(".").glob("RoomScanner*/**/*.swift"))
for f in files:
    s = re.sub(r'"(?:\\.|[^"\\])*"', '""', f.read_text())
    s = re.sub(r'//.*', '', s)
    for a, b in ["{}", "()", "[]"]:
        if s.count(a) != s.count(b):
            print(f"UNBALANCED {a}{b}: {f}"); bad += 1
tests = [m for f in files if "Tests" in str(f) for m in re.findall(r"func (test\w+)", f.read_text())]
print(f"{len(files)} swift files, {len(tests)} tests, {bad} problems")
sys.exit(1 if bad else 0)
PY
