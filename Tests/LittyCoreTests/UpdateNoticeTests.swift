import Testing
@testable import LittyCore

@Suite("Update Notice")
struct UpdateNoticeTests {
    private let running = ReleaseVersion(major: 0, minor: 1, patch: 4)
    private let next = ReleaseVersion(major: 0, minor: 2, patch: 0)
    private let later = ReleaseVersion(major: 0, minor: 10, patch: 0)

    private func relaunch(_ notice: UpdateNotice, running: ReleaseVersion) -> UpdateNotice {
        UpdateNotice(
            runningVersion: running,
            savedAvailableVersion: notice.availableVersion?.description,
            savedSeenVersion: notice.seenVersion?.description
        )
    }

    @Test func `Dot shows only for a version newer than the running one`() {
        var notice = UpdateNotice(runningVersion: running)
        #expect(!notice.showsDot(autoCheckEnabled: true))
        notice.recordLatest(running, isVisibleToUser: false)
        #expect(!notice.showsDot(autoCheckEnabled: true))
        notice.recordLatest(next, isVisibleToUser: false)
        #expect(notice.showsDot(autoCheckEnabled: true))
    }

    @Test func `Seen version stays quiet across rechecks and relaunch but remains available`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(next, isVisibleToUser: false)
        notice.markSeen()
        notice.recordLatest(next, isVisibleToUser: false)
        #expect(!notice.showsDot(autoCheckEnabled: true))

        let relaunched = relaunch(notice, running: running)
        #expect(!relaunched.showsDot(autoCheckEnabled: true))
        #expect(relaunched.availableVersion == next)
    }

    @Test func `Newer version brings the dot back after an older one was seen`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(next, isVisibleToUser: true)
        #expect(!notice.showsDot(autoCheckEnabled: true))
        notice.recordLatest(later, isVisibleToUser: false)
        #expect(notice.showsDot(autoCheckEnabled: true))
    }

    @Test func `Withdrawn release does not bring the dot back for an older version`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(later, isVisibleToUser: true)
        notice.recordLatest(next, isVisibleToUser: true)
        #expect(notice.seenVersion == later)
        #expect(!notice.showsDot(autoCheckEnabled: true))
    }

    @Test func `Unseen update survives relaunch until that version or newer is running`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(next, isVisibleToUser: false)
        #expect(relaunch(notice, running: running).showsDot(autoCheckEnabled: true))
        for installed in [next, later] {
            let updated = relaunch(notice, running: installed)
            #expect(updated.availableVersion == nil)
            #expect(!updated.showsDot(autoCheckEnabled: true))
        }
    }

    @Test func `Disabled daily check never shows the dot`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(next, isVisibleToUser: false)
        #expect(!notice.showsDot(autoCheckEnabled: false))
    }

    @Test func `Unreadable release answer keeps a known update and damaged saved values are ignored`() {
        var notice = UpdateNotice(runningVersion: running)
        notice.recordLatest(next, isVisibleToUser: false)
        notice.recordLatest(nil, isVisibleToUser: false)
        #expect(notice.availableVersion == next)

        let damaged = UpdateNotice(runningVersion: running, savedAvailableVersion: "latest", savedSeenVersion: "")
        #expect(damaged == UpdateNotice(runningVersion: running))
    }
}
