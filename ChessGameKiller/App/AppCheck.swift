import CryptoKit
import DeviceCheck
import Foundation

/// What every request to our servers says about this app: its platform and version, so a server
/// can ask an old version to update (HTTP 426, "update_required").
enum AppIdentity {
    static let platform = "ios"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String ?? "0"
    }

    /// Adds `X-App-Platform`, `X-App-Version` and `X-App-Build`.
    static func stamp(_ request: inout URLRequest) {
        request.setValue(platform, forHTTPHeaderField: "X-App-Platform")
        request.setValue(version, forHTTPHeaderField: "X-App-Version")
        request.setValue(build, forHTTPHeaderField: "X-App-Build")
    }
}

/// The App Store's signed proof that this player has Premium (StoreKit 2's signed transaction),
/// kept so requests to the coach and the scanner can carry it: the servers check Apple's
/// signature themselves instead of taking the app's word. `Premium` keeps it up to date.
enum PremiumProof {
    static let key = "premium.proof"

    static func current(_ defaults: UserDefaults = .standard) -> String? {
        guard let proof = defaults.string(forKey: key), !proof.isEmpty else { return nil }
        return proof
    }

    static func set(_ proof: String?, defaults: UserDefaults = .standard) {
        if let proof, !proof.isEmpty {
            defaults.set(proof, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Proves to the coach and the scanner that a request comes from this app on a real iPhone, with
/// Apple's App Attest (coach/PROTOCOL.md, "Who may ask").
///
/// Once per server the phone makes a key in the Secure Enclave and has Apple attest it; after
/// that every request is signed with it. Nothing here can stop a talk or a scan: when a step
/// fails (no connection, the Simulator, an iPad app on a Mac) the request simply goes without
/// proof, and the server decides. While the server only logs the check, that changes nothing
/// for the player.
actor AppCheck {
    static let shared = AppCheck()

    private let defaults: UserDefaults
    private let session: URLSession
    /// One handshake per server at a time; a second request waits for the first one's answer.
    private var attesting: [String: Task<String?, Never>] = [:]
    /// When a server's handshake last failed, so a phone that can't attest doesn't ask on every request.
    private var failedAt: [String: Date] = [:]

    static let keyPrefix = "appcheck.key."
    /// After a failed handshake the next one waits this long.
    static let retryAfter: TimeInterval = 600

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session
    }

    /// The headers that go with one request: the app's proof for it and, with Premium, the
    /// store's proof. `body` is what the request sends (the server checks the signature covers it).
    func headers(for url: URL, body: Data) async -> [String: String] {
        var headers: [String: String] = [:]
        if let proof = PremiumProof.current(defaults) { headers["X-App-Premium"] = proof }
        if let token = Self.debugToken(defaults) {
            headers["X-App-Debug"] = token
            return headers
        }
        guard DCAppAttestService.shared.isSupported, let server = Self.server(of: url) else { return headers }
        guard let keyID = await key(for: server) else { return headers }
        let clientData = Self.clientData(path: url.path, body: body)
        let hash = Data(SHA256.hash(data: Data(clientData.utf8)))
        do {
            let assertion = try await DCAppAttestService.shared.generateAssertion(keyID, clientDataHash: hash)
            headers["X-App-Key"] = keyID
            headers["X-App-Assertion"] = assertion.base64EncodedString()
        } catch let error as DCError where error.code == .invalidKey {
            // The key is gone (the app was restored to another phone, say): make a new one next time.
            forget(server)
        } catch {
            // Apple's service is busy or unreachable: this request goes without proof.
        }
        return headers
    }

    /// `request` with this app's proof for it added. `body` is given when it travels apart from
    /// the request (an upload); otherwise the request's own body is signed.
    func signed(_ request: URLRequest, body: Data? = nil) async -> URLRequest {
        guard let url = request.url else { return request }
        var signed = request
        for (name, value) in await headers(for: url, body: body ?? request.httpBody ?? Data()) {
            signed.setValue(value, forHTTPHeaderField: name)
        }
        return signed
    }

    /// Reads the server's verdict on the proof (`X-App-Check`). True when the server doesn't know
    /// this phone's key and refused the request: the key is forgotten, so one more try attests afresh.
    func shouldRetry(after response: HTTPURLResponse) -> Bool {
        guard let url = response.url, let server = Self.server(of: url) else { return false }
        guard response.value(forHTTPHeaderField: "X-App-Check") == "unknown" else { return false }
        guard defaults.string(forKey: Self.keyPrefix + server) != nil else { return false }
        forget(server)
        return response.statusCode == 401
    }

    // MARK: The key

    /// This phone's attested key for `server`, making and attesting one the first time.
    private func key(for server: String) async -> String? {
        if let saved = defaults.string(forKey: Self.keyPrefix + server), !saved.isEmpty { return saved }
        if let running = attesting[server] { return await running.value }
        if let failed = failedAt[server], Date.now.timeIntervalSince(failed) < Self.retryAfter { return nil }
        let session = self.session
        let task = Task<String?, Never> { await Self.attest(server: server, session: session) }
        attesting[server] = task
        let keyID = await task.value
        attesting[server] = nil
        if let keyID {
            defaults.set(keyID, forKey: Self.keyPrefix + server)
            failedAt[server] = nil
        } else {
            failedAt[server] = .now
        }
        return keyID
    }

    private func forget(_ server: String) {
        defaults.removeObject(forKey: Self.keyPrefix + server)
    }

    private struct Challenge: Decodable {
        let challenge: String
    }

    private struct Attestation: Encodable {
        let platform = "ios"
        let keyId: String
        let challenge: String
        let attestation: String
    }

    /// The handshake: a new key, the server's challenge, Apple's attestation of the key for that
    /// challenge, and the server's yes. Nil when any step fails.
    private static func attest(server: String, session: URLSession) async -> String? {
        guard let base = URL(string: server) else { return nil }
        do {
            var ask = URLRequest(url: base.appending(path: "app/challenge"))
            ask.httpMethod = "POST"
            ask.timeoutInterval = 15
            ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
            ask.httpBody = Data("{}".utf8)
            AppIdentity.stamp(&ask)
            let (asked, askedResponse) = try await session.data(for: ask)
            guard (askedResponse as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let challenge = try JSONDecoder().decode(Challenge.self, from: asked).challenge

            // Made only for a server that asks for it: one that isn't set up says no before this.
            let keyID = try await DCAppAttestService.shared.generateKey()
            let hash = Data(SHA256.hash(data: Data(challenge.utf8)))
            let attestation = try await DCAppAttestService.shared.attestKey(keyID, clientDataHash: hash)

            var send = URLRequest(url: base.appending(path: "app/attest"))
            send.httpMethod = "POST"
            send.timeoutInterval = 20
            send.setValue("application/json", forHTTPHeaderField: "Content-Type")
            send.httpBody = try JSONEncoder().encode(Attestation(keyId: keyID, challenge: challenge,
                                                                 attestation: attestation.base64EncodedString()))
            AppIdentity.stamp(&send)
            let (_, sentResponse) = try await session.data(for: send)
            guard (sentResponse as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return keyID
        } catch {
            return nil
        }
    }

    // MARK: Pieces (pure, so the tests can check them against the server's)

    /// "https://host" for a request's address: each server holds its own key for this phone.
    static func server(of url: URL) -> String? {
        guard let scheme = url.scheme, let host = url.host else { return nil }
        if let port = url.port { return "\(scheme)://\(host):\(port)" }
        return "\(scheme)://\(host)"
    }

    /// What an assertion signs for one request: the path, a line break, and the body's SHA-256 in
    /// lowercase hex. The server builds the same text (guard.js, `assertionData`).
    static func clientData(path: String, body: Data) -> String {
        let digest = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        return "\(path)\n\(digest)"
    }

    /// Debug builds only: the server's debug token, from the launch argument
    /// `-appCheckDebugToken <token>` or the environment variable `APP_CHECK_DEBUG_TOKEN` (set in the
    /// Xcode scheme, never in the repository). With it the Simulator, which has no App Attest, still
    /// passes a server that enforces the check. Release builds never read or send one.
    static func debugToken(_ defaults: UserDefaults = .standard) -> String? {
        #if DEBUG
        let fromEnvironment = ProcessInfo.processInfo.environment["APP_CHECK_DEBUG_TOKEN"]
        let token = (defaults.string(forKey: "appCheckDebugToken") ?? fromEnvironment ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
        #else
        return nil
        #endif
    }
}
