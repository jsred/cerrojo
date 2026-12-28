#!/bin/zsh
set -eu
cd "${0:A:h}"
app=build/Cerrojo.app
/bin/rm -rf "$app"
mkdir -p "$app/Contents/"{MacOS,Resources} build/Cerrojo.iconset
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
cp LICENSE Conectar.command Conectar-1Password.command "$app/Contents/Resources/"
cp assets/mark-github-16.svg assets/Octicons-LICENSE "$app/Contents/Resources/"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if (( scale == 2 )); then suffix="@2x"; fi
    pixels=$((size*scale))
    sips -s format png -z "$pixels" "$pixels" assets/icon.svg --out "build/Cerrojo.iconset/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil --convert icns build/Cerrojo.iconset --output "$app/Contents/Resources/Cerrojo.icns"
swiftc -parse-as-library -O -swift-version 5 -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$app/Contents/MacOS/Cerrojo"
codesign -fs - --options runtime --identifier local.julian.cerrojo "$app"
codesign --verify --strict --deep "$app"
python3 Tests/check_archive.py "$app"
