#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
out="$PWD/build/coverage"
zsh -n Conectar.command
zsh -n Conectar-1Password.command
python3 Tests/manual_login.py
mkdir -p "$out/profiles"
cp assets/mark-github-16.svg "$out/"
swiftc -parse-as-library -D TESTING -swift-version 5 -target arm64-apple-macos14.0 \
    -profile-generate -profile-coverage-mapping \
    Sources/*.swift Tests/*.swift -o "$out/test"
rm -f "$out"/profiles/*.profraw(N)
LLVM_PROFILE_FILE="$out/profiles/%p.profraw" "$out/test"
xcrun llvm-profdata merge -sparse "$out"/profiles/*.profraw -o "$out/tests.profdata"
args=("$out/test" -instr-profile="$out/tests.profdata" -ignore-filename-regex='/Tests/')
xcrun llvm-cov report "${args[@]}" | tee "$out/report.txt"
xcrun llvm-cov show "${args[@]}" -format=html -output-dir="$out/html"
xcrun llvm-cov export "${args[@]}" -summary-only > "$out/summary.json"
