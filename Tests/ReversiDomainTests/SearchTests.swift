import Testing

@testable import ReversiDomain

@Test func searchBudgetsAndOpeningMovesMatchReference() {
    #expect(Search.cpuBudget(0) == 300_000)
    #expect(Search.levelBudget(.fairlyStrong, size: 8, budget: 300_000) == 6_400)
    let board = try! Board(size: 8)
    #expect(Search.bestMoves(board, color: .black, budget: 100_000).count == 4)
}
