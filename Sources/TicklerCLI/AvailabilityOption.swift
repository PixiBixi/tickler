import ArgumentParser
import TicklerCore

/// `--availability`: how the reminder's calendar event shows; `default` follows Tickler.app's setting.
enum AvailabilityOption: String, CaseIterable, ExpressibleByArgument {
    case free
    case busy
    case `default`

    /// What the store keeps: nil follows the app's default.
    var stored: Reminder.Availability? {
        switch self {
        case .free: .free
        case .busy: .busy
        case .default: nil
        }
    }
}
