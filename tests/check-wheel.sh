#!/usr/bin/env bash
set -euo pipefail

wheel=$1
image=$2
tests=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${PYTHON:-python3}" -m venv "$work/venv"
if [[ -d "$work/venv/Scripts" ]]; then
    source "$work/venv/Scripts/activate"
else
    source "$work/venv/bin/activate"
fi
if [[ $(uname) == Darwin ]]; then
    python -c 'import platform, sys; assert platform.machine() == sys.argv[1]' "$3"
    export ARCHFLAGS="-arch $3"
fi
python -m pip install "$wheel" cffi setuptools
python "$tests/smoke.py" "$image"
cd "$work"
python "$tests/smoke_cffi.py"
