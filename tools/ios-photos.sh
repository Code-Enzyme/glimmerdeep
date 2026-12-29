#!/bin/bash
# tools/ios-photos.sh <folder> <name of the device>
# Takes the pictures out of every test result here (*.xcresult) and names them "<device>-<picture>".
set -euo pipefail
mkdir -p "$1"
for result in *.xcresult; do
  [ -d "$result" ] || continue
  raw=$(mktemp -d)
  xcrun xcresulttool export attachments --path "$result" --output-path "$raw" > /dev/null || continue
  jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName] | @tsv' "$raw/manifest.json" |
    while IFS=$'\t' read -r file name; do
      case "$file" in *.png | *.jpeg | *.jpg | *.heic) ;; *) continue ;; esac   # a failed test leaves reports of its own
      cp "$raw/$file" "$1/$2-$(printf %s "${name%%_*}" | tr -c 'A-Za-z0-9.-' '-').${file##*.}"
    done
done
ls "$1"
