/// Selects an index from a nonempty choice list for deterministic game tests.
public protocol Picker: Sendable {
    /// Returns a value in the range `0..<count`.
    func pick(_ count: Int) -> Int
}
