import ReversiDomain
import Testing

@testable import ReversiWeb

private struct SessionPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

private func newSharedGame() -> SharedGame { SharedGame(Game(picker: SessionPicker())) }

@Test func sessionExpiresAdayAfterLastUse() {
    let sessions = Sessions()
    let clock = ContinuousClock()
    let start = clock.now
    let id = sessions.insert(newSharedGame(), now: start)
    let used = start.advanced(by: .seconds(86_399))
    #expect(sessions.find(id, now: used) != nil)
    #expect(sessions.find(id, now: used.advanced(by: .seconds(86_399))) != nil)
    #expect(sessions.find(id, now: start.advanced(by: .seconds(3 * 86_400))) == nil)
    _ = sessions.insert(newSharedGame(), now: start.advanced(by: .seconds(3 * 86_400)))
    #expect(sessions.count == 1)
}

@Test func onlyNewSessionPushesOutOldest() {
    let sessions = Sessions(limit: 10)
    let start = ContinuousClock().now
    let shared = newSharedGame()
    let first = sessions.insert(shared, now: start)
    let second = sessions.insert(shared, now: start.advanced(by: .seconds(1)))
    for _ in 2..<10 { _ = sessions.insert(shared, now: start.advanced(by: .seconds(2))) }
    let later = start.advanced(by: .seconds(3))
    #expect(sessions.find(first, now: later) != nil)
    sessions.store(first, game: shared, now: later)
    #expect(sessions.count == 10)
    _ = sessions.insert(shared, now: later)
    #expect(sessions.find(first, now: later) != nil)
    #expect(sessions.find(second, now: later) == nil)
    #expect(sessions.count == 10)
}

@Test func sessionsDefaultLimitIsTenThousand() {
    #expect(Sessions().limit == 10_000)
}

@Test func unknownSessionHasNoGame() {
    #expect(Sessions().find("", now: ContinuousClock().now) == nil)
}
