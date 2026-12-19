import Foundation
import SwiftUI
import Security
import CryptoKit

enum APIError: LocalizedError {
    case message(String)
    case unreachable(String)      // the PC could not be reached at all (off, other Wi-Fi, no signal)

    var errorDescription: String? {
        switch self {
        case .message(let m):
            return m
        case .unreachable(let m):
            return m
        }
    }
}

/// A scrambled copy of the user name and password, kept in the Keychain, so the person can sign in with no PC and no Wi-Fi.
enum OfflineCredential {
    private static let service = "com.cinevault.app.offline"

    struct Stored: Codable {
        let user: String
        let salt: String
        let hash: String
    }

    private static func scramble(_ password: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + password).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func query() -> [String: Any] {
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: "cinevault"]
    }

    static func save(user: String, password: String) {
        let salt = UUID().uuidString
        let stored = Stored(user: user, salt: salt, hash: scramble(password, salt: salt))
        guard let data = try? JSONEncoder().encode(stored) else { return }
        SecItemDelete(query() as CFDictionary)
        var q = query()
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }

    static func load() -> Stored? {
        var q = query()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data {
            return try? JSONDecoder().decode(Stored.self, from: d)
        }
        return nil
    }

    static func matches(user: String, password: String) -> Bool {
        guard let s = load() else { return false }
        return s.user.lowercased() == user.trimmingCharacters(in: .whitespaces).lowercased()
            && s.hash == scramble(password, salt: s.salt)
    }
}


/// The password is kept in the iPhone Keychain so the app can sign in again by itself.
enum KeychainPassword {
    private static let service = "com.cinevault.app.password"

    private static func query() -> [String: Any] {
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: "cinevault"]
    }

    static func save(_ value: String) {
        SecItemDelete(query() as CFDictionary)
        if value.isEmpty { return }
        var q = query()
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }

    static func load() -> String {
        var q = query()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
           let d = out as? Data, let t = String(data: d, encoding: .utf8) {
            return t
        }
        return ""
    }
}

/// Who is signed in and which PC the app talks to.
@MainActor
final class Session: ObservableObject {
    @Published var baseURL: String
    @Published var token: String
    @Published var name: String
    @Published var username: String
    @Published var isAdmin: Bool
    @Published var offlineChosen = false      // the person chose "Sign in offline": do not wait for the PC
    @Published var sessionExpired = false     // the PC no longer accepts the saved sign-in and the saved password did not work

    init() {
        baseURL = UserDefaults.standard.string(forKey: "cv.base") ?? ""
        token = UserDefaults.standard.string(forKey: "cv.token") ?? ""
        name = UserDefaults.standard.string(forKey: "cv.name") ?? ""
        username = UserDefaults.standard.string(forKey: "cv.user") ?? ""
        isAdmin = UserDefaults.standard.bool(forKey: "cv.admin")
    }

    var signedIn: Bool {
        return !token.isEmpty && !baseURL.isEmpty
    }

