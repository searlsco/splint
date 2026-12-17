import Foundation

/// The one store a ``Setting`` reads, writes and observes. Use
/// `UserDefaults` for local preferences or `NSUbiquitousKeyValueStore`
/// for preferences shared through iCloud.
///
/// A test double for the iCloud store can simulate incoming data by
/// posting `NSUbiquitousKeyValueStore.didChangeExternallyNotification`
/// with itself as the object.
public protocol SettingStore: AnyObject {
  func object(forKey key: String) -> Any?
  func set(_ value: Any?, forKey key: String)
  func removeObject(forKey key: String)
}

extension UserDefaults: SettingStore {}
extension NSUbiquitousKeyValueStore: SettingStore {}

extension SettingStore where Self == UserDefaults {
  /// The app's local preferences.
  public static var standard: UserDefaults { UserDefaults.standard }
}

extension SettingStore where Self == NSUbiquitousKeyValueStore {
  /// The app's iCloud key-value store.
  public static var iCloud: NSUbiquitousKeyValueStore { NSUbiquitousKeyValueStore.default }
}
