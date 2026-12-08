# Choosing the right type

A decision guide for picking a Splint primitive — or deliberately not
picking one.

## Overview

Every SwiftUI app assembles views from the same handful of data shapes.
Splint names them. The library is *corrective, not prescriptive*: it
does not replace SwiftUI's architecture, it names the things you put
into `@State`, `@Environment`, `@Query`, and `@Observable`.

## The type inventory

| Type | What it holds | Observation | Persistence | Mutability |
|------|---------------|-------------|-------------|------------|
| ``Resource`` | Decoded remote data | None — value type | None | Immutable after decode |
| ``Catalog`` | Ordered collection of Resources loaded by criteria, plus fetch lifecycle | `@Observable` | None (in-memory cache) | Collection mutates on load/refresh |
| ``Lens`` | Filtered/sorted view over a ``Catalog`` | `@Observable` | None | Predicates mutate; data is derived |
| ``GroupedLens`` | Filtered/sorted view + cached grouped sections | `@Observable` | None | Predicates mutate; data is derived |
| ``Job`` | Async operation lifecycle | `@Observable` | None | Phase mutates as work progresses |
| ``Selection`` | Currently selected item identifier | `@Observable` | None | Mutates on user tap |
| ``Setting`` | Single typed user preference | `@Observable` | UserDefaults | Mutates, persists automatically |
| ``DefaultsBlob`` | Small `Codable` value as JSON | None — read on demand | UserDefaults | Mutates via explicit save/remove |
| ``CloudSync`` | Mirrors chosen ``Setting`` keys to iCloud key-value storage | None | iCloud KVS | Uploads on Setting mutation |
| ``Credential`` | Keychain-backed secret | None — read on demand | Keychain | Mutates via explicit save/delete |

## Decision guide

- Decoded remote data → ``Resource``
- Collection of Resources → ``Catalog``
- Filtered/sorted view of a Catalog → ``Lens``
- Sectioned view of a Catalog → ``GroupedLens``
- Async fetch lifecycle → ``Job``
- Selected item identifier → ``Selection``
- User preference → ``Setting``
- User preference synced across devices → ``Setting`` + ``CloudSync``
- Small `Codable` value kept on the device (recents, a resume point) → ``DefaultsBlob``
- Secret → ``Credential``
- SwiftData entity → `@Model` + `@Query` (*not* a Splint type)
- Presentation state (sheet, alert, popover) → `@State` on the presenter
- Transition/animation state → `@State` on the animating view
- Draft/form input → `@State` on the form view
- Player/media state → dedicated `@Observable` with 1–2 fields
- Anything else shared across views → small purpose-built `@Observable`
  with 1–2 fields. If it grows past 3 fields, you've discovered a new
  category — name it and split it.

## There is no `ViewState` type

If a value doesn't fit one of the types above, it is `@State` on the
view that owns it. If two views need the same value, make a small
purpose-built `@Observable` class with 1–2 fields. A general-purpose
"view state" container becomes a god-object over time.

## Sharing state

Escalate in order and stop at the first that fits: `@State` on the
owning view; pass via `init` to direct children; a Splint type; a
capability closure when the consumer wants to *do* something rather than
observe; a custom `@Observable`, only when two views read it today, no
Splint type fits, and it has 1–2 fields. Discrete signals travel as
callbacks or an `AsyncStream`, not observable properties. Don't park a
feature's `@Observable` in `@Environment` just so descendants can call
its methods; pass a closure. Login and
logout coordination is a plain `@Observable` on the authenticated root,
with Splint types as its fields.

## Observation boundaries

Extract `ForEach` content into a named child view and pass data via
`init`; the child's `body` is its own observation scope, so reading
`@Observable` properties there does not widen the parent's. Row and
detail views of one entity hold the *same* instance, not parallel
stores.

## When you *don't* need Splint

If your feature is just `@Query` → `List` → detail, write plain
SwiftUI. SwiftData `@Model` already includes `@Observable`: pass
instances directly to child views, never wrap them in ViewModels or
Splint types. `@Model` types are not `Sendable` and cannot be held in a
``Catalog``; join `@Query` results with catalog lookups at the view
level. Splint addresses data structure, not render performance; use the
SwiftUI Instruments template for that.
