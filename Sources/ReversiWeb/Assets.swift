import Crypto
import Foundation
import Hummingbird
import NIOCore

struct Assets: Sendable {
    private struct Asset: Sendable {
        let body: ByteBuffer
        let etag: String
        let contentType: String
    }

    private let entries: [String: Asset]

    init(root: URL) throws {
        var loaded: [String: Asset] = [:]
        let manager = FileManager.default
        guard
            let enumerator = manager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey]
            )
        else {
            throw CocoaError(.fileReadUnknown)
        }
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let data = try Data(contentsOf: url)
            let relative = url.path.replacingOccurrences(of: root.path + "/", with: "")
            let key = "/" + relative.replacingOccurrences(of: "\\", with: "/")
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            loaded[key] = Asset(
                body: ByteBuffer(data: data), etag: "\"\(digest)\"",
                contentType: Self.contentType(for: url.pathExtension))
        }
        // An enumerator of a missing directory is empty rather than an error.
        guard loaded["/index.html"] != nil else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: root.path])
        }
        entries = loaded
    }

    func response(method: HTTPRequest.Method, path: String, ifNoneMatch: [String] = []) -> Response
    {
        guard method == .get || method == .head else {
            return Response(status: .notFound, headers: [.cacheControl: "no-cache"])
        }
        let key = path == "/" ? "/index.html" : path
        guard let asset = entries[key] else {
            return Response(status: .notFound, headers: [.cacheControl: "no-cache"])
        }
        var headers: HTTPFields = [
            .cacheControl: "no-cache", .eTag: asset.etag, .contentType: asset.contentType,
        ]
        if ifNoneMatch.contains(where: { candidate in
            candidate.split(separator: ",").contains { tag in
                let value = tag.trimmingCharacters(in: .whitespaces)
                let normalized = value.hasPrefix("W/") ? String(value.dropFirst(2)) : value
                return value == "*" || normalized == asset.etag
            }
        }) {
            return Response(status: .notModified, headers: headers)
        }
        headers[.contentLength] = String(asset.body.readableBytes)
        let body = method == .get ? ResponseBody(byteBuffer: asset.body) : ResponseBody()
        return Response(status: .ok, headers: headers, body: body)
    }

    private static func contentType(for extensionName: String) -> String {
        let ext = extensionName.lowercased()
        let values: [String: (String, Bool)] = [
            "html": ("text/html", true), "css": ("text/css", true), "js": ("text/javascript", true),
            "json": ("application/json", true), "png": ("image/png", false),
            "svg": ("image/svg+xml", true), "ico": ("image/x-icon", false),
            "woff": ("font/woff", false), "woff2": ("font/woff2", false),
            "ttf": ("font/ttf", false), "eot": ("application/vnd.ms-fontobject", false),
            "map": ("application/json", true), "txt": ("text/plain", true),
        ]
        guard let (type, charset) = values[ext] else { return "application/octet-stream" }
        return charset ? "\(type); charset=utf-8" : type
    }
}
