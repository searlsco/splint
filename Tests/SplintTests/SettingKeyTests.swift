import Foundation
import SplintTesting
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

  private func freshStore() -> UserDefaults { InMemoryDefaults() }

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
