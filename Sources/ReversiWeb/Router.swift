import Foundation
import HTTPTypes
import Hummingbird
import NIOCore
import NIOPosix
import ReversiAdapter
import ReversiDomain

private let referrerPolicy = HTTPField.Name("Referrer-Policy")!
private let secFetchSite = HTTPField.Name("Sec-Fetch-Site")!
private let forwardedProto = HTTPField.Name("X-Forwarded-Proto")!

private struct RouterState: Sendable {
    let assets: Assets
    let sessions: Sessions
    let picker: any Picker
    let threadPool: NIOThreadPool
}

/// Builds the application router with static files and game routes.
public func makeRouter(
    publicDirectory: String, picker: any Picker
) throws -> Router<BasicRequestContext> {
    try makeRouter(publicDirectory: publicDirectory, picker: picker, sessions: Sessions())
}

/// Builds the router around a session store, so that tests can hold a game.
func makeRouter(
    publicDirectory: String, picker: any Picker, sessions: Sessions
) throws -> Router<BasicRequestContext> {
    let processorCount = max(1, ProcessInfo.processInfo.activeProcessorCount)
    let threadPool = NIOThreadPool(numberOfThreads: processorCount)
    threadPool.start()
    let state = RouterState(
        assets: try Assets(root: URL(fileURLWithPath: publicDirectory)),
        sessions: sessions,
        picker: picker,
        threadPool: threadPool
    )
    let router = Router(options: .autoGenerateHeadEndpoints)
    router.add(middleware: BoundaryMiddleware(assets: state.assets))
    router.get("/version") { _, _ in Version.response() }
    router.post("/FrontController") { request, _ in
        await frontController(request, state: state)
    }
    return router
}

private struct BoundaryMiddleware: RouterMiddleware {
    let assets: Assets

    func handle(
        _ request: Request, context: BasicRequestContext,
        next: (Request, BasicRequestContext) async throws -> Response
    ) async throws -> Response {
        do {
            var response = try await next(request, context)
            secureHeaders(&response)
            return response
        } catch let error as HTTPError {
            var response =
                error.status == .notFound
                ? assets.response(
                    method: request.method, path: request.uri.path,
                    ifNoneMatch: request.headers[values: .ifNoneMatch])
                : Response(status: error.status)
            secureHeaders(&response)
            return response
        }
    }

    private func secureHeaders(_ response: inout Response) {
        response.headers.append(HTTPField(name: .xContentTypeOptions, value: "nosniff"))
        response.headers.append(HTTPField(name: referrerPolicy, value: "same-origin"))
    }
}

private func frontController(_ request: Request, state: RouterState) async -> Response {
    let secure = request.headers[forwardedProto] == "https"
    guard sameSite(request.headers, authority: request.head.authority) else {
        return Response(status: .forbidden)
    }
    let cookies = parseCookies(request.headers)
    let sessionID = cookies["cookie-name"]
    let savedGame = cookies["reversi-game"]
    let body: [UInt8]
    do {
        body = try await readBody(request.body, maximum: 1_048_576)
    } catch BodyTimeout.expired {
        return Response(status: .requestTimeout)
    } catch {
        body = []
    }
    let form = parseForm(body)
    let existing = sessionID.flatMap { state.sessions.find($0, now: ContinuousClock.now) }
    // The cookies outlive the stored game when the server restarts or removes it.
    let restored = existing == nil ? restore(savedGame, picker: state.picker) : nil
    let lost = sessionID != nil && existing == nil && restored == nil
    let shared = existing ?? restored ?? SharedGame(Game(picker: state.picker))
    let locked = existing != nil
    if locked { await shared.turn.lock() }
    let result: (Reply, String?)?
    do {
        result = try await state.threadPool.runIfActive {
            return shared.withGame { game in
                let reply = ReversiAdapter.execute(form: form, game: game, lost: lost)
                return (reply, game.ended ? nil : GameCookie.encode(game))
            }
        }
    } catch {
        result = nil
    }
    if locked { shared.turn.unlock() }
    guard let (reply, gameCookie) = result else { return Response(status: .internalServerError) }
    if reply.status == .conflict {
        return Response(
            status: .conflict, headers: [.contentType: "application/json"],
            body: .init(byteBuffer: ByteBuffer(string: reply.body)))
    }
    let id: String
    if let sessionID, existing != nil {
        id = sessionID
        state.sessions.store(id, game: shared, now: ContinuousClock.now)
    } else {
        id = state.sessions.insert(shared, now: ContinuousClock.now)
    }
    var response = Response(
        status: reply.status == .badRequest ? .badRequest : .ok,
        headers: [.contentType: "application/json"],
        body: .init(byteBuffer: ByteBuffer(string: reply.body)))
    let gameValue = gameCookie ?? ""
    let gameAge = gameCookie == nil ? 0 : 2_592_000
    let securePart = secure ? "; Secure" : ""
    response.headers.append(
        HTTPField(
            name: .setCookie,
            value: "cookie-name=\(id); Path=/; Max-Age=2592000; HttpOnly\(securePart); SameSite=Lax"
        ))
    response.headers.append(
        HTTPField(
            name: .setCookie,
            value: "reversi-game=\(gameValue); Path=/FrontController; Max-Age=\(gameAge); "
                + "HttpOnly\(securePart); SameSite=Lax"
        ))
    return response
}

