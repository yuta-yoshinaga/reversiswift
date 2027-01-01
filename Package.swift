// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "reversiswift",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ReversiDomain", targets: ["ReversiDomain"]),
        .library(name: "ReversiUseCase", targets: ["ReversiUseCase"]),
        .library(name: "ReversiAdapter", targets: ["ReversiAdapter"]),
        .library(name: "ReversiWeb", targets: ["ReversiWeb"]),
        .executable(name: "Server", targets: ["Server"]),
    ],
    dependencies: [
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.30.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.4.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.106.1"),
        .package(url: "https://github.com/apple/swift-nio-extras.git", from: "1.35.6"),
        .package(url: "https://github.com/apple/swift-http-types.git", from: "1.0.0"),
    ],
    targets: [
        .target(name: "ReversiDomain"),
        .target(name: "ReversiUseCase", dependencies: ["ReversiDomain"]),
        .target(name: "ReversiAdapter", dependencies: ["ReversiUseCase", "ReversiDomain"]),
        .target(
            name: "ReversiWeb",
            dependencies: [
                "ReversiAdapter", "ReversiDomain",
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOHTTPTypes", package: "swift-nio-extras"),
            ]),
        .executableTarget(
            name: "Server",
            dependencies: [
                "ReversiWeb", .product(name: "Hummingbird", package: "hummingbird"),
            ]),
        .testTarget(name: "ReversiDomainTests", dependencies: ["ReversiDomain"]),
        .testTarget(
            name: "ReversiUseCaseTests", dependencies: ["ReversiUseCase", "ReversiDomain"]),
        .testTarget(
            name: "ReversiAdapterTests",
            dependencies: ["ReversiAdapter", "ReversiUseCase", "ReversiDomain"]),
        .testTarget(
            name: "ReversiWebTests",
            dependencies: [
                "ReversiWeb", .product(name: "HummingbirdTesting", package: "hummingbird"),
                .product(name: "NIOEmbedded", package: "swift-nio"),
                .product(name: "NIOHTTPTypes", package: "swift-nio-extras"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
            ]),
        .testTarget(
            name: "GoldenTests",
            dependencies: [
                "ReversiWeb", "ReversiDomain",
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "HummingbirdTesting", package: "hummingbird"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
