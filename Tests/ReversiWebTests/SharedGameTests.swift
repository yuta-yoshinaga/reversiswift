import ReversiDomain
@testable import ReversiWeb
import Testing

private struct LockPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

private actor ArrivalGate {
    private var count = 0
    private var continuations: [CheckedContinuation<Void, Never>] = []

    func arrive() async {
        count += 1
        if count == 3 {
            for continuation in continuations { continuation.resume() }
            continuations.removeAll()
            return
        }
        await withCheckedContinuation { continuations.append($0) }
    }
}

@Test func sharedGameRunsRequestsInArrivalOrder() async {
    let lock = AsyncLock()
    let gate = ArrivalGate()
    let log = ArrivalLog()
    await lock.lock()
    let first = Task {
        await gate.arrive()
        await lock.lock()
        await log.append(1)
        lock.unlock()
    }
    let second = Task {
        await gate.arrive()
        await lock.lock()
        await log.append(2)
        lock.unlock()
    }
    await gate.arrive()
    lock.unlock()
    await first.value
    await second.value
    #expect(await log.values == [1, 2])
}

@Test func cancellingWaitingRequestStillPassesTheLock() async {
    let lock = AsyncLock()
    await lock.lock()
    let cancelled = Task { await lock.lock(); lock.unlock() }
    let following = Task { await lock.lock(); lock.unlock() }
    cancelled.cancel()
    lock.unlock()
    await cancelled.value
    await following.value
    #expect(true)
}

private actor ArrivalLog {
    private(set) var values: [Int] = []
    func append(_ value: Int) { values.append(value) }
}
