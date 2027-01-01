import Foundation
import Hummingbird
import NIOCore
import ReversiWeb
import ServiceLifecycle
import UnixSignals

@main
struct Server {
    static func main() async {
        do {
            try await run()
        } catch {
            FileHandle.standardError.write(Data("server: \(error)\n".utf8))
            Foundation.exit(1)
        }
    }

    private static func run() async throws {
        let rawPort = ProcessInfo.processInfo.environment["PORT"]
        let port: Int
        if let rawPort, !rawPort.isEmpty {
            guard let parsed = Int(rawPort), (0...65_535).contains(parsed) else {
                throw ServerError.invalidPort(rawPort)
            }
            port = parsed
        } else {
            port = 80
        }
        let router = try makeRouter(publicDirectory: "public", picker: RandomPicker())
        var configuration = ApplicationConfiguration(address: .hostname("0.0.0.0", port: port))
        configuration.serverName = nil
        let application = Application(
            router: router,
            server: .http1(
                configuration: .init(
                    additionalChannelHandlers: [WriteTimeoutHandler(timeout: .seconds(60))],
                    idleTimeout: .seconds(180)
                )),
            configuration: configuration
        )
        var serviceConfiguration = ServiceGroupConfiguration(
            services: [application], gracefulShutdownSignals: [.sigterm, .sigint],
            logger: application.logger
        )
        serviceConfiguration.maximumGracefulShutdownDuration = .seconds(5)
        try await ServiceGroup(configuration: serviceConfiguration).run()
    }
}

private enum ServerError: Error, CustomStringConvertible {
    case invalidPort(String)
    var description: String {
        switch self {
        case .invalidPort(let value): "invalid PORT \(value)"
        }
    }
}
