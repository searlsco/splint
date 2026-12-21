import Foundation
import Security
import Splint
import SplintTesting
import Testing

@Suite("InMemoryCredentialBackend")
struct InMemoryCredentialBackendTests {
  @Test func answersWithTheKeychainsStatuses() {
    let backend = InMemoryCredentialBackend()
    let data = Data("secret".utf8)

    #expect(backend.read(service: "s", account: "a", synchronizable: false).status == errSecItemNotFound)
    #expect(backend.update(service: "s", account: "a", synchronizable: false, data: data) == errSecItemNotFound)
    #expect(backend.delete(service: "s", account: "a", synchronizable: false) == errSecItemNotFound)
    #expect(backend.add(service: "s", account: "a", synchronizable: false, data: data) == errSecSuccess)
    #expect(backend.add(service: "s", account: "a", synchronizable: false, data: data) == errSecDuplicateItem)
    #expect(backend.delete(service: "s", account: "a", synchronizable: false) == errSecSuccess)
  }

  @Test func keysItemsBySynchronizableToo() throws {
    let backend = InMemoryCredentialBackend()
    let synced = Credential(service: "s", account: "a", synchronizable: true, backend: backend)
    let local = Credential(service: "s", account: "a", synchronizable: false, backend: backend)

    try synced.save("roams")
    try local.save("stays")

    #expect(try synced.read() == "roams")
    #expect(try local.read() == "stays")
  }

  @Test(arguments: [false, true])
  func sameAccountInDifferentGroups(synchronizable: Bool) throws {
    let store = InMemoryCredentialBackend()
    func credential(_ group: String, sync: Bool) -> Credential {
      Credential(service: "s", account: "a", synchronizable: sync, backend: store.scoped(to: group))
    }
    let shared = credential("TEAM.shared", sync: synchronizable)
    let other = credential("TEAM.private", sync: synchronizable)
    let opposite = credential("TEAM.shared", sync: !synchronizable)
    try other.save("private")
    try opposite.save("opposite")
    try shared.save("first")
    let companion = credential("TEAM.shared", sync: synchronizable)
    #expect(try companion.read() == "first")
    try companion.save("replacement")
    #expect(try shared.read() == "replacement")
    #expect(try other.read() == "private")
    try shared.delete()
    #expect(try companion.read() == nil)
    #expect(try other.read() == "private")
    #expect(try opposite.read() == "opposite")
  }
}
