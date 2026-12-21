import Foundation
import Security

/// A keychain-backed secret. A struct — not `@Observable` — because
/// credentials are read on demand, not watched by views.
///
/// Wraps `SecItem` with the correct add-or-update dance and accessibility
/// defaults. Raw keychain code is hostile and agent-produced
/// implementations drift wrong; this wrapper is the canonical form.
///
/// On macOS every item lives in the data-protection keychain (as on iOS),
/// which requires a development-team signature with the
/// `keychain-access-groups` entitlement; without it every call fails with
/// `errSecMissingEntitlement` (-34018).
public struct Credential: Sendable {
  /// The `kSecAttrService` value. Group credentials by app-level concern.
  public let service: String
  /// The `kSecAttrAccount` value. Identifies the specific credential within
  /// a service (e.g. username, provider id).
  public let account: String
  /// When `true`, the credential syncs via iCloud Keychain. Defaults to
  /// `true` for cross-device convenience; pass `false` for device-local
  /// secrets.
  public let synchronizable: Bool

  let backend: any CredentialBackend

  public init(service: String, account: String, synchronizable: Bool = true) {
    self.init(
      service: service,
      account: account,
      synchronizable: synchronizable,
      backend: SystemKeychainBackend()
    )
  }

  /// Restrict every operation to the fully qualified Keychain access group.
  /// Each participating target must be entitled to use that group. Omitting
  /// it adds to the default group and searches all accessible groups for
  /// reads, updates and deletes. Selecting a group does not move old items.
  public init(service: String, account: String, synchronizable: Bool = true, accessGroup: String) {
    self.init(
      service: service,
      account: account,
      synchronizable: synchronizable,
      backend: SystemKeychainBackend(accessGroup: accessGroup)
    )
  }

  /// A credential whose keychain calls go to `backend` instead of
  /// ``SystemKeychainBackend``: a backend that wraps the system one (to
  /// reach a different keychain, or move items from an old one), or
  /// `InMemoryCredentialBackend` from `SplintTesting` in tests.
  public init(
    service: String,
    account: String,
    synchronizable: Bool,
    backend: any CredentialBackend
  ) {
    self.service = service
    self.account = account
    self.synchronizable = synchronizable
    self.backend = backend
  }

  /// Error thrown on non-success, non-"not found" `SecItem*` status.
  public struct KeychainError: Error, CustomStringConvertible, Equatable {
    public let status: OSStatus
    public init(status: OSStatus) { self.status = status }
    public var description: String { "KeychainError(status: \(status))" }
  }

  /// Read the current value, or `nil` if absent.
  ///
  /// - Throws: ``KeychainError`` when `SecItemCopyMatching` returns a
  ///   non-success, non-"not found" status.
  public func read() throws(KeychainError) -> String? {
    let (status, data) = backend.read(
      service: service, account: account, synchronizable: synchronizable)
    switch status {
    case errSecSuccess:
      guard let data else { return nil }
      return String(data: data, encoding: .utf8)
    case errSecItemNotFound:
      return nil
    default:
      throw KeychainError(status: status)
    }
  }

  /// Save the value. Creates the item if absent, updates it in place if
  /// present. Does NOT delete-then-add (which would churn the item's
  /// creation date and can cause iCloud Keychain sync conflicts).
  ///
  /// - Throws: ``KeychainError`` when either the add or the fallback
  ///   update returns a non-success status.
  public func save(_ value: String) throws(KeychainError) {
    let data = Data(value.utf8)
    let addStatus = backend.add(
      service: service, account: account, synchronizable: synchronizable, data: data)
    switch addStatus {
    case errSecSuccess:
      return
    case errSecDuplicateItem:
      let updateStatus = backend.update(
        service: service, account: account, synchronizable: synchronizable, data: data)
      guard updateStatus == errSecSuccess else {
        throw KeychainError(status: updateStatus)
      }
    default:
      throw KeychainError(status: addStatus)
    }
  }

  /// Delete the credential. Missing items are not an error.
  ///
  /// - Throws: ``KeychainError`` when `SecItemDelete` returns a
  ///   non-success, non-"not found" status.
  public func delete() throws(KeychainError) {
    let status = backend.delete(
      service: service, account: account, synchronizable: synchronizable)
    switch status {
    case errSecSuccess, errSecItemNotFound:
      return
    default:
      throw KeychainError(status: status)
    }
  }
}

/// The keychain operations a ``Credential`` performs, each returning the
/// `SecItem*` status. ``SystemKeychainBackend`` is the real keychain and the
/// default. Write your own to wrap it (another keychain, a migration from an
/// old one) or to stub statuses in tests; `SplintTesting` has an in-memory
/// one.
public protocol CredentialBackend: Sendable {
  func read(service: String, account: String, synchronizable: Bool)
    -> (status: OSStatus, data: Data?)
  func add(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus
  func update(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus
  func delete(service: String, account: String, synchronizable: Bool) -> OSStatus
}

/// Real backend wrapping `SecItem*`. Hardcodes
/// `kSecAttrAccessibleAfterFirstUnlock` because the OS default has
/// changed across versions and agents tend to pick the wrong value.
public struct SystemKeychainBackend: CredentialBackend {
  private let accessGroup: String?

  public init() {
    accessGroup = nil
  }

  /// Use this backend inside a custom wrapper to restrict all four
  /// operations to the same entitled group.
  public init(accessGroup: String) {
    self.accessGroup = accessGroup
  }

  // Keep the Security boundary replaceable for unsigned host tests.
  var copyMatching: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = SecItemCopyMatching
  var addItem: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = SecItemAdd
  var updateItem: @Sendable (CFDictionary, CFDictionary) -> OSStatus = SecItemUpdate
  var deleteItem: @Sendable (CFDictionary) -> OSStatus = SecItemDelete

  public func read(service: String, account: String, synchronizable: Bool)
    -> (status: OSStatus, data: Data?)
  {
    var query = baseQuery(service: service, account: account, synchronizable: synchronizable)
    query[kSecReturnData as String] = kCFBooleanTrue
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = copyMatching(query as CFDictionary, &item)
    return (status, item as? Data)
  }

  public func add(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    var query = baseQuery(service: service, account: account, synchronizable: synchronizable)
    query[kSecValueData as String] = data
    query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    return addItem(query as CFDictionary, nil)
  }

  public func update(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    let query = baseQuery(service: service, account: account, synchronizable: synchronizable)
    let attrs: [String: Any] = [kSecValueData as String: data]
    return updateItem(query as CFDictionary, attrs as CFDictionary)
  }

  public func delete(service: String, account: String, synchronizable: Bool) -> OSStatus {
    let query = baseQuery(service: service, account: account, synchronizable: synchronizable)
    return deleteItem(query as CFDictionary)
  }

  func baseQuery(service: String, account: String, synchronizable: Bool) -> [String: Any] {
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrSynchronizable as String: synchronizable
        ? kCFBooleanTrue as Any : kCFBooleanFalse as Any,
      // Keeps non-synced items out of the macOS legacy login keychain,
      // whose per-app ACLs prompt for the keychain password. No-op on iOS.
      kSecUseDataProtectionKeychain as String: kCFBooleanTrue as Any,
    ]
    if let accessGroup {
      query[kSecAttrAccessGroup as String] = accessGroup
    }
    return query
  }
}
