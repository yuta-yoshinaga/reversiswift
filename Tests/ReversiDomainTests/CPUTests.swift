import Testing
@testable import ReversiDomain

private struct FirstPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

@Test func weakCPUChoosesFirstLegalMoveAndCallsPickerForSingleCandidate() throws {
    let board = try Board(size: 8)
    let move = CPU.choose(board, level: .weak, color: .black, budget: 1, picker: FirstPicker())
    #expect(move == Point(y: 2, x: 3))
}

private struct FixedPicker: Picker { let value: Int; func pick(_ count: Int) -> Int { min(value, max(0, count - 1)) } }
private func cpuPoint(_ y: Int, _ x: Int) -> Point { Point(y: y, x: x) }

@Test func weakPickerIsCalledOnceAndNoMovesNeverPicks() throws {
    let board = try Board(size: 8)
    #expect(CPU.choose(board, level: .weak, color: .black, budget: 10, picker: FixedPicker(value: 2)) == cpuPoint(4, 2))
}

@Test func normalUsesMaximumCaptureLastAndAllTakeWithoutPick() throws {
    let board = try Board(size: 8)
    #expect(CPU.choose(board, level: .normal, color: .black, budget: 1, picker: FixedPicker(value: 0)) == cpuPoint(5, 3))
}

@Test func normalTakesAllOpposingStonesRatherThanABetterSquare() throws {
    var board = try Board(size: 8)
    for y in 0..<8 { for x in 0..<8 { try board.setForcibly(nil, at: cpuPoint(y, x)) } }
    for (color, p) in [(Color.black, cpuPoint(1, 2)), (.black, cpuPoint(2, 3)), (.white, cpuPoint(1, 3)), (.white, cpuPoint(1, 4))] { try board.setForcibly(color, at: p) }
    try board.play(.black, at: cpuPoint(5, 3))
    #expect(board.legalMoves(.black) == [cpuPoint(0, 3), cpuPoint(0, 5), cpuPoint(1, 5)])
    #expect(CPU.choose(board, level: .normal, color: .black, budget: 1, picker: FixedPicker(value: 0)) == cpuPoint(1, 5))
}

@Test func strongerLevelsPickFromSearchCandidatesAfterInitialPick() throws {
    let board = try Board(size: 8)
    let selected = CPU.choose(board, level: .strong, color: .black, budget: 100_000, picker: FixedPicker(value: 0))
    #expect(selected.map(board.legalMoves(.black).contains) == true)
}

private func cpuPosition(_ black: [Point], _ white: [Point]) throws -> Board {
    var board = try Board(size: 8)
    for y in 0..<8 { for x in 0..<8 { try board.setForcibly(nil, at: cpuPoint(y, x)) } }
    for p in black { try board.setForcibly(.black, at: p) }
    for p in white { try board.setForcibly(.white, at: p) }
    try board.play(.black, at: cpuPoint(5, 3))
    return board
}
private func expectNormal(_ board: Board, legal: [Point], selected: Point) {
    #expect(board.legalMoves(.black) == legal)
    #expect(CPU.choose(board, level: .normal, color: .black, budget: 1, picker: FixedPicker(value: 0)) == selected)
}
@Test func normalTakesACornerRatherThanMoreStones() throws {
    expectNormal(try cpuPosition([cpuPoint(0, 2), cpuPoint(2, 6)], [cpuPoint(0, 1), cpuPoint(2, 4), cpuPoint(2, 5)]), legal: [cpuPoint(0, 0), cpuPoint(2, 3)], selected: cpuPoint(0, 0))
}
@Test func normalTakesAnEdgeRatherThanMoreStones() throws {
    expectNormal(try cpuPosition([cpuPoint(0, 5), cpuPoint(2, 6)], [cpuPoint(0, 4), cpuPoint(2, 4), cpuPoint(2, 5)]), legal: [cpuPoint(0, 3), cpuPoint(2, 3)], selected: cpuPoint(0, 3))
}
@Test func normalLeavesTheSquareNextToACornerForAnInnerOne() throws {
    expectNormal(try cpuPosition([cpuPoint(0, 4), cpuPoint(2, 6)], [cpuPoint(0, 2), cpuPoint(0, 3), cpuPoint(2, 5)]), legal: [cpuPoint(0, 1), cpuPoint(2, 4)], selected: cpuPoint(2, 4))
}
@Test func normalPlaysNextToACornerWhenNothingElseIsLegal() throws {
    expectNormal(try cpuPosition([cpuPoint(0, 3)], [cpuPoint(0, 2), cpuPoint(7, 7)]), legal: [cpuPoint(0, 1)], selected: cpuPoint(0, 1))
}
