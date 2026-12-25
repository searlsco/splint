# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- `Catalog.awaitSettled()` and `Job.awaitSettled()` return when the phase settles, instead of also waiting for a superseded or cancelled operation that ignores cancellation.
- `GroupedLens` no longer traps when a floating-point category is NaN.
- `InMemoryDefaults.setPersistentDomain(_:forName:)` replaces the values in memory instead of writing the named domain to disk.

## [0.18.0] - 2026-12-24

### Added

- Select a Keychain access group with `Credential(service:account:synchronizable:accessGroup:)` or `SystemKeychainBackend(accessGroup:)`. Test group isolation with `InMemoryCredentialBackend.scoped(to:)`.

### Changed

- **Breaking** — Removed `CloudSync`. Each `Setting` uses one `SettingStore`. Pass `store: .iCloud` to read, write and observe iCloud key-value storage directly. Local preferences continue to use `UserDefaults`. No existing values are copied or deleted.

## [0.17.0] - 2026-12-09

### Added

- `SplintTesting.InMemoryCredentialBackend`: a keychain stand-in for tests that answers with the keychain's statuses (duplicate on a second add, not found on reading, updating or deleting a missing item).

### Changed

- `CredentialBackend`, `SystemKeychainBackend` and `Credential(service:account:synchronizable:backend:)` are plain `public` instead of `@_spi(Testing)`. Wrapping the system backend (to reach another keychain, or to move items out of an old one) is supported; drop `@_spi(Testing)` from `import Splint`.

## [0.16.0] - 2026-12-09

### Added

- `CloudSync.refresh()`: starts a stopped sync, and otherwise synchronizes and pulls the values iCloud has already delivered. Call it at launch and on every return to the foreground instead of `stop()` then `start()`.

## [0.15.0] - 2026-12-09

### Added

- `SplintTesting` library product with `InMemoryDefaults`, a `UserDefaults` for tests that keeps its values in memory. A real suite opened under a fresh name per test leaves a property list file behind on every run, which `removePersistentDomain(forName:)` does not delete. Writes still post key-value observation and `didChangeNotification`, values round-trip through a property list, and it can be subclassed to count reads or writes.

## [0.14.0] - 2026-12-08

### Added

- `SettingKey<Value>`: a `UserDefaults` key and its default named once, with `Setting(_ key:store:)` and a read-only `UserDefaults[key]` subscript that decodes as `Setting` does, `RawRepresentable` values included.

## [0.13.0] - 2026-12-08

### Added

- `DefaultsBlob<Value: Codable>`: a small `Codable` value stored as JSON `Data` under one `UserDefaults` key, with `load()`, `save(_:)` and `remove()`.

### Removed

- The 100% line-coverage gate and the Lens benchmark harness; neither affected the library.

## [0.12.4] - 2026-10-18

### Fixed

- Cancel a Job's current operation when the Job is released.
- Refresh Bookshelf metadata when the selected book changes, without retaining the view in the operation.

## [0.12.3] - 2026-10-11

### Changed

- Internal tidying of tests, the benchmark, and lens observation closures; no public API change.

## [0.12.2] - 2026-10-04

### Documentation

- The Credential guide and the Example README explain that a macOS app
  needs a development team and the `keychain-access-groups` entitlement
  for `Credential` since 0.12.1.

## [0.12.1] - 2026-10-01

### Fixed

- `Credential` now stores every item in the data-protection keychain on
  macOS. Non-synchronizable items used to land in the legacy login
  keychain, whose per-app access lists prompt for the keychain password
  when the app's build changes. Items saved there by earlier versions are
  no longer visible. No effect on iOS. A macOS app must now be signed by
  a development team with the `keychain-access-groups` entitlement, or
  every `Credential` call fails with `errSecMissingEntitlement` (-34018).

## [0.12.0] - 2026-09-25

### Added

- `CloudSync.announceMutation(of:in:)` uploads a key written to
  `UserDefaults` directly, as assigning a mirrored `Setting` would, from
  any thread.

## [0.11.0] - 2026-09-22

### Removed

- `GroupedLens`'s source-aware categorizer: `init(source:filter:sort:categorize:)`
  with an `(item, visible, source)` closure and the matching
  `updateCategories(_:)` overload. No consumer used them; the one- and
  two-argument (`item, visible`) forms remain.

