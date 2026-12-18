#!/usr/bin/env bash
set -eu

for library in PNG JPEG libsharpyuv; do
    grep -F "Found $library:" "$1" || { echo "Missing $library" >&2; exit 1; }
done
for backend in jpegenc jpegdec x265 libde265 aomdec aomenc; do
    grep -F "'$backend' as built-in backend" "$1" || { echo "Missing $backend" >&2; exit 1; }
done
