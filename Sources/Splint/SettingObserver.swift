import Foundation

/// Bridges changes in one store to a Setting. The callbacks only touch
/// immutable state and dispatch the read to the main actor.
final class SettingObserver: NSObject {
  private var localWrite: Notification.Name { Notification.Name("SplintUbiquitousSetting.\(key)") }
  private let key: String
  private let store: any SettingStore
  private let onChange: @Sendable (_ accountChanged: Bool) -> Void

  init(key: String, store: any SettingStore, onChange: @escaping @Sendable (_ accountChanged: Bool) -> Void) {
    self.key = key
    self.store = store
    self.onChange = onChange
    super.init()
    let center = NotificationCenter.default
    if let defaults = store as? UserDefaults {
      if key.contains(".") {
        // Different UserDefaults instances can refer to the same suite.
        center.addObserver(
          self, selector: #selector(valueChanged), name: UserDefaults.didChangeNotification,
          object: nil)
      } else {
        defaults.addObserver(self, forKeyPath: key, options: [], context: nil)
      }
    } else {
      center.addObserver(
        self, selector: #selector(cloudChanged),
        name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store)
      center.addObserver(
        self, selector: #selector(valueChanged), name: localWrite, object: store)
    }
  }

  deinit {
    if let defaults = store as? UserDefaults, !key.contains(".") {
      defaults.removeObserver(self, forKeyPath: key)
    }
  }

  func announceLocalWrite() {
    guard !(store is UserDefaults) else { return }
    NotificationCenter.default.post(name: localWrite, object: store)
  }

  @objc private func cloudChanged(_ note: Notification) {
    let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
    if reason != NSUbiquitousKeyValueStoreAccountChange,
      let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String],
      !keys.contains(key)
    {
      return
    }
    onChange(reason == NSUbiquitousKeyValueStoreAccountChange)
  }

  @objc private func valueChanged(_ note: Notification) { onChange(false) }

  override func observeValue(
    forKeyPath keyPath: String?, of object: Any?,
    change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
  ) {
    onChange(false)
  }
}
