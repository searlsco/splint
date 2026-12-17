import Foundation

/// A preference's key together with the value it reads as
/// while the key is unset, so the default is written once rather than at
/// every ``Setting`` and every direct read.
///
/// ```swift
/// enum Keys {
///   static let dailyLimit = SettingKey("dailyLimit", default: 15)
/// }
///
/// let limit = Setting(Keys.dailyLimit)          // observed, in a view
/// let today = UserDefaults.standard[Keys.dailyLimit]  // a one-off read
/// ```
///
/// A key only names storage; it owns no state. Reading through it decodes
/// exactly as ``Setting`` does, `RawRepresentable` values included.
public struct SettingKey<Value: SettingValue>: Sendable, Equatable {
  /// The name in the selected store.
  public let name: String
  /// The value read while the key is absent or undecodable.
  public let defaultValue: Value

  public init(_ name: String, default defaultValue: Value) {
    self.name = name
    self.defaultValue = defaultValue
  }
}

extension Setting {
  /// A setting bound to `key`, defaulting to its `defaultValue`.
  public convenience init(_ key: SettingKey<Value>, store: any SettingStore = .standard) {
    self.init(key.name, default: key.defaultValue, store: store)
  }
}

extension Setting where Value: RawRepresentable, Value.RawValue: SettingValue {
  /// A setting bound to `key`, stored by raw value.
  public convenience init(_ key: SettingKey<Value>, store: any SettingStore = .standard) {
    self.init(key.name, default: key.defaultValue, store: store)
  }
}

extension SettingStore {
  /// The value stored under `key`, or its default when the key is absent
  /// or holds something that isn't a `Value`. Use a ``Setting``
  /// to write so that other live settings observe the change.
  public subscript<Value: SettingValue>(key: SettingKey<Value>) -> Value {
    Value.decodeSetting(object(forKey: key.name)) ?? key.defaultValue
  }

  /// The value stored under `key` by raw value, or its default when the
  /// key is absent or holds an unknown raw value.
  public subscript<Value: SettingValue & RawRepresentable>(key: SettingKey<Value>) -> Value
  where Value.RawValue: SettingValue {
    Value.decodeSetting(object(forKey: key.name)) ?? key.defaultValue
  }
}
