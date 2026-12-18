import Testing
@testable import TicklerCore

struct BusyInvalidationTests {
    @Test func startsDirty() {
        #expect(BusyInvalidation().isDirty)
    }

    @Test func finishedReadSettlesTheFlag() {
        var flag = BusyInvalidation()
        let read = flag.begin()
        flag.finish(read, stillDirty: false)
        #expect(!flag.isDirty)
        let retry = flag.begin()
        flag.finish(retry, stillDirty: true)
        #expect(flag.isDirty)
    }

    /// #80: a calendar change that arrives while the copy is being read survives the end of that read.
    @Test func invalidationDuringReadSurvives() {
        var flag = BusyInvalidation()
        let first = flag.begin()
        flag.finish(first, stillDirty: false)
        let read = flag.begin()
        flag.invalidate()
        flag.finish(read, stillDirty: false)
        #expect(flag.isDirty)
        let next = flag.begin()
        flag.finish(next, stillDirty: false)
        #expect(!flag.isDirty)
    }
}
