#!/bin/bash
set -eu
cd "$(dirname "$0")"
d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
python3 Tests/fixtures.py "$d"
shasum -a 256 "$d/winmail.dat" > "$d/before"
./compiler.sh -O Core/*.swift Tests/main.swift -o "$d/tests"
"$d/tests" "$d" "$@"
shasum -a 256 -c "$d/before"
python3 - "$d" <<'PY'
from pathlib import Path
import sys,zipfile
p=Path(sys.argv[1])
with zipfile.ZipFile(p/'export/添付ファイル.zip') as z:
    assert z.testzip() is None and len(set(z.namelist())) == 8
    for i,n in enumerate(z.namelist()):
        assert '/' not in n and z.read(n)==(p/str(i)).read_bytes()
print('PASS independent ZIP verification')
PY
./compiler.sh -parse-as-library Core/*.swift App/AttachmentTable.swift App/Model.swift Tests/Transfer.swift -o "$d/transfer"
"$d/transfer" "$d"
