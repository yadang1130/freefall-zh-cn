// Called by update-zh.sh only after signature verification, dry run and backup.
// Quit only the installed app, without Apple Events or a forced termination.
import AppKit

let files = FileManager.default
let destination = URL(fileURLWithPath: "/Applications/Freefall.app")
let stage = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let candidate = stage.appendingPathComponent("Freefall.app")
let previous = stage.appendingPathComponent("previous.app")

func installedProcesses() -> [NSRunningApplication] {
    NSRunningApplication.runningApplications(withBundleIdentifier: "ai.freefall.app").filter {
        !$0.isTerminated && $0.bundleURL?.path == destination.path
    }
}

func waitFor(_ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(15)
    while !condition() {
        if Date() >= deadline { return false }
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    }
    return true
}

func launch() -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    process.arguments = [destination.path]
    do { try process.run() } catch { return false }
    process.waitUntilExit()
    guard process.terminationStatus == 0,
          waitFor({ installedProcesses().contains(where: { $0.isFinishedLaunching }) }) else { return false }
    RunLoop.current.run(until: Date().addingTimeInterval(1))
    return !installedProcesses().isEmpty
}

func stop(_ reason: String) -> Never {
    FileHandle.standardError.write(Data(("安装停止。" + reason + "\n").utf8))
    exit(1)
}

let running = installedProcesses()
for app in running { _ = app.terminate() }
guard waitFor({ installedProcesses().isEmpty }) else { stop("请在任务结束后退出 Freefall 再重试。") }

do {
    if files.fileExists(atPath: destination.path) {
        try files.moveItem(at: destination, to: previous)
    }
    try files.moveItem(at: candidate, to: destination)
    if !launch() {
        guard installedProcesses().isEmpty else { stop("新版本尚未完成启动。请检查应用和备份。") }
        try files.moveItem(at: destination, to: candidate)
        throw CocoaError(.executableLoad)
    }
} catch {
    if files.fileExists(atPath: previous.path) && !files.fileExists(atPath: destination.path) {
        try files.moveItem(at: previous, to: destination)
        if !running.isEmpty { _ = launch() }
        stop("已放回原应用。\(error.localizedDescription)")
    }
    stop(error.localizedDescription)
}
// The zip in Application Support is the permanent backup.
if files.fileExists(atPath: previous.path) { try files.removeItem(at: previous) }
