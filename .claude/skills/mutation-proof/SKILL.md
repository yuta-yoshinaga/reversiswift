---
name: mutation-proof
description: Check that a focused Swift test detects a one-literal mutation and restore the source bytes exactly.
allowed-tools: Read, Grep, Glob, Bash
argument-hint: "<file> <old-literal> <new-literal> -- <test command...>"
---

# Mutation Proof

Use a small change that should break a real assertion. This example changes a public API literal and runs its focused test:

```bash
bash .claude/skills/mutation-proof/scripts/mutate.sh Sources/ReversiDomain/Color.swift 'case white = 2' 'case white = 3' -- swift test -c release -Xswiftc -enable-testing --filter pageNumbersAndOpponentsMatchProtocol
```

The old literal must occur exactly once. The script restores the original bytes, including CRLF, before the baseline run. It counts every swift-testing summary row, strips ANSI color codes, and counts failed test rows. Passed is total tests minus failed tests; each summary row is counted separately. `PROVEN` requires at least one executed test and at least one failure after mutation, then a successful restored run. A successful mutated command with tests executed is `NOT PROVEN`. Zero executed tests, or a mutated command that fails without a failed test, is `INCONCLUSIVE`. A failed restored command is `BROKEN BASELINE`. All outcomes except `PROVEN` exit 1. An ambiguous literal exits 3 without editing the file.
