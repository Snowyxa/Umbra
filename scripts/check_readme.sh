#!/bin/sh
# Fails when WHATS_NEW.md has a new part that the README hasn't been checked against.
# The README holds the title of the newest part it covers: <!-- covers: Title -->
set -eu
cd "$(dirname "$0")/.."
newest=$(sed -n 's/^## *//p' WHATS_NEW.md | head -n 1)
covered=$(sed -n 's/^<!-- covers: \(.*\) -->$/\1/p' README.md | head -n 1)
if [ -z "$newest" ] || [ "$newest" != "$covered" ]; then
  echo "README.md is behind. Newest part of WHATS_NEW.md: \"$newest\". README covers: \"$covered\"."
  echo "Update \"What's in it\" in README.md if something big changed, then set: <!-- covers: $newest -->"
  exit 1
fi
echo "README.md is up to date with \"$newest\"."
