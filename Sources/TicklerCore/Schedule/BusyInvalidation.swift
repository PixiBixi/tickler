/// Whether the busy copy must be read again (#80). A read that ends only settles the flag when no invalidation arrived
/// since it began: assigning a snapshot taken before the read would drop a calendar change received during it.
public struct BusyInvalidation: Sendable {
    public private(set) var isDirty = true
    private var generation = 0

    public init() {}

    /// Launch, wake, `EKEventStoreChanged` and a new calendar selection.
    public mutating func invalidate() {
        isDirty = true
        generation += 1
    }

    /// Taken before the read starts, then handed to `finish`.
    public func begin() -> Int {
        generation
    }

    /// `stillDirty` is the outcome of the read that began at `read`; a later invalidation keeps the flag set.
    public mutating func finish(_ read: Int, stillDirty: Bool) {
        guard read == generation else { return }
        isDirty = stillDirty
    }
}
