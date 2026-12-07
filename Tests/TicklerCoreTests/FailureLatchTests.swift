import Testing
@testable import TicklerCore

struct FailureLatchTests {
    /// #104: a failure that repeats at every pass shows once, until a pass goes through without it.
    @Test func showsARepeatedFailureOnce() {
        var latch = FailureLatch()
        #expect(latch.pass("disk I/O error") == "disk I/O error")
        #expect(latch.pass("disk I/O error") == nil)
        #expect(latch.pass(nil) == nil)
        #expect(latch.pass("disk I/O error") == "disk I/O error")
    }

    @Test func aDifferentFailureShowsAtOnce() {
        var latch = FailureLatch()
        #expect(latch.pass("locked") == "locked")
        #expect(latch.pass("corrupt") == "corrupt")
    }
}
