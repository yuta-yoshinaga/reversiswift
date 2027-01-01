#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

image=swift:6.4.4-noble
# A runner may carry an older Swift, so any other version goes to the image.
if swift --version 2>/dev/null | grep -q 'Swift version 6\.4'; then
  swift test --enable-code-coverage -c release -Xswiftc -enable-testing
  codecov_path=$(swift test -c release --show-codecov-path)
  test_root=$PWD
else
  command -v docker >/dev/null || { echo 'Swift 6.4 or Docker is required' >&2; exit 2; }
  mkdir -p .cache
  docker_swift() {
    docker run --init --rm --user "$(id -u):$(id -g)" -e HOME=/src/.cache \
      -v "$PWD:/src" -w /src "$image" "$@"
  }
  docker_swift swift test --enable-code-coverage -c release -Xswiftc -enable-testing
  codecov_path=$(docker_swift swift test -c release --show-codecov-path)
  codecov_path=${codecov_path/#\/src/$PWD}
  test_root=/src
fi

python=${PYTHON:-python3}
"$python" -I - "$codecov_path" "$test_root" <<'PY'
import json
import pathlib
import sys

report_path = pathlib.Path(sys.argv[1])
test_root = pathlib.Path(sys.argv[2])
report = json.loads(report_path.read_text())
files = []
for unit in report.get("data", []):
    files.extend(unit.get("files", []))

sources_root = test_root / "Sources"
counts = {"covered": 0, "total": 0}
for item in files:
    path = pathlib.Path(item["filename"])
    try:
        relative = path.relative_to(sources_root)
    except ValueError:
        continue
    if relative.parts[0] == "Server":
        continue
    summary = item.get("summary", {}).get("lines", {})
    counts["covered"] += summary.get("covered", 0)
    counts["total"] += summary.get("count", 0)

if not counts["total"]:
    raise SystemExit("coverage report contains no Sources/ lines")
percent = 100 * counts["covered"] / counts["total"]
print(f"Sources/ line coverage (excluding Server): {percent:.2f}%")
if percent < 80:
    raise SystemExit("line coverage is below 80%")
PY
