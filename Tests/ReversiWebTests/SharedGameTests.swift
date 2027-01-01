import ReversiDomain
import Testing

@testable import ReversiWeb

private struct LockPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

@Test(.timeLimit(.minutes(1))) func sharedGameRunsRequestsInArrivalOrder() async {
    let lock = AsyncLock()
    let log = ArrivalLog()
    await lock.lock()
    var tasks: [Task<Void, Never>] = []
    for number in 1...5 {
        tasks.append(
            Task {
                await lock.lock()
                await log.append(number)
                lock.unlock()
            })
        // Tasks start in any order, so the next one waits until this one is in the queue.
        while lock.waiting < number { await Task.yield() }
    }
    lock.unlock()
    for task in tasks { await task.value }
    #expect(await log.values == [1, 2, 3, 4, 5])
}

@Test(.timeLimit(.minutes(1))) func cancellingWaitingRequestStillPassesTheLock() async {
    let lock = AsyncLock()
    let log = ArrivalLog()
    await lock.lock()
    let cancelled = Task {
        await lock.lock()
        await log.append(1)
        lock.unlock()
    }
    while lock.waiting < 1 { await Task.yield() }
    let following = Task {
        await lock.lock()
        await log.append(2)
        lock.unlock()
    }
    while lock.waiting < 2 { await Task.yield() }
    cancelled.cancel()
    lock.unlock()
    await cancelled.value
    await following.value
    #expect(await log.values == [1, 2])
}

private actor ArrivalLog {
    private(set) var values: [Int] = []
    func append(_ value: Int) { values.append(value) }
}
