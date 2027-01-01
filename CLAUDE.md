# ReversiSwift

## Overview

ReversiSwift serves a browser Reversi game. The Swift server applies the game rules, chooses CPU moves, and returns drawing events to the shared page.

## Requirements

Use Swift 6.4.4. Docker is needed to build and smoke test the production image and to run commands when the local Swift version differs. Node.js 26 and npm are needed for the shared page browser tests.

## Commands

- `PORT=8080 swift run -c release Server` starts the server from the repository root. `PORT` defaults to 80.
- `swift test -c release -Xswiftc -enable-testing` runs Swift tests.
- `scripts/coverage.sh` checks that line coverage is at least 80%; it needs Swift 6.4.4 or Docker.
- `swift build -c release --static-swift-stdlib --product Server` builds the server used by the browser tests.
- `.claude/receipt-check.sh` runs `swift format lint --strict` and Swift tests.
- `scripts/api-docs.sh` builds the API documentation in `_site/`.
- `scripts/shared-page.sh check` checks the shared page copy.
- `scripts/smoke-image.sh reversiswift` checks a built Docker image.

## Architecture

`Sources/ReversiDomain/` contains the board, rules, CPU, and game state. `Sources/ReversiUseCase/` runs game operations. `Sources/ReversiAdapter/` translates requests and builds replies. `Sources/ReversiWeb/` serves HTTP routes, assets, sessions, cookies, and `/version`. `Sources/Server/` starts the server. SwiftPM module dependencies enforce the direction between these layers.

The session store is in memory. After a restart, the game is restored from the browser's game cookie. The store expires sessions after 24 hours and holds at most 10,000 entries.

The authoritative page and server contract is [reversigo's `docs/page-server-contract.md`](https://github.com/yuta-yoshinaga/reversigo/blob/develop/docs/page-server-contract.md).

`public/` is a copy of the tag in `scripts/shared-page.version`. Do not edit it here. Make page changes in reversigo, then run `scripts/shared-page.sh sync <tag>`.

`Tests/Golden/` records the Go version's behavior. Do not change expected results to match an implementation. Line coverage must remain at least 80%.

## Shared hooks

The files in `.claude/hooks/shared-hooks.manifest` are exact copies from repo-standards, at the commit in `scripts/shared-hooks.conf`. CI fails when a copy differs. Change them in repo-standards, then run `scripts/shared-hooks.sh sync <SHA>` here with a commit of its `develop`. Run `scripts/hooks-test.sh` after changing `.claude/` or `.agents/`.

## Skills, agents, and rules

Use `.claude/skills/land-pr` to check required PR gates and `.claude/skills/mutation-proof` to verify that a focused Swift test catches a mutation. The `vacuous-test-hunter` agent reviews Swift tests for assertions that miss claimed behavior. Repository contracts and Swift development rules are in `.agents/rules/` and `.claude/rules/swift.md`.

## Testing

Run relevant Swift tests with `swift test -c release -Xswiftc -enable-testing --filter <name>`, and use `scripts/shared-page.sh check` after page-related changes. CI builds and smoke tests the Docker image and runs the shared page browser tests against this server.

## Git workflow

`develop` is the default branch and the target for pull requests. A push to `master` deploys production and creates a GitHub Release. Pushes, pull requests, and merges require an explicit instruction in the current session.

The Verify Deploy workflow checks production after pushes to `master` and daily. Render deploys `master` using the root Dockerfile. The service is `reversiswift`, its health check is `/`, and its Build Filter is `Dockerfile, .dockerignore, Package.swift, Package.resolved, Sources/**, public/**`. When adding a file used by the image, add it to this list and to Render's Build Filter. When changing Render's Build Filter, update `scripts/verify-deploy.sh` to keep its site file list in sync.

`/version` returns the commit that is running.

`.github/workflows/api-docs.yml` builds the API documentation with DocC and publishes it at https://yuta-yoshinaga.github.io/reversiswift/ on every push to `develop`. Public declarations without documentation fail Swift format lint.

## Commit message format

Use Conventional Commits: `<type>[optional scope]: <description>`. Use a short, lowercase, imperative description without a period. Common types are `feat`, `fix`, `refactor`, `perf`, `docs`, `test`, `ci` and `chore`.

## Core principles

- Keep the Swift behavior aligned with the Go golden records.
- Keep the shared page unchanged in this repository; update it in reversigo and sync its release tag.
- Preserve the page and server contract when changing the HTTP interface or cookies.
- Keep production image inputs in sync with Render's Build Filter.
