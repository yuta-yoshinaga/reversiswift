import ReversiDomain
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

private func resultGame() -> Game {
    Game(picker: FirstGamePicker())
}

private func fillResultBoard(_ game: Game, black: Int, white: Int) throws {
    for y in 0..<8 {
        for x in 0..<8 {
            let index = y * 8 + x
            let stone: Color? =
                if index < black - 1 {
                    .black
                } else if index < black - 1 + white {
                    .white
                } else {
                    nil
                }
            try game.board.setForcibly(stone, at: Point(y: y, x: x))
        }
    }
    // The last black stone is a move: it counts the stones again.
    try game.board.play(.black, at: Point(y: 5, x: 3))
    #expect(game.board.stoneCount(.black) == black)
    #expect(game.board.stoneCount(.white) == white)
}

@Test func movesEventTracksPlayIllegalMoveAndUndo() throws {
    let game = resultGame()
    try game.start(Setting(mode: .twoPlayers))
    var events = game.takeEvents()
    #expect(events.contains(.moves(moves: "", canUndo: false)))
    game.play(y: 2, x: 4)
    events = game.takeEvents()
    #expect(events.contains(.moves(moves: "1e3", canUndo: true)))
    game.play(y: 2, x: 5)
    events = game.takeEvents()
    #expect(events.contains(.moves(moves: "1e3 2f3", canUndo: true)))
    game.play(y: 0, x: 0)
    events = game.takeEvents()
    #expect(events.contains(.moves(moves: "1e3 2f3", canUndo: true)))
    game.undo()
    #expect(game.takeEvents().contains(.moves(moves: "1e3", canUndo: true)))
}

@Test func replayRejectsInvalidSequencesAndRestoresValidMoves() throws {
    let setting = Setting(mode: .twoPlayers)
    #expect(throws: (any Error).self) {
        try Game.replay(
            setting: setting, points: [Point(y: 0, x: 0)], undone: false,
            picker: FirstGamePicker())
    }
    let restored = try Game.replay(
        setting: setting, points: [Point(y: 2, x: 4)], undone: false,
        picker: FirstGamePicker())
    #expect(restored.moves == [Move(color: .black, point: Point(y: 2, x: 4))])
    #expect(restored.turn == .white)
    #expect(restored.events.isEmpty)
}

@Test func resultTextAndRecordFieldsMatchGoForCPUAndTwoPlayerOutcomes() throws {
    let cases: [(Mode, Int, Int, Color, Color?, String, Bool)] = [
        (.twoPlayers, 3, 1, .black, .black, "プレイヤー1の勝ちです。", false),
        (.twoPlayers, 1, 3, .black, .white, "プレイヤー2の勝ちです。", false),
        (.twoPlayers, 2, 2, .black, nil, "引き分けです。", false),
        (.cpu, 3, 1, .black, .black, "あなたの勝ちです。", true),
        (.cpu, 1, 3, .black, .white, "あなたの負けです。", true),
        (.cpu, 1, 3, .white, .white, "あなたの勝ちです。", true),
        (.cpu, 2, 2, .black, nil, "引き分けです。", true),
    ]
    for (mode, black, white, player, winner, text, record) in cases {
        let game = resultGame()
        try game.start(Setting(mode: mode, endAnim: false))
        game.turn = player
        _ = game.takeEvents()
        try fillResultBoard(game, black: black, white: white)
        game.end()
        let events = game.takeEvents()
        #expect(
            events.contains(
                .gameResult(
                    winner: winner, player: record ? player : nil,
                    level: record ? .normal : nil)))
        #expect(
            events.contains(
                .viewMsgDlg(
                    title: "ゲーム終了",
                    text: "プレイヤー1 = \(black) プレイヤー2 = \(white)\n\(text)")))
    }
}

@Test func undoResultExcludesTheCPUGameFromRecords() throws {
    let game = resultGame()
    try game.start(Setting(endAnim: false))
    game.undone = true
    try fillResultBoard(game, black: 3, white: 1)
    game.end()
    let events = game.takeEvents()
    #expect(events.contains(.gameResult(winner: .black, player: nil, level: nil)))
    #expect(
        events.contains(
            .viewMsgDlg(
                title: "ゲーム終了",
                text: "プレイヤー1 = 3 プレイヤー2 = 1\nあなたの勝ちです。\n待ったを使ったので、戦績には数えません。")))
}

