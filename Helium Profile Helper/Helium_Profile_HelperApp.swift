import AppKit
import ApplicationServices
import OSLog

let log = Logger(subsystem: "com.dev.Helium-Profile-Helper", category: "helper")

@main
final class Helper: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Helper()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var monitor: Any?
    private var browser: AXUIElement?
    private var window: AXUIElement?
    private var strip: AXUIElement?
    private var armed = false
    private var waitingForReveal = false
    private var swipe = Swipe()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            log.notice("Waiting for Accessibility permission.")
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(updateBrowser),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        updateBrowser()
    }

    @objc private func updateBrowser() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        browser = nil
        reset()
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "net.imput.helium" else { return }
        browser = AXUIElementCreateApplication(app.processIdentifier)
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel]
        ) { [weak self] event in self?.handle(event) }
        if monitor == nil { log.error("Could not start the global event monitor.") }
    }

    private func reset() {
        window = nil
        strip = nil
        armed = false
        waitingForReveal = false
        swipe = Swipe()
    }

    private func handle(_ event: NSEvent) {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "net.imput.helium",
              let browser, let point = event.cgEvent?.location,
              let focused = browser.element(kAXFocusedWindowAttribute),
              let frame = focused.frame else { reset(); return }
        if window != focused { reset(); window = focused }
        let edge = isLeftRevealEdge(point, in: frame)
        if event.type != .scrollWheel && edge && !armed { armed = true; waitingForReveal = true }
        guard armed else { return }
        guard frame.contains(point),
              let hit = AXUIElementCreateSystemWide().hit(at: point),
              hit.belongs(to: NSWorkspace.shared.frontmostApplication?.processIdentifier),
              let region = hit.leftTabStrip(in: focused, frame: frame, at: point, known: strip) else {
            swipe = Swipe()
            strip = nil
            // Zen's floating strip begins 8 points in, beyond the 6-point trigger.
            armed = edge || (waitingForReveal && frame.contains(point) &&
                             point.x < frame.minX + 8 && point.y >= frame.minY + 6)
            waitingForReveal = armed
            return
        }
        strip = region
        waitingForReveal = false
        guard event.type == .scrollWheel else { return }
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty,
              !event.phase.isEmpty else { swipe = Swipe(); return }
        if event.phase.contains(.began) { swipe.begin() }
        if !event.phase.intersection([.ended, .cancelled]).isEmpty { swipe = Swipe(); return }
        let physicalX = event.scrollingDeltaX * (event.isDirectionInvertedFromDevice ? 1 : -1)
        if let step = swipe.update(x: physicalX, y: event.scrollingDeltaY) {
            do {
                if let target = try cycleProfile(step, browser: browser, current: focused) {
                    window = target
                    strip = nil
                }
            }
            catch { log.error("Profile switch failed: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