### Changed

- `UbiquitousKeyValueStore` and the `store:` parameter of
  `CloudSync(keys:defaults:store:)` are no longer public. They were a
  test seam; `CloudSync(keys:defaults:)` always uses
  `NSUbiquitousKeyValueStore.default`.
- `Catalog.currentTask`, `Job.currentTask`, `Setting`'s
  `init(_:default:store:read:write:)`, and `Setting._applyExternalChange()`
  are now `internal` instead of `@_spi(Internal) public`.
- `README.md` is cut to the thin-README contract; conceptual guidance
  lives in the DocC catalog on Swift Package Index. `CloudSync` and
  `GroupedLens` are now in the type inventory and in
  `claude/rules/splint.md`.

## [0.10.0] - 2026-08-17

### Fixed

- `CloudSync` no longer treats a key listed in an **initial-sync**
  notification with a nil remote value as a cloud deletion. Apple fires
  that notification when a write races iCloud's still-in-progress first
  download, so deleting there could destroy the value the user just
  chose. Initial sync now applies present values only, like quota
  violations; server-change and account-change notifications keep their
  deletion semantics.

### Changed

- `CloudSync.init` no longer exposes the `center:` parameter. It was a
  test seam, and any value other than `.default` silently disabled
  uploads (Setting posts its mutation signal to the default center).
- Documented `CloudSync`'s receive-only contract in a new DocC guide:
  the one-store-instance requirement, cloud-wide `reset()`, pre-`start()`
  mutations staying local, and how a preference that predates mirroring
  gets published.

## [0.9.2] - 2026-08-17

### Fixed

- `CloudSync` is now strictly receive-only except when the app explicitly
  mutates a mirrored `Setting`, superseding 0.9.1's timer-based mitigation
  (which could still upload a local value over a real cloud preference
  whenever iCloud's initial download took longer than its five-second
  delay). Startup pulls already-delivered iCloud values and then waits;
  values and deletions arriving later apply whenever their notification
  lands, and a local-only value stays local until the user next changes
  it. Assigning `Setting.value` or calling `reset()` uploads exactly that
  key; direct `UserDefaults` writes no longer upload at all. A
  quota-violation notification never deletes local state.

### Changed

- `Setting.reset()` now removes the key before restoring the default
  value in memory, so the default is never transiently persisted to the
  store on its way to removal.
- `CloudSync`'s launch-time local-to-cloud migration is gone with the
  timer: a preference that predates mirroring uploads on its next
  explicit change rather than at startup.

## [0.9.1] - 2026-08-17

### Fixed

- `CloudSync` no longer uploads local-only preferences while iCloud's initial
  key-value download may still be in progress. Existing cloud values can now
  arrive before the deferred startup reconciliation without being overwritten;
  an initial-sync notification restarts the safety delay.
- `Setting`'s dotted-key notification bridge now carries its callback as
  `@Sendable`, eliminating a Swift 6.4 concurrency warning.

## [0.9.0] - 2026-07-23

### Added

- `CloudSync`: mirrors a declared set of `UserDefaults` keys into iCloud
  key-value storage (`NSUbiquitousKeyValueStore`), so `Setting`s on those
  keys sync across devices — and across apps that share a ubiquity
  key-value store identifier. Last-writer-wins; on `start()` an existing
  iCloud value wins and local-only values upload (first-run migration).
  Backed by the new `UbiquitousKeyValueStore` seam protocol.

## [0.8.1] - 2026-07-13

### Fixed

- `Setting` instances bound to a key containing a dot (e.g.
  `"learner.targetLanguage"`) never synced: UserDefaults KVO treats
  the dot as key-path traversal and silently never fires. Dotted keys
  now fall back to `UserDefaults.didChangeNotification`. The fallback
  is same-process only, so App Group cross-process sync still
  requires a dot-free key (now documented).

## [0.8.0] - 2026-05-03

### Changed

