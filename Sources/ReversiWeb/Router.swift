import Foundation
import Hummingbird
import NIOCore
import NIOPosix
import ReversiAdapter
import ReversiDomain

private struct RouterState: Sendable {
    let assets: Assets
    let sessions: Sessions
    let picker: any Picker
    let threadPool: NIOThreadPool
}

/// Builds the application router with static files and game routes.
public func makeRouter(publicDirectory: String, picker: any Picker) throws -> Router<BasicRequestContext> {
    let processorCount = max(1, ProcessInfo.processInfo.activeProcessorCount)
    let threadPool = NIOThreadPool(numberOfThreads: processorCount)
    threadPool.start()
    let state = RouterState(
        assets: try Assets(root: URL(fileURLWithPath: publicDirectory)),
        sessions: Sessions(),
        picker: picker,
        threadPool: threadPool
    )
    let router = Router()
    router.add(middleware: BoundaryMiddleware())
    router.get("/version") { _, _ in Version.response() }
    router.post("/FrontController") { request, _ in
        await frontController(request, state: state)
    }
    router.get("/*") { request, _ in
        state.assets.response(method: request.method, path: request.uri.path,
                              ifNoneMatch: request.headers[.ifNoneMatch].map { [$0] } ?? [])
    }
    router.head("/*") { request, _ in
        state.assets.response(method: .head, path: request.uri.path,
                              ifNoneMatch: request.headers[.ifNoneMatch].map { [$0] } ?? [])
    }
    return router
}

private struct BoundaryMiddleware: RouterMiddleware {
    func handle(_ request: Request, context: BasicRequestContext,
                next: (Request, BasicRequestContext) async throws -> Response) async throws -> Response {
        do {
            var response = try await next(request, context)
            response.headers["X-Content-Type-Options"] = "nosniff"
            response.headers["Referrer-Policy"] = "same-origin"
            return response
        } catch let error as HTTPError {
            var response = Response(status: error.status)
            response.headers["X-Content-Type-Options"] = "nosniff"
            response.headers["Referrer-Policy"] = "same-origin"
            return response
        }
    }
}

private func frontController(_ request: Request, state: RouterState) async -> Response {
    let secure = request.headers["x-forwarded-proto"] == "https"
    guard sameSite(request.headers) else { return Response(status: .forbidden) }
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
    let restored = try? GameCookie.decode(savedGame ?? "", picker: state.picker)
    let isLost = sessionID != nil && existing == nil && restored == nil
    let shared = existing ?? SharedGame(restored ?? Game(picker: state.picker))
    if existing != nil { await shared.turn.lock() }
    let result: (Reply, String?, Bool)?
    do {
        result = try await state.threadPool.runIfActive {
            return shared.withGame { game in
                let reply = ReversiAdapter.execute(form: form, game: game, lost: isLost)
                return (reply, game.ended ? nil : GameCookie.encode(game), isLost)
            }
        }
    } catch {
        if existing != nil { shared.turn.unlock() }
        return Response(status: .internalServerError)
    }
    if existing != nil { shared.turn.unlock() }
    guard let (reply, gameCookie, _) = result else { return Response(status: .internalServerError) }
    if reply.status == .conflict { return Response(status: .conflict, body: .init(byteBuffer: ByteBuffer(string: reply.body))) }
    let id = sessionID ?? state.sessions.insert(shared, now: ContinuousClock.now)
    if sessionID != nil { state.sessions.store(id, game: shared, now: ContinuousClock.now) }
    var response = Response(status: reply.status == .badRequest ? .badRequest : .ok,
                            headers: [.contentType: "application/json"],
                            body: .init(byteBuffer: ByteBuffer(string: reply.body)))
    let gameValue = gameCookie ?? ""
    let gameAge = gameCookie == nil ? 0 : 2_592_000
    let securePart = secure ? "; Secure" : ""
    response.headers.add(name: "Set-Cookie", value: "cookie-name=\(id); Path=/; Max-Age=2592000; HttpOnly\(securePart); SameSite=Lax")
    response.headers.add(name: "Set-Cookie", value: "reversi-game=\(gameValue); Path=/FrontController; Max-Age=\(gameAge); HttpOnly\(securePart); SameSite=Lax")
    return response
}

private enum BodyTimeout: Error { case expired }
private enum BodyFailure: Error { case tooLarge }

private func readBody(_ body: RequestBody, maximum: Int) async throws -> [UInt8] {
    try await withThrowingTaskGroup(of: [UInt8].self) { group in
        group.addTask {
            var bytes: [UInt8] = []
            for try await buffer in body {
                guard buffer.readableBytes <= maximum - bytes.count else { throw BodyFailure.tooLarge }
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
        if bytes[index] == 43 { output.append(32); index += 1 }
        else if bytes[index] == 37, index + 2 < bytes.count,
                let high = hex(bytes[index + 1]), let low = hex(bytes[index + 2]) {
            output.append(high * 16 + low); index += 3
        } else { output.append(bytes[index]); index += 1 }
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
    for line in headers[.cookie] {
        for part in line.utf8.split(separator: 59) {
            let text = String(decoding: part, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            guard let separator = text.firstIndex(of: "=") else { continue }
            let name = String(text[..<separator])
            if result[name] == nil { result[name] = String(text[text.index(after: separator)...]) }
        }
    }
    return result
}

private func sameSite(_ headers: HTTPFields) -> Bool {
    if let site = headers["sec-fetch-site"] { return site == "same-origin" || site == "none" }
    guard let origin = headers[.origin] else { return true }
    guard let host = headers[.host], let range = origin.range(of: "://") else { return false }
    let authority = origin[range.upperBound...].split(separator: "/", maxSplits: 1).first ?? ""
    return authority.caseInsensitiveCompare(host) == .orderedSame
}
