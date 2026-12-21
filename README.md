# Splint

[![Certified Shovelware](https://justin.searls.co/img/shovelware.svg)](https://justin.searls.co/shovelware/)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsearlsco%2Fsplint%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/searlsco/splint)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsearlsco%2Fsplint%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/searlsco/splint)

Learn Splint interactively: [Naming the Shapes](https://artifact.land/@scott/naming-the-shapes-1) on artifact.land.

Named data types for SwiftUI apps. Splint is a small library that gives
every data shape in your app a name — so that an agent (or anyone else)
reaching for a value reaches for the right kind of value. It is
*corrective, not prescriptive*: it immobilizes the data skeleton so it
heals correctly.

Agents building SwiftUI apps consistently produce a god-object
`@Observable` class with 15+ properties that every view observes, causing
cascading re-renders across the view hierarchy. The root cause is not
data *flow* — it's data *modeling*. Splint names the types.

## Install

```swift
dependencies: [
    .package(url: "https://github.com/searlsco/splint", from: "0.17.0")
]
```

## Quick start

```swift
import Splint

struct Book: Resource {
    let id: String
    let title: String
    let author: String
}

struct BookCriteria: Equatable, Sendable {
    let libraryID: String
}

let catalog = Catalog<Book, BookCriteria> { criteria in
    try await api.fetchBooks(in: criteria.libraryID)
}

// Or seed from a disk cache so the UI renders immediately on cold launch.
// The seed stays visible through the first load() until the fetch lands.
//   Catalog<Book, BookCriteria>(initialItems: cachedBooks) { criteria in … }

catalog.load(BookCriteria(libraryID: "main"))

let favorites = Lens<Book>(source: catalog, filter: { $0.isFavorite })
```

## The type inventory

| Type | What it holds | Observation | Persistence | Mutability |
|------|---------------|-------------|-------------|------------|
| `Resource` | Decoded remote data (channels, programs, episodes) | None — value type | None | Immutable after decode |
| `Catalog` | Ordered collection of Resources loaded by criteria, plus fetch lifecycle | `@Observable` | None (in-memory cache) | Collection mutates on load/refresh |
| `Lens` | Filtered/sorted view over a Catalog | `@Observable` | None | Criteria mutate; data is derived |
| `GroupedLens` | Filtered/sorted view over a Catalog plus cached grouped sections | `@Observable` | None | Criteria mutate; data is derived |
| `Job` | Async operation lifecycle (idle → running → completed/failed) | `@Observable` | None | Phase mutates as work progresses |
| `Selection` | Currently selected item identifier | `@Observable` | None | Mutates on user tap |
| `Setting` | Single typed user preference | `@Observable` | UserDefaults or iCloud KVS | Mutates, persists automatically |
| `Credential` | Keychain-backed secret | None — read on demand | Keychain | Mutates via explicit save/delete |

In tests, pass a `Setting` an `InMemoryDefaults()` from the `SplintTesting`
product instead of a uniquely named `UserDefaults(suiteName:)`: every real
suite leaves a property list file in the preferences folder, and
`removePersistentDomain(forName:)` does not delete it. Likewise pass a
`Credential` an `InMemoryCredentialBackend()`: an unsigned test runner
cannot reach the keychain.

**There is no `ViewState` type.** If a value doesn't fit one of the types
above, it's `@State` on the view that owns it.

## Keychain access groups

To share an item, give both targets the same Keychain Sharing entitlement
and pass the full group name from their signed entitlements, including the
prefix. Use the same service, account and sync setting on both sides.

```swift
let token = Credential(service: "session", account: "alice", accessGroup: "ABCDE12345.shared")
try token.save("example")
```

The group limits reads, adds, updates and deletes. It does not move existing
items or change iCloud Keychain sync (on by default). Pass `synchronizable: false`
before `accessGroup:` for device-local storage. Keychain errors such as
`errSecMissingEntitlement` reach the caller without a retry in another group.

Without a group, [Keychain Services](https://developer.apple.com/documentation/security/ksecattraccessgroup)
adds to the first group and searches **all accessible groups** for reads,
updates and deletes. Use an explicit group for private items too if their
service and account can match a shared item.

Custom backends own their scope. Wrap `SystemKeychainBackend(accessGroup:)`
and forward every operation to that instance. For tests, pass
`backend: store.scoped(to: "ABCDE12345.shared")` with a shared
`InMemoryCredentialBackend`. The unscoped test store has a separate namespace
and does not emulate entitlement-based searches.

## Preferences

Choose one store for each preference. Omit `store` for standard local
defaults, pass a `UserDefaults` suite for an App Group, or use `.iCloud`
with the iCloud key-value storage entitlement.

```swift
let theme = SettingKey("theme", default: "light")
let preference = Setting(theme, store: .iCloud)
preference.value = "dark"
let saved = NSUbiquitousKeyValueStore.default[theme]
```

Use `Setting` for writes and resets so other live settings see them.
iCloud reports incoming changes and handles persistence and delivery.

When upgrading from `CloudSync`, remove its lifecycle calls and key lists.
For a named defaults suite, spell out
`store: UserDefaults(suiteName: "Example")!` where you previously used
`store: .init(suiteName: "Example")!`. The parameter now accepts any
`SettingStore`, so Swift cannot infer the concrete type.

Update every reader and writer of a synced key to use the same iCloud
store, keeping its name and value type. Existing iCloud values are read
directly. Splint leaves old defaults untouched. Review any values that
only exist locally before switching, since an absent iCloud key reads
as the declared default.

## Documentation

API reference and the "Choosing the right type" article live in the DocC catalog, hosted on
[Swift Package Index](https://swiftpackageindex.com/searlsco/splint/documentation/splint).

## License

MIT. See `LICENSE`.
