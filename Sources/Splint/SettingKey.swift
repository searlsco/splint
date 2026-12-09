import Foundation

/// A preference's `UserDefaults` key together with the value it reads as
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
  /// The `UserDefaults` key.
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
  public convenience init(_ key: SettingKey<Value>, store: UserDefaults = .standard) {
    self.init(key.name, default: key.defaultValue, store: store)
  }
}

extension Setting where Value: RawRepresentable, Value.RawValue: SettingValue {
  /// A setting bound to `key`, stored by raw value.
  public convenience init(_ key: SettingKey<Value>, store: UserDefaults = .standard) {
    self.init(key.name, default: key.defaultValue, store: store)
  }
}

extension UserDefaults {
  /// The value stored under `key`, or its default when the key is absent
  /// or holds something that isn't a `Value`. Read-only on purpose: a
  /// write belongs to a ``Setting``, which tells ``CloudSync`` about it.
  public subscript<Value: SettingValue>(key: SettingKey<Value>) -> Value {
    settingValue(forKey: key.name) ?? key.defaultValue
  }

  /// The value stored under `key` by raw value, or its default when the
  /// key is absent or holds an unknown raw value.
  public subscript<Value: SettingValue & RawRepresentable>(key: SettingKey<Value>) -> Value
  where Value.RawValue: SettingValue {
    settingValue(forKey: key.name) ?? key.defaultValue
  }

  /// How every `Setting` and `SettingKey` read decodes a stored value: nil
  /// when absent or not a `Value`.
  func settingValue<Value: SettingValue>(forKey key: String) -> Value? {
    object(forKey: key) as? Value
  }

  /// The raw-value counterpart: nil when absent or an unknown raw value.
  func settingValue<Value: SettingValue & RawRepresentable>(forKey key: String) -> Value?
  where Value.RawValue: SettingValue {
    (object(forKey: key) as? Value.RawValue).flatMap(Value.init(rawValue:))
  }
}
