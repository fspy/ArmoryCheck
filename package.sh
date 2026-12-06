#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

VERSION="$(sed -n 's/^## Version:[[:space:]]*//p' ArmoryCheck.toc | tr -d '\r')"
if [[ -z "$VERSION" ]]; then
  echo "Could not read ## Version from ArmoryCheck.toc" >&2
  exit 1
fi

NAME="ArmoryCheck-${VERSION}"
OUT="dist"
STAGE="${OUT}/stage/ArmoryCheck"

rm -rf "$OUT/stage"
rm -f "$OUT/${NAME}.zip" "$OUT/release.json"
mkdir -p "$STAGE"

cp ArmoryCheck.toc Core.lua Popup.lua UnitMenus.lua README.md "$STAGE/"

(cd "$OUT/stage" && zip -qr "../${NAME}.zip" ArmoryCheck)

# WowUp's GitHub provider only offers a Forever build when a release.json
# lists it (or the zip name ends in -forever / -camelot).
cat > "$OUT/release.json" <<EOF
{
  "releases": [
    {
      "name": "ArmoryCheck",
      "version": "${VERSION}",
      "filename": "${NAME}.zip",
      "nolib": false,
      "metadata": [
        { "flavor": "forever", "interface": 16001 }
      ]
    }
  ]
}
EOF

rm -rf "$OUT/stage"
echo "Built dist/${NAME}.zip"
echo "Built dist/release.json"
