import XCTest
import Darwin
@testable import BridgeeSDK

final class InstallationIdentityTests: XCTestCase {
    private var directory: URL!
    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("bridgee-owned-" + UUID().uuidString)
    }
    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
    private func store() -> InstallationIdentityStore { InstallationIdentityStore(directory: directory) }
    func testPrivacyManifestIncludesLocalFileMetadataReason() throws {
        let resource = try XCTUnwrap(Bundle.module.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: resource), format: nil) as? [String: Any])
        let entries = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        XCTAssertTrue(entries.contains { ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryFileTimestamp" && ($0["NSPrivacyAccessedAPITypeReasons"] as? [String]) == ["C617.1"] })
    }
    func testReopeningPreservesIdentityAndScopesTenant() throws {
        let id = try store().getOrCreate(tenant: "tenant-a")
        XCTAssertEqual(id, try store().getOrCreate(tenant: "tenant-a"))
        XCTAssertNotEqual(id, try store().getOrCreate(tenant: "tenant-b"))
        XCTAssertNotNil(id.range(of: "^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$", options: .regularExpression))
        XCTAssertEqual(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        let bytes = try Data(contentsOf: directory.appendingPathComponent("identity.sqlite"))
        XCTAssertNil(bytes.range(of: Data("tenant-a".utf8)))
    }
    func testConcurrentInstancesCommitOneIdentityAndDeliveryClaim() throws {
        let lock = NSLock(); var ids: [String] = [], claims = 0, failures = 0
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            do {
                let id = try store().getOrCreate(tenant: "concurrent")
                let claimed = try store().claimDelivery(tenant: "concurrent")
                lock.lock(); ids.append(id); if claimed { claims += 1 }; lock.unlock()
            } catch { lock.lock(); failures += 1; lock.unlock() }
        }
        XCTAssertEqual(failures, 0); XCTAssertEqual(ids.count, 8); XCTAssertEqual(Set(ids).count, 1); XCTAssertEqual(claims, 1)
        XCTAssertEqual(ids.first, try store().getOrCreate(tenant: "concurrent"))
    }
    func testCorruptionAndTruncationNeverGenerateAnotherIdentity() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("identity.sqlite"), original = Data("synthetic-corrupt-file".utf8)
        try original.write(to: file)
        XCTAssertThrowsError(try store().getOrCreate(tenant: "tenant-a"))
        XCTAssertEqual(try Data(contentsOf: file), original)
        try Data().write(to: file)
        XCTAssertThrowsError(try store().getOrCreate(tenant: "tenant-a"))
        XCTAssertEqual(try Data(contentsOf: file).count, 0)
    }
    func testDeliveryClaimDoesNotBlockMatchIdentityAfterReopening() throws {
        let id = try store().getOrCreate(tenant: "tenant-a")
        XCTAssertTrue(try store().claimDelivery(tenant: "tenant-a"))
        XCTAssertFalse(try store().claimDelivery(tenant: "tenant-a"))
        XCTAssertEqual(id, try store().getOrCreate(tenant: "tenant-a"))
    }
    func testBusyFileLockFailsWithoutCreatingAnotherIdentity() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = Darwin.open(directory.appendingPathComponent("identity.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        XCTAssertGreaterThanOrEqual(descriptor, 0); guard descriptor >= 0 else { return }
        defer { flock(descriptor, LOCK_UN); Darwin.close(descriptor) }
        XCTAssertEqual(flock(descriptor, LOCK_EX | LOCK_NB), 0)
        let complete = DispatchSemaphore(value: 0), privateStore = store()
        DispatchQueue.global().async {
            defer { complete.signal() }
            do { _ = try privateStore.getOrCreate(tenant: "tenant-a"); XCTFail("Busy lock must not create an identity") } catch {}
        }
        XCTAssertEqual(complete.wait(timeout: .now() + 2), .success)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("identity.sqlite").path))
    }
    func testWireConsentAndStableIdentityAreSeparateFromMetadata() throws {
        let bundle = MatchBundle(); bundle.setCustom(key: "installation_id", value: "untrusted")
        let first = try BridgeeSDK.buildRequest(metadata: bundle.snapshotMetadata(), tenant: "tenant-a", token: "synthetic-mobile-token", consent: true, store: store())
        let retry = try BridgeeSDK.buildRequest(metadata: [], tenant: "tenant-a", token: "rotated-mobile-token", consent: true, store: store())
        let a = try JSONDecoder().decode(APIRequest.self, from: first.httpBody!), b = try JSONDecoder().decode(APIRequest.self, from: retry.httpBody!)
        XCTAssertEqual(a.installationID, b.installationID); XCTAssertNotEqual(a.installationID, "untrusted"); XCTAssertEqual(a.consentGranted, true)
        XCTAssertEqual(first.value(forHTTPHeaderField: "x-tenant-token"), "synthetic-mobile-token")
        XCTAssertFalse(String(data: first.httpBody!, encoding: .utf8)!.contains("synthetic-mobile-token"))
        let legacy = try BridgeeSDK.buildRequest(metadata: [], tenant: "tenant-a", token: "synthetic", consent: nil, store: store())
        XCTAssertNil(try JSONDecoder().decode(APIRequest.self, from: legacy.httpBody!).consentGranted)
    }
    func testDeniedConsentDryRunAndNativeGoogleNeverStartNetworkOrIdentity() {
        let sdk = BridgeeSDK(identityStore: store(), sender: { _, _ in XCTFail("Network must not start") })
        let provider = MockAnalyticsProvider(); sdk.configure(provider: provider, tenantId: "tenant-a", tenantKey: "synthetic")
        sdk.firstOpen(with: MatchBundle(), consentGranted: false, preserveNativeGoogleAttribution: false) { data, error in XCTAssertNil(data); XCTAssertEqual(error, "attribution_consent_required") }
        sdk.firstOpen(with: MatchBundle(), consentGranted: true, preserveNativeGoogleAttribution: true) { data, error in XCTAssertEqual(data?.utm_source, ""); XCTAssertEqual(data?.match_state, "native_google_preserved"); XCTAssertNil(error) }
        sdk.configure(provider: provider, tenantId: "tenant-a", tenantKey: "synthetic", dryRun: true)
        sdk.firstOpen(with: MatchBundle()) { data, error in XCTAssertEqual(data?.utm_source, ""); XCTAssertEqual(data?.match_state, "dry_run"); XCTAssertNil(error) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path)); XCTAssertEqual(provider.eventLogCount, 0)
    }
    func testWriteFailureDoesNotStartNetworkOrExposeDetails() throws {
        try Data("private-path-fixture".utf8).write(to: directory)
        let sdk = BridgeeSDK(identityStore: store(), sender: { _, _ in XCTFail("Network must not start") })
        sdk.configure(provider: MockAnalyticsProvider(), tenantId: "tenant-a", tenantKey: "private-key")
        let done = expectation(description: "failed closed")
        sdk.firstOpen(with: MatchBundle(), consentGranted: true, preserveNativeGoogleAttribution: false) { data, error in
            XCTAssertNil(data); XCTAssertEqual(error, "installation_store_unavailable"); done.fulfill()
        }
        wait(for: [done], timeout: 3)
    }
    func testConfigurationInFlightRetainsOriginalProviderAndTenant() throws {
        let lock = NSLock(); var pending: ((Result<APIResponse, Error>) -> Void)?
        let started = expectation(description: "request prepared"), done = expectation(description: "original provider")
        let first = MockAnalyticsProvider(), next = MockAnalyticsProvider()
        let sdk = BridgeeSDK(identityStore: store(), sender: { request, completion in
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-tenant-token"), Data("tenant-a;first-key".utf8).base64EncodedString())
            lock.lock(); pending = completion; lock.unlock(); started.fulfill()
        })
        sdk.configure(provider: first, tenantId: "tenant-a", tenantKey: "first-key")
        sdk.firstOpen(with: MatchBundle(), consentGranted: true, preserveNativeGoogleAttribution: false) { data, error in XCTAssertNil(error); XCTAssertEqual(data?.utm_campaign, "first"); done.fulfill() }
        wait(for: [started], timeout: 3)
        sdk.configure(provider: next, tenantId: "tenant-b", tenantKey: "other-key", dryRun: true)
        lock.lock(); let callback = pending; lock.unlock(); callback?(.success(APIResponse(utm_source: "source", utm_medium: "cpc", utm_campaign: "first")))
        wait(for: [done], timeout: 3); XCTAssertEqual(first.eventLogCount, 2); XCTAssertEqual(next.eventLogCount, 0)
    }
    func testRepeatedMatchAfterSDKRecreationDoesNotRepeatCampaign() throws {
        var identities: [String] = []
        for attempt in 0..<2 {
            let provider = MockAnalyticsProvider(), done = expectation(description: "match \(attempt)")
            let sdk = BridgeeSDK(identityStore: store(), sender: { request, completion in
                let body = try! JSONDecoder().decode(APIRequest.self, from: request.httpBody!); identities.append(body.installationID!)
                completion(.success(APIResponse(utm_source: "source", utm_medium: "cpc", utm_campaign: "campaign")))
            })
            sdk.configure(provider: provider, tenantId: "tenant-a", tenantKey: "synthetic")
            sdk.firstOpen(with: MatchBundle(), consentGranted: true, preserveNativeGoogleAttribution: false) { data, error in XCTAssertNil(error); XCTAssertEqual(data?.utm_campaign, "campaign"); done.fulfill() }
            wait(for: [done], timeout: 3); XCTAssertEqual(provider.eventLogCount, attempt == 0 ? 2 : 0)
        }
        XCTAssertEqual(identities[0], identities[1])
    }
    func testEarlyNotFoundCanRetryWithSameIdentityAndDeliverLaterCapture() throws {
        var identities: [String] = []
        let provider = MockAnalyticsProvider()
        let sdk = BridgeeSDK(identityStore: store(), sender: { request, completion in
            identities.append(try! JSONDecoder().decode(APIRequest.self, from: request.httpBody!).installationID!)
            if identities.count == 1 { completion(.failure(APIError.notFound)) }
            else { completion(.success(APIResponse(utm_source: "source", utm_medium: "cpc", utm_campaign: "late-capture"))) }
        })
        sdk.configure(provider: provider, tenantId: "tenant-a", tenantKey: "synthetic")
        for attempt in 0..<2 {
            let done = expectation(description: "attempt \(attempt)")
            sdk.firstOpen(with: MatchBundle(), consentGranted: true, preserveNativeGoogleAttribution: false) { data, error in
                XCTAssertNil(error); XCTAssertEqual(data?.utm_campaign, attempt == 0 ? "" : "late-capture"); XCTAssertEqual(data?.match_state, attempt == 0 ? "unmatched" : "resolved"); done.fulfill()
            }
            wait(for: [done], timeout: 3); XCTAssertEqual(provider.eventLogCount, attempt == 0 ? 0 : 2)
        }
        XCTAssertEqual(identities[0], identities[1])
    }
}
