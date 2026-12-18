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
    private var handoff: StripHandoff<AXUIElement>?
    private var swipe = Swipe()
    private var discovery: [AXUIElement] = []
    private let shortcut = IncognitoShortcut()

    func applicationDidFinishLaunching(_ notification: Notification) {
        shortcut.onSwitch = { [weak self] source, target, point in
            self?.continueSwiping(from: source, to: target, at: point)
        }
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
        shortcut.stop()
        reset()
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "net.imput.helium" else { return }
        let helium = AXUIElementCreateApplication(app.processIdentifier)
        browser = helium
        shortcut.start(browser: helium, pid: app.processIdentifier)
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel]
        ) { [weak self] event in self?.handle(event) }
        if monitor == nil { log.error("Could not start the global event monitor.") }
    }

    private func reset() {
        window = nil
        strip = nil
        armed = false
        waitingForReveal = false
        handoff = nil
        swipe = Swipe()
    }

    private func continueSwiping(from source: AXUIElement, to target: AXUIElement, at point: CGPoint) {
        guard let next = handoff?.continuing(from: source, to: target, cursor: point) else {
            reset()
            return
        }
        window = target
        strip = nil
        swipe = Swipe()
        handoff = next
    }

    private func handle(_ event: NSEvent) {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "net.imput.helium",
              let browser, let point = event.cgEvent?.location else { reset(); return }
        let reportedFocus = browser.element(kAXFocusedWindowAttribute)
        if let handoff {
            if handoff.keepsArm(focused: reportedFocus, cursor: point) {
                if event.type == .scrollWheel, event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty {
                    if event.phase.contains(.began) { swipe.begin() }
                    if !event.phase.intersection([.ended, .cancelled]).isEmpty { swipe = Swipe() }
                }
                // Raising a window can report the old focus (or no focus) for trailing events.
                guard reportedFocus == handoff.target else { return }
            } else {
                self.handoff = nil
            }
        }
        guard let focused = reportedFocus,
              let frame = focused.frame else {
            if handoff == nil { reset() }
            return
        }
        if window != focused { reset(); window = focused }
        let edge = isLeftRevealEdge(point, in: frame)
        if event.type != .scrollWheel && edge && !armed { armed = true; waitingForReveal = true }
        guard armed else { return }
        guard frame.contains(point),
              let hit = AXUIElementCreateSystemWide().hit(at: point),
              hit.belongs(to: NSWorkspace.shared.frontmostApplication?.processIdentifier),
              let region = hit.leftTabStrip(in: focused, frame: frame, at: point, known: strip) else {
            strip = nil
            if handoff != nil { return } // Retry the live hit test as the new strip appears.
            swipe = Swipe()
            // Zen's floating strip begins 8 points in, beyond the 6-point trigger.
            armed = edge || (waitingForReveal && frame.contains(point) &&
                             point.x < frame.minX + 8 && point.y >= frame.minY + 6)
            waitingForReveal = armed
            return
        }
        strip = region
        // Closing a tab can replace the AX node under a stationary pointer.
        // Remember the verified location, but still require a live strip hit for every delta.
        handoff = StripHandoff(source: focused, target: focused, point: point)
        waitingForReveal = false
        guard event.type == .scrollWheel else { return }
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty,
              !event.phase.isEmpty else { swipe = Swipe(); return }
        if event.phase.contains(.began) { swipe.begin() }
        if !event.phase.intersection([.ended, .cancelled]).isEmpty { swipe = Swipe(); return }
        let physicalX = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaX : event.scrollingDeltaX
        if let step = swipe.update(x: physicalX, y: event.scrollingDeltaY) {
            do {
                if let target = try cycleWindow(step, browser: browser, current: focused,
                                                discovery: &discovery) {
                    continueSwiping(from: focused, to: target, at: point)
                }
            }
            catch { log.error("Window switch failed: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
