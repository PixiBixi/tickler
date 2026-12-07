/// Lets a failure that repeats at every pass through once, until a pass goes through without it (#104).
public struct FailureLatch: Sendable {
    private var last: String?

    public init() {}

    /// The failure to show now: nil after a success, or when this same failure was already shown.
    public mutating func pass(_ failure: String?) -> String? {
        defer { last = failure }
        guard let failure, failure != last else { return nil }
        return failure
    }
}
