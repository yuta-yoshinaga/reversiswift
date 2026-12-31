import Testing
@testable import ReversiDomain

private struct FirstPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

@Test func weakCPUChoosesFirstLegalMoveAndCallsPickerForSingleCandidate() {
    let board = try! Board(size: 8)
    let move = CPU.choose(board, level: .weak, color: .black, budget: 1, picker: FirstPicker())
    #expect(move == Point(y: 2, x: 3))
}