- `Catalog.subscript(id:)` is now O(1). The previous implementation
  was a linear scan over `items`; in selection-driven SwiftUI code a
  single body evaluation can resolve "which item is selected right
  now" several times across child views (sidebar, content, detail) on
  every keystroke, every `.onChange`, every selection transition that
  observers care about. The catalog now maintains a private id-keyed
  dictionary, rebuilt whenever `items` is reassigned, so id lookups
  are constant time. Behavior on duplicate ids is preserved — when
  multiple items share an id, the first occurrence wins, matching
  the prior `items.first { $0.id == id }` semantics
  ([#42](https://github.com/searlsco/splint/issues/42)).

### Added

- `Lens.subscript(id:)` and `GroupedLens.subscript(id:)` — O(1) id
  lookup over the lens's filtered projection. An item present in the
  source catalog but excluded by `filter` returns `nil`, matching the
  intuitive reading: a lens reports what it shows. Same first-wins
  semantics on duplicate ids as `Catalog`.

## [0.7.1] - 2026-05-02

### Changed

- Enables `Selection<ID>()` and `Job<Value>()` as
  `EnvironmentKey.defaultValue` in projects using Splint primitives in
  SwiftUI environment values. `Selection<ID>.init()` (parameterless)
  and `Job<Value>.init()` are now `nonisolated`, allowing construction
  from any actor context (`EnvironmentKey.defaultValue` is a
  nonisolated protocol requirement). Property reads and writes on
  these types remain `@MainActor`-isolated; only parameterless
  construction is loosened.

  `Selection`'s previous combined initializer
  `init(_ initial: ID? = nil)` is split into a `nonisolated init()`
  and an unchanged `@MainActor init(_ initial: ID?)`. Existing call
  sites — `Selection<X>()`, `Selection<X>("seed")`,
  `Selection<X>(nil)` — continue to compile without modification
  ([#39](https://github.com/searlsco/splint/issues/39)).

  Not in this release: seeded `Selection` construction
  (`Selection<X>("seed")`) and `Setting` construction remain
  `@MainActor`. Both initializers write to `@Observable` stored
  properties, which the Swift 6 compiler treats as
  main-actor-isolated even from `init` bodies; relaxing them would
  require dropping `@MainActor` from the type or a
  `nonisolated(unsafe)` workaround, neither of which preserves the
  property-access guardrail.

## [0.7.0] - 2026-04-29

### Added

- `Catalog<Item, NoCriteria>.init(initialItems:fetch:)` — seeded form of
  the parameter-free convenience init. Combines `initialItems:`
  (cache-first / disk-snapshot) with the existing parameter-free
  `init(fetch:)` so cache-first parameter-free catalogs avoid dropping
  back to the base init's `_ in` placeholder
  ([#37](https://github.com/searlsco/splint/issues/37)).

## [0.6.1] - 2026-04-27

### Added

- New DocC article **Sharing state across views** under the *Core
  concepts* topic group. Names the three primitives that should
  appear when state must cross a feature boundary — capabilities
  (closures), coordination (`Selection`), and events
  (`AsyncStream` / one-shot callbacks) — and the escalation ladder
  that defaults to `@State`, prefers a Splint primitive over a custom
  `@Observable`, and treats a custom `@Observable` as a last resort.
- Matching `## Sharing state across views` section in
  `claude/rules/splint.md` with stronger, more directive language
  than the DocC voice, so agent-driven Splint adoption inherits the
  same boundaries — explicit "never park an `@Observable` in
  `@Environment`," all-conditions-must-hold checklist for the
  last-resort `@Observable` case, and worked `❌`/`✅` examples for
  the three most common drift modes
  ([#36](https://github.com/searlsco/splint/issues/36)).

## [0.6.0] - 2026-04-27

### Added

- `Catalog.awaitSettled()` and `Job.awaitSettled()` — public async
  primitives that suspend until the catalog/job reaches a settled
  `Phase` (`.completed` or `.failed`). Replaces the
  `@_spi(Internal) currentTask?.value` pattern for production
  sequencing of "load then proceed" flows: `.refreshable` closures,
  multi-catalog dependency chains, and cached-then-fresh launch
  logic. Tracks supersedes — if a load/run is cancelled and replaced
  by another while suspended, the method continues waiting until the
  catalog/job ultimately stops loading, not when the cancelled task
  resolves. Non-throwing; does not propagate cancellation
  ([#34](https://github.com/searlsco/splint/issues/34)).
- `Job.currentTask` exposed under `@_spi(Internal)` for tests that
  need to synchronize on the specific task instance, mirroring
  `Catalog.currentTask`.

## [0.5.0] - 2026-04-24

### Added

- `GroupedLens` categorizer overload that receives the raw source
  collection alongside the filtered+sorted visible one:
  `(Item, _ visible: [Item], _ source: [Item]) -> Category`. Enables
  bucketing anchored to the source (e.g. "above the library-wide mean"
  while the lens is filtered to a subset) without reaching outside the
  lens. Available on both `init` and `updateCategories(_:)`; the
  existing one- and two-argument forms are unchanged.

## [0.4.0] - 2026-04-24

### Added

- `GroupedLens` categorizer overload that receives the full
  filtered+sorted collection alongside each item:
  `(Item, [Item]) -> Category`. Enables aggregate-aware bucketing
  (percentiles, above/below median, rank-based groups) without
  precomputing aggregates outside the lens. Available on both `init`
  and `updateCategories(_:)`; the existing `(Item) -> Category` form
  is unchanged and remains the default.
- `Lens.refresh()` and `GroupedLens.refresh()` — public entry points
  that re-run the current filter, sort, and (for `GroupedLens`)
  categorizer over the source catalog's items without changing the
  closures themselves. Intended for predicates that read from state
  the lens cannot practically observe: clocks (`Date.now`,
  time-windowed filters), locale changes, reachability / online
  status, feature flags, newly-granted permissions, cleared caches,
  and RNG-based shuffles. Previously this required calling
  `updateFilter` (or `updateSort` / `updateCategories`) with an
  identical closure
  ([#31](https://github.com/searlsco/splint/pull/31)).

### Changed

- `Lens` and `GroupedLens` init-parameter documentation: the "do not
  capture mutable view state" warning now scopes to *observable* view
  state and points at `refresh()` as the escape hatch for exogenous
  state. The underlying advice (observable inputs flow through
  `.onChange(of:)` + `updateFilter`) is unchanged; the guidance just
  no longer discourages legitimate exogenous-state patterns.

## [0.3.0] - 2026-04-20

### Added

- `Catalog.init(initialItems:fetch:)` — seed a catalog with a snapshot
  so `items` is non-empty from moment zero. Lets consumers show a
  disk-cached copy immediately on cold launch instead of flashing an
  empty state while the first fetch runs. `Lens` and `GroupedLens`
  built on top see the seed immediately. `phase` stays `.idle` until
  a real `load()` completes
  ([#29](https://github.com/searlsco/splint/issues/29)).

### Changed

- `Catalog.load(_:)` now preserves `items` on the first load (when
  the prior criteria was `nil`) instead of clearing them. Clearing on
  criteria change still applies when transitioning between two
  distinct non-nil criteria. This is what makes `initialItems:` seeds
  stay visible through the first fetch.

## [0.2.0] - 2026-04-19

### Added

- `GroupedLens<Item, Category>` — a new sibling projection type
  alongside `Lens<Item>` for sectioned lists. Exposes both the
  filter+sort output (`items`) and a cached grouped form
  (`groups: [(category: Category, items: [Item])]`) derived from an
  optional `@Sendable (Item) -> Category` categorizer. Groups are
  ordered by `Category`'s `Comparable`; items within each group
  preserve the lens's sort. Enables `ForEach { Section }` SwiftUI
  patterns without per-render `Dictionary(grouping:)`
  ([#26](https://github.com/searlsco/splint/issues/26)).

## [0.1.0] - 2026-04-17

### Added

- Initial public API: `Resource`, `Catalog`, `Lens`, `Job`, `Phase`,
  `Selection`, `Setting`, `SettingValue`, `Credential`, `NoCriteria`.
- Agent rules at `claude/rules/splint.md`.
- README install instructions for dropping `claude/rules/splint.md`
  into a consuming project via `curl`.
- `Setting` now observes its key via `UserDefaults` KVO. Multiple
  `Setting` instances bound to the same key/store stay in sync
  automatically, and App Group suites stay in sync across the host
  app and its extensions via `userdefaultsd`.

### Changed

- `SettingValue` now requires `Equatable` (in addition to `Sendable`).
  Every built-in conformer is already `Equatable`, so existing
  conformances continue to work; user-defined conformers must add it.
