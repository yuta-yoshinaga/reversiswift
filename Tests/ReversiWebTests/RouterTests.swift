import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdTesting
import NIOCore
import ReversiDomain
import Testing

@testable import ReversiWeb

private let root = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private struct RouterPicker: Picker {
    func pick(_ count: Int) -> Int { count > 0 ? 0 : 0 }
}

private func makeTestRouter() throws -> Router<BasicRequestContext> {
    try makeRouter(publicDirectory: root.appending(path: "public").path, picker: RouterPicker())
}

private func request(
    _ client: any TestClientProtocol,
    _ uri: String,
    method: HTTPRequest.Method = .get,
    headers: HTTPFields = [:],
    body: String? = nil
) async throws -> TestResponse {
    try await client.execute(
        uri: uri, method: method, headers: headers, body: body.map { ByteBuffer(string: $0) })
}

private func post(
    _ client: any TestClientProtocol,
    _ form: String,
    cookies: [String: String] = [:],
    extra: HTTPFields = [:]
) async throws -> TestResponse {
    var headers = extra
    headers[.contentType] = "application/x-www-form-urlencoded"
    if !cookies.isEmpty {
        headers[.cookie] = cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }
    return try await request(
        client, "/FrontController", method: .post, headers: headers, body: form)
}

private func cookieValues(_ response: TestResponse) -> [String: String] {
    var result: [String: String] = [:]
    for line in response.headers[values: .setCookie] {
        guard let pair = line.split(separator: ";", maxSplits: 1).first,
            let equals = pair.firstIndex(of: "=")
        else { continue }
        let name = String(pair[..<equals])
        if line.contains("; Max-Age=0") {
            result[name] = nil
        } else {
            result[name] = String(pair[pair.index(after: equals)...])
        }
    }
    return result
}

private func gameMoves(_ body: String) -> String {
    guard let data = body.data(using: .utf8),
        let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let callbacks = value["Callbacks"] as? [String: Any],
        let functions = callbacks["Funcs"] as? [[String: Any]],
        let event = functions.first(where: { $0["Function"] as? String == "Moves" })
    else { return "" }
    return event["Param1"] as? String ?? ""
}

private func startGame(_ client: any TestClientProtocol, size: Int = 8) async throws -> TestResponse
{
    try await post(
        client,
        "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A\(size)%7D")
}

@Test func crossSiteRequestsAreRefused() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        let cases: [(String, HTTPFields, HTTPResponse.Status, Bool)] = [
            ("same-origin", [HTTPField.Name("Sec-Fetch-Site")!: "same-origin"], .ok, true),
            ("same-origin origin", [.origin: "http://localhost"], .ok, true),
            ("no browser headers", [:], .ok, true),
            ("cross-site", [HTTPField.Name("Sec-Fetch-Site")!: "cross-site"], .forbidden, false),
            ("foreign origin", [.origin: "https://other.example"], .forbidden, false),
        ]
        for (name, headers, status, cookies) in cases {
            // The test client always names the host "localhost".
            let response = try await post(client, "func=reset", extra: headers)
            #expect(response.status == status, "\(name)")
            #expect(!response.headers[values: .setCookie].isEmpty == cookies, "\(name)")
        }
        let link = try await request(
            client, "/FrontController?func=reset",
            headers: [HTTPField.Name("Sec-Fetch-Site")!: "cross-site"])
        #expect(link.status == .notFound)
    }
}

@Test func everyReplyHasTheSecurityHeaders() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        for path in ["/", "/js/func.js", "/version", "/missing"] {
            let response = try await request(client, path)
            #expect(response.headers[.xContentTypeOptions] == "nosniff", "\(path)")
            #expect(
                response.headers[HTTPField.Name("Referrer-Policy")!] == "same-origin", "\(path)")
        }
        let denied = try await post(
            client, "func=reset", extra: [HTTPField.Name("Sec-Fetch-Site")!: "cross-site"])
        #expect(denied.headers[.xContentTypeOptions] == "nosniff")
        #expect(denied.headers[HTTPField.Name("Referrer-Policy")!] == "same-origin")
    }
}

