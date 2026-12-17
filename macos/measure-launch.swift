// Run with xcrun swift macos/measure-launch.swift after building the release bundle.
// Observe a fresh process from outside the app, without instrumenting the UI.
import CoreGraphics
import Foundation

let executable = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("build/Glassblade.app/Contents/MacOS/Glassblade")

func hasWindow(pid: Int32) -> Bool {
    let windows =
        CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID) as? [[String: Any]] ?? []
    return windows.contains { window in
        guard window[kCGWindowOwnerPID as String] as? Int32 == pid,
            window[kCGWindowLayer as String] as? Int == 0,
            let bounds = window[kCGWindowBounds as String] as? [String: CGFloat]
        else { return false }
        return (bounds["Width"] ?? 0) >= 680 && (bounds["Height"] ?? 0) >= 440
    }
}

let process = Process()
process.executableURL = executable
process.arguments = ["--preview"]  // Never restore a real account for launch measurements.
let start = ContinuousClock.now
try process.run()
while process.isRunning && start.duration(to: .now) < .seconds(10) {
    if hasWindow(pid: process.processIdentifier) {
        let elapsed = start.duration(to: .now)
        print("Process launch to on-screen window: \(elapsed)")
        process.terminate()
        process.waitUntilExit()
        exit(elapsed < .seconds(2) ? 0 : 1)
    }
    Thread.sleep(forTimeInterval: 0.01)
}
if process.isRunning { process.terminate() }
print("No Glassblade window observed within 10 seconds.")
exit(2)
