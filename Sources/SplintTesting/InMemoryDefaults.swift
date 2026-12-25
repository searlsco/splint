import Foundation

/// A `UserDefaults` for tests whose values live only in this object.
///
/// A real suite opened with a fresh name gets its own property list file
/// on its first write, and the file outlives the test: neither the process
/// exiting nor `removePersistentDomain(forName:)` deletes it, so a test
/// suite that opens a uniquely named suite per test leaves a new file
/// behind for every test on every run. That first write is also a
/// synchronous round trip to the preferences daemon (about 3 ms), which a
/// main-actor test pays while every other main-actor test waits.
///
/// Writes announce themselves the way the real store's do, by key-value
/// observation and `didChangeNotification`, so a Splint `Setting` sees
/// another one's change. Every value goes through a property list on the
/// way in, so a test reads back the same types (and traps on the same
/// non-property-list value) as the real store. A relaunch in a test is a
/// new reader of the same instance.
///
/// The persistent domain is this object's values whatever name is asked
/// for (nil while it is empty, as for a suite never written), so code that
/// lists, replaces or clears its own suite works against it. Registered
/// defaults and volatile domains are not read here: a value passed to
/// `register(defaults:)` never comes back from `object(forKey:)`.
///
/// Subclass it to count or intercept reads and writes, calling `super`.
open class InMemoryDefaults: UserDefaults, @unchecked Sendable {
  private let lock = NSLock()
  private nonisolated(unsafe) var values: [String: Any] = [:]

  /// A store that starts empty.
  public init() {
    // Every read and write is overridden, so the named suite underneath
    // is never touched and the shared name carries nothing between tests.
    super.init(suiteName: "SplintTesting.InMemoryDefaults")!
  }

  open override func object(forKey key: String) -> Any? {
    lock.withLock { values[key] }
  }

  open override func set(_ value: Any?, forKey key: String) {
    let stored = value.map(Self.propertyList)
    willChangeValue(forKey: key)
    lock.withLock { values[key] = stored }
    didChangeValue(forKey: key)
    NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: self)
  }

  open override func removeObject(forKey key: String) { set(nil, forKey: key) }

  open override func dictionaryRepresentation() -> [String: Any] {
    lock.withLock { values }
  }

  open override func persistentDomain(forName domainName: String) -> [String: Any]? {
    let values = dictionaryRepresentation()
    return values.isEmpty ? nil : values
  }

  open override func setPersistentDomain(_ domain: [String: Any], forName domainName: String) {
    for key in dictionaryRepresentation().keys where domain[key] == nil {
      removeObject(forKey: key)
    }
    for (key, value) in domain {
      set(value, forKey: key)
    }
  }

  open override func removePersistentDomain(forName domainName: String) {
    for key in dictionaryRepresentation().keys {
      removeObject(forKey: key)
    }
  }

  private static func propertyList(_ value: Any) -> Any {
    // A value a real store refuses traps here too.
    try! PropertyListSerialization.propertyList(
      from: PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0),
      format: nil)
  }
}
