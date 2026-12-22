#!/bin/sh
set -eu

SOURCE="preferences/Resources/icon.svg"
BUNDLE_ICON="preferences/Resources/icon.png"
REPO_ICON="CydiaIcon.png"

test -s "$SOURCE"
convert -background none -density 192 "$SOURCE" -resize 128x128 -colors 128 -type Palette -strip -define png:compression-level=9 "$BUNDLE_ICON"
cp "$BUNDLE_ICON" "$REPO_ICON"

identify "$BUNDLE_ICON" "$REPO_ICON"
test -s "$BUNDLE_ICON"
test -s "$REPO_ICON"
