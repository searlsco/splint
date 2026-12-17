import Foundation
import Splint
import SplintTesting
import Testing

private final class FakeCloud: NSObject, SettingStore {
  var values: [String: Any] = [:]
  var writes = 0

  func object(forKey key: String) -> Any? { values[key] }
  func set(_ value: Any?, forKey key: String) {
    writes += 1
    values[key] = value
  }
  func removeObject(forKey key: String) {
    writes += 1
    values[key] = nil
  }

  @MainActor func receive(_ keys: [String]? = nil, reason: Int = NSUbiquitousKeyValueStoreServerChange) async {
    var info: [String: Any] = [NSUbiquitousKeyValueStoreChangeReasonKey: reason]
    info[NSUbiquitousKeyValueStoreChangedKeysKey] = keys
    NotificationCenter.default.post(
      name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
      object: self, userInfo: info)
    await drainMain()
  }
}

private enum Theme: String, SettingValue { case dark, light }

@MainActor
struct UbiquitousSettingTests {
  private let cloud = FakeCloud()
  private let theme = SettingKey("reader.theme", default: Theme.light)

  @Test func readsAndWritesOnlyTheSelectedStore() async {
    let defaults = InMemoryDefaults()
    defaults.set("light", forKey: theme.name)
    cloud.values[theme.name] = "dark"
    let local = Setting(theme, store: defaults)
    let synced = Setting(theme, store: cloud)
    #expect(synced.value == .dark)
    #expect(cloud[theme] == .dark)
    #expect(cloud.writes == 0)

    synced.value = .light
    #expect(cloud.values[theme.name] as? String == "light")
    local.value = .dark
    await drainMain()
    #expect(cloud[theme] == .light)
    synced.reset()
    await drainMain()
    #expect(cloud.values[theme.name] == nil)
    #expect(cloud.writes == 2)
    #expect(defaults[theme] == .dark)
  }

  @Test func localChangesPropagateBetweenSettingsWithoutWritingBack() async {
    let a = Setting("limit", default: 1, store: cloud)
    let b = Setting("limit", default: 2, store: cloud)
    #expect(cloud.writes == 0)
    a.value = 9
    await drainMain()
    #expect(b.value == 9)
    b.reset()
    await drainMain()
    #expect(a.value == 1)
    #expect(b.value == 2)
    #expect(cloud.writes == 2)
  }

  @Test func externalChangesRespectKeysAndNeverWriteBack() async {
    let setting = Setting(theme, store: cloud)
    cloud.values[theme.name] = "dark"
    await cloud.receive(["other"])
    #expect(setting.value == .light)
    await cloud.receive([theme.name])
    #expect(setting.value == .dark)
    cloud.values[theme.name] = "unknown"
    await cloud.receive()
    #expect(setting.value == .dark)
    cloud.values.removeAll()
    await cloud.receive([theme.name])
    #expect(setting.value == .light)
    #expect(cloud.writes == 0)
  }

  @Test func accountChangeReloadsEvenWhenTheKeyIsNotListed() async {
    cloud.values[theme.name] = "dark"
    let setting = Setting(theme, store: cloud)
    cloud.values.removeAll()
    await cloud.receive([], reason: NSUbiquitousKeyValueStoreAccountChange)
    #expect(setting.value == .light)
    #expect(cloud.writes == 0)
  }
}

extension UbiquitousSettingTests {
  @Test func accountSwitchWithNewerEnumDoesNotLeakLastAccount() async {
    cloud.values[theme.name] = "dark"
    let setting = Setting(theme, store: cloud)
    cloud.values[theme.name] = "unknown"
    await cloud.receive([], reason: NSUbiquitousKeyValueStoreAccountChange)
    #expect(setting.value == cloud[theme])
    #expect(cloud.writes == 0)
  }
}

private final class DuringReadCloud: NSObject, SettingStore {
  var first = true
  func object(forKey key: String) -> Any? {
    guard first else { return 42 }
    first = false
    NotificationCenter.default.post(
      name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: self,
      userInfo: [NSUbiquitousKeyValueStoreChangedKeysKey: [key]])
    return 12
  }
  func set(_ value: Any?, forKey key: String) {}
  func removeObject(forKey key: String) {}
}

extension UbiquitousSettingTests {
  @Test func initialReadRacingIncomingData() async {
    let store = DuringReadCloud()
    let setting = Setting("number", default: 0, store: store)
    await drainMain()
    #expect(setting.value == 42)
  }
}
