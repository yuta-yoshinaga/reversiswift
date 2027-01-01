/// A board coordinate in row then column order.
public struct Point: Sendable, Equatable, Hashable {
    /// Row from the top.
    public let y: Int
    /// Column from the left.
    public let x: Int

    /// Creates a board coordinate.
    public init(y: Int, x: Int) {
        self.y = y
        self.x = x
    }
}

/// Legal move marker, including ties for the largest capture count.
public enum Mark: Sendable, Equatable {
    /// Square is not a legal move.
    case none
    /// Legal move with fewer captures than the maximum.
    case legal
    /// Legal move tied for the maximum capture count.
    case best
}

/// One of the events understood by the Reversi page.
public enum Event: Sendable, Equatable {
    /// Draws a square, its stone, legal mark, and capture count.
    case drawSingle(point: Point, stone: Color?, mark: Mark, count: Int)
    /// Displays the current color message.
    case curColMsg(String)
    /// Displays the current stone count message.
    case curStsMsg(String)
    /// Displays a dialog title and body.
    case viewMsgDlg(title: String, text: String)
    /// Waits for a number of milliseconds.
    case wait(Int64)
    /// Marks the previous move, or clears the mark.
    case lastMove(Point?)
    /// Announces the winner and optional CPU record context.
    case gameResult(winner: Color?, player: Color?, level: Level?)
    /// Sends the formatted move history and undo availability.
    case moves(moves: String, canUndo: Bool)
}
