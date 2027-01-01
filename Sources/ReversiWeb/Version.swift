import Foundation
import Hummingbird

enum Version {
    static func response(
        revision: String? = ProcessInfo.processInfo.environment["RENDER_GIT_COMMIT"]
    ) -> Response {
        var response = Response(status: .ok)
        response.headers[.contentType] = "text/plain; charset=utf-8"
        response.headers[.cacheControl] = "no-store"
        response.body = .init(byteBuffer: .init(string: "\(revision ?? "unknown")\n"))
        return response
    }
}