@Test func thePageAndTheVersionAreServed() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        let home = try await request(client, "/")
        #expect(home.status == .ok)
        #expect(home.headers[values: .setCookie].isEmpty)
        #expect(String(buffer: home.body ?? ByteBuffer()).contains("func.js"))
        let version = try await request(client, "/version")
        #expect(version.status == .ok)
        #expect(version.headers[.cacheControl] == "no-store")
        #expect(String(buffer: version.body ?? ByteBuffer()).hasSuffix("\n"))
        let versionHead = try await request(client, "/version", method: .head)
        #expect(versionHead.status == .ok)
        #expect(versionHead.body.readableBytes == 0)
        for (path, expected) in [
            ("/js/func.js", "javascript"), ("/css/style.css", "text/css"), ("/", "text/html"),
        ] {
            let response = try await request(client, path)
            #expect((response.headers[.contentType] ?? "").contains(expected), "\(path)")
        }
        for path in ["/../Cargo.toml", "/%2e%2e/Cargo.toml"] {
            #expect(try await request(client, path).status == .notFound)
        }
    }
}

@Test func staticFilesAreRevalidated() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        for path in ["/", "/js/func.js", "/css/style.css"] {
            let first = try await request(client, path)
            #expect(first.status == .ok, "\(path)")
            #expect(first.headers[.cacheControl] == "no-cache")
            let etag = try #require(first.headers[.eTag])
            #expect(!etag.isEmpty)
            for tag in [etag, "W/\(etag)", "\"other\", \(etag)"] {
                let cached = try await request(client, path, headers: [.ifNoneMatch: tag])
                #expect(cached.status == .notModified, "\(path) \(tag)")
                #expect(cached.body.readableBytes == 0)
            }
            let changed = try await request(client, path, headers: [.ifNoneMatch: "\"different\""])
            #expect(changed.status == .ok)
            let head = try await request(client, path, method: .head)
            #expect(head.status == .ok)
            #expect(head.body.readableBytes == 0)
            #expect(
                head.headers[.contentLength] == String((first.body ?? ByteBuffer()).readableBytes),
                "\(path)")
        }
    }
}

@Test func aGameContinuesWithoutItsSession() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        var cookies = cookieValues(try await startGame(client))
        let played = try await post(client, "func=reversiPlay&y=2&x=4", cookies: cookies)
        #expect(played.status == .ok)
        cookies.merge(cookieValues(played)) { _, new in new }
        let before = gameMoves(
            String(
                buffer: try #require(try await post(client, "func=redraw", cookies: cookies).body)))
        cookies["cookie-name"] = "unknown-session"
        let resumed = try await post(client, "func=redraw", cookies: cookies)
        #expect(resumed.status == .ok)
        #expect(gameMoves(String(buffer: resumed.body ?? ByteBuffer())) == before)
        #expect(cookieValues(resumed)["cookie-name"] != "unknown-session")
    }
}

@Test func aLostGameIsReported() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        var cookies = ["cookie-name": "unknown-session"]
        for command in ["reset", "redraw", "undo", "reversiPlay"] {
            let response = try await post(client, "func=\(command)", cookies: cookies)
            #expect(response.status == .conflict, "\(command)")
            #expect(
                String(buffer: response.body ?? ByteBuffer())
                    == #"{"Auth":"","Callbacks":{"Funcs":[]}}"#)
            #expect(response.headers[values: .setCookie].isEmpty)
        }
        for command in ["setSetting", "resume"] {
            #expect(
                try await post(client, "func=\(command)&para=null", cookies: cookies).status == .ok)
        }
    }
}

