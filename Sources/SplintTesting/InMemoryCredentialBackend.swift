import Foundation
import Security
import Splint

/// A ``Splint/CredentialBackend`` whose items live only in this object.
///
/// An unsigned test runner has no `keychain-access-groups` entitlement, so
/// every call to the real keychain fails. Pass one of these to
/// `Credential(service:account:synchronizable:backend:)` instead. It answers
/// with the statuses the keychain does: adding an item that exists fails
/// with `errSecDuplicateItem`, and reading, updating or deleting one that
/// does not fails with `errSecItemNotFound`. Items are keyed by service,
/// account and `synchronizable`, as the keychain keys them. Safe to share
/// across threads.
public final class InMemoryCredentialBackend: CredentialBackend, @unchecked Sendable {
  private let lock = NSLock()
  private var items: [String: Data] = [:]

  public init() {}

  public func read(service: String, account: String, synchronizable: Bool)
    -> (status: OSStatus, data: Data?)
  {
    lock.withLock {
      guard let data = items[key(service, account, synchronizable)] else {
        return (errSecItemNotFound, nil)
      }
      return (errSecSuccess, data)
    }
  }

  public func add(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    lock.withLock {
      let k = key(service, account, synchronizable)
      guard items[k] == nil else { return errSecDuplicateItem }
      items[k] = data
      return errSecSuccess
    }
  }

  public func update(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    lock.withLock {
      let k = key(service, account, synchronizable)
      guard items[k] != nil else { return errSecItemNotFound }
      items[k] = data
      return errSecSuccess
    }
  }

  public func delete(service: String, account: String, synchronizable: Bool) -> OSStatus {
    lock.withLock {
      items.removeValue(forKey: key(service, account, synchronizable)) == nil
        ? errSecItemNotFound : errSecSuccess
    }
  }

  private func key(_ service: String, _ account: String, _ synchronizable: Bool) -> String {
    "\(service)|\(account)|\(synchronizable)"
  }
}
