import Foundation
import Testing

@testable import Splint

private enum Flavor: String, SettingValue {
  case plain, salty
}

@MainActor
@Suite("SettingKey")
struct SettingKeyTests {
  private let count = SettingKey("count", default: 15)
  private let flavor = SettingKey("flavor", default: Flavor.plain)

  private func freshStore(_ fn: String = #function) -> UserDefaults {
    let suite = "SplintTests.SettingKey.\(fn).\(UUID().uuidString)"
    let store = UserDefaults(suiteName: suite)!
    store.removePersistentDomain(forName: suite)
    return store
  }

  @Test func settingReadsTheKeysDefault() {
    let store = freshStore()
    #expect(Setting(count, store: store).value == 15)
    #expect(Setting(flavor, store: store).value == .plain)
  }

  @Test func settingWritesUnderTheKeysName() {
    let store = freshStore()
    Setting(count, store: store).value = 3
    Setting(flavor, store: store).value = .salty
    #expect(store.integer(forKey: "count") == 3)
    #expect(store.string(forKey: "flavor") == "salty")
  }

  @Test func subscriptReadsStoredValueOrDefault() {
    let store = freshStore()
    #expect(store[count] == 15)
    #expect(store[flavor] == .plain)
    store.set(7, forKey: "count")
    store.set("salty", forKey: "flavor")
    #expect(store[count] == 7)
    #expect(store[flavor] == .salty)
  }

  @Test func subscriptFallsBackOnUndecodableValues() {
    let store = freshStore()
    store.set("seven", forKey: "count")
    store.set("sweet", forKey: "flavor")
    #expect(store[count] == 15)
    #expect(store[flavor] == .plain)
  }
}
