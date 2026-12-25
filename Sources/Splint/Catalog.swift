import Foundation
import Observation

/// Marker type for catalogs that require no fetch parameters.
///
/// `Void` does not conform to `Equatable` in Swift 6.3 (SE-0283 was
/// accepted but never shipped), so Splint provides a named empty struct.
/// Consumers never see `NoCriteria()` at a call site — they write
/// `catalog.load()` and `Catalog<Item, NoCriteria>(fetch:)`. The type name
/// appears only in the declaration.
public struct NoCriteria: Equatable, Sendable {
  fileprivate init() {}
}

/// An observable, ordered collection of ``Resource`` values fetched by
/// criteria, plus the fetch lifecycle.
///
/// Almost every real catalog is parameterized — channels need a provider,
/// programs need a channel, EPG entries need a channel and a date range.
/// The parameter-free case is handled by a convenience extension on
/// ``NoCriteria``.
///
/// Hold the catalog as `@State` on the narrowest view that contains its
/// usage; SwiftUI then decides its lifetime (session-scoped on the
/// authenticated root, navigation-scoped on a detail view) and `deinit`
/// cancels in-flight fetches. Capture dependencies in the fetch closure
/// at construction. Scope large datasets with `Criteria` rather than
/// fetching in bulk and filtering with a ``Lens``. Pair with
/// `.task(id:)` so a changed id cancels the old fetch.
@Observable
@MainActor
public final class Catalog<Item: Resource, Criteria: Equatable & Sendable> {
  /// Items returned by the most recent fetch, or the seed passed to
  /// ``init(initialItems:fetch:)`` before any fetch has completed.
  /// Cleared when ``load(_:)`` is called with criteria that differ from
  /// the current non-nil criteria; preserved across a first load (so
  /// seeded items stay visible until the first fetch completes) and
  /// across ``refresh()``.
  public private(set) var items: [Item] = [] {
    didSet { rebuildItemsByID() }
  }
  /// The criteria used for the most recent (or in-flight) load.
  public private(set) var criteria: Criteria?
  /// Fetch lifecycle phase.
  public private(set) var phase: Phase = .idle {
    didSet { resumePhaseWaiters() }
  }
  /// Timestamp of the last successful fetch, or `nil` if none has succeeded.
  public private(set) var lastLoaded: Date?

  @ObservationIgnored private let fetch: @Sendable (Criteria) async throws -> [Item]
  @ObservationIgnored private var task: Task<Void, Never>?
  /// Callers suspended in ``awaitSettled()``. They wait on ``phase``, not on
  /// the task, which keeps running after a cancel it does not notice.
  @ObservationIgnored private var phaseWaiters: [CheckedContinuation<Void, Never>] = []
  @ObservationIgnored private var fetchGeneration: UInt64 = 0
  @ObservationIgnored private var itemsByID: [Item.ID: Item] = [:]

  /// Underlying task for the most recent fetch, internal so tests can
  /// assert on Task identity (e.g. that a superseded task is no longer
  /// the current one). Production callers wanting to await load
  /// completion should use ``awaitSettled()`` instead.
  var currentTask: Task<Void, Never>? { task }

  /// Suspend until the catalog reaches a settled ``Phase`` —
  /// `.completed` or `.failed`. Returns immediately if no load has
  /// been kicked off, or if the catalog is already settled.
  ///
  /// Use this to sequence "load then proceed" flows in production
  /// code: `.refreshable` closures, multi-catalog dependency chains,
  /// or cached-then-fresh launch logic.
  ///
  /// ```swift
  /// catalog.load(criteria)
  /// await catalog.awaitSettled()
  /// // catalog.items now reflects the completed (or failed) load
  /// ```
  ///
  /// **Tracks supersedes.** If a load is cancelled and replaced by a
  /// later ``load(_:)`` / ``refresh()`` / ``retry()`` while this
  /// method is suspended, it follows the new task: returns only when
  /// the catalog ultimately stops loading, not when the cancelled
  /// task resolves. If callers keep loading without pause, this
  /// method never returns — that matches the contract ("settled"
  /// means "not currently loading").
  ///
  /// Does not propagate cancellation. If the calling `Task` is
  /// cancelled mid-await, this method still waits for the catalog to
  /// settle — the load is owned by the catalog and continues
  /// regardless. Callers needing to bail early on cancellation
  /// should follow with `try Task.checkCancellation()`.
  public func awaitSettled() async {
    while phase == .running {
      task?.escalatePriority(to: Task.currentPriority)
      await withCheckedContinuation { phaseWaiters.append($0) }
    }
  }