@Test func aDamagedGameCookieIsALostGame() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        let malformed = [
            "", "1.1.2.1.1.1.1.8.1.", String(repeating: "x", count: 2000),
            "2.1.2.1.1.1.1.5.1.", "2.1.2.1.1.1.1.21.1.", "2.1.9.1.1.1.1.8.1.",
            "2.-1.2.1.1.1.1.8.1.", "2.1.2.1.1.1.1.8.0.1", "2.1.2.1.1.1.1.8.0.99",
            "2.1.2.1.1.1.1.8.0.9999", "2.1.2.1.1.1.1.8.0.0000000000000000",
            "2.1.2.1.1.1.1.8.0.0é!", "2.0.2.2.1.1.1.8.0.", "2.1.2.1.1.1.1.8.0.0A",
            "2.0.1.2.1.1.1.8.0.", "2.1.1.1.1.1.1.16.0.7A",
        ]
        for value in malformed {
            let response = try await post(
                client, "func=redraw",
                cookies: ["cookie-name": "unknown-session", "reversi-game": value])
            #expect(response.status == .conflict, "cookie \(value)")
        }
        var cookies = cookieValues(try await startGame(client, size: 16))
        var alphabeticCookie: String?
        for _ in 0..<256 {
            for square in 0..<(16 * 16) {
                let response = try await post(
                    client, "func=reversiPlay&y=\(square / 16)&x=\(square % 16)", cookies: cookies)
                #expect(response.status == .ok)
                let body = String(buffer: response.body ?? ByteBuffer())
                if !body.contains("そのマスには置けません。") {
                    cookies.merge(cookieValues(response)) { _, new in new }
                    if cookies["reversi-game"]?.split(separator: ".").last?.contains(where: {
                        $0.isLetter
                    }) == true {
                        alphabeticCookie = cookies["reversi-game"]
                        break
                    }
                    if body.contains("ゲーム終了") { break }
                }
            }
            if alphabeticCookie != nil || cookies["reversi-game"] == "" { break }
        }
        let cookie = try #require(alphabeticCookie)
        let expectedMovesResponse = try await post(client, "func=redraw", cookies: cookies)
        let expectedMoves = gameMoves(String(buffer: expectedMovesResponse.body ?? ByteBuffer()))
        #expect(expectedMoves.contains(where: { $0.isLetter }))
        cookies["cookie-name"] = "unknown-session"
        cookies["reversi-game"] = cookie
        let resumed = try await post(client, "func=redraw", cookies: cookies)
        #expect(resumed.status == .ok)
        #expect(gameMoves(String(buffer: resumed.body ?? ByteBuffer())) == expectedMoves)
        let pieces = cookie.split(separator: ".")
        let upper =
            pieces.dropLast().joined(separator: ".") + "." + (pieces.last?.uppercased() ?? "")
        cookies["reversi-game"] = upper
        cookies["cookie-name"] = "unknown-session"
        #expect(try await post(client, "func=redraw", cookies: cookies).status == .conflict)
    }
}

@Test func invalidSettingsChangeNothing() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        var cookies = cookieValues(
            try await post(client, "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A8%7D"))
        _ = try await post(client, "func=reversiPlay&y=2&x=4", cookies: cookies)
        let before = try await post(client, "func=redraw", cookies: cookies)
        let baseline = gameMoves(String(buffer: before.body ?? ByteBuffer()))
        #expect(!baseline.isEmpty)
        let bad = try await post(
            client, "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A21%7D",
            cookies: cookies)
        #expect(bad.status == .badRequest)
        let after = try await post(client, "func=redraw", cookies: cookies)
        #expect(
            String(buffer: after.body ?? ByteBuffer())
                == String(buffer: before.body ?? ByteBuffer()))
        #expect(gameMoves(String(buffer: after.body ?? ByteBuffer())) == baseline)
    }
}

@Test func theGameCookieEndsWithTheGame() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        var cookies = cookieValues(try await startGame(client, size: 6))
        var ended = false
        var lastMoves = ""
        for _ in 0..<100 where !ended {
            var progressed = false
            for square in 0..<(6 * 6) {
                let response = try await post(
                    client, "func=reversiPlay&y=\(square / 6)&x=\(square % 6)", cookies: cookies)
                let body = String(buffer: response.body ?? ByteBuffer())
                if body.contains("そのマスには置けません。") { continue }
                progressed = true
                cookies.merge(cookieValues(response)) { _, new in new }
                if body.contains("ゲーム終了") {
                    ended = true
                    lastMoves = gameMoves(body)
                    break
                }
            }
            if !progressed { break }
        }
        #expect(ended, "the 6-square game did not end")
        let undo = try await post(client, "func=undo", cookies: cookies)
        #expect(undo.status == .ok)
        #expect(gameMoves(String(buffer: undo.body ?? ByteBuffer())) == lastMoves)
    }
}

@Test func cookiesAreSecureOverHttps() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        for (proto, secure) in [("https", true), ("http", false), ("", false)] {
            let response = try await post(
                client, "func=reset", extra: [HTTPField.Name("X-Forwarded-Proto")!: proto])
            let cookies = response.headers[values: .setCookie]
            #expect(cookies.count == 2)
            for cookie in cookies {
                #expect(cookie.contains("; Secure") == secure)
                #expect(cookie.contains("; HttpOnly"))
                #expect(cookie.contains("; SameSite=Lax"))
            }
        }
    }
}

