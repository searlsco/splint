import Foundation
import Security
import Splint
import Synchronization

/// A ``Splint/CredentialBackend`` whose items live only in this object.
///
/// An unsigned test runner has no `keychain-access-groups` entitlement, so
/// every call to the real keychain fails. Pass one of these to
/// `Credential(service:account:synchronizable:backend:)` instead. It answers
/// with the statuses the keychain does: adding an item that exists fails
/// with `errSecDuplicateItem`, and reading, updating or deleting one that
/// does not fails with `errSecItemNotFound`. Items are keyed by service,
/// account, sync setting and access group. Safe to share across threads.
public final class InMemoryCredentialBackend: CredentialBackend {
  private struct Key: Hashable {
    let accessGroup: String?
    let service: String
    let account: String
    let synchronizable: Bool
  }

  private final class Store: Sendable {
    let items = Mutex<[Key: Data]>([:])
  }

  private let store: Store
  private let accessGroup: String?

  public init() {
    store = Store()
    accessGroup = nil
  }

  private init(store: Store, accessGroup: String) {
    self.store = store
    self.accessGroup = accessGroup
  }

  /// A view of the same store restricted to one group. The original view
  /// has its own namespace. It cannot simulate the system's search across
  /// entitled groups because this store has no entitlements.
  public func scoped(to accessGroup: String) -> InMemoryCredentialBackend {
    InMemoryCredentialBackend(store: store, accessGroup: accessGroup)
  }

  public func read(service: String, account: String, synchronizable: Bool)
    -> (status: OSStatus, data: Data?)
  {
    store.items.withLock { items in
      guard let data = items[key(service, account, synchronizable)] else {
        return (errSecItemNotFound, nil)
      }
      return (errSecSuccess, data)
    }
  }

  public func add(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    store.items.withLock { items in
      let k = key(service, account, synchronizable)
      guard items[k] == nil else { return errSecDuplicateItem }
      items[k] = data
      return errSecSuccess
    }
  }

  public func update(service: String, account: String, synchronizable: Bool, data: Data) -> OSStatus {
    store.items.withLock { items in
      let k = key(service, account, synchronizable)
      guard items[k] != nil else { return errSecItemNotFound }
      items[k] = data
      return errSecSuccess
    }
  }

  public func delete(service: String, account: String, synchronizable: Bool) -> OSStatus {
    store.items.withLock { items in
      items.removeValue(forKey: key(service, account, synchronizable)) == nil
        ? errSecItemNotFound : errSecSuccess
    }
  }

  private func key(_ service: String, _ account: String, _ synchronizable: Bool) -> Key {
    Key(accessGroup: accessGroup, service: service, account: account, synchronizable: synchronizable)
  }
}
