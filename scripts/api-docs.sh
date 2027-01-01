#!/usr/bin/env bash
# Build the four Swift module archives and merge them into _site/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

image=swift:6.4.4-noble
run_swift() {
  # GitHub's runners have swift without docc in PATH.
  if command -v docc >/dev/null && swift --version 2>/dev/null | grep -q 'Swift version 6\.4\.4'; then
    "$@"
  else
    command -v docker >/dev/null || { echo 'Swift 6.4.4 or Docker is required' >&2; exit 2; }
    docker run --init --rm --user "$(id -u):$(id -g)" -e HOME=/src/.cache \
      -v "$PWD:/src" -w /src "$image" "$@"
  fi
}

rm -rf _site .build/api-docs .build/out/symbolgraph
mkdir -p .build/api-docs
run_swift swift package dump-symbol-graph --minimum-access-level public
generated_symbols=.build/out/symbolgraph
symbols_dir=.build/api-docs/symbol-graphs
[[ -d $generated_symbols ]] || { echo "symbol graph directory not found: $generated_symbols" >&2; exit 1; }
rm -rf "$symbols_dir"
mv "$generated_symbols" "$symbols_dir"

archives=()
for module in ReversiDomain ReversiUseCase ReversiAdapter ReversiWeb; do
  graph="$symbols_dir/$module.symbols.json"
  [[ -f $graph ]] || { echo "symbol graph not found: $graph" >&2; exit 1; }
  module_dir=".build/api-docs/$module"
  catalog="$module_dir/$module.docc"
  mkdir -p "$module_dir/symbols" "$catalog"
  cp "$graph" "$module_dir/symbols/"
  # shellcheck disable=SC2016 # The double backticks are DocC's link to the module.
  printf '# ``%s``\n\nAPI reference for the %s module.\n' "$module" "$module" > "$catalog/index.md"
  run_swift docc convert "$catalog" \
    --additional-symbol-graph-dir "$module_dir/symbols" \
    --fallback-display-name "$module" \
    --fallback-bundle-identifier "$module" \
    --transform-for-static-hosting \
    --hosting-base-path reversiswift \
    --warnings-as-errors \
    --output-path "$module_dir/$module.doccarchive"
  archives+=("$module_dir/$module.doccarchive")
done
run_swift docc merge "${archives[@]}" \
  --synthesized-landing-page-name ReversiSwift \
  --output-path _site
cat > _site/index.html <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>ReversiSwift API Documentation</title>
<meta http-equiv="refresh" content="0; url=documentation/">
<a href="documentation/">ReversiSwift API Documentation</a>
HTML
chmod -R a+rX _site
