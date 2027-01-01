import Testing

@testable import ReversiDomain

private func point(_ y: Int, _ x: Int) -> Point { Point(y: y, x: x) }

@Test func initialMovesMarksAndCountsMatchGoForEvenAndOddSizes() throws {
    for (size, expected) in [
        (6, [point(1, 3), point(2, 4), point(3, 1), point(4, 2)]),
        (7, [point(1, 3), point(2, 4), point(3, 1), point(4, 2)]),
        (8, [point(2, 4), point(3, 5), point(4, 2), point(5, 3)]),
    ] {
        let board = try Board(size: size)
        #expect(board.legalMoves(.black) == expected)
        for square in expected {
            #expect(board.mark(.black, at: square) == .best)
            #expect(board.captureCount(.black, at: square) == 1)
        }
        #expect(board.stoneCount(.black) == 2)
        #expect(board.stoneCount(.white) == 2)
    }
}

@Test func moveUpdatesOldBoardAndWhiteLegalCache() throws {
    var board = try Board(size: 8)
    try board.play(.black, at: point(2, 4))
    #expect(board.legalMoves(.white) == [point(2, 3), point(2, 5), point(4, 5)])
    #expect(board.stoneCount(.black) == 4)
    #expect(board.stoneCount(.white) == 1)
    #expect(board.oldStone(at: point(2, 4)) == nil)
    #expect(board.oldStone(at: point(3, 4)) == .white)
}

@Test func outsideMoveAndForcedChangeAreHandledSafely() throws {
    var board = try Board(size: 8)
    #expect(throws: GameError.self) { try board.play(.black, at: point(8, 0)) }
    #expect(board.stone(at: point(-1, 0)) == nil)
    #expect(board.captureCount(.black, at: point(8, 0)) == nil)
    let moves = board.legalMoves(.black)
    try board.setForcibly(.black, at: point(0, 0))
    #expect(board.legalMoves(.black) == moves)
    #expect(board.stoneCount(.black) == 2)
}

@Test func allEdgeTiersMatchGoMap() throws {
    let board = try Board(size: 8)
    let rows = [
        "01233210", "11....11", "2.2..2.2", "3......3", "3......3", "2.2..2.2", "11....11",
        "01233210",
    ]
    for (y, row) in rows.enumerated() {
        for (x, expected) in row.enumerated() {
            #expect(board.edgeTier(point(y, x)) == UInt8(String(expected)))
        }
    }
    #expect(board.edgeTier(point(-1, 0)) == nil)
}

@Test func checkEdgeHandlesOutOfBoardCoordinates() throws {
    let board = try Board(size: 8)
    #expect(!board.checkEdge(.black, at: point(8, 0)))
}

@Test func onlyMovesWithMaximumCaptureCountAreBest() throws {
    var board = try Board(size: 8)
    for y in 0..<8 { for x in 0..<8 { try board.setForcibly(nil, at: point(y, x)) } }
    for (y, x, color) in [
        (3, 3, Color.black), (3, 4, Color.white), (5, 2, Color.black), (5, 3, Color.white),
        (5, 4, Color.white), (2, 2, Color.black), (2, 3, Color.white), (2, 4, Color.white),
    ] { try board.setForcibly(color, at: point(y, x)) }
    board.recalculate()
    #expect(board.captureCount(.black, at: point(3, 5)) == 1)
    #expect(board.mark(.black, at: point(3, 5)) == .legal)
    #expect(board.captureCount(.black, at: point(5, 5)) == 2)
    #expect(board.mark(.black, at: point(5, 5)) == .best)
    #expect(board.captureCount(.black, at: point(2, 5)) == 2)
    #expect(board.mark(.black, at: point(2, 5)) == .best)
}

@Test func checkEdgeCoversEveryCornerDirection() throws {
    let n = 8
    for (target, step) in [
        (point(0, 1), (0, 1)), (point(1, 0), (1, 0)), (point(1, 1), (1, 1)),
        (point(0, 6), (0, -1)), (point(1, 7), (1, 0)), (point(1, 6), (1, -1)),
        (point(6, 0), (-1, 0)), (point(7, 1), (0, 1)), (point(6, 1), (-1, 1)),
        (point(6, 7), (-1, 0)), (point(7, 6), (0, -1)), (point(6, 6), (-1, -1)),
    ] {
        var board = try Board(size: n)
        for y in 0..<n { for x in 0..<n { try board.setForcibly(nil, at: point(y, x)) } }
        var endY = target.y
        var endX = target.x
        while endY + step.0 >= 0 && endX + step.1 >= 0 && endY + step.0 < n && endX + step.1 < n {
            endY += step.0
            endX += step.1
        }
        try board.setForcibly(.black, at: point(endY, endX))
        #expect(board.checkEdge(.black, at: target))
        try board.setForcibly(nil, at: point(endY, endX))
        try board.setForcibly(.black, at: point(endY - step.0, endX - step.1))
        try board.setForcibly(.white, at: point(endY, endX))
        #expect(!board.checkEdge(.black, at: target))
    }
}