private func restore(_ value: String?, picker: any Picker) -> SharedGame? {
    guard let value else { return nil }
    do {
        return SharedGame(try GameCookie.decode(value, picker: picker))
    } catch {
        return nil
    }
}

private enum BodyTimeout: Error { case expired }
private enum BodyFailure: Error { case tooLarge }

private func readBody(_ body: RequestBody, maximum: Int) async throws -> [UInt8] {
    try await withThrowingTaskGroup(of: [UInt8].self) { group in
        group.addTask {
            var bytes: [UInt8] = []
            for try await buffer in body {
                guard buffer.readableBytes <= maximum - bytes.count else {
                    throw BodyFailure.tooLarge
                }
                bytes.append(contentsOf: buffer.readableBytesView)
            }
            return bytes
        }
        group.addTask {
            try await Task.sleep(for: .seconds(30))
            throw BodyTimeout.expired
        }
        guard let value = try await group.next() else { throw BodyTimeout.expired }
        group.cancelAll()
        return value
    }
}

private func parseForm(_ bytes: [UInt8]) -> [String: String] {
    var result: [String: String] = [:]
    for field in bytes.split(separator: 38, omittingEmptySubsequences: false) {
        let pair = field.split(separator: 61, maxSplits: 1, omittingEmptySubsequences: false)
        let key = decodeForm(Array(pair.first ?? []))
        let value = decodeForm(pair.count > 1 ? Array(pair[1]) : [])
        if result[key] == nil { result[key] = value }
    }
    return result
}

private func decodeForm(_ bytes: [UInt8]) -> String {
    var output: [UInt8] = []
    var index = 0
    while index < bytes.count {
        if bytes[index] == 43 {
            output.append(32)
            index += 1
        } else if bytes[index] == 37, index + 2 < bytes.count,
            let high = hex(bytes[index + 1]), let low = hex(bytes[index + 2])
        {
            output.append(high * 16 + low)
            index += 3
        } else {
            output.append(bytes[index])
            index += 1
        }
    }
    return String(decoding: output, as: UTF8.self)
}

private func hex(_ byte: UInt8) -> UInt8? {
    switch byte {
    case 48...57: byte - 48
    case 65...70: byte - 55
    case 97...102: byte - 87
    default: nil
    }
}

private func parseCookies(_ headers: HTTPFields) -> [String: String] {
    var result: [String: String] = [:]
    for line in headers[values: .cookie] {
        for part in line.utf8.split(separator: 59) {
            let text = String(decoding: part, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            guard let separator = text.firstIndex(of: "=") else { continue }
            let name = String(text[..<separator])
            if result[name] == nil { result[name] = String(text[text.index(after: separator)...]) }
        }
    }
    return result
}

func sameSite(_ headers: HTTPFields, authority host: String?) -> Bool {
    if let site = headers[secFetchSite] { return site == "same-origin" || site == "none" }
    guard let origin = headers[.origin] else { return true }
    guard let host, let range = origin.range(of: "://") else { return false }
    let authority = origin[range.upperBound...].split(separator: "/", maxSplits: 1).first ?? ""
    return authority.caseInsensitiveCompare(host) == .orderedSame
}
