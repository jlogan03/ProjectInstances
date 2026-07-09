#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$repo_root"

if ! command -v zip >/dev/null 2>&1; then
    echo "error: zip is required to build a KiCad PCM package" >&2
    exit 1
fi

if [[ ! -f src/sexpdata/sexpdata.py ]]; then
    echo "error: src/sexpdata/sexpdata.py is missing; run: git submodule update --init src/sexpdata" >&2
    exit 1
fi

short_sha="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
version="${VERSION:-1.3.3+local.${short_sha}}"
output="${1:-dist/projectinstances-${version}.zip}"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

mkdir -p \
    "$stage/plugins/interface" \
    "$stage/plugins/sexpdata" \
    "$stage/resources" \
    "$(dirname "$output")"

cp src/*.py "$stage/plugins/"
cp src/interface/*.py "$stage/plugins/interface/"
cp src/sexpdata/sexpdata.py "$stage/plugins/sexpdata/"

# PCM icon is 64x64.  The action-plugin toolbar icon lives in plugins/icon.png.
cp images/icon64.png "$stage/resources/icon.png"
cp images/icon32.png "$stage/plugins/icon.png"

install_size="$(du -sb "$stage/plugins" "$stage/resources" | awk '{ total += $1 } END { print total }')"

python3 - "$stage/metadata.json" "$version" "$install_size" <<'PY'
import json
import sys

metadata_path, version, install_size = sys.argv[1], sys.argv[2], int(sys.argv[3])

metadata = {
    "$schema": "https://go.kicad.org/pcm/schemas/v2",
    "name": "Project Instances",
    "description": "Import another KiCad project through the use of sheets",
    "description_full": (
        "Create a KiCad sub-project, include its schematic as a sheet, "
        "and replicate its PCB layout as many times as needed."
    ),
    "identifier": "com.github.officialdyray.projectinstances",
    "type": "plugin",
    "author": {
        "name": "officialdyray",
        "contact": {
            "github": "https://github.com/OfficialDyray"
        },
    },
    "maintainer": {
        "name": "local fork",
        "contact": {},
    },
    "license": "MIT",
    "resources": {
        "homepage": "https://github.com/OfficialDyray/ProjectInstances"
    },
    "versions": [
        {
            "version": version,
            "status": "development",
            "kicad_version": "10.0",
            "runtime": "swig",
            "install_size": install_size,
        }
    ],
}

with open(metadata_path, "w", encoding="utf-8") as f:
    json.dump(metadata, f, indent=4)
    f.write("\n")
PY

rm -f "$output"
(
    cd "$stage"
    zip -X -r "$repo_root/$output" metadata.json plugins resources >/dev/null
)

sha256="$(sha256sum "$output" | awk '{ print $1 }')"
size="$(stat -c '%s' "$output")"

cat <<EOF
Built KiCad PCM package:
  $output
  version: $version
  size:    $size bytes
  sha256:  $sha256

Install in KiCad with: Plugin and Content Manager -> Install from File...
EOF
