import Foundation
import Observation

/// One typed preference in a single store. Pass `store: .iCloud` for
/// iCloud, omit the store for local defaults, or pass an App Group's
/// `UserDefaults` suite. Each setting is its own observation point.
///
/// Settings on the same key and store observe one another's writes and
/// resets. For iCloud, write through a Setting because the system only
/// announces changes arriving from elsewhere. For UserDefaults, direct
/// writes are also observed via KVO. Dotted defaults keys use same-process
/// notifications because KVO treats dots as key-path separators. Use a
/// dot-free key for cross-process App Group observation.
@Observable
@MainActor
public final class Setting<Value: SettingValue> {
  /// The current value. Only explicit assignments and resets write to storage.
  public var value: Value {
    get { current }
    set {
      current = newValue
      store.set(encode(newValue), forKey: key)
      observer?.announceLocalWrite()
    }
  }

  private var current: Value
  private let key: String
  private let defaultValue: Value
  private let store: any SettingStore
  private let decode: (Any?) -> Value?
  private let encode: (Value) -> Any
  @ObservationIgnored private var observer: SettingObserver?

  public convenience init(
    _ key: String,
    default defaultValue: Value,
    store: any SettingStore = .standard
  ) {
    self.init(
      key, default: defaultValue, store: store,
      decode: Value.decodeSetting, encode: { $0 })
  }

  private init(
    _ key: String,
    default defaultValue: Value,
    store: any SettingStore,
    decode: @escaping (Any?) -> Value?,
    encode: @escaping (Value) -> Any
  ) {
    self.key = key
    self.defaultValue = defaultValue
    self.store = store
    self.decode = decode
    self.encode = encode
    self.current = defaultValue
    self.observer = SettingObserver(key: key, store: store) { [weak self] accountChanged in
      // KVO and iCloud notifications may arrive on a background thread.
      DispatchQueue.main.async { self?._applyExternalChange(accountChanged: accountChanged) }
    }
    // Observe before reading so an update during the first read cannot be missed.
    self.current = decode(store.object(forKey: key)) ?? defaultValue
  }

  /// Remove the stored key. Each observer falls back to its own default.
  public func reset() {
    store.removeObject(forKey: key)
    current = defaultValue
    observer?.announceLocalWrite()
  }

  func _applyExternalChange(accountChanged: Bool = false) {
    // Preserve a valid value across unknown formats only within the same account.
    let object = store.object(forKey: key)
    let fallback = accountChanged || object == nil ? defaultValue : current
    let next = decode(object) ?? fallback
    if next != current { current = next }
  }
}

extension Setting where Value: RawRepresentable, Value.RawValue: SettingValue {
  /// Persist a raw value so that existing enum preferences round-trip.
  public convenience init(
    _ key: String,
    default defaultValue: Value,
    store: any SettingStore = .standard
  ) {
    self.init(
      key, default: defaultValue, store: store,
      decode: Value.decodeSetting, encode: { $0.rawValue })
  }
}
