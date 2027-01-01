/// One stone placed during a game.
public struct Move: Sendable, Equatable {
    /// The color that moved.
    public let color: Color
    /// The square that received the stone.
    public let point: Point

    /// Creates a recorded move.
    public init(color: Color, point: Point) {
        self.color = color
        self.point = point
    }
}

/// Mutable game state and the page events produced by its actions.
public final class Game {
    var board: Board
    /// Current validated settings.
    public private(set) var setting: Setting
    var turn: Color = .black
    /// Recorded moves in play order.
    public private(set) var moves: [Move] = []
    var events: [Event] = []
    /// Whether the result has been announced.
    public private(set) var ended = false
    /// Whether a move was taken back.
    public private(set) var undone = false
    private let picker: any Picker

    /// Creates a game with default settings and no pending events.
    public init(picker: any Picker) {
        self.picker = picker
        self.setting = Setting()
        do {
            self.board = try Board(size: 8)
        } catch {
            preconditionFailure("default board size is valid")
        }
    }

    /// Rebuilds an unfinished game from settings and its move coordinates.
    public static func replay(
        setting: Setting, points: [Point], undone: Bool,
        picker: any Picker
    ) throws -> Game {
        try setting.validate()
        let game = Game(picker: picker)
        game.setting = setting
        game.board = try Board(size: setting.size)
        let turn = try game.replayMoves(points)
        game.turn = turn
        if setting.mode == .cpu && turn != setting.player {
            throw GameError(message: "the CPU is to move")
        }
        guard game.canMove(turn) else { throw GameError(message: "the game is over") }
        game.undone = undone
        game.events.removeAll()
        return game
    }

    /// Returns and clears pending page events.
    public func takeEvents() -> [Event] {
        defer { events.removeAll() }
        return events
    }

    /// Starts a new game after validating its settings.
    public func start(_ setting: Setting) throws {
        try setting.validate()
        self.setting = setting
        reset()
    }

    /// Resets and redraws the current game.
    public func reset() {
        board = (try? Board(size: setting.size)) ?? board
        moves.removeAll()
        ended = false
        undone = false
        turn = setting.mode == .cpu ? setting.player : .black
        if turn == .white {
            let legal = board.legalMoves(.black)
            if !legal.isEmpty { place(.black, legal[picker.pick(legal.count)]) }
        }
        drawGame(setting.assist)
    }

    /// Applies display preferences and redraws if this is the same game.
    @discardableResult
    public func continueWith(_ setting: Setting) -> Bool {
        guard !ended, self.setting.mode == setting.mode, self.setting.level == setting.level,
            self.setting.player == setting.player, self.setting.size == setting.size
        else { return false }
        self.setting = setting
        redraw()
        return true
    }

    /// Redraws the current board and result, if the game has ended.
    public func redraw() {
        drawGame(ended ? .off : setting.assist)
        if ended { showResult() }
    }

    /// Plays the requested square for the current player, safely rejecting any invalid coordinate.
    public func play(y: Int, x: Int) {
        if !ended {
            if y >= 0 && x >= 0 && y < board.size && x < board.size {
                let point = Point(y: y, x: x)
                if board.mark(turn, at: point) != .none {
                    playLegal(point)
                } else {
                    showMessage("エラー", "そのマスには置けません。")
                }
            } else {
                showMessage("エラー", "そのマスには置けません。")
            }
        }
        showMoves()
    }

    /// Takes back the latest player move and redraws the game.
    public func undo() {
        if let keep = movesToKeep() {
            let points = moves.prefix(keep).map(\.point)
            if let next = try? replayMoves(Array(points)) {
                turn = next
                undone = true
            }
        }
        redraw()
    }

    private func playLegal(_ point: Point) {
        place(turn, point)
        if setting.assist == .on { drawAll(false) }
        showMove(point)
        let other = turn.opponent
        var cpuMoves = false
        if isOver() {
            end()
        } else if !canMove(other) {
            showPass(other)
            if setting.assist == .on { drawAll(true) }
        } else if setting.mode == .cpu {
            cpuMoves = true
        } else {
            turn = other
            if setting.assist == .on { drawAll(true) }
            drawChanges()
        }
        events.append(.wait(cpuMoves ? setting.playCPUInterval : 0))
        if cpuMoves { playCPU(other) }
    }

    private func playCPU(_ color: Color) {
        var number = 0
        while true {
            guard
                let point = CPU.choose(
                    board, level: setting.level, color: color,
                    budget: Search.cpuBudget(number), picker: picker)
            else { return }
            place(color, point)
            showMove(point)
            if setting.assist == .on { drawAll(true) }
            if isOver() {
                end()
                return
            }
            if canMove(turn) { return }
            showPass(turn)
            number += 1
        }
    }

    private func end() {
        ended = true
        if setting.endAnim { animateEnd() }
        events.append(.wait(0))
        showResult()
        if setting.endAnim { showTurnAndScore() }
    }

