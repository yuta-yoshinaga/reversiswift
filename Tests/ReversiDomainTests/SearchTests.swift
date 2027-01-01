import Testing

@testable import ReversiDomain

private func emptyBoard(size: Int) throws -> Board {
    var board = try Board(size: size)
    for y in 0..<size {
        for x in 0..<size {
            try board.setForcibly(nil, at: Point(y: y, x: x))
        }
    }
    return board
}

@Test func budgetsAndOpeningTiesMatchGo() throws {
    #expect(Search.cpuBudget(0) == Search.budget)
    #expect((0..<64).map(Search.cpuBudget).reduce(0, +) <= Search.budget * 2)
    #expect(Search.levelBudget(.fairlyStrong, size: 8, budget: Search.budget) == 6_400)
    let board = try Board(size: 8)
    #expect(Search.bestMoves(board, color: .black, budget: 100_000).count == 4)
}

@Test func fastRulesMatchBoardMovesAndUndoRestoresThePosition() throws {
    let board = try Board(size: 8)
    let search = Search.Position(board: board, budget: 0)
    let before = search.cells
    for color in [Color.black, .white] {
        for y in 0..<8 {
            for x in 0..<8 {
                let point = Point(y: y, x: x)
                let at = (y + 1) * search.width + x + 1
                let expected = board.legalMoves(color).contains(point)
                #expect(search.legal(at, color) == expected)
                if expected {
                    let mark = search.flipped.count
                    #expect(search.play(at, color))
                    #expect(search.flipped.count - mark == board.captureCount(color, at: point))
                    search.undo(at, color, mark)
                    #expect(search.cells == before)
                }
            }
        }
    }
}

@Test func replyBudgetAndLevelCapsMatchGoValues() {
    let total = (0..<400).map(Search.cpuBudget).reduce(0, +)
    #expect(Search.cpuBudget(0) == Search.budget)
    #expect(total <= 2 * Search.budget)
    #expect(Search.levelBudget(.fairlyStrong, size: 6, budget: Search.budget) == 3_600)
    #expect(Search.levelBudget(.fairlyStrong, size: 16, budget: Search.budget) == 25_600)
    #expect(Search.levelBudget(.fairlyStrong, size: 16, budget: 1_000) == 1_000)
    #expect(Search.levelBudget(.strong, size: 8, budget: Search.budget) == Search.budget)
}

@Test func estimatePrefersGoReferencePositions() throws {
    func estimate(_ stones: [(Int, Int, Color)]) throws -> Int {
        var board = try emptyBoard(size: 8)
        for (y, x, color) in stones {
            try board.setForcibly(color, at: Point(y: y, x: x))
        }
        return Search.Position(board: board, budget: Search.budget).estimate(.black)
    }
    let better = try estimate([
        (3, 2, .white), (3, 3, .black), (3, 4, .white), (5, 5, .black),
    ])
    let worse = try estimate([
        (3, 2, .black), (3, 3, .white), (3, 4, .black), (5, 5, .white),
    ])
    #expect(better > worse)
}

@Test func estimateCoversAllGoReferencePositionsAndIsSymmetric() throws {
    func position(_ stones: [(Int, Int, Color?)]) throws -> Int {
        var board = try emptyBoard(size: 8)
        for (y, x, color) in stones {
            try board.setForcibly(color, at: Point(y: y, x: x))
        }
        let black = Search.Position(board: board, budget: Search.budget).estimate(.black)
        let white = Search.Position(board: board, budget: Search.budget).estimate(.white)
        #expect(black == -white)
        return black
    }
    let positions: [([(Int, Int, Color?)], [(Int, Int, Color?)])] = [
        (
            [(3, 2, .white), (3, 3, .black), (3, 4, .white), (5, 5, .black)],
            [(3, 2, .black), (3, 3, .white), (3, 4, .black), (5, 5, .white)]
        ),
        (
            [(2, 5, .black), (4, 3, .black), (4, 4, .white)],
            [(1, 1, .black), (4, 3, .black), (4, 4, .white)]
        ),
        (
            [(0, 0, .white), (1, 1, .black), (4, 3, .black), (4, 4, .white)],
            [(0, 0, .white), (1, 6, .black), (4, 3, .black), (4, 4, .white)]
        ),
    ]
    for (better, worse) in positions {
        #expect(try position(better) > position(worse))
    }
}

@Test func shallowSearchTakesACornerFromBothSidesAndBoardSizes() throws {
    for size in [6, 8, 16] {
        let last = size - 1
        let cases: [(Point, [Point])] = [
            (Point(y: 0, x: 0), [Point(y: 0, x: 1), Point(y: 0, x: 2)]),
            (
                Point(y: last, x: last),
                [Point(y: last - 1, x: last), Point(y: last - 2, x: last)]
            ),
        ]
        for (corner, line) in cases {
            var board = try emptyBoard(size: size)
            try board.setForcibly(.black, at: line[0])
            try board.setForcibly(.white, at: line[1])
            let search = Search.Position(board: board, budget: 1)
            let moves = (0..<size).flatMap { y in
                (0..<size).compactMap { x -> Int? in
                    let at = (y + 1) * search.width + x + 1
                    return search.legal(at, .white) ? at : nil
                }
            }
            let chosen = search.best(moves, .white)
            #expect(chosen.count == 1)
            let at = moves[chosen[0]]
            #expect((at / search.width - 1, at % search.width - 1) == (corner.y, corner.x))
        }
    }
}

@Test func exactEndgameSearchReturnsOnlyMovesWithMaximumFinalStoneDifference() throws {
    var board = try Board(size: 6)
    var turn = Color.black
    while board.size * board.size - board.stoneCount(.black) - board.stoneCount(.white) > 5 {
        if let point = board.legalMoves(turn).first {
            try board.play(turn, at: point)
        }
        turn = turn.opponent
    }
    if board.legalMoves(turn).isEmpty { turn = turn.opponent }
    let moves = board.legalMoves(turn)
    #expect(!moves.isEmpty)

    func finalDifference(_ board: Board, _ turn: Color) throws -> Int {
        let legal = board.legalMoves(turn)
        if legal.isEmpty {
            if board.legalMoves(turn.opponent).isEmpty {
                return board.stoneCount(turn) - board.stoneCount(turn.opponent)
            }
            return try -finalDifference(board, turn.opponent)
        }
        let values = try legal.map { point -> Int in
            var next = board
            try next.play(turn, at: point)
            return try -finalDifference(next, turn.opponent)
        }
        return values.max() ?? 0
    }

    let values = try moves.map { point -> Int in
        var next = board
        try next.play(turn, at: point)
        return try -finalDifference(next, turn.opponent)
    }
    let best = values.max() ?? 0
    #expect(values.contains { $0 < best })
    let expected = values.enumerated().compactMap { index, value in value == best ? index : nil }
    #expect(Search.bestMoves(board, color: turn, budget: Search.budget) == expected)
}
