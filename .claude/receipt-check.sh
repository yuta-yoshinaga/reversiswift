#!/usr/bin/env bash
# Checks for a finished change; `quick` skips the tests. dele-receipt runs this too.
# Uses Docker when there is no Swift on this machine.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
image=swift:6.4.4-noble
if ! command -v swift >/dev/null && [[ -z ${IN_SWIFT_IMAGE:-} ]]; then
  mkdir -p .cache
  exec docker run --rm --init --user "$(id -u):$(id -g)" -e IN_SWIFT_IMAGE=1 -e HOME=/src/.cache \
    -v "$PWD:/src" -w /src "$image" .claude/receipt-check.sh "$@"
fi
swift format lint --strict --recursive Package.swift Sources Tests
# The recorded games are slow without optimization.
options=(-c release -Xswiftc -enable-testing)
swift build "${options[@]}" --build-tests
[[ ${1:-} == quick ]] || swift test "${options[@]}" --skip-build
