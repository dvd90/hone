import XCTest
@testable import PromptForge

/// The update check against a stubbed GitHub API, with a scratch UserDefaults suite.
@MainActor
final class UpdateTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var requests = 0

    override func setUp() async throws {
        suiteName = "PF-updates-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        requests = 0
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        StubProtocol.handler = nil
    }

    private func github(status: Int = 200, body: String = #"{"tag_name":"v1.3.0","name":"Hone 1.3.0"}"#) -> URLSession {
        StubProtocol.handler = { [unowned self] request in
            requests += 1
            XCTAssertEqual(request.url, Updates.latestAPI)
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    private func makeState() -> AppState {
        AppState(defaults: defaults, historyURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("PF-history-\(UUID().uuidString).json")) { _ in throw ForgeError.config("unused") }
    }

    func testVersionsCompareNumerically() {
        XCTAssertTrue(Updates.isNewer("1.2.0", than: "1.1.0"))
        XCTAssertTrue(Updates.isNewer("v1.10.0", than: "1.9.9"))
        XCTAssertTrue(Updates.isNewer("2", than: "1.9"))
        XCTAssertFalse(Updates.isNewer("1.2", than: "1.2.0"))
        XCTAssertFalse(Updates.isNewer("1.1.0", than: "1.2.0"))
        XCTAssertEqual(Updates.parts("v1.x.3"), [1, 0, 3])
        XCTAssertFalse(Updates.currentVersion.isEmpty)
    }

    func testChecksAtMostOnceADay() {
        let now = Date()
        XCTAssertTrue(Updates.isDue(lastCheck: nil, now: now))
        XCTAssertFalse(Updates.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(Updates.isDue(lastCheck: now.addingTimeInterval(-25 * 3600), now: now))
    }

    func testReadsTheLatestTag() async throws {
        let latest = try await Updates.latestVersion(session: github())
        XCTAssertEqual(latest, "1.3.0")
    }

    func testFailsOnAnErrorOrUnreadableReply() async {
        for session in [github(status: 403, body: #"{"message":"rate limited"}"#), github(body: "not json")] {
            do {
                _ = try await Updates.latestVersion(session: session)
                XCTFail("expected an error")
            } catch {
                XCTAssertEqual(error.localizedDescription, "GitHub didn't return the latest release. Try again later.")
            }
        }
    }

    func testFlagsANewerReleaseThenWaitsADay() async throws {
        let state = makeState()
        XCTAssertTrue(state.checkForUpdates)   // on by default
        let session = github()
        let now = Date()

        let latest = try await state.checkForUpdate(current: "1.2.0", session: session, now: now)
        XCTAssertEqual(latest, "1.3.0")
        XCTAssertEqual(state.availableUpdate, "1.3.0")

        // An hour later: no request.
        let again = try await state.checkForUpdate(current: "1.2.0", session: session, now: now.addingTimeInterval(3600))
        XCTAssertNil(again)
        XCTAssertEqual(requests, 1)

        // Check for Updates… asks anyway; on the latest version nothing is flagged.
        _ = try await state.checkForUpdate(force: true, current: "1.3.0", session: session, now: now.addingTimeInterval(3600))
        XCTAssertNil(state.availableUpdate)
        XCTAssertEqual(requests, 2)
    }

    func testTurnedOffMeansNoRequest() async throws {
        let state = makeState()
        state.checkForUpdates = false
        XCTAssertEqual(defaults.object(forKey: "checkForUpdates") as? Bool, false)
        let latest = try await state.checkForUpdate(current: "1.2.0", session: github())
        XCTAssertNil(latest)
        XCTAssertEqual(requests, 0)
        XCTAssertFalse(makeState().checkForUpdates)   // the choice persists
    }
}
