import Foundation
import SplintTesting
import Testing

@Suite("InMemoryDefaults")
struct InMemoryDefaultsTests {
  @Test func aWriteReadsBackAsThePropertyListValue() {
    let defaults = InMemoryDefaults()
    defaults.set(NSNumber(value: 3), forKey: "count")
    defaults.set(["a", "b"] as NSArray, forKey: "letters")
    defaults.set(true, forKey: "flag")

    #expect(defaults.integer(forKey: "count") == 3)
    #expect(defaults.stringArray(forKey: "letters") == ["a", "b"])
    #expect(defaults.bool(forKey: "flag"))
    #expect(defaults.object(forKey: "letters") is [Any])
  }

  @Test func aURLIsStoredAsTheRealStoreStoresIt() {
    let defaults = InMemoryDefaults()
    let url = URL(fileURLWithPath: "/tmp/example")
    defaults.set(url, forKey: "url")
    #expect(defaults.url(forKey: "url") == url)
  }

  @Test func aWritePostsDidChangeNotificationFromTheStore() async {
    let defaults = InMemoryDefaults()
    let center = NotificationCenter.default
    nonisolated(unsafe) var posted = 0
    let token = center.addObserver(
      forName: UserDefaults.didChangeNotification, object: defaults, queue: nil
    ) { _ in posted += 1 }
    defer { center.removeObserver(token) }

    defaults.set("x", forKey: "name")
    defaults.removeObject(forKey: "name")

    #expect(posted == 2)
  }

  @Test func aWriteFiresKeyValueObservation() {
    let defaults = InMemoryDefaults()
    let observer = Observer()
    defaults.addObserver(observer, forKeyPath: "name", options: [.new], context: nil)
    defer { defaults.removeObserver(observer, forKeyPath: "name") }

    defaults.set("x", forKey: "name")

    #expect(observer.keyPaths == ["name"])
  }

  @Test func theDictionaryHoldsOnlyWhatWasWritten() {
    let defaults = InMemoryDefaults()
    #expect(defaults.dictionaryRepresentation().isEmpty)

    defaults.set(1, forKey: "one")
    defaults.set(2, forKey: "two")
    defaults.removeObject(forKey: "two")

    #expect(defaults.dictionaryRepresentation().keys.sorted() == ["one"])
  }

  @Test func eachStoreStartsEmptyAndKeepsItsOwnValues() {
    let first = InMemoryDefaults()
    first.set("first", forKey: "name")
    let second = InMemoryDefaults()

    #expect(second.object(forKey: "name") == nil)
    #expect(first.string(forKey: "name") == "first")
  }

  @Test func thePersistentDomainIsTheStoresValues() {
    let defaults = InMemoryDefaults()
    defaults.set("kept", forKey: "name")
    #expect(defaults.persistentDomain(forName: "any")?["name"] as? String == "kept")

    defaults.removePersistentDomain(forName: "any")

    #expect(defaults.dictionaryRepresentation().isEmpty)
    #expect(defaults.persistentDomain(forName: "any") == nil)
  }

  @Test func settingThePersistentDomainReplacesTheStoresValues() {
    let defaults = InMemoryDefaults()
    defaults.set("old", forKey: "name")
    defaults.set("gone", forKey: "stale")

    defaults.setPersistentDomain(["name": "new", "count": 3], forName: "SplintTesting.InMemoryDefaults")

    #expect(defaults.string(forKey: "name") == "new")
    #expect(defaults.integer(forKey: "count") == 3)
    #expect(defaults.object(forKey: "stale") == nil)
  }

  @Test func aSubclassSeesEveryWrite() {
    let counting = CountingDefaults()
    counting.set(1, forKey: "one")
    counting.set(true, forKey: "flag")
    #expect(counting.writes == 2)
    #expect(counting.integer(forKey: "one") == 1)
  }
}

private final class Observer: NSObject, @unchecked Sendable {
  private(set) var keyPaths: [String] = []

  override func observeValue(
    forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
    context: UnsafeMutableRawPointer?
  ) {
    keyPaths.append(keyPath ?? "")
  }
}

private final class CountingDefaults: InMemoryDefaults, @unchecked Sendable {
  private(set) var writes = 0

  override func set(_ value: Any?, forKey key: String) {
    writes += 1
    super.set(value, forKey: key)
  }
}
