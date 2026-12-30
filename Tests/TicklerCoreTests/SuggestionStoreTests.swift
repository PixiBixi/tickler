import Foundation
import Testing
@testable import TicklerCore

struct SuggestionStoreTests {
    @Test func dismissedSuggestionsAreKept() throws {
        let path = Fixture.temporaryDatabasePath()
        let first = "https://gitlab.example.com/acme/ingress/-/merge_requests/1"
        let second = "https://github.com/acme/ingress/pull/2"
        let store = try Fixture.store(path: path)
        #expect(try store.dismissedSuggestions().isEmpty)
        try store.dismissSuggestions([first])
        try store.dismissSuggestions([first, second])
        #expect(try Fixture.store(path: path).dismissedSuggestions() == [first, second])
    }
}
