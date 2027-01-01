import ReversiDomain

/// Picks a random index from a nonempty choice list.
public struct RandomPicker: Picker {
    /// Creates a random picker.
    public init() {}

    /// Returns an index in the supplied range.
    public func pick(_ count: Int) -> Int {
        guard count > 0 else { return 0 }
        var generator = SystemRandomNumberGenerator()
        return Int.random(in: 0..<count, using: &generator)
    }
}
