import ReversiDomain

private actor GameRequestLock {
    private var occupied = false
    private var owner: UInt64?
    private var nextID: UInt64 = 0
    private var queue: [(UInt64, CheckedContinuation<Void, any Error>)] = []
    private var cancelled: Set<UInt64> = []
    private var issued: Set<UInt64> = []

    func ticket() -> UInt64 {
        let id = nextID
        nextID &+= 1
        issued.insert(id)
        return id
    }

    func acquire(_ id: UInt64) async throws {
        if cancelled.remove(id) != nil {
            issued.remove(id)
            throw CancellationError()
        }
        if !occupied {
            occupied = true
            owner = id
            return
        }
        try await withCheckedThrowingContinuation { continuation in
            queue.append((id, continuation))
        }
    }

    func cancel(_ id: UInt64) {
        if owner == id { return }
        guard let index = queue.firstIndex(where: { $0.0 == id }) else {
            if issued.contains(id) { cancelled.insert(id) }
            return
        }
        let item = queue.remove(at: index)
        issued.remove(id)
        item.1.resume(throwing: CancellationError())
    }

    func release(_ id: UInt64) {
        issued.remove(id)
        cancelled.remove(id)
        guard owner == id else { return }
        guard !queue.isEmpty else {
            occupied = false
            owner = nil
            return
        }
        let next = queue.removeFirst()
        owner = next.0
        issued.remove(next.0)
        next.1.resume()
    }
}

final class SharedGame {
    private let game: Game
    private let lock = GameRequestLock()

    init(_ game: Game) { self.game = game }

    func withLock<T: Sendable>(_ operation: @Sendable (Game) async throws -> T) async throws -> T {
        let id = await lock.ticket()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await lock.acquire(id)
        } onCancel: {
            Task { await self.lock.cancel(id) }
        }
        do {
            try Task.checkCancellation()
            let value = try await operation(game)
            await lock.release(id)
            return value
        } catch {
            await lock.release(id)
            throw error
        }
    }
}
