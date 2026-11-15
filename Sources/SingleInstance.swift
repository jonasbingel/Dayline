import AppKit

/// Only one Dayline at a time: a second launch (a new version, or a copy opened from Downloads) quits the
/// older ones, which would otherwise add a second line and menu bar item and hold the ⌃⌥⌘B hotkey.
@MainActor enum SingleInstance {
    static func quitOthers() {
        let me = NSRunningApplication.current
        // Only older copies, so two copies started at the same moment don't quit each other.
        func isOlder(_ app: NSRunningApplication) -> Bool {
            let mine = me.launchDate ?? .distantFuture, theirs = app.launchDate ?? .distantPast
            return theirs != mine ? theirs < mine : app.processIdentifier < me.processIdentifier
        }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.dayline")
            .filter { $0.processIdentifier != me.processIdentifier && isOlder($0) }
        guard !others.isEmpty else { return }
        others.forEach { $0.terminate() }
        // Wait until they are gone, so the hotkey is free when we register it; force it after 2 s.
        func wait(_ seconds: TimeInterval) {
            let deadline = Date().addingTimeInterval(seconds)
            while others.contains(where: { !$0.isTerminated }), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        wait(2)
        others.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
        wait(1)
    }
}
