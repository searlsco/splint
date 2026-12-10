import Foundation
import SplintTesting
import Testing

@testable import Splint

/// Dictionary-backed stand-in for `NSUbiquitousKeyValueStore` (the seam
/// exists so tests never touch iCloud). Call counters expose whether the
/// sync wrote or flushed when it shouldn't have.
private final class FakeUbiquitousStore: UbiquitousKeyValueStore {
  var values: [String: Any] = [:]
  var setCount = 0
  var removeCount = 0
  var synchronizeCount = 0

  func object(forKey aKey: String) -> Any? { values[aKey] }
  func set(_ anObject: Any?, forKey aKey: String) {
    setCount += 1
    values[aKey] = anObject
  }
  func removeObject(forKey aKey: String) {
    removeCount += 1
    values[aKey] = nil
  }
  func synchronize() -> Bool {
    synchronizeCount += 1
    return true
  }
}

private enum Flavor: String, SettingValue { case plain, glossy }

/// `Setting`'s KVO callback hops to the main actor via
/// `DispatchQueue.main.async`; this sentinel lands after it (FIFO), so
/// awaiting it guarantees pending external-change applications ran.
@MainActor
private func drainMain() async {
  await withCheckedContinuation { c in
    DispatchQueue.main.async { c.resume() }
  }
}

@MainActor
@Suite("CloudSync")
struct CloudSyncTests {
  private let defaults: UserDefaults = InMemoryDefaults()
  /// Fresh per test: Foundation posts `UserDefaults.didChangeNotification`
  /// only to the default center, where parallel tests would cross-talk, so
  /// each test posts its own equivalents here. Tests that exercise real
  /// `Setting` instances use `.default` instead (Setting posts its
  /// mutation signal there); those stay parallel-safe because CloudSync
  /// filters both observations by this test's unique store and defaults.
  private let center = NotificationCenter()
  private let store = FakeUbiquitousStore()

  private func sync(
    keys: [String] = ["mirrored"], center: NotificationCenter? = nil
  ) -> CloudSync {
    CloudSync(keys: keys, defaults: defaults, store: store, center: center ?? self.center)
  }

  private func postSettingMutation(key: String) {
    center.post(
      name: SettingMutation.didMutate, object: defaults,
      userInfo: [SettingMutation.keyKey: key])
  }