    private func animateEnd() {
        var black = board.stoneCount(.black)
        var white = board.stoneCount(.white)
        events.append(.curColMsg(""))
        events.append(.curStsMsg(""))
        events.append(.wait(setting.endInterval))
        let points = allPoints()
        for point in points { try? board.setForcibly(nil, at: point) }
        drawAll(false)
        events.append(.lastMove(nil))
        let last = board.size - 1
        for point in points {
            if black == 0 && white == 0 { break }
            if black > 0 {
                black -= 1
                try? board.setForcibly(.black, at: point)
                draw(point)
            }
            if white > 0 {
                white -= 1
                let mirrored = Point(y: last - point.y, x: last - point.x)
                try? board.setForcibly(.white, at: mirrored)
                draw(mirrored)
            }
            events.append(.wait(setting.endDrawInterval))
        }
    }

    private func replayMoves(_ points: [Point]) throws -> Color {
        board = try Board(size: setting.size)
        moves.removeAll()
        var color = Color.black
        for (index, point) in points.enumerated() {
            color = canMove(color) ? color : color.opponent
            guard board.mark(color, at: point) != .none else {
                throw GameError(message: "move \(index + 1) is illegal")
            }
            place(color, point)
            color = color.opponent
        }
        return canMove(color) ? color : color.opponent
    }

    private func place(_ color: Color, _ point: Point) {
        try? board.play(color, at: point)
        moves.append(Move(color: color, point: point))
    }
    private func canMove(_ color: Color) -> Bool { !board.legalMoves(color).isEmpty }
    private func isOver() -> Bool { !canMove(.black) && !canMove(.white) }
    private func movesToKeep() -> Int? {
        guard !ended else { return nil }
        return moves.lastIndex { setting.mode == .twoPlayers || $0.color == turn }
    }
    private func allPoints() -> [Point] {
        (0..<board.size).flatMap { y in (0..<board.size).map { Point(y: y, x: $0) } }
    }
    private func draw(_ point: Point) {
        events.append(
            .drawSingle(
                point: point, stone: board.stone(at: point), mark: board.mark(turn, at: point),
                count: board.captureCount(turn, at: point) ?? 0))
    }
    private func drawAll(_ marks: Bool) {
        for point in allPoints() {
            if marks {
                draw(point)
            } else {
                events.append(
                    .drawSingle(point: point, stone: board.stone(at: point), mark: .none, count: 0))
            }
        }
    }
    private func drawGame(_ assist: Assist) {
        drawAll(true)
        drawAll(assist == .on)
        showLastMove()
        showMoves()
        showTurnAndScore()
    }
    private func showMove(_ point: Point) {
        draw(point)
        showLastMove()
        drawChanges()
    }
    private func drawChanges() {
        for point in allPoints() where board.stone(at: point) != board.oldStone(at: point) {
            events.append(.wait(setting.playDrawInterval))
            draw(point)
        }
        showTurnAndScore()
    }
    private func showTurnAndScore() {
        let name =
            setting.mode == .cpu ? "あなたはプレイヤー\(turn.rawValue)です " : "プレイヤー\(turn.rawValue)の番です "
        events.append(.curColMsg(name))
        events.append(
            .curStsMsg("プレイヤー1 = \(board.stoneCount(.black)) プレイヤー2 = \(board.stoneCount(.white))"))
    }
    private func showLastMove() {
        events.append(.lastMove(ended && setting.endAnim ? nil : moves.last?.point))
    }
    private func showMoves() {
        let names = moves.map { move in
            // A board has at most 20 columns.
            let column = Character(UnicodeScalar(UInt8(ascii: "a") + UInt8(move.point.x)))
            return "\(move.color.rawValue)\(column)\(move.point.y + 1)"
        }
        events.append(.moves(moves: names.joined(separator: " "), canUndo: movesToKeep() != nil))
    }
    private func showPass(_ color: Color) {
        let text: String
        if setting.mode == .cpu {
            text = color == turn ? "あなたはパスです。" : "CPUはパスです。"
        } else {
            text = "プレイヤー\(color.rawValue)はパスです。"
        }
        showMessage("", text)
    }
    private func showMessage(_ title: String, _ text: String) {
        events.append(.viewMsgDlg(title: title, text: text))
    }
    private func showResult() {
        let black = board.stoneCount(.black)
        let white = board.stoneCount(.white)
        let winner: Color? = black == white ? nil : (black > white ? .black : .white)
        let text: String
        if let winner {
            if setting.mode == .twoPlayers {
                text = "プレイヤー\(winner.rawValue)の勝ちです。"
            } else {
                text = winner == turn ? "あなたの勝ちです。" : "あなたの負けです。"
            }
        } else {
            text = "引き分けです。"
        }
        let record = setting.mode == .cpu && !undone
        events.append(
            .gameResult(
                winner: winner, player: record ? turn : nil, level: record ? setting.level : nil))
        let suffix = setting.mode == .cpu && undone ? "\n待ったを使ったので、戦績には数えません。" : ""
        showMessage("ゲーム終了", "プレイヤー1 = \(black) プレイヤー2 = \(white)\n\(text)\(suffix)")
    }
}
