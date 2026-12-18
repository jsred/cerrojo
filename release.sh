#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

mode=${1:-prepare}
[[ "$mode" == prepare || "$mode" == sign || "$mode" == publish ]] || { echo "Uso: ./release.sh [prepare|sign|publish]" >&2; exit 2; }
repo=jsred/cerrojo
account=jsred.cerrojo
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' && "$build" =~ '^[1-9][0-9]*$' ]] || { echo "Versión o compilación inválida" >&2; exit 1; }
tag="v$version"
notes="releases/$version.md"
[[ -s "$notes" ]] || { echo "Faltan las notas en $notes" >&2; exit 1; }
if [[ "$mode" == publish ]]; then
    [[ -z "$(git status --porcelain)" ]] || { echo "Guardá los cambios en Git antes de publicar." >&2; exit 1; }
    head=$(git rev-parse HEAD)
    [[ "$(gh api "repos/$repo/commits/main" --jq .sha)" == "$head" ]] || { echo "El commit local debe estar en main de GitHub." >&2; exit 1; }
    previous=$(gh release list --repo "$repo" --exclude-drafts --exclude-pre-releases --limit 1 --json tagName --jq '.[0].tagName // empty')
    if [[ -n "$previous" ]]; then
        old=$(gh api "repos/$repo/contents/Info.plist?ref=$previous" -H 'Accept: application/vnd.github.raw+json')
        oldBuild=$(printf '%s\n' "$old" | plutil -extract CFBundleVersion raw -)
        [[ "$oldBuild" =~ '^[1-9][0-9]*$' ]] && (( build > oldBuild )) || { echo "Aumentá CFBundleVersion." >&2; exit 1; }
        [[ "$(printf '%s\n' "$previous" "$tag" | sort -V | tail -1)" == "$tag" && "$previous" != "$tag" ]] || { echo "Aumentá la versión publicada." >&2; exit 1; }
    fi
fi

if [[ "$mode" != prepare ]]; then
    sdk=$(./sparkle.sh)
    [[ "$("$sdk/bin/generate_keys" --account "$account" -p)" == "$(plutil -extract SUPublicEDKey raw Info.plist)" ]] || {
        echo "La clave de publicación del Llavero no coincide con la de Cerrojo." >&2
        exit 1
    }
fi
./test.sh
./build.sh
tmp=$(mktemp -d "$PWD/build/release.XXXXXXXX")
trap '/bin/rm -rf "$tmp"' EXIT
archive="Cerrojo-$version-arm64.zip"
ditto -c -k --keepParent --norsrc --noextattr --noacl "build/Cerrojo.app" "$tmp/$archive"
ditto -x -k "$tmp/$archive" "$tmp/unpacked"
codesign --verify --deep --strict "$tmp/unpacked/Cerrojo.app"
python3 Tests/check_archive.py "$tmp/unpacked/Cerrojo.app"
dest="build/releases/$tag"
mkdir -p "$dest"
if [[ "$mode" == prepare ]]; then
    cp "$tmp/$archive" "$dest/"
    rm -f "$dest/$archive.sig" "$dest/$archive.sha256"
    echo "ZIP listo en $dest/$archive"
    exit 0
fi
(cd "$tmp" && shasum -a 256 "$archive" > "$archive.sha256")
"$sdk/bin/sign_update" --account "$account" -p "$tmp/$archive" > "$tmp/$archive.sig"
swift Tools/verify.swift "$tmp/$archive" "$tmp/$archive.sig"
cp "$tmp/$archive" "$tmp/$archive.sig" "$tmp/$archive.sha256" "$dest/"
echo "Listo en $dest"
if [[ "$mode" == publish ]]; then
    [[ "$(git rev-parse HEAD)" == "$head" && -z "$(git status --porcelain)" ]] || { echo "El código cambió durante la preparación." >&2; exit 1; }
    gh release create "$tag" --repo "$repo" --target "$head" --latest --title "Cerrojo $version" \
        --notes-file "$notes" "$dest/$archive" "$dest/$archive.sig" "$dest/$archive.sha256"
fi