  private func postExternalChange(keys: [String]?, reason: Int? = nil) {
    var userInfo: [AnyHashable: Any]?
    if let keys { userInfo = [NSUbiquitousKeyValueStoreChangedKeysKey: keys] }
    if let reason { userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] = reason }
    center.post(
      name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
      object: store, userInfo: userInfo)
  }

  @Test func publicInitializerBuildsWithoutTouchingICloud() {
    // The public init binds the real iCloud store; constructing it must
    // not read or write anything until `start()`.
    _ = CloudSync(keys: ["mirrored"], defaults: defaults)
    #expect(defaults.object(forKey: "mirrored") == nil)
  }

  @Test func defaultCenterDeliversExternalChanges() {
    let sync = sync(center: .default)
    sync.start()
    store.values["mirrored"] = "cloud"
    NotificationCenter.default.post(
      name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
      object: store,
      userInfo: [NSUbiquitousKeyValueStoreChangedKeysKey: ["mirrored"]])

    #expect(defaults.string(forKey: "mirrored") == "cloud")
    sync.stop()
  }

  // MARK: - Receive-only startup

  @Test func startNeverUploadsALocalOnlyValue() {
    defaults.set("local", forKey: "mirrored")
    let sync = sync()
    sync.start()

    #expect(store.values["mirrored"] == nil)
    #expect(store.setCount == 0)
    #expect(defaults.string(forKey: "mirrored") == "local")
  }

  @Test func startPrefersTheCloudValueWhenBothExist() {
    defaults.set("local", forKey: "mirrored")
    store.values["mirrored"] = "cloud"
    let sync = sync()
    sync.start()

    #expect(defaults.string(forKey: "mirrored") == "cloud")
  }

  @Test func startWithNeitherValueWritesNothing() {
    let sync = sync()
    sync.start()

    #expect(defaults.object(forKey: "mirrored") == nil)
    #expect(store.values.isEmpty)
    #expect(store.setCount == 0)
  }

  @Test func startLeavesUnmirroredCloudKeysAlone() {
    store.values["unmirrored"] = "cloud"
    let sync = sync()
    sync.start()

    #expect(defaults.object(forKey: "unmirrored") == nil)
  }

  @Test func startingTwiceDoesNotReRunTheCloudWinsReconcile() {
    store.values["mirrored"] = "cloud"
    let sync = sync()
    sync.start()
    defaults.set("newer local", forKey: "mirrored")
    sync.start()

    #expect(defaults.string(forKey: "mirrored") == "newer local")
  }

  @Test func refreshStartsAStoppedSync() {
    store.values["mirrored"] = "cloud"
    let sync = sync()
    sync.refresh()
    #expect(defaults.string(forKey: "mirrored") == "cloud")

    defaults.set("local", forKey: "mirrored")
    postSettingMutation(key: "mirrored")
    #expect(store.values["mirrored"] as? String == "local")
  }

  @Test func refreshWhileStartedSynchronizesAndPullsPresentValuesAgain() {
    let sync = sync()
    sync.start()
    store.values["mirrored"] = "cloud"
    let synchronized = store.synchronizeCount
    sync.refresh()

    #expect(store.synchronizeCount == synchronized + 1)
    #expect(defaults.string(forKey: "mirrored") == "cloud")
  }

  @Test func refreshNeverTreatsAMissingCloudValueAsDeletion() {
    let sync = sync()
    sync.start()
    defaults.set("local", forKey: "mirrored")
    sync.refresh()

    #expect(defaults.string(forKey: "mirrored") == "local")
    #expect(store.setCount == 0)
  }

  @Test func refreshKeepsOneObserverPerDirection() {
    let sync = sync()
    sync.refresh()
    sync.refresh()
    defaults.set("local", forKey: "mirrored")
    postSettingMutation(key: "mirrored")
    #expect(store.setCount == 1)
  }

  // MARK: - Pulling external changes

  @Test func aCloudValueArrivingArbitrarilyLateReplacesTheLocalValue() {
    defaults.set("local", forKey: "mirrored")
    let sync = sync()
    sync.start()

    store.values["mirrored"] = "cloud, eventually"
    postExternalChange(keys: ["mirrored"])

    #expect(defaults.string(forKey: "mirrored") == "cloud, eventually")
    #expect(store.setCount == 0)
  }

  @Test func aCloudDeletionClearsTheLocalValue() {
    defaults.set("stale", forKey: "mirrored")
    store.values["mirrored"] = "stale"
    let sync = sync()
    sync.start()
    store.values["mirrored"] = nil
    postExternalChange(keys: ["mirrored"])

    #expect(defaults.object(forKey: "mirrored") == nil)
  }

  @Test func externalChangesWithoutAKeyListPullEveryPresentMirroredKey() {
    let sync = sync(keys: ["a", "b"])
    sync.start()
    store.values["a"] = 1
    store.values["b"] = 2
    postExternalChange(keys: nil)

    #expect(defaults.integer(forKey: "a") == 1)
    #expect(defaults.integer(forKey: "b") == 2)
  }

  @Test func externalChangesWithoutAKeyListDoNotTreatAbsenceAsDeletion() {
    defaults.set("local", forKey: "mirrored")
    let sync = sync()
    sync.start()
    postExternalChange(keys: nil)

    #expect(defaults.string(forKey: "mirrored") == "local")
  }

  @Test func externalChangesToUnmirroredKeysAreIgnored() {
    let sync = sync()
    sync.start()
    store.values["unmirrored"] = "noise"
    postExternalChange(keys: ["unmirrored"])

    #expect(defaults.object(forKey: "unmirrored") == nil)
  }

  /// A write attempted while iCloud's initial download is in progress
  /// generates an initial-sync notification listing that key — with the
  /// remote value possibly still nil because it hasn't downloaded yet.
  /// Treating that as a deletion would destroy the value the user just
  /// chose, so initial sync applies present values only.
  @Test func initialSyncDeliveriesApplyValuesButNeverDeletions() {
    defaults.set("just chosen", forKey: "mirrored")
    store.values["other"] = "downloaded"
    let sync = sync(keys: ["mirrored", "other"])
    sync.start()

    postExternalChange(
      keys: ["mirrored", "other"], reason: NSUbiquitousKeyValueStoreInitialSyncChange)

    #expect(defaults.string(forKey: "other") == "downloaded")
    #expect(defaults.string(forKey: "mirrored") == "just chosen")
    #expect(store.setCount == 0)
  }

  @Test func accountChangeToAnAccountWithoutTheKeyClearsTheLocalValue() {
    defaults.set("previous account's", forKey: "mirrored")
    store.values["mirrored"] = "previous account's"
    let sync = sync()
    sync.start()
    store.values["mirrored"] = nil
    postExternalChange(keys: ["mirrored"], reason: NSUbiquitousKeyValueStoreAccountChange)

    #expect(defaults.object(forKey: "mirrored") == nil)
    #expect(store.setCount == 0)
  }

  @Test func quotaViolationsNeverDeleteLocalValues() {
    defaults.set("rejected upload", forKey: "mirrored")
    let sync = sync()
    sync.start()
    postExternalChange(
      keys: ["mirrored"], reason: NSUbiquitousKeyValueStoreQuotaViolationChange)

    #expect(defaults.string(forKey: "mirrored") == "rejected upload")
  }

  // MARK: - Pushing explicit Setting mutations

  @Test func assigningAMirroredSettingUploadsExactlyThatKey() {
    let sync = sync(center: .default)
    sync.start()
    let setting = Setting("mirrored", default: "", store: defaults)

    setting.value = "chosen"

    #expect(store.values["mirrored"] as? String == "chosen")
    #expect(store.setCount == 1)
  }

  @Test func assigningAnUnmirroredSettingNeverUploads() {
    let sync = sync(center: .default)
    sync.start()
    let setting = Setting("unmirrored", default: "", store: defaults)

    setting.value = "kept local"

    #expect(store.values.isEmpty)
    #expect(store.setCount == 0)
  }

  @Test func aDirectUserDefaultsWriteNeverUploads() {
    let sync = sync(center: .default)
    sync.start()

    defaults.set("written behind Setting's back", forKey: "mirrored")

    #expect(store.values.isEmpty)
    #expect(store.setCount == 0)
    #expect(store.synchronizeCount == 1)  // start()'s pull request only
  }

  @Test func anAnnouncedDirectWriteUploadsThatKey() {
    let sync = sync(center: .default)
    sync.start()

    defaults.set("written by a library", forKey: "mirrored")
    CloudSync.announceMutation(of: "mirrored", in: defaults)

    #expect(store.values["mirrored"] as? String == "written by a library")
    #expect(store.setCount == 1)
  }

  @Test func anAnnouncedRemovalRemovesTheUbiquitousKey() {
    defaults.set("chosen", forKey: "mirrored")
    store.values["mirrored"] = "chosen"
    let sync = sync(center: .default)
    sync.start()

    defaults.removeObject(forKey: "mirrored")
    CloudSync.announceMutation(of: "mirrored", in: defaults)

    #expect(store.values["mirrored"] == nil)
    #expect(store.removeCount == 1)
  }

  @Test func anAnnouncementFromOffTheMainActorUploads() async {
    let sync = sync(center: .default)
    sync.start()
    // CloudSync matches the mutation by defaults instance, so the
    // background write must use this very instance.
    nonisolated(unsafe) let defaults = defaults

    // A `@Sendable` GCD closure rather than `Task.detached`: Swift 6.2
    // rejects the `nonisolated(unsafe)` capture in a `sending` closure.
    await withCheckedContinuation { continuation in
      DispatchQueue.global().async {
        defaults.set("from the background", forKey: "mirrored")
        CloudSync.announceMutation(of: "mirrored", in: defaults)
        continuation.resume()
      }
    }

    await waitUntil { store.values["mirrored"] as? String == "from the background" }
    #expect(store.setCount == 1)
  }

  @Test func resetRemovesTheUbiquitousKeyWithoutUploadingTheDefault() {
    defaults.set("chosen", forKey: "mirrored")
    store.values["mirrored"] = "chosen"
    let sync = sync(center: .default)
    sync.start()
    let setting = Setting("mirrored", default: "factory", store: defaults)

    setting.reset()

    #expect(store.values["mirrored"] == nil)
    #expect(store.removeCount == 1)
    #expect(store.setCount == 0)
    #expect(defaults.object(forKey: "mirrored") == nil)
    #expect(setting.value == "factory")
  }

  @Test func aPulledCloudChangeNeverEchoesBackToTheCloud() async {
    let sync = sync(center: .default)
    sync.start()
    let setting = Setting("mirrored", default: "", store: defaults)

    store.values["mirrored"] = "external"
    NotificationCenter.default.post(
      name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
      object: store,
      userInfo: [NSUbiquitousKeyValueStoreChangedKeysKey: ["mirrored"]])
    await drainMain()

    #expect(setting.value == "external")
    #expect(store.setCount == 0)
  }

  @Test func multipleSettingsOnOneKeySyncLocallyWithASingleUpload() async {
    let sync = sync(center: .default)
    sync.start()
    let a = Setting("mirrored", default: "", store: defaults)
    let b = Setting("mirrored", default: "", store: defaults)

    a.value = "from a"
    await drainMain()

    #expect(b.value == "from a")
    #expect(store.values["mirrored"] as? String == "from a")
    #expect(store.setCount == 1)
  }

  @Test func aDottedKeySettingUploadsOnAssignment() {
    let sync = sync(keys: ["dotted.mirrored"], center: .default)
    sync.start()
    let setting = Setting("dotted.mirrored", default: "", store: defaults)

    setting.value = "chosen"

    #expect(store.values["dotted.mirrored"] as? String == "chosen")
  }

  @Test func aRawRepresentableSettingUploadsItsRawValue() {
    let sync = sync(center: .default)
    sync.start()
    let setting = Setting("mirrored", default: Flavor.plain, store: defaults)

    setting.value = .glossy

    #expect(store.values["mirrored"] as? String == "glossy")
  }

  @Test func mutationsBeforeStartStayLocalUntilTheNextMutationAfterStart() {
    let setting = Setting("mirrored", default: "", store: defaults)
    setting.value = "too early"
    let sync = sync(center: .default)
    sync.start()

    #expect(store.values["mirrored"] == nil)

    setting.value = "after start"

    #expect(store.values["mirrored"] as? String == "after start")
  }

  // MARK: - Lifecycle

  @Test func stopSilencesBothDirections() {
    let sync = sync()
    sync.start()
    sync.stop()

    defaults.set("local", forKey: "mirrored")
    postSettingMutation(key: "mirrored")
    #expect(store.values["mirrored"] == nil)

    store.values["mirrored"] = "cloud"
    postExternalChange(keys: ["mirrored"])
    #expect(defaults.string(forKey: "mirrored") == "local")
  }

  @Test func deallocationSilencesBothDirections() {
    var sync: CloudSync? = sync()
    sync?.start()
    sync = nil
    _ = sync

    defaults.set("local", forKey: "mirrored")
    postSettingMutation(key: "mirrored")
    #expect(store.values["mirrored"] == nil)

    store.values["mirrored"] = "cloud"
    postExternalChange(keys: ["mirrored"])
    #expect(defaults.string(forKey: "mirrored") == "local")
  }

  @Test func stopThenStartReArmsBothDirections() {
    let sync = sync()
    sync.start()
    sync.stop()
    sync.start()

    store.values["mirrored"] = "cloud"
    postExternalChange(keys: ["mirrored"])
    #expect(defaults.string(forKey: "mirrored") == "cloud")

    defaults.set("local", forKey: "mirrored")
    postSettingMutation(key: "mirrored")
    #expect(store.values["mirrored"] as? String == "local")
  }

  @Test func mutationsForAnotherDefaultsStoreAreIgnored() {
    let other = InMemoryDefaults()
    other.set("someone else's", forKey: "mirrored")
    let sync = sync()
    sync.start()

    center.post(
      name: SettingMutation.didMutate, object: other,
      userInfo: [SettingMutation.keyKey: "mirrored"])

    #expect(store.values.isEmpty)
  }
}
