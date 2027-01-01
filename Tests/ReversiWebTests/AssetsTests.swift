import Foundation
import Testing

@testable import ReversiWeb

@Test func assetsServeExactPathsWithEtagAndHead() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try Data("hello".utf8).write(to: root.appending(path: "index.html"))
    try Data("{}".utf8).write(to: root.appending(path: "data.json"))
    let assets = try Assets(root: root)
    let get = assets.response(method: .get, path: "/")
    #expect(get.status == .ok)
    #expect(get.headers[.contentType] == "text/html; charset=utf-8")
    #expect(get.headers[.eTag] != nil)
    let head = assets.response(method: .head, path: "/", ifNoneMatch: [get.headers[.eTag] ?? ""])
    #expect(head.status == .notModified)
    #expect(assets.response(method: .get, path: "/../index.html").status == .notFound)
    #expect(assets.response(method: .post, path: "/").status == .notFound)
    #expect(assets.response(method: .get, path: "/missing").status == .notFound)
}

@Test func aMissingPageStopsTheStart() {
    let missing = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    #expect(throws: CocoaError.self) { try Assets(root: missing) }
}
