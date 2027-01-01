import ReversiDomain
@testable import ReversiWeb
import Testing

private struct LockPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

private actor OrderLog {
    private(set) var values: [Int] = []
    func append(_ value: Int) { values.append(value) }
}

@Test func sharedGameRunsRequestsInArrivalOrder() async throws {
    let shared = SharedGame(Game(picker: LockPicker()))
    let log = OrderLog()
    let first = Task {
        try await shared.withLock { _ in
            await log.append(1)
            try await Task.sleep(for: .milliseconds(40))
        }
    }
    try await Task.sleep(for: .milliseconds(5))
    let second = Task {
        try await shared.withLock { _ in await log.append(2) }
    }
    _ = try await first.value
    _ = try await second.value
    let values = await log.values
    #expect(values == [1, 2])
}

@Test func cancellingWaitingRequestDoesNotLeakLock() async throws {
    let shared = SharedGame(Game(picker: LockPicker()))
    let started = LockSignal()
    let holder = Task {
        try await shared.withLock { _ in
            await started.set()
            try await Task.sleep(for: .milliseconds(100))
        }
    }
    await started.wait()
    let waiting = Task {
        try await shared.withLock { _ in 7 }
    }
    waiting.cancel()
    do {
        _ = try await waiting.value
        Issue.record("cancelled waiter unexpectedly acquired the lock")
    } catch is CancellationError {}
    _ = try await holder.value
    let next = try await shared.withLock { _ in 9 }
    #expect(next == 9)
}

private actor LockSignal {
    private var isSet = false
    private var continuations: [CheckedContinuation<Void, Never>] = []
    func set() {
        isSet = true
        for continuation in continuations { continuation.resume() }
        continuations.removeAll()
    }
    func wait() async {
        if isSet { return }
        await withCheckedContinuation { continuations.append($0) }
    }
}
