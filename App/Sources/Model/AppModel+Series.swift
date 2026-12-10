import Foundation
import TicklerCore

extension AppModel {
    /// Fills series and skips missed occurrences before the lists are read; usually writes nothing.
    /// A failure is shown but must not keep the lists from loading.
    func topUpSeries(_ store: ReminderStore) {
        do {
            try store.topUpSeries()
        } catch {
            showError(String(describing: error))
        }
    }

    /// Stops the series: its future occurrences go, the past and those edited on their own stay.
    func stopSeries(_ series: Series) {
        perform {
            try $0.stopSeries(series.id)
            return String(localized: "Stopped repeating: \(series.title)")
        }
    }
}
