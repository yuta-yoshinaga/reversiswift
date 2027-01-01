// Compares the replies with those of reversigo, byte for byte.
//
// `Tests/Golden/generate.sh` recorded `cpu_games.jsonl` from reversigo, with `Sequence` in
// place of its random numbers. The two `.golden` files are copies from reversigo.
//
// Do not change an expected result to match the implementation.

import Crypto
import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdTesting
import ReversiDomain
import ReversiWeb
import Synchronization
import Testing

private let root = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let golden = root.appending(path: "Tests/Golden")

/// The fixed sequence that `Tests/Golden/pick.go.txt` also implements.
private final class Sequence: Picker {
    private let state: Mutex<UInt64>

    init(seed: UInt64) {
        state = Mutex(seed)
    }

    func pick(_ count: Int) -> Int {
        state.withLock { state in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(count))
        }
    }
}

private struct Reply {
    var status: Int
    var contentType: String
    var body: String
    var gameCookie: String
}

/// A client that keeps cookies the way a browser does.
private struct Player {
    let client: any TestClientProtocol
    var cookies: [String: String] = [:]

    mutating func send(_ form: String) async throws -> Reply {
        var headers: HTTPFields = [.contentType: "application/x-www-form-urlencoded"]
        if !cookies.isEmpty {
            headers[.cookie] = cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
        }
        let response = try await client.execute(
            uri: "/FrontController", method: .post, headers: headers,
            body: ByteBuffer(string: form))
        var gameCookie = ""
        for line in response.headers[values: .setCookie] {
            let pair = line.prefix { $0 != ";" }
            let equals = try #require(pair.firstIndex(of: "="))
            let name = String(pair[..<equals])
            if name == "reversi-game" {
                gameCookie = line
            }
            if line.contains("; Max-Age=0") {
                cookies[name] = nil
            } else {
                cookies[name] = String(pair[pair.index(after: equals)...])
            }
        }
        return Reply(
            status: response.status.code,
            contentType: response.headers[.contentType] ?? "",
            body: String(buffer: response.body),
            gameCookie: gameCookie)
    }

    mutating func text(_ form: String) async throws -> String {
        let reply = try await send(form)
        #expect(reply.status == 200, "\(form)")
        #expect(reply.contentType == "application/json", "\(form)")
        return reply.body
    }
}

private func withPlayer(seed: UInt64, _ play: @Sendable (inout Player) async throws -> Void)
    async throws
{
    let router = try makeRouter(
        publicDirectory: root.appending(path: "public").path, picker: Sequence(seed: seed))
    try await Application(router: router).test(.router) { client in
        var player = Player(client: client)
        try await play(&player)
    }
}

private func hex(_ bytes: some Collection<UInt8>) -> String {
    bytes.map { byte in (byte < 16 ? "0" : "") + String(byte, radix: 16) }.joined()
}

/// The start of the SHA-256 of `text`, as `generate_test.go.txt` writes it.
private func digest(_ text: String) -> String {
    hex(Array(SHA256.hash(data: Data(text.utf8))).prefix(8))
}

/// `{"Mode":1,"MasuCnt":<size>}`; the other fields take their defaults.
private func twoPlayers(size: Int) -> String {
    "func=setSetting&para=%7B%22Mode%22%3A1%2C%22MasuCnt%22%3A\(size)%7D"
}

private func move(_ y: Int, _ x: Int) -> String {
    "func=reversiPlay&y=\(y)&x=\(x)"
}

private struct Game: Decodable, Sendable, CustomTestStringConvertible {
    struct Step: Decodable, Sendable {
        var form: String
        var dropSession: Bool?
        var status: Int
        var body: String
        var cookie: String

        enum CodingKeys: String, CodingKey {
            case form, status, body, cookie
            case dropSession = "drop_session"
        }
    }

    var name: String
    var seed: UInt64
    var steps: [Step]
    var testDescription: String { name }
}

private let games: [Game] = {
    let text = try! String(contentsOf: golden.appending(path: "cpu_games.jsonl"), encoding: .utf8)
    return text.split(separator: "\n").map { line in
        try! JSONDecoder().decode(Game.self, from: Data(line.utf8))
    }
}()

@Suite struct GoldenTests {
    @Test func everyRecordedGameIsReplayed() {
        let kinds = [
            "mode0-type0-": 24, "mode0-type1-": 24, "mode0-type2-": 24, "mode0-type3-": 24,
            "mode1-": 6,
        ]
        for (kind, count) in kinds {
            #expect(games.filter { $0.name.hasPrefix(kind) }.count == count, "\(kind)")
        }
        #expect(games.count == 102)
        #expect(games.reduce(0) { $0 + $1.steps.count } == 8092)
    }

    @Test(arguments: games)
    fileprivate func repliesMatchReversigo(game: Game) async throws {
        try await withPlayer(seed: game.seed) { player in
            for (index, step) in game.steps.enumerated() {
                if step.dropSession == true {
                    player.cookies["cookie-name"] = nil
                }
                let reply = try await player.send(step.form)
                let cookie = reply.gameCookie.isEmpty ? "" : digest(reply.gameCookie)
                let same =
                    reply.status == step.status && digest(reply.body) == step.body
                    && cookie == step.cookie
                // The later steps depend on this one, so stop at the first difference.
                try #require(
                    same,
                    """
                    step \(index) (\(step.form)) differs from reversigo
                    status: \(reply.status), want \(step.status)
                    cookie: \(reply.gameCookie)
                    body: \(reply.body.prefix(2000))
                    """)
            }
        }
    }

    @Test func twoPlayerRepliesMatchReversigo() async throws {
        let want = try String(
            contentsOf: golden.appending(path: "two_player.golden"), encoding: .utf8)
        try await withPlayer(seed: 1) { player in
            let steps = [
                ("no command", ""),
                ("unknown command", "func=unknown"),
                ("setSetting", twoPlayers(size: 8)),
                ("black 2,4", move(2, 4)),
                ("white 2,5", move(2, 5)),
                ("illegal 0,0", move(0, 0)),
                ("off board 8,0", move(8, 0)),
                ("reset", "func=reset"),
            ]
            var transcript = ""
            for (name, form) in steps {
                transcript += "== \(name)\n\(try await player.text(form))\n"
            }
            #expect(transcript == want)
        }
    }

    @Test func fullGameMatchesReversigo() async throws {
        let want = try String(
            contentsOf: golden.appending(path: "full_game.golden"), encoding: .utf8)
        try await withPlayer(seed: 1) { player in
            let size = 6
            var hash = SHA256()
            hash.update(data: Data(try await player.text(twoPlayers(size: size)).utf8))
            var moves = 0
            var ended = false
            var progressed = true
            while progressed && !ended {
                progressed = false
                for square in 0..<(size * size) {
                    let body = try await player.text(move(square / size, square % size))
                    hash.update(data: Data(body.utf8))
                    if !body.contains("そのマスには置けません。") {
                        moves += 1
                        progressed = true
                    }
                    if body.contains("ゲーム終了") {
                        ended = true
                        break
                    }
                }
            }
            #expect(ended, "the game did not end after \(moves) moves")
            #expect("moves=\(moves) sha256=\(hex(Array(hash.finalize())))\n" == want)
        }
    }
}
