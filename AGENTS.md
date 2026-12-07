# Splint

A multiplatform Swift library of data-modeling helpers and primitives that keep
hot-path code fast. Module and product are both `Splint`; zero runtime
dependencies. Public API is default-closed: every `public` symbol is a semver
commitment.

## Commands

```bash
script/test        # full run; enforces 100% line coverage on Sources/Splint/
script/test_fast   # inner-loop subset, no coverage gate, skips real-keychain tests
script/format      # swift format, mutating
script/lint        # swift format lint --strict
script/docs        # local DocC preview
script/benchmark   # benchmarks against committed thresholds (header says how to bootstrap)
script/release <major|minor|patch>   # driven by the global `release` skill; bare semver tags
```

## Toolchain

Local floor is Xcode 26.4+ / Swift 6.x, with no accommodation for older ones.
CI uses the newest Xcode on `macos-latest` (pinned in `.github/workflows/ci.yml`);
deployment targets in `Package.swift` must stay buildable against that SDK.

## Testing

swift-testing only. A line that cannot be covered by a behavioural test is deleted,
restructured, or tagged `// coverage:ignore — <rationale of 10+ chars>` (or an
`-start` / `-end` block).

## Never

- Call `SecItem*` without going through `SystemKeychainBackend.baseQuery`; it sets
  `kSecUseDataProtectionKeychain` so non-synced items stay out of the macOS legacy
  login keychain, whose per-app ACLs prompt for a password.
- Add a Linux target: `Credential.swift` imports `Security`.

## Deferred decisions (revisit before 1.0)

- **Target/product split** — whether to break out macros, build-time
  helpers, or integration-specific code (e.g. SwiftUI/Observation
  adapters) into their own targets. Decide based on real usage patterns.
