import XCTest
@testable import ChessGameKiller

/// The app's side of the servers' guard (coach/src/guard.js): the version every request carries,
/// what an App Attest assertion signs, Premium's proof, and the words for each refusal.
@MainActor
final class AppCheckTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "AppCheckTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testEveryRequestSaysWhichAppAndVersionItIs() throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "https://play.example.test/api/lobby")))
        AppIdentity.stamp(&request)
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Platform"), "ios")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Version"), AppIdentity.version)
        XCTAssertFalse(AppIdentity.version.isEmpty)
    }

    func testAnAssertionSignsThePathAndTheBodysHashAsTheServerExpects() {
        // SHA-256("abc"), the standard test vector; guard.js builds "{path}\n{hex}" the same way.
        XCTAssertEqual(AppCheck.clientData(path: "/talk", body: Data("abc".utf8)),
                       "/talk\nba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(AppCheck.clientData(path: "/read", body: Data()),
                       "/read\ne3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    func testEachServerHasItsOwnKey() throws {
        XCTAssertEqual(AppCheck.server(of: try XCTUnwrap(URL(string: "https://coach.example.test/talk"))), "https://coach.example.test")
        XCTAssertEqual(AppCheck.server(of: try XCTUnwrap(URL(string: "http://localhost:8787/read"))), "http://localhost:8787")
        XCTAssertNotEqual(AppCheck.server(of: TalkAPI.live.baseURL), ScannerConfig.endpoint.flatMap(AppCheck.server(of:)))
    }

    func testPremiumsProofIsKeptAndDropped() {
        XCTAssertNil(PremiumProof.current(defaults))
        PremiumProof.set("header.payload.signature", defaults: defaults)
        XCTAssertEqual(PremiumProof.current(defaults), "header.payload.signature")
        PremiumProof.set(nil, defaults: defaults)
        XCTAssertNil(PremiumProof.current(defaults))
        PremiumProof.set("", defaults: defaults)
        XCTAssertNil(PremiumProof.current(defaults))
    }

    func testARequestCarriesPremiumsProofAndTheDebugTokenOnlyWhenThereIsOne() async throws {
        let check = AppCheck(defaults: defaults)
        let url = try XCTUnwrap(URL(string: "https://coach.example.test/talk"))
        // The Simulator has no App Attest: with nothing kept, a request goes as it is.
        let bare = await check.headers(for: url, body: Data("{}".utf8))
        XCTAssertNil(bare["X-App-Premium"])
        XCTAssertNil(bare["X-App-Debug"])

        PremiumProof.set("header.payload.signature", defaults: defaults)
        defaults.set("debug-token-for-tests-1234", forKey: "appCheckDebugToken")
        let full = await check.headers(for: url, body: Data("{}".utf8))
        XCTAssertEqual(full["X-App-Premium"], "header.payload.signature")
        XCTAssertEqual(full["X-App-Debug"], "debug-token-for-tests-1234")
        XCTAssertNil(full["X-App-Assertion"], "a debug build with the token doesn't also sign")
    }

    func testTheServersRefusalsBecomePlainWords() {
        let json: (String) -> Data = { Data($0.utf8) }
        XCTAssertEqual(TalkAPI.failure(status: 426, body: json(#"{"error":"update_required","message":"Please update","min":"1.2"}"#)),
                       .server("update_required"))
        XCTAssertEqual(TalkAPI.failure(status: 401, body: json(#"{"error":"app_check_failed","check":"none"}"#)), .server("app_check_failed"))
        // The hosting's own ceiling answers without our JSON: its day's limit, or "slow down".
        XCTAssertEqual(TalkAPI.failure(status: 429, body: json("error code: 1027")), .server("daily_limit"))
        XCTAssertEqual(TalkAPI.failure(status: 429, body: json("error code: 1015")), .server("rate_limited"))
        XCTAssertEqual(TalkAPI.failure(status: 502, body: Data()), .server("http_502"))

        XCTAssertTrue(TalkSession.problem(forCode: "update_required").contains("update Beauty of Chess"))
        XCTAssertTrue(TalkSession.problem(forCode: "device_limit").contains("tomorrow"))
        XCTAssertTrue(TalkSession.problem(forCode: "network_limit").contains("tomorrow"))
        XCTAssertTrue(TalkSession.problem(forCode: "free_limit").contains("Premium"))
        XCTAssertTrue(TalkSession.problem(forCode: "app_check_failed").contains("update"))
        XCTAssertFalse(TalkSession.problem(forCode: "free_limit").contains("Pro "))

        XCTAssertTrue(DeepReviewPlayer.problem(for: TalkFailure.server("update_required")).contains("update Beauty of Chess"))
        XCTAssertTrue(DeepReviewPlayer.problem(for: TalkFailure.server("premium_required")).contains("Premium"))
        XCTAssertTrue(DeepReviewPlayer.problem(for: TalkFailure.server("device_limit")).contains("tomorrow"))
    }

    func testTheGameServerCanAskForAnUpdateAndSaysWhenItIsFull() {
        let update = ChallengeError.server(status: 426, code: "update_required", message: "Please update Beauty of Chess.", game: nil)
        XCTAssertTrue(update.message.contains("update Beauty of Chess"))
        XCTAssertFalse(update.isRetryable)
        // The hosting's own refusal has no code of ours.
        let full = ChallengeError.server(status: 429, code: "http_429", message: nil, game: nil)
        XCTAssertTrue(full.message.contains("busy"))
    }
}
