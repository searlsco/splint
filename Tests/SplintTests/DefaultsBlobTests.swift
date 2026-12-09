import Foundation
import Splint
import Testing

@Suite("DefaultsBlob")
struct DefaultsBlobTests {
  struct Point: Codable, Equatable {
    var x: Int
    var label: String?
  }

  let store: UserDefaults

  init() {
    let suite = "DefaultsBlobTests.\(UUID().uuidString)"
    store = UserDefaults(suiteName: suite)!
    store.removePersistentDomain(forName: suite)
  }

  @Test("an absent key loads nil")
  func absent() {
    #expect(DefaultsBlob<Point>("p", store: store).load() == nil)
  }

  @Test("a saved value loads back, and is stored as a default JSONEncoder writes it")
  func roundTrip() throws {
    let blob = DefaultsBlob<[Point]>("points", store: store)
    let points = [Point(x: 1, label: "a"), Point(x: 2, label: nil)]
    blob.save(points)
    #expect(blob.load() == points)
    // Compared as parsed JSON: key order differs between encodes.
    let stored = try JSONSerialization.jsonObject(with: #require(store.data(forKey: "points")))
    let expected = try JSONSerialization.jsonObject(with: JSONEncoder().encode(points))
    #expect(stored as? NSArray == expected as? NSArray)
  }

  @Test("a value written before the blob existed loads")
  func readsExistingData() throws {
    store.set(Data(#"{"x":7}"#.utf8), forKey: "p")
    #expect(DefaultsBlob<Point>("p", store: store).load() == Point(x: 7))
  }

  @Test("data that doesn't decode loads nil and is left in place")
  func undecodable() {
    store.set(Data("not json".utf8), forKey: "p")
    #expect(DefaultsBlob<Point>("p", store: store).load() == nil)
    #expect(store.data(forKey: "p") == Data("not json".utf8))
  }

  @Test("remove clears only its own key")
  func remove() {
    let blob = DefaultsBlob<Point>("p", store: store)
    blob.save(Point(x: 1))
    store.set(true, forKey: "other")
    blob.remove()
    #expect(blob.load() == nil)
    #expect(store.object(forKey: "p") == nil)
    #expect(store.bool(forKey: "other"))
  }
}