  /// When `Criteria == NoCriteria`, prefer the convenience overloads on
  /// ``NoCriteria`` that drop the unused criteria from the fetch
  /// signature.
  ///
  /// - Parameters:
  ///   - initialItems: A seed populating ``items`` before any fetch. Use
  ///     this to show a cached/snapshot copy on cold launch so consumers
  ///     of ``items`` (including ``Lens`` and ``GroupedLens``) have data
  ///     to render immediately. ``phase`` stays `.idle` until a real
  ///     ``load(_:)`` completes — seeding is not a completed fetch. The
  ///     seed remains visible through the first ``load(_:)``; it is
  ///     only cleared when ``load(_:)`` is called with criteria that
  ///     differ from an existing non-nil criteria.
  ///   - fetch: The async fetch closure invoked by ``load(_:)`` and
  ///     ``refresh()``.
  public init(
    initialItems: [Item] = [],
    fetch: @escaping @Sendable (Criteria) async throws -> [Item]
  ) {
    self.items = initialItems
    self.fetch = fetch
    // Property observers (didSet) do not fire for assignments inside an
    // init body, so seed the index manually after the stored property is set.
    rebuildItemsByID()
  }

  /// Load with `criteria`. If `criteria` differs from an existing non-nil
  /// criteria, clears ``items`` immediately so the view shows a loading
  /// state rather than wrong data from the previous criteria. The first
  /// load after init (criteria was `nil`) preserves any existing items —
  /// including seed values from ``init(initialItems:fetch:)`` — so the
  /// seed stays visible until the fetch completes.
  public func load(_ criteria: Criteria) {
    if let existing = self.criteria, existing != criteria {
      items = []
    }
    self.criteria = criteria
    performFetch(criteria)
  }

  /// Re-fetch with the current criteria. Keeps existing ``items`` visible
  /// during the fetch (pull-to-refresh, periodic polling). No-op if
  /// ``load(_:)`` has never been called.
  public func refresh() {
    guard let criteria else { return }
    performFetch(criteria)
  }

  /// Alias for ``refresh()``. Reads better after a failure:
  /// `catalog.retry()` vs `catalog.refresh()`.
  public func retry() {
    refresh()
  }

  /// Find an item by id. O(1). Convenience for detail views receiving an id
  /// from navigation. When ``items`` contains multiple entries with the same
  /// id, the first occurrence wins.
  public subscript(id id: Item.ID) -> Item? {
    _ = items
    return itemsByID[id]
  }

  private func rebuildItemsByID() {
    itemsByID = Dictionary(items.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  }

  private func performFetch(_ criteria: Criteria) {
    task?.cancel()
    fetchGeneration &+= 1
    let myGeneration = fetchGeneration
    phase = .running
    task = Task { [weak self, fetch] in
      do {
        let fetched = try await fetch(criteria)
        guard let self, self.fetchGeneration == myGeneration else { return }
        self.items = fetched
        self.lastLoaded = .now
        self.phase = .completed
      } catch {
        guard let self, self.fetchGeneration == myGeneration else { return }
        self.phase = .failed(error.localizedDescription)
      }
    }
  }

  private func resumePhaseWaiters() {
    let waiters = phaseWaiters
    phaseWaiters = []
    for waiter in waiters { waiter.resume() }
  }

  deinit { task?.cancel() }
}

extension Catalog where Criteria == NoCriteria {
  /// Convenience init for parameter-free catalogs.
  public convenience init(fetch: @escaping @Sendable () async throws -> [Item]) {
    self.init { _ in try await fetch() }
  }

  /// Convenience init for parameter-free catalogs with a seed.
  public convenience init(
    initialItems: [Item],
    fetch: @escaping @Sendable () async throws -> [Item]
  ) {
    self.init(initialItems: initialItems) { _ in try await fetch() }
  }

  /// Load with no criteria.
  public func load() {
    load(NoCriteria())
  }
}
