#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/swift" <<'SWIFT'
#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then
  echo 'Swift version 6.4.4 (test)'
elif [[ $1 == package && $2 == dump-symbol-graph ]]; then
  mkdir -p .build/out/symbolgraph
  for module in ReversiDomain ReversiUseCase ReversiAdapter ReversiWeb; do
    printf '{"module":{"name":"%s"}}\n' "$module" > ".build/out/symbolgraph/$module.symbols.json"
  done
else
  exit 1
fi
SWIFT
mkdir -p "$TMP/repo/scripts"
cp "$ROOT/scripts/api-docs.sh" "$TMP/repo/scripts/api-docs.sh"
cat > "$TMP/bin/docc" <<'DOCC'
#!/usr/bin/env bash
set -euo pipefail
operation=$1; shift
output=
while (($#)); do
  if [[ $1 == --output-path ]]; then output=$2; shift 2; else shift; fi
done
[[ -n $output ]] || exit 1
mkdir -p "$output"
if [[ $operation == convert ]]; then touch "$output/archive-marker"; else mkdir -p "$output/documentation"; fi
DOCC
chmod +x "$TMP/bin/swift" "$TMP/bin/docc"
PATH="$TMP/bin:$PATH" bash "$TMP/repo/scripts/api-docs.sh"
for module in ReversiDomain ReversiUseCase ReversiAdapter ReversiWeb; do
  [[ -f "$TMP/repo/.build/api-docs/$module/$module.doccarchive/archive-marker" ]] || { echo "missing archive for $module" >&2; exit 1; }
  [[ -f "$TMP/repo/.build/api-docs/$module/symbols/$module.symbols.json" ]] || { echo "missing symbol graph for $module" >&2; exit 1; }
done
[[ -f "$TMP/repo/_site/documentation" ]] || [[ -d "$TMP/repo/_site/documentation" ]]
grep -q 'url=documentation/' "$TMP/repo/_site/index.html"
echo 'API docs script test passed'
