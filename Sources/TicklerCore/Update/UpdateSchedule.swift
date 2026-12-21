import Foundation

public enum UpdateSchedule {
    public static let interval: TimeInterval = 24 * 3600
    /// A check that ran a few minutes short of a day ago still counts as due: its write lands after the network round trip.
    public static let tolerance: TimeInterval = 5 * 60

    public static func isDue(lastChecked: Date?, now: Date) -> Bool {
        guard let lastChecked else { return true }
        return now.timeIntervalSince(lastChecked) >= interval - tolerance
    }
}
