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
    let replay = try Game.replay(
        setting: Setting(mode: .twoPlayers),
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

@Test(arguments: [false, true])
func finalLastMoveDependsOnEndAnimation(_ endAnim: Bool) throws {
    let game = Game(picker: FirstGamePicker())
    try game.start(Setting(mode: .twoPlayers, endAnim: endAnim, size: 6))
    var lastMove: Point?
    for _ in 0..<100 {
        if game.ended { break }
        var changed = false
        for y in 0..<6 where !changed {
            for x in 0..<6 {
                let prior = game.moves.count
                game.play(y: y, x: x)
                if game.moves.count > prior {
                    changed = true
                    lastMove = Point(y: y, x: x)
                    break
                }
                _ = game.takeEvents()
            }
        }
        if !changed { break }
        _ = game.takeEvents()
    }
    game.redraw()
    #expect(game.ended)
    let lastMoves = game.takeEvents().compactMap { event -> Point?? in
        guard case .lastMove(let point) = event else { return nil }
        return .some(point)
    }
    #expect(lastMoves == [endAnim ? nil : lastMove])
}
