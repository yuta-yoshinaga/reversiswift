import Foundation
import ReversiDomain
import Synchronization

final class Sessions: Sendable {
    private struct Entry {
        let game: SharedGame
        var lastUsed: ContinuousClock.Instant
    }

    private let entries = Mutex<[String: Entry]>([:])
    private let ttl = Duration.seconds(86_400)
    let limit: Int

    init(limit: Int = 10_000) {
        self.limit = max(1, limit)
    }

    var count: Int { entries.withLock { $0.count } }

    func find(_ id: String, now: ContinuousClock.Instant) -> SharedGame? {
        entries.withLock { values in
            guard var entry = values[id], now - entry.lastUsed < ttl else { return nil }
            entry.lastUsed = now
            values[id] = entry
            return entry.game
        }
    }

    func insert(_ game: SharedGame, now: ContinuousClock.Instant) -> String {
        var generator = SystemRandomNumberGenerator()
        let id = (0..<32).map { _ in
            String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator))
        }.joined()
        store(id, game: game, now: now)
        return id
    }

    func store(_ id: String, game: SharedGame, now: ContinuousClock.Instant) {
        entries.withLock { values in
            if values[id] == nil {
                values = values.filter { now - $0.value.lastUsed < ttl }
            }
            if values.count >= limit, values[id] == nil,
                let oldest = values.min(by: { $0.value.lastUsed < $1.value.lastUsed })?.key
            {
                values.removeValue(forKey: oldest)
            }
            values[id] = Entry(game: game, lastUsed: now)
        }
    }
}
