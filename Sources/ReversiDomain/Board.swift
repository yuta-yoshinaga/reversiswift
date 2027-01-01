/// A board with cached legal moves and stone counts for both colors.
public struct Board: Sendable, Equatable {
    private static let directions: [(Int, Int)] = [
        (-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1),
    ]
    private var cells: [Color?]
    private var old: [Color?]
    private var blackMarks: [Mark]
    private var whiteMarks: [Mark]
    private var blackCounts: [Int]
    private var whiteCounts: [Int]
    private var blackMoves: [Point]
    private var whiteMoves: [Point]
    private var blackStones: Int
    private var whiteStones: Int

    /// Board side length.
    public let size: Int

    /// Creates a board of size 6 through 20 with the four starting stones.
    public init(size: Int) throws {
        guard (6...20).contains(size) else {
            throw GameError(message: "board size \(size) is outside 6-20")
        }
        self.size = size
        let area = size * size
        self.cells = Array(repeating: nil, count: area)
        self.old = Array(repeating: nil, count: area)
        self.blackMarks = Array(repeating: .none, count: area)
        self.whiteMarks = Array(repeating: .none, count: area)
        self.blackCounts = Array(repeating: 0, count: area)
        self.whiteCounts = Array(repeating: 0, count: area)
        self.blackMoves = []
        self.whiteMoves = []
        self.blackStones = 0
        self.whiteStones = 0
        let center = size / 2
        self.cells[(center - 1) * size + center - 1] = .black
        self.cells[(center - 1) * size + center] = .white
        self.cells[center * size + center - 1] = .white
        self.cells[center * size + center] = .black
        recalculate()
        self.old = self.cells
    }

    /// Returns the stone at a square, or nil for an empty or off-board square.
    public func stone(at point: Point) -> Color? {
        guard let i = index(point) else { return nil }
        return cells[i]
    }

    /// Returns the stone at a square before the last board change.
    public func oldStone(at point: Point) -> Color? {
        guard let i = index(point) else { return nil }
        return old[i]
    }

    /// Returns whether a square is legal and whether it ties for maximum captures.
    public func mark(_ color: Color, at point: Point) -> Mark {
        guard let i = index(point) else { return .none }
        return marks(color)[i]
    }

    /// Returns captures for a move, or nil off board.
    public func captureCount(_ color: Color, at point: Point) -> Int? {
        guard let i = index(point) else { return nil }
        return counts(color)[i]
    }

    /// Returns legal moves in row-major order.
    public func legalMoves(_ color: Color) -> [Point] {
        color == .black ? blackMoves : whiteMoves
    }

    /// Returns the number of stones of a color.
    public func stoneCount(_ color: Color) -> Int {
        color == .black ? blackStones : whiteStones
    }

    /// Places a legal stone and updates move caches and counts.
    public mutating func play(_ color: Color, at point: Point) throws {
        guard let i = index(point) else { throw GameError(message: "square is outside the board") }
        guard marks(color)[i] != .none else {
            throw GameError(message: "square is not a legal move")
        }
        var flipped: [Int]? = []
        _ = flips(point, color, captured: &flipped)
        old = cells
        cells[i] = color
        for captured in flipped ?? [] { cells[captured] = color }
        recalculate()
    }

    /// Replaces one square without flipping stones or refreshing caches and counts.
    public mutating func setForcibly(_ color: Color?, at point: Point) throws {
        guard let i = index(point) else { throw GameError(message: "square is outside the board") }
        old = cells
        cells[i] = color
    }

    /// Reports whether this square on a corner edge has a safe uninterrupted line.
    public func checkEdge(_ color: Color, at point: Point) -> Bool {
        guard index(point) != nil else { return false }
        let n = size
        let cases: [(Bool, Int, Int)] = [
            (point.y == 0 && point.x == 1, 0, 1), (point.y == 1 && point.x == 0, 1, 0),
            (point.y == 1 && point.x == 1, 1, 1), (point.y == 0 && point.x == n - 2, 0, -1),
            (point.y == 1 && point.x == n - 1, 1, 0), (point.y == 1 && point.x == n - 2, 1, -1),
            (point.y == n - 2 && point.x == 0, -1, 0), (point.y == n - 1 && point.x == 1, 0, 1),
            (point.y == n - 2 && point.x == 1, -1, 1),
            (point.y == n - 2 && point.x == n - 1, -1, 0),
            (point.y == n - 1 && point.x == n - 2, 0, -1),
            (point.y == n - 2 && point.x == n - 2, -1, -1),
        ]
        for (matches, dy, dx) in cases where matches {
            var y = point.y
            var x = point.x
            var foundOwn = false
            var foundOpponent = false
            while inBounds(y, x) {
                switch cells[y * n + x] {
                case .some(let stone) where stone == color: foundOwn = true
                case .none where foundOwn: break
                case .some where foundOwn: foundOpponent = true
                default: break
                }
                if cells[y * n + x] == nil && foundOwn { break }
                y += dy
                x += dx
            }
            if foundOwn && !foundOpponent { return true }
        }
        return false
    }