@Test func passMessagesUseTheModeAndPassKeepsTheCurrentTurn() throws {
    let cases: [(Mode, Color, String)] = [
        (.cpu, .black, "あなたはパスです。"),
        (.cpu, .white, "CPUはパスです。"),
        (.twoPlayers, .white, "プレイヤー2はパスです。"),
    ]
    for (mode, passed, expected) in cases {
        let game = resultGame()
        try game.start(Setting(mode: mode))
        _ = game.takeEvents()
        game.showPass(passed)
        #expect(game.takeEvents() == [.viewMsgDlg(title: "", text: expected)])
        #expect(game.turn == .black)
    }
}

@Test func undoAgainstTheCPUTakesBackTheMoveAndTheAnswer() throws {
    let game = resultGame()
    game.play(y: 2, x: 4)
    #expect(game.moves.count >= 2)
    _ = game.takeEvents()
    game.undo()
    #expect(game.turn == .black)
    #expect(game.moves.isEmpty)
    #expect(game.undone)
    let fresh = resultGame()
    fresh.undo()
    #expect(fresh.moves.isEmpty)
    #expect(!fresh.undone)
}

@Test func undoDoesNotChangeAnEndedGame() throws {
    let game = resultGame()
    try game.start(Setting(endAnim: false))
    try fillResultBoard(game, black: 3, white: 1)
    game.end()
    _ = game.takeEvents()
    game.undo()
    #expect(game.ended)
    #expect(game.moves.isEmpty)
    #expect(game.takeEvents().contains(.gameResult(winner: .black, player: .black, level: .normal)))
}

@Test func replayRestoresCPUPositionAndRejectsWrongTurnOutsideAndFinishedGames() throws {
    let setting = Setting(level: .weak, endAnim: false)
    let original = resultGame()
    try original.start(setting)
    original.play(y: 2, x: 4)
    let points = original.moves.map(\.point)
    let restored = try Game.replay(
        setting: setting, points: points, undone: false,
        picker: FirstGamePicker())
    #expect(restored.board == original.board)
    #expect(restored.turn == original.turn)
    #expect(restored.moves == original.moves)
    #expect(throws: (any Error).self) {
        try Game.replay(
            setting: setting, points: [Point(y: 2, x: 4)], undone: false,
            picker: FirstGamePicker())
    }
    #expect(throws: (any Error).self) {
        try Game.replay(
            setting: setting, points: [Point(y: 9, x: 9)], undone: false,
            picker: FirstGamePicker())
    }
    let finished = resultGame()
    try finished.start(Setting(mode: .twoPlayers, size: 6))
    while !finished.ended {
        let point = try #require(finished.board.legalMoves(finished.turn).first)
        finished.play(y: point.y, x: point.x)
    }
    let finishedPoints = finished.moves.map(\.point)
    #expect(throws: (any Error).self) {
        try Game.replay(
            setting: finished.setting, points: finishedPoints, undone: false,
            picker: FirstGamePicker())
    }
    let unfinished = Array(finishedPoints.dropLast(2))
    #expect(throws: Never.self) {
        try Game.replay(
            setting: finished.setting, points: unfinished, undone: false,
            picker: FirstGamePicker())
    }
}

@Test func continueWithRejectsIdentityChangesAndKeepsDisplayPreferences() throws {
    let base = Setting(mode: .twoPlayers)
    let altered = [
        Setting(mode: .cpu),
        Setting(mode: .twoPlayers, level: .strong),
        Setting(mode: .twoPlayers, player: .white),
        Setting(mode: .twoPlayers, size: 10),
    ]
    for setting in altered {
        let game = resultGame()
        try game.start(base)
        _ = game.takeEvents()
        #expect(!game.continueWith(setting))
        #expect(game.setting == base)
        #expect(game.takeEvents().isEmpty)
    }
    let game = resultGame()
    try game.start(base)
    let changed = Setting(mode: .twoPlayers, assist: .off, speed: .slow, endAnim: false)
    #expect(game.continueWith(changed))
    #expect(game.setting.assist == .off)
    #expect(game.setting.speed == .slow)
    #expect(!game.setting.endAnim)
}
