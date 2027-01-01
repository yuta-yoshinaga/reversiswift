/// Selects a legal move without changing the board.
enum CPU {
    static func choose(_ board: Board, level: Level, color: Color, budget: Int, picker: Picker)
        -> Point?
    {
        let moves = board.legalMoves(color)
        guard !moves.isEmpty else { return nil }
        let initial = picker.pick(moves.count)
        if level == .weak { return moves.indices.contains(initial) ? moves[initial] : nil }
        if level == .strong || level == .fairlyStrong {
            let best = Search.bestMoves(
                board, color: color,
                budget: Search.levelBudget(level, size: board.size, budget: budget))
            let selected = picker.pick(best.count)
            guard best.indices.contains(selected), moves.indices.contains(best[selected]) else {
                return nil
            }
            return moves[best[selected]]
        }
        let opponentCount = board.stoneCount(color.opponent)
        for point in moves.reversed() where board.captureCount(color, at: point) == opponentCount {
            return point
        }
        var near: [Point] = []
        var regular: [Point] = []
        for point in moves {
            if board.edgeTier(point) == 1 { near.append(point) } else { regular.append(point) }
        }
        let candidates = regular.isEmpty ? near : regular
        var fallback: Point?
        for point in candidates.reversed() where board.mark(color, at: point) == .best {
            fallback = point
            break
        }
        if fallback == nil {
            let pick = picker.pick(candidates.count)
            if candidates.indices.contains(pick) { fallback = candidates[pick] }
        }
        if regular.isEmpty {
            for point in near.reversed() where board.checkEdge(color, at: point) { return point }
        } else {
            for tier in [UInt8(0), 2, 3] {
                for point in regular.reversed() where board.edgeTier(point) == tier { return point }
            }
        }
        return fallback
    }
}
