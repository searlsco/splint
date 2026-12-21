import Foundation
import Security
import Synchronization
import Testing

@testable import Splint

struct KeychainAccessGroupTests {
  @Test(arguments: [nil, "TEAM.shared"] as [String?], [false, true])
  func scopesEveryQueryIncludingDuplicateUpdates(group: String?, sync: Bool) throws {
    let calls = Mutex<[String]>([])
    @Sendable func record(_ operation: String, _ query: CFDictionary) {
      let attributes = query as NSDictionary
      #expect(attributes[kSecAttrAccessGroup] as? String == group)
      #expect(attributes[kSecAttrSynchronizable] as? Bool == sync)
      #expect(attributes[kSecUseDataProtectionKeychain] as? Bool == true)
      calls.withLock { $0.append(operation) }
    }

    let original =
      if let group {
        Credential(service: "s", account: "a", synchronizable: sync, accessGroup: group)
      } else {
        Credential(service: "s", account: "a", synchronizable: sync)
      }
    var backend = try #require(original.backend as? SystemKeychainBackend)
    backend.copyMatching = { query, _ in
      record("read", query)
      return errSecItemNotFound
    }
    backend.addItem = { query, _ in
      record("add", query)
      return errSecDuplicateItem
    }
    backend.updateItem = { query, changes in
      record("update", query)
      #expect((changes as NSDictionary)[kSecAttrAccessGroup] == nil)
      return errSecSuccess
    }
    backend.deleteItem = { query in
      record("delete", query)
      return errSecSuccess
    }

    let credential = Credential(service: "s", account: "a", synchronizable: original.synchronizable, backend: backend)
    _ = try credential.read()
    try credential.save("secret")
    try credential.delete()
    #expect(calls.withLock { $0 } == ["read", "add", "update", "delete"])
  }

  @Test func missingEntitlementDoesNotRetryWithoutTheGroup() {
    let attempts = Mutex<[String?]>([])
    var backend = SystemKeychainBackend(accessGroup: "TEAM.denied")
    backend.addItem = { query, _ in
      attempts.withLock { $0.append((query as NSDictionary)[kSecAttrAccessGroup] as? String) }
      return errSecMissingEntitlement
    }
    let credential = Credential(service: "s", account: "a", synchronizable: true, backend: backend)
    #expect(throws: Credential.KeychainError(status: errSecMissingEntitlement)) {
      try credential.save("secret")
    }
    #expect(attempts.withLock { $0 } == ["TEAM.denied"])
  }
}