    /// Returns the edge tier, or nil for interior and off-board squares.
    public func edgeTier(_ point: Point) -> UInt8? {
        let y = point.y
        let x = point.x
        let n = size
        guard y >= 0, x >= 0, y < n, x < n else { return nil }
        if (y == 0 || y == n - 1) && (x == 0 || x == n - 1) { return 0 }
        if ((y == 0 || y == n - 1) && (x == 1 || x == n - 2))
            || ((x == 0 || x == n - 1) && (y == 1 || y == n - 2))
            || ((y == 1 || y == n - 2) && (x == 1 || x == n - 2))
        {
            return 1
        }
        if ((y == 0 || y == n - 1) && (x == 2 || x == n - 3))
            || ((x == 0 || x == n - 1) && (y == 2 || y == n - 3))
            || ((y == 2 || y == n - 3) && (x == 2 || x == n - 3))
        {
            return 2
        }
        if ((y == 0 || y == n - 1) && x >= 3 && x <= n - 4)
            || ((x == 0 || x == n - 1) && y >= 3 && y <= n - 4)
        {
            return 3
        }
        return nil
    }

    func rawCell(at index: Int) -> UInt8 {
        guard index >= 0, index < cells.count else { return 0 }
        return UInt8(cells[index]?.rawValue ?? 0)
    }

    private func index(_ point: Point) -> Int? {
        guard point.y >= 0, point.x >= 0, point.y < size, point.x < size else { return nil }
        return point.y * size + point.x
    }

    private func inBounds(_ y: Int, _ x: Int) -> Bool {
        y >= 0 && x >= 0 && y < size && x < size
    }

    private func marks(_ color: Color) -> [Mark] { color == .black ? blackMarks : whiteMarks }
    private func counts(_ color: Color) -> [Int] { color == .black ? blackCounts : whiteCounts }

    mutating func recalculate() {
        blackMarks = Array(repeating: .none, count: cells.count)
        whiteMarks = Array(repeating: .none, count: cells.count)
        blackCounts = Array(repeating: 0, count: cells.count)
        whiteCounts = Array(repeating: 0, count: cells.count)
        blackMoves.removeAll(keepingCapacity: true)
        whiteMoves.removeAll(keepingCapacity: true)
        blackStones = 0
        whiteStones = 0
        var maxima = [0, 0]
        for y in 0..<size {
            for x in 0..<size {
                let i = y * size + x
                if let stone = cells[i] {
                    if stone == .black { blackStones += 1 } else { whiteStones += 1 }
                } else {
                    let point = Point(y: y, x: x)
                    var noCapture: [Int]? = nil
                    let blackAmount = flips(point, .black, captured: &noCapture)
                    if blackAmount > 0 {
                        blackMarks[i] = .legal
                        blackCounts[i] = blackAmount
                        blackMoves.append(point)
                        maxima[0] = max(maxima[0], blackAmount)
                    }
                    let whiteAmount = flips(point, .white, captured: &noCapture)
                    if whiteAmount > 0 {
                        whiteMarks[i] = .legal
                        whiteCounts[i] = whiteAmount
                        whiteMoves.append(point)
                        maxima[1] = max(maxima[1], whiteAmount)
                    }
                }
            }
        }
        for i in cells.indices {
            if blackMarks[i] != .none && blackCounts[i] == maxima[0] { blackMarks[i] = .best }
            if whiteMarks[i] != .none && whiteCounts[i] == maxima[1] { whiteMarks[i] = .best }
        }
    }

    private func flips(_ point: Point, _ color: Color, captured: inout [Int]?) -> Int {
        guard let i = index(point), cells[i] == nil else { return 0 }
        var total = 0
        for (dy, dx) in Self.directions {
            var y = point.y + dy
            var x = point.x + dx
            var count = 0
            while inBounds(y, x) && cells[y * size + x] == color.opponent {
                count += 1
                y += dy
                x += dx
            }
            if count > 0 && inBounds(y, x) && cells[y * size + x] == color {
                total += count
                if captured != nil {
                    var scanY = y
                    var scanX = x
                    for _ in 0..<count {
                        scanY -= dy
                        scanX -= dx
                        captured?.append(scanY * size + scanX)
                    }
                }
            }
        }
        return total
    }
}
