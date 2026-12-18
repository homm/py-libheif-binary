#!/usr/bin/env bash
set -eu

grep -F "Found libpng, version" "$1" || { echo "Missing PNG" >&2; exit 1; }
grep -F "Found JPEG:" "$1" || { echo "Missing JPEG" >&2; exit 1; }
for backend in x265 libde265 aomdec aomenc; do
    grep -F "'$backend' as built-in backend" "$1" || { echo "Missing $backend" >&2; exit 1; }
done
