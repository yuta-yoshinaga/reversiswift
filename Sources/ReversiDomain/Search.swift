/// Budgeted alpha-beta search used by stronger CPU levels.
enum Search {
    static let budget = 300_000
    private static let infinite = 1 << 30
    private static let stoneValue = 100_000

    struct Square {
        var at: Int
        var value: Int
        var corner: Int
    }

    final class Position {
        var cells: [UInt8]
        let width: Int
        var squares: [Square]
        var flipped: [Int] = []
        var budget: Int
        var exhausted = false

        init(board: Board, budget: Int) {
            let size = board.size
            width = size + 2
            cells = Array(repeating: 0, count: width * width)
            squares = []
            squares.reserveCapacity(size * size)
            self.budget = budget
            for y in 0..<size {
                for x in 0..<size {
                    let at = (y + 1) * width + x + 1
                    cells[at] = board.rawCell(at: y * size + x)
                    squares.append(Self.square(y, x, size, width))
                }
            }
            squares.sort {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.at < $1.at
            }
            flipped.reserveCapacity(size * size)
        }

        static func square(_ y: Int, _ x: Int, _ size: Int, _ width: Int) -> Square {
            let dy = min(y, size - 1 - y)
            let dx = min(x, size - 1 - x)
            let near = min(dy, dx)
            let far = max(dy, dx)
            let at = (y + 1) * width + x + 1
            var corner = -1
            let value: Int
            if far == 0 {
                value = 100
            } else if far == 1 {
                let cy = y > dy ? size - 1 : 0
                let cx = x > dx ? size - 1 : 0
                corner = (cy + 1) * width + cx + 1
                value = near == 1 ? -50 : -25
            } else if near == 0 {
                value = 8
            } else if near == 1 {
                value = -2
            } else {
                value = 1
            }
            return Square(at: at, value: value, corner: corner)
        }

        func legal(_ at: Int, _ color: Color) -> Bool {
            let own = UInt8(color.rawValue)
            let other = UInt8(color.opponent.rawValue)
            for dy in -1...1 {
                for dx in -1...1 where dy != 0 || dx != 0 {
                    let step = dy * width + dx
                    var i = at + step
                    guard cells[i] == other else { continue }
                    while cells[i] == other { i += step }
                    if cells[i] == own { return true }
                }
            }
            return false
        }

        func play(_ at: Int, _ color: Color) -> Bool {
            let mark = flipped.count
            let own = UInt8(color.rawValue)
            let other = UInt8(color.opponent.rawValue)
            for dy in -1...1 {
                for dx in -1...1 where dy != 0 || dx != 0 {
                    let step = dy * width + dx
                    var i = at + step
                    while cells[i] == other { i += step }
                    guard cells[i] == own else { continue }
                    i -= step
                    while i != at {
                        cells[i] = own
                        flipped.append(i)
                        i -= step
                    }
                }
            }
            guard flipped.count != mark else { return false }
            cells[at] = own
            return true
        }

        func undo(_ at: Int, _ color: Color, _ mark: Int) {
            let other = UInt8(color.opponent.rawValue)
            if flipped.count > mark {
                for i in mark..<flipped.count { cells[flipped[i]] = other }
                flipped.removeSubrange(mark..<flipped.count)
            }
            cells[at] = 0
        }

        func best(_ moves: [Int], _ color: Color) -> [Int] {
            let empty = squares.reduce(0) { $0 + (cells[$1.at] == 0 ? 1 : 0) }
            var order = Array(moves.indices)
            var best: [Int] = []
            for depth in 0..<empty {
                var equal: [Int] = []
                var value = -Search.infinite
                for index in order {
                    let at = moves[index]
                    let mark = flipped.count
                    _ = play(at, color)
                    let score = -search(color.opponent, depth, -Search.infinite, -(value - 1))
                    undo(at, color, mark)
                    if exhausted && depth > 0 { return best }
                    if score > value {
                        value = score
                        equal.removeAll(keepingCapacity: true)
                    }
                    if score == value { equal.append(index) }
                }
                best = equal
                var next = best
                next.reserveCapacity(order.count)
                for index in order where !best.contains(index) { next.append(index) }
                order = next
                if exhausted { break }
            }
            return best
        }

        func search(_ color: Color, _ depth: Int, _ alphaValue: Int, _ beta: Int) -> Int {
            if depth == 0 { return estimate(color) }
            budget -= squares.count
            exhausted = exhausted || budget < 0
            if exhausted { return 0 }
            var alpha = alphaValue
            var value = -Search.infinite
            var moved = false
            for square in squares {
                let at = square.at
                let mark = flipped.count
                if cells[at] != 0 || !play(at, color) { continue }
                moved = true
                value = max(value, -search(color.opponent, depth - 1, -beta, -alpha))
                undo(at, color, mark)
                if exhausted { return 0 }
                alpha = max(alpha, value)
                if alpha >= beta { break }
            }
            if moved { return value }
            if canMove(color.opponent) { return -search(color.opponent, depth, -beta, -alpha) }
            return stones(color) * Search.stoneValue
        }

        func estimate(_ color: Color) -> Int {
            budget -= squares.count
            exhausted = exhausted || budget < 0
            var value = 0
            var own = 0
            var other = 0
            for square in squares {
                let stone = cells[square.at]
                if stone == 0 {
                    if legal(square.at, color) { own += 1 }
                    if legal(square.at, color.opponent) { other += 1 }
                } else if stone == UInt8(color.rawValue) {
                    value += squareValue(square)
                } else {
                    value -= squareValue(square)
                }
            }
            return own == 0 && other == 0
                ? stones(color) * Search.stoneValue : value + 6 * (own - other)
        }

        func squareValue(_ square: Square) -> Int {
            square.corner >= 0 && cells[square.corner] != 0 ? 8 : square.value
        }

        func stones(_ color: Color) -> Int {
            var total = 0
            for square in squares {
                if cells[square.at] == UInt8(color.rawValue) {
                    total += 1
                } else if cells[square.at] != 0 {
                    total -= 1
                }
            }
            return total
        }

        func canMove(_ color: Color) -> Bool {
            for square in squares where cells[square.at] == 0 {
                if legal(square.at, color) { return true }
            }
            return false
        }
    }

    static func cpuBudget(_ moveNumber: Int) -> Int {
        300_000 >> min(max(moveNumber, 0), 62)
    }

    static func levelBudget(_ level: Level, size: Int, budget: Int) -> Int {
        level == .fairlyStrong ? min(budget, 100 * size * size) : budget
    }

    static func bestMoves(_ board: Board, color: Color, budget: Int) -> [Int] {
        let position = Position(board: board, budget: budget)
        let moves = board.legalMoves(color).map { ($0.y + 1) * position.width + $0.x + 1 }
        return position.best(moves, color)
    }
}
