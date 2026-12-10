# Splint

A multiplatform Swift library of data-modeling helpers and primitives that keep
hot-path code fast. Module and product are both `Splint`; zero runtime
dependencies. Public API is default-closed: every `public` symbol is a semver
commitment.

## Commands

```bash
script/test_fast   # swift test without the real-keychain tests: the loop while making a change work
script/check       # lint: once before merging
script/test        # check + test_fast + the keychain tests + the Example app
script/format      # swift format, mutating
script/lint        # swift format lint --strict
script/release <major|minor|patch>   # driven by the global `release` skill; bare semver tags
```

## Toolchain

The floor is Xcode 26.4 / Swift 6.3, with no accommodation for older ones.
This is the only place it is stated. CI pins the newest Xcode on `macos-latest`
in `.github/workflows/ci.yml`; bump that pin when the runner image adds one.

## Testing

swift-testing only.

## Never

- Call `SecItem*` without going through `SystemKeychainBackend.baseQuery`; it sets
  `kSecUseDataProtectionKeychain` so non-synced items stay out of the macOS legacy
  login keychain, whose per-app ACLs prompt for a password.
- Add a Linux target: `Credential.swift` imports `Security`.

## Deferred decisions (revisit before 1.0)

- **Target/product split** — whether to break out macros, build-time
  helpers, or integration-specific code (e.g. SwiftUI/Observation
  adapters) into their own targets. Decide based on real usage patterns.