@Test func requestsOfOneSessionRunOneAfterAnother() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        let initial = try await startGame(client)
        let cookieHeader = initial.headers[values: .setCookie].compactMap {
            $0.split(separator: ";").first
        }.joined(separator: "; ")
        let headers: HTTPFields = [
            .contentType: "application/x-www-form-urlencoded", .cookie: cookieHeader,
        ]
        let responses = try await withThrowingTaskGroup(of: TestResponse.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try await request(
                        client, "/FrontController", method: .post, headers: headers,
                        body: "func=reversiPlay&y=2&x=4")
                }
            }
            var result: [TestResponse] = []
            for try await response in group { result.append(response) }
            return result
        }
        var accepted = 0
        for response in responses {
            #expect(response.status == .ok)
            if !String(buffer: response.body ?? ByteBuffer()).contains("そのマスには置けません。") {
                accepted += 1
            }
        }
        #expect(accepted == 1)
        let cookies = cookieValues(initial)
        let finalState = try await post(client, "func=redraw", cookies: cookies)
        #expect(
            gameMoves(String(buffer: finalState.body ?? ByteBuffer())).split(
                whereSeparator: \.isWhitespace
            ).count == accepted)
    }
}

@Test func japaneseCookieValuesPreserveTheSession() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        var cookies = cookieValues(try await startGame(client))
        _ = try await post(client, "func=reversiPlay&y=2&x=4", cookies: cookies)
        let before = gameMoves(
            String(
                buffer: try #require(try await post(client, "func=redraw", cookies: cookies).body)))
        let session = try #require(cookies["cookie-name"])
        cookies["reversi-game"] = nil
        cookies["other-cookie"] = "日本語"
        let resumed = try await post(client, "func=redraw", cookies: cookies)
        #expect(resumed.status == .ok)
        #expect(gameMoves(String(buffer: resumed.body ?? ByteBuffer())) == before)
        #expect(cookieValues(resumed)["cookie-name"] == session)
    }
}

@Test func firstDuplicateCookieNameIsUsed() async throws {
    let router = try makeTestRouter()
    try await Application(router: router).test(.router) { client in
        let initial = try await startGame(client)
        let session = try #require(cookieValues(initial)["cookie-name"])
        let response = try await post(
            client, "func=redraw",
            extra: [
                .cookie: "cookie-name=\(session); cookie-name=unknown"
            ])
        #expect(response.status == .ok)
    }
}

@Test func crossOriginDecisionMatchesBrowserHeaderTable() {
    let cases: [(fetch: String?, origin: String?, host: String?, allowed: Bool)] = [
        ("same-origin", nil, nil, true),
        ("none", nil, nil, true),
        ("same-site", nil, nil, false),
        ("cross-site", "https://evil.test", "local.test", false),
        (nil, nil, nil, true),
        (nil, "https://local.test:8443/path", "local.test:8443", true),
        (nil, "https://local.test", "local.test:8443", false),
    ]
    for (fetch, origin, host, allowed) in cases {
        var headers: HTTPFields = [:]
        headers[HTTPField.Name("Sec-Fetch-Site")!] = fetch
        headers[.origin] = origin
        #expect(
            sameSite(headers, authority: host) == allowed,
            "\(fetch ?? "-") \(origin ?? "-") \(host ?? "-")")
    }
}

@Test(.timeLimit(.minutes(1)))
func requestsThatWaitForOneGameDoNotStopTheOthers() async throws {
    let sessions = Sessions()
    let game = SharedGame(Game(picker: RouterPicker()))
    let id = sessions.insert(game, now: .now)
    let router = try makeRouter(
        publicDirectory: root.appending(path: "public").path, picker: RouterPicker(),
        sessions: sessions)
    try await Application(router: router).test(.router) { client in
        await game.turn.lock()
        // More than the threads of any pool. They wait until the game is free.
        let waiting = (0..<600).map { _ in
            Task { try await post(client, "func=redraw", cookies: ["cookie-name": id]).status }
        }
        // If the others took the threads, this would never answer.
        let other = try await post(client, "func=reset")
        #expect(other.status == .ok)
        game.turn.unlock()
        for request in waiting {
            #expect(try await request.value == .ok)
        }
    }
}
