import HTTPTypes
import Hummingbird
import HummingbirdTesting
import ReversiDomain
import Testing

private struct RouterPicker: Picker {
    func pick(_ count: Int) -> Int { count > 0 ? 0 : 0 }
}

@Test func routerServesStaticFilesAndVersionWithSecurityHeaders() async throws {
    let router = try makeRouter(publicDirectory: "public", picker: RouterPicker())
    try await Application(router: router).test(.router) { client in
        for path in ["/", "/js/func.js", "/version", "/missing"] {
            let response = try await client.execute(uri: path)
            #expect(response.headers["x-content-type-options"] == "nosniff")
            #expect(response.headers["referrer-policy"] == "same-origin")
        }
        let version = try await client.execute(uri: "/version")
        #expect(version.status == .ok)
        #expect(version.headers[.cacheControl] == "no-store")
    }
}

@Test func routerRejectsCrossSiteAndReturnsJsonForGameCommands() async throws {
    let router = try makeRouter(publicDirectory: "public", picker: RouterPicker())
    try await Application(router: router).test(.router) { client in
        let denied = try await client.execute(
            uri: "/FrontController", method: .post,
            headers: ["content-type": "application/x-www-form-urlencoded", "sec-fetch-site": "cross-site"],
            body: ByteBuffer(string: "func=reset"))
        #expect(denied.status == .forbidden)
        let accepted = try await client.execute(
            uri: "/FrontController", method: .post,
            headers: ["content-type": "application/x-www-form-urlencoded"],
            body: ByteBuffer(string: "func=reset"))
        #expect(accepted.status == .ok)
        #expect(accepted.headers[.contentType] == "application/json")
        #expect(accepted.headers[values: .setCookie].count == 2)
    }
}

@Test func routerServesStaticHeadAndConditionalRequests() async throws {
    let router = try makeRouter(publicDirectory: "public", picker: RouterPicker())
    try await Application(router: router).test(.router) { client in
        let first = try await client.execute(uri: "/")
        #expect(first.status == .ok)
        let etag = try #require(first.headers[.eTag])
        let cached = try await client.execute(uri: "/", headers: [.ifNoneMatch: etag])
        #expect(cached.status == .notModified)
        let head = try await client.execute(uri: "/", method: .head)
        #expect(head.status == .ok)
        #expect(head.body.readableBytes == 0)
    }
}
