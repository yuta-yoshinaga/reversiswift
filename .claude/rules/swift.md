---
globs: ["**/*.swift"]
---
# Swift Rules

- Format and lint Swift files with `swift format lint --strict`.
- Follow TDD: write a failing test, make it pass, then refactor.
- Run tests with `swift test -c release -Xswiftc -enable-testing`.
- Dependencies point inward: ReversiWeb -> ReversiAdapter -> ReversiUseCase -> ReversiDomain.
- Keep tests deterministic by controlling CPU choices.
- Do not change `Tests/Golden/` expected values to match an implementation.
- Keep line coverage at 80% or higher with `scripts/coverage.sh`.
