# ReversiSwift

## Overview

ReversiSwift serves a browser Reversi game. The Swift server applies the game rules, chooses CPU moves, and returns drawing events to the shared page.

## Requirements

Install Swift 6.4 or later. Docker is needed to build and smoke test the production image. Node.js 26 and npm are needed for the shared page browser tests.

## Commands

- `PORT=8080 swift run -c release Server` starts the server from the repository root. `PORT` defaults to 80.
- `swift test -c release -Xswiftc -enable-testing` runs Swift tests.
- `scripts/coverage.sh` checks that line coverage is at least 80%.
- `.claude/receipt-check.sh` runs formatting and Swift tests, using Docker when Swift is unavailable.
- `scripts/shared-page.sh check` checks the shared page copy.
- `scripts/smoke-image.sh reversiswift` checks a built Docker image.

## Architecture

`Sources/ReversiDomain/` contains the board, rules, CPU, and game state. `Sources/ReversiUseCase/` runs game operations. `Sources/ReversiAdapter/` translates requests and builds replies. `Sources/ReversiWeb/` serves HTTP routes, assets, sessions, cookies, and `/version`. `Sources/Server/` starts the server. SwiftPM module dependencies enforce the direction between these layers.

The session store is in memory. After a restart, the game is restored from the browser's game cookie. The store expires sessions after 24 hours and holds at most 10,000 entries.

`public/` is a copy of the tag in `scripts/shared-page.version`. Do not edit it here. Make page changes in reversigo, then run `scripts/shared-page.sh sync <tag>`.

`Tests/Golden/` records the Go version's behavior. `Tests/GoldenTests/` checks those records. Do not change expected results to match an implementation. Line coverage must remain at least 80%.

## Testing

Run Swift tests with `swift test -c release -Xswiftc -enable-testing`. Run `scripts/shared-page.sh check` after page-related changes. CI also builds and smoke tests the Docker image and runs the shared page browser tests against this server.

## Deployment

`develop` is the default branch. Render deploys `master` using the root Dockerfile. The service is `reversiswift`, its health check is `/`, and its Build Filter is `Dockerfile, .dockerignore, Package.swift, Package.resolved, Sources/**, public/**`. When adding a file used by the image, add it to this list and to Render's Build Filter. `/version` returns the deployed commit.

## Core principles

- Keep the Swift behavior aligned with the Go golden records.
- Keep the shared page unchanged in this repository; update it in reversigo and sync its release tag.
- Preserve the page and server contract when changing the HTTP interface or cookies.
