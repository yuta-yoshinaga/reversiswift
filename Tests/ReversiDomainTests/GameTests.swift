import Testing
@testable import ReversiDomain

private struct FirstGamePicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

@Test func gameRejectsExtremeCoordinatesAndReplaysLegalMoves() throws {
    let game = Game(picker: FirstGamePicker())
    try game.start(Setting(mode: .twoPlayers))
    game.play(y: Int.min, x: Int.max)
    #expect(game.moves.isEmpty)
    let replay = try Game.replay(setting: Setting(mode: .twoPlayers),
                                 points: [Point(y: 2, x: 4)], undone: false,
                                 picker: FirstGamePicker())
    #expect(replay.moves == [Move(color: .black, point: Point(y: 2, x: 4))])
}

@Test func sixBySixEdgeTierAndCheckEdgeAcceptEverySquare() throws {
    let board = try Board(size: 6)
    for y in 0..<6 {
        for x in 0..<6 {
            let point = Point(y: y, x: x)
            _ = board.edgeTier(point)
            _ = board.checkEdge(.black, at: point)
        }
    }
}
