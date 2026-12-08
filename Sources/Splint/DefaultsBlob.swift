import Foundation

/// A small `Codable` value kept as JSON `Data` under one `UserDefaults`
/// key: a short list of recent items, a resume point, a few choices per
/// account.
///
/// It is not a ``Setting``: nothing observes the key, so the value's owner
/// keeps what it shows and writes through the blob when that changes. Use
/// SwiftData for records that grow, sync, or are queried.
///
/// Values are encoded with a default `JSONEncoder`. Installed builds read
/// what earlier ones wrote, so keep the type's coding keys stable.
public struct DefaultsBlob<Value: Codable>: @unchecked Sendable {
  // `@unchecked`: `UserDefaults` is documented thread-safe but isn't
  // marked `Sendable`, and nothing else is stored.
  public let key: String
  private let store: UserDefaults

  public init(_ key: String, store: UserDefaults = .standard) {
    self.key = key
    self.store = store
  }

  /// The stored value, or nil when the key is absent or holds something
  /// that doesn't decode as `Value`.
  public func load() -> Value? {
    store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }

  /// Stores `value`. One that fails to encode leaves the key as it was.
  public func save(_ value: Value) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    store.set(data, forKey: key)
  }

  /// Removes the key.
  public func remove() {
    store.removeObject(forKey: key)
  }
}
