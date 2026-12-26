import Foundation
import TicklerCore

@MainActor
extension AppModel {
    /// Fills series and skips missed occurrences; usually writes nothing. Off the main actor: the write waits for the
    /// CLI's lock, up to the 5 s busy timeout. What it wrote is loaded by its own reload, one run at a time.
    func topUpSeries(_ store: ReminderStore) {
        guard !toppingUp else {
            topUpAgain = true
            return
        }
        toppingUp = true
        Task {
            repeat {
                topUpAgain = false
                switch await Task.detached(operation: { Result { try store.topUpSeries() } }).value {
                case .success(true):
                    reload()
                    requestReconcile()
                case .success(false):
                    break
                case let .failure(error):
                    showError(String(describing: error))
                }
            } while topUpAgain
            toppingUp = false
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
