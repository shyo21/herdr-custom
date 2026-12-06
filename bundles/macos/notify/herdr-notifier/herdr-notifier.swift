// herdr-notifier: posts and removes Herdr's macOS notifications, and handles their clicks.
//  herdr-notifier post <tag> <title> <body> [<command> <args json>]   posts silently; the same tag replaces the earlier banner
//  herdr-notifier remove <tag>...                                     removes those banners from Notification Center
//  herdr-notifier list                                                prints the tags of its banners in Notification Center
//  herdr-notifier                                                     (macOS starts it for a click) runs the banner's command
//                                                                     with Herdr's CLI, then brings Herdr forward
// It lives in the app bundle "Herdr Notifier" in ~/Applications: macOS posts only from an app bundle, refused one under /tmp,
// and shows the banners under the bundle's name and icon.
import AppKit
import UserNotifications

let herdrID = "dev.herdr.app"
let center = UNUserNotificationCenter.current()
let args = Array(CommandLine.arguments.dropFirst())
let settingsHint = "시스템 설정 > 알림 > Herdr Notifier 에서 알림을 켜십시오"

func fail(_ s: String) -> Never {
    FileHandle.standardError.write(Data(("herdr-notifier: " + s + "\n").utf8))
    exit(1)
}

// Waits for a callback-style call; nil when it did not answer in time.
func waitFor<T>(_ seconds: Double, _ call: (@escaping (T) -> Void) -> Void) -> T? {
    let done = DispatchSemaphore(value: 0)
    var value: T?
    call { value = $0; done.signal() }
    return done.wait(timeout: .now() + seconds) == .timedOut ? nil : value
}

func authorize() {
    guard let status = waitFor(10, { done in center.getNotificationSettings { done($0.authorizationStatus) } }) else {
        fail("알림 설정을 읽지 못했습니다")
    }
    switch status {
    case .authorized, .provisional:
        return
    case .denied:
        fail("알림이 꺼져 있습니다. \(settingsHint)")
    case .notDetermined:
        // The permission prompt can stay hidden (a Focus mode, say), so the wait is bounded.
        guard let answer = waitFor(120, { done in center.requestAuthorization(options: [.alert]) { done(($0, $1)) } }) else {
            fail("알림 허용 창에 답이 없습니다. \(settingsHint)")
        }
        let (ok, error) = answer
        if !ok { fail("알림이 허용되지 않았습니다\(error.map { " (\($0.localizedDescription))" } ?? ""). \(settingsHint)") }
    @unknown default:
        fail("알 수 없는 알림 권한 상태입니다: \(status.rawValue)")
    }
}

func post(_ a: [String]) {
    guard a.count == 3 || a.count == 5 else { fail("사용법: herdr-notifier post <tag> <title> <body> [<command> <args json>]") }
    authorize()
    let content = UNMutableNotificationContent()
    content.title = a[1]
    content.body = a[2]
    if a.count == 5 {
        guard (try? JSONSerialization.jsonObject(with: Data(a[4].utf8))) is [String: Any] else {
            fail("명령 인자가 JSON 객체가 아닙니다: \(a[4])")
        }
        content.userInfo = ["command": a[3], "args": a[4]]
    }
    let request = UNNotificationRequest(identifier: a[0], content: content, trigger: nil)
    guard let result = waitFor(10, { (done: @escaping (Error?) -> Void) in center.add(request) { done($0) } }) else {
        fail("알림 센터가 답하지 않았습니다")
    }
    if let e = result { fail("알림을 올리지 못했습니다: \(e.localizedDescription)") }
}

func remove(_ tags: [String]) {
    guard !tags.isEmpty else { fail("사용법: herdr-notifier remove <tag>...") }
    center.removeDeliveredNotifications(withIdentifiers: tags)
    center.removePendingNotificationRequests(withIdentifiers: tags)
    // The removal has no completion; a query on the same center returns after it, so the process does not exit first.
    guard waitFor(10, { done in center.getDeliveredNotifications { done($0) } }) != nil else {
        fail("알림 센터가 답하지 않았습니다")
    }
}

func list() {
    guard let shown = waitFor(10, { done in center.getDeliveredNotifications { done($0) } }) else {
        fail("알림 센터가 답하지 않았습니다")
    }
    for n in shown { print(n.request.identifier) }
}

func log(_ line: String) {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/herdr-notifier.log")
    let stamp = ISO8601DateFormatter().string(from: Date())
    guard let h = try? FileHandle(forWritingTo: url) else {
        try? Data("\(stamp) \(line)\n".utf8).write(to: url)
        return
    }
    h.seekToEndOfFile()
    h.write(Data("\(stamp) \(line)\n".utf8))
    h.closeFile()
}

func bringHerdrForward(then: @escaping () -> Void) {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: herdrID) else {
        log("Herdr (\(herdrID)) not found")
        return then()
    }
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, e in
        if let e = e { log("activate failed: \(e.localizedDescription)") }
        then()
    }
}

final class Clicks: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.identifier
        let info = r.notification.request.content.userInfo
        if let command = info["command"] as? String, let json = info["args"] as? String {
            if let cli = NSWorkspace.shared.urlForApplication(withBundleIdentifier: herdrID)?
                .appendingPathComponent("Contents/MacOS/Herdr") {
                let p = Process()
                p.executableURL = cli
                p.arguments = ["do", command, json]
                do {
                    try p.run()
                    p.waitUntilExit()
                    log("click \(id): \(command) exit \(p.terminationStatus)")
                } catch {
                    log("click \(id): \(command) did not start: \(error.localizedDescription)")
                }
            } else {
                log("click \(id): Herdr (\(herdrID)) not found")
            }
        } else {
            log("click \(id)")
        }
        done()
        bringHerdrForward { exit(0) }
    }
}

switch args.first {
case "post":
    post(Array(args.dropFirst()))
case "remove":
    remove(Array(args.dropFirst()))
case "list":
    list()
case nil:
    // Started by macOS for a click: the response arrives once the app runs. Started by hand: none comes, so just
    // bring Herdr forward.
    let clicks = Clicks()
    center.delegate = clicks
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { bringHerdrForward { exit(0) } }
    app.run()
default:
    fail("모르는 명령입니다: \(args[0])")
}
