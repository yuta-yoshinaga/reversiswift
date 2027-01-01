import ReversiDomain
import Synchronization

/// A FIFO asynchronous mutex that ignores waiter cancellation.
final class AsyncLock: Sendable {
    private struct State {
        var locked = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    var waiting: Int { state.withLock { $0.waiters.count } }

    func lock() async {
        await withCheckedContinuation { continuation in
            let acquired = state.withLock { state -> Bool in
                if !state.locked {
                    state.locked = true
                    return true
                }
                state.waiters.append(continuation)
                return false
            }
            if acquired { continuation.resume() }
        }
    }

    func unlock() {
        let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
            guard !state.waiters.isEmpty else {
                state.locked = false
                return nil
            }
            return state.waiters.removeFirst()
        }
        next?.resume()
    }
}

/// Holds one mutable game behind a request-level asynchronous turn lock.
final class SharedGame: Sendable {
    let turn = AsyncLock()
    private let game: Mutex<Game>

    init(_ game: consuming sending Game) {
        self.game = Mutex(game)
    }

    func withGame<T: Sendable>(_ body: @Sendable (Game) -> T) -> T {
        game.withLock { game in body(game) }
    }
}
