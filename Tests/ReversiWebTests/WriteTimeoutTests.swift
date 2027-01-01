import HTTPTypes
import NIOCore
import NIOEmbedded
import NIOHTTPTypes
import Testing
@testable import ReversiWeb

@Test func unflushedWriteTimesOutAfterSixtySeconds() throws {
    let fixture = try WriteTimeoutFixture(timeout: .seconds(60))
    fixture.write()

    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(59))
    #expect(fixture.channel.isActive)

    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(1))
    #expect(!fixture.channel.isActive)
    try fixture.channel.closeFuture.wait()
}

@Test func completedFlushedWriteDoesNotTimeOut() throws {
    let fixture = try WriteTimeoutFixture(timeout: .seconds(60))
    let promise = fixture.channel.eventLoop.makePromise(of: Void.self)
    fixture.write(promise: promise, flush: true)

    try promise.futureResult.wait()
    fixture.channel.embeddedEventLoop.advanceTime(by: .hours(1))

    #expect(fixture.channel.isActive)
}

@Test func completionOfOneWriteRestartsTimerForRemainingWrites() throws {
    let gate = WriteGateHandler()
    let fixture = try WriteTimeoutFixture(timeout: .seconds(60), downstream: gate)
    fixture.write()
    fixture.write()
    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(59))

    gate.completeWrite(at: 0)
    fixture.channel.embeddedEventLoop.run()
    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(59))
    #expect(fixture.channel.isActive)

    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(1))
    #expect(!fixture.channel.isActive)
    try fixture.channel.closeFuture.wait()
}

@Test func nextWriteAfterCompletionStartsTimerAgain() throws {
    let gate = WriteGateHandler()
    let fixture = try WriteTimeoutFixture(timeout: .seconds(60), downstream: gate)
    fixture.write()
    gate.completeWrite(at: 0)
    fixture.channel.embeddedEventLoop.run()

    fixture.write()
    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(59))
    #expect(fixture.channel.isActive)
    fixture.channel.embeddedEventLoop.advanceTime(by: .seconds(1))

    #expect(!fixture.channel.isActive)
    try fixture.channel.closeFuture.wait()
}

@Test func callerPromiseSucceedsAfterFlushedWriteCompletes() throws {
    let fixture = try WriteTimeoutFixture(timeout: .seconds(60))
    let promise = fixture.channel.eventLoop.makePromise(of: Void.self)

    fixture.write(promise: promise, flush: true)

    try promise.futureResult.wait()
    #expect(fixture.channel.isActive)
}

private struct WriteTimeoutFixture {
    let channel: EmbeddedChannel

    init(timeout: TimeAmount, downstream: (any ChannelOutboundHandler)? = nil) throws {
        self.channel = EmbeddedChannel()
        let connectPromise = self.channel.eventLoop.makePromise(of: Void.self)
        self.channel.connect(
            to: try SocketAddress(ipAddress: "127.0.0.1", port: 80), promise: connectPromise)
        try connectPromise.futureResult.wait()
        if let downstream {
            try self.channel.pipeline.syncOperations.addHandler(downstream)
        }
        try self.channel.pipeline.syncOperations.addHandler(
            WriteTimeoutHandler(timeout: timeout))
    }

    func write(promise: EventLoopPromise<Void>? = nil, flush: Bool = false) {
        self.channel.write(HTTPResponsePart.head(HTTPResponse(status: .ok)), promise: promise)
        if flush {
            self.channel.flush()
        }
    }
}

private final class WriteGateHandler: ChannelOutboundHandler {
    typealias OutboundIn = HTTPResponsePart
    typealias OutboundOut = HTTPResponsePart

    private var promises: [EventLoopPromise<Void>] = []

    func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        if let promise {
            self.promises.append(promise)
        }
    }

    func completeWrite(at index: Int) {
        self.promises[index].succeed(())
    }
}
