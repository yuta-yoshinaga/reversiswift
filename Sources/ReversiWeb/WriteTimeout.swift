import NIOCore
import NIOHTTPTypes

/// Closes a channel when an outbound HTTP response write remains incomplete too long.
public final class WriteTimeoutHandler: ChannelOutboundHandler, RemovableChannelHandler {
    /// The response parts that the server writes.
    public typealias OutboundIn = HTTPResponsePart
    /// The same parts, passed on unchanged.
    public typealias OutboundOut = HTTPResponsePart

    private let timeout: TimeAmount
    private var outstandingWrites = 0
    private var scheduledTimeout: Scheduled<Void>?

    /// Creates a handler with the maximum time allowed for a pending write.
    /// - Parameter timeout: The time to wait before closing a channel with incomplete writes.
    public init(timeout: TimeAmount) {
        self.timeout = timeout
    }

    /// Passes a part on and watches it until it reaches the socket.
    public func write(
        context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?
    ) {
        let writePromise = promise ?? context.eventLoop.makePromise(of: Void.self)
        self.outstandingWrites += 1
        if self.outstandingWrites == 1 {
            self.startTimer(context: context)
        }

        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
        let loopBoundContext = NIOLoopBound(context, eventLoop: context.eventLoop)
        writePromise.futureResult.whenComplete { _ in
            let handler = loopBoundSelf.value
            handler.outstandingWrites -= 1
            if handler.outstandingWrites == 0 {
                handler.stopTimer()
            } else {
                handler.startTimer(context: loopBoundContext.value)
            }
        }
        context.write(data, promise: writePromise)
    }

    /// Stops the timer when the channel goes away.
    public func handlerRemoved(context: ChannelHandlerContext) {
        self.stopTimer()
    }

    private func startTimer(context: ChannelHandlerContext) {
        self.stopTimer()
        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
        let loopBoundContext = NIOLoopBound(context, eventLoop: context.eventLoop)
        self.scheduledTimeout = context.eventLoop.scheduleTask(in: self.timeout) {
            loopBoundSelf.value.scheduledTimeout = nil
            loopBoundContext.value.close(promise: nil)
        }
    }

    private func stopTimer() {
        self.scheduledTimeout?.cancel()
        self.scheduledTimeout = nil
    }
}
