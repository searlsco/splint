import Foundation

/// Marker protocol for values that preferences can store.
///
/// `URL` is deliberately absent — `UserDefaults` archives URLs via
/// `NSKeyedArchiver`, so a plain `object(forKey:) as? URL` round-trip fails
/// silently. Store URLs as `String`.
///
/// `Codable` structs are also absent: a ``Setting`` holds one preference.
/// Keep a small `Codable` value with ``DefaultsBlob``, and structured
/// records in SwiftData.
///
/// `Equatable` is required so that ``Setting`` can suppress redundant
/// observation cycles when an external change delivers a value
/// that matches the current one.
public protocol SettingValue: Sendable & Equatable {}

extension Bool: SettingValue {}
extension Int: SettingValue {}
extension Double: SettingValue {}
extension Float: SettingValue {}
extension String: SettingValue {}
extension Data: SettingValue {}
extension Date: SettingValue {}
extension Array: SettingValue where Element: SettingValue {}
extension Dictionary: SettingValue where Key == String, Value: SettingValue {}

extension SettingValue {
  static func decodeSetting(_ object: Any?) -> Self? { object as? Self }
}

extension SettingValue where Self: RawRepresentable, RawValue: SettingValue {
  static func decodeSetting(_ object: Any?) -> Self? {
    (object as? RawValue).flatMap(Self.init(rawValue:))
  }
}
