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
}