    /// "192.168.1.20" -> "http://192.168.1.20:8750"
    static func normalize(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") {
            t.removeLast()
        }
        if t.isEmpty { return "" }
        if !t.contains("://") {
            t = "http://" + t
            let host = String(t.dropFirst(7))
            if !host.contains(":") {
                t += ":8750"
            }
        }
        return t
    }

    /// Only when the person presses "Sign out". The app never signs out by itself.
    func signOut() {
        token = ""
        sessionExpired = false
        offlineChosen = false
        UserDefaults.standard.set("", forKey: "cv.token")
        KeychainPassword.save("")
    }

    /// The PC refused the saved sign-in (for example after a very long time): sign in again with the saved password.
    private func relogin() async -> Bool {
        let pw = KeychainPassword.load()
        if pw.isEmpty || username.isEmpty || baseURL.isEmpty { return false }
        do {
            let r: LoginResponse = try await request("/api/login", method: "POST",
                                                     body: ["username": username, "password": pw], expireOn401: false)
            accept(token: r.token, name: r.name, username: r.username, admin: r.admin)
            sessionExpired = false
            return true
        } catch {
            return false
        }
    }

    private func accept(token t: String, name n: String, username u: String, admin a: Bool) {
        offlineChosen = false
        token = t
        name = n
        username = u
        isAdmin = a
        UserDefaults.standard.set(baseURL, forKey: "cv.base")
        UserDefaults.standard.set(t, forKey: "cv.token")
        UserDefaults.standard.set(n, forKey: "cv.name")
        UserDefaults.standard.set(u, forKey: "cv.user")
        UserDefaults.standard.set(a, forKey: "cv.admin")
        UserDefaults.standard.set(t, forKey: "cv.lasttoken")
    }

    /// No PC reachable: let the person in when the user name and password are the ones this iPhone already knows.
    private func offlineLogin(user: String, password: String) -> Bool {
        guard OfflineCredential.matches(user: user, password: password),
              let stored = OfflineCredential.load() else { return false }
        let d = UserDefaults.standard
        let last = d.string(forKey: "cv.lasttoken") ?? ""
        token = last.isEmpty ? "offline" : last
        username = stored.user
        name = d.string(forKey: "cv.name") ?? ""
        isAdmin = d.bool(forKey: "cv.admin")
        d.set(baseURL, forKey: "cv.base")
        d.set(token, forKey: "cv.token")
        d.set(stored.user, forKey: "cv.user")
        KeychainPassword.save(password)       // so the app can sign in on the PC by itself when it is reachable again
        sessionExpired = false
        return true
    }

    func login(address: String, username u: String, password: String) async throws {
        let base = Session.normalize(address)
        if base.isEmpty { throw APIError.message("Type the address shown in Vyrel Movie Store on your PC (the iPhone button).") }
        baseURL = base
        token = ""
        do {
            let r: LoginResponse = try await request("/api/login", method: "POST",
                                                     body: ["username": u, "password": password], expireOn401: false)
            accept(token: r.token, name: r.name, username: r.username, admin: r.admin)
            KeychainPassword.save(password)
            OfflineCredential.save(user: r.username, password: password)
            sessionExpired = false
        } catch APIError.unreachable(let text) {
            if offlineLogin(user: u, password: password) { return }
            throw APIError.message(text + " To sign in without the PC, sign in once on this iPhone with the PC on, then use the same user name and password.")
        }
    }

    /// "Sign in offline": no address and no network needed. Only for a user name and password this iPhone already knows.
    func signInOffline(user: String, password: String) throws {
        if OfflineCredential.load() == nil {
            throw APIError.message("This iPhone does not know any sign-in yet. Sign in once with the PC address (PC on), then offline sign-in will work.")
        }
        if baseURL.isEmpty { baseURL = UserDefaults.standard.string(forKey: "cv.base") ?? "" }
        if baseURL.isEmpty {
            throw APIError.message("Sign in once with the PC address first.")
        }
        if !offlineLogin(user: user, password: password) {
            throw APIError.message("Wrong user name or password.")
        }
        offlineChosen = true
    }

    func register(address: String, name n: String, username u: String, password: String, phone: String) async throws {
        let base = Session.normalize(address)
        if base.isEmpty { throw APIError.message("Type the address shown in Vyrel Movie Store on your PC (the iPhone button).") }
        baseURL = base
        token = ""
        let r: LoginResponse = try await request("/api/register", method: "POST",
                                                 body: ["name": n, "username": u, "password": password, "phone": phone], expireOn401: false)
        accept(token: r.token, name: r.name, username: r.username, admin: r.admin)
        KeychainPassword.save(password)
        OfflineCredential.save(user: r.username, password: password)
        sessionExpired = false
    }

    // MARK: requests

    func send(_ path: String, method: String, body: [String: Any]?, expireOn401: Bool, retried: Bool = false) async throws -> Data {
        guard let url = URL(string: baseURL + path) else {
            throw APIError.message("The PC address is not valid.")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        req.httpMethod = method
        if !token.isEmpty {
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let received: (Data, URLResponse)
        do {
            received = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.unreachable("Cannot reach the PC. Check that Vyrel Movie Store is open on the PC, that the phone is on the same Wi-Fi, and that the address is right.")
        }
        guard let http = received.1 as? HTTPURLResponse else {
            throw APIError.message("No answer from the PC.")
        }
        if http.statusCode >= 200 && http.statusCode < 300 {
            return received.0
        }
        var msg = "The PC answered with error \(http.statusCode)."
        if let obj = try? JSONSerialization.jsonObject(with: received.0) as? [String: Any],
           let m = obj["error"] as? String {
            msg = m
        }
        if http.statusCode == 401 && expireOn401 && !token.isEmpty {
            if !retried, await relogin() {
                return try await send(path, method: method, body: body, expireOn401: expireOn401, retried: true)
            }
            sessionExpired = true      // stay signed in: saved movies keep playing; Account offers "Sign in again"
        }
        throw APIError.message(msg)
    }

    func request<T: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil, expireOn401: Bool = true) async throws -> T {
        let data = try await send(path, method: method, body: body, expireOn401: expireOn401)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.message("The PC answered in a way the app does not understand. Update Vyrel Movie Store on the PC to the newest version.")
        }
    }

    func get<T: Decodable>(_ path: String) async throws -> T {
        return try await request(path)
    }

    func post<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        return try await request(path, method: "POST", body: body)
    }

    /// A request whose answer does not matter (progress, My List, view counter).
    func postQuiet(_ path: String, _ body: [String: Any]) {
        Task {
            _ = try? await self.send(path, method: "POST", body: body, expireOn401: false)
        }
    }

    // MARK: addresses of pictures and videos

    func imageURL(id: Int, wide: Bool) -> URL? {
        let kind = wide ? "wide" : "poster"
        return URL(string: baseURL + "/api/img/" + String(id) + "/" + kind + "?t=" + token)
    }

    func streamURL(id: Int, preview: Bool = false) -> URL? {
        return URL(string: baseURL + "/api/stream/" + String(id) + "?t=" + token + (preview ? "&preview=1" : ""))
    }
}
