import AppKit
import ApplicationServices
import Carbon.HIToolbox
import OSLog

final class IncognitoShortcut {
    var onSwitch: ((AXUIElement, AXUIElement, CGPoint) -> Void)?
    var onWindowCreated: ((AXUIElement) -> Void)?
    var interceptScroll: ((NSEvent) -> Bool)?
    private var browser: AXUIElement?
    private var tap: CFMachPort?
    private var observer: AXObserver?
    private var cycle = PrivateCycle<AXUIElement>()

    func start(browser: AXUIElement, pid: pid_t) {
        self.browser = browser
        let context = Unmanaged.passUnretained(self).toOpaque()
        var watcher: AXObserver?
        let status = AXObserverCreate(pid, { _, element, notification, context in
            guard let context else { return }
            MainActor.assumeIsolated {
                let shortcut = Unmanaged<IncognitoShortcut>.fromOpaque(context).takeUnretainedValue()
                if notification as String == kAXWindowCreatedNotification {
                    shortcut.onWindowCreated?(element)
                } else {
                    shortcut.rememberFocus()
                }
            }
        }, &watcher)
        if status == .success, let watcher,
           AXObserverAddNotification(watcher, browser, kAXFocusedWindowChangedNotification as CFString, context) == .success {
            observer = watcher
            if AXObserverAddNotification(watcher, browser, kAXWindowCreatedNotification as CFString, context) != .success {
                log.error("Could not observe new Helium windows; using discovery order.")
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(watcher), .commonModes)
        } else { log.error("Could not observe Helium window focus for shortcut return.") }
        rememberFocus()
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.scrollWheel.rawValue),
                                callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let shortcut = Unmanaged<IncognitoShortcut>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated {
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = shortcut.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else if type == .scrollWheel, let scroll = NSEvent(cgEvent: event),
                          shortcut.interceptScroll?(scroll) == true {
                    return nil
                } else if type == .keyDown,
                          event.getIntegerValueField(.keyboardEventKeycode) == kVK_ANSI_Grave,
                          event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn]) == .maskCommand,
                          let browser = shortcut.browser,
                          browser.belongs(to: NSWorkspace.shared.frontmostApplication?.processIdentifier) {
                    if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                        let point = event.location
                        DispatchQueue.main.async { shortcut.route(browser, at: point) }
                    }
                    return nil
                }
                return Unmanaged.passUnretained(event)
            }
        }, userInfo: context)
        guard let tap else { log.error("Could not intercept Command-grave. Check Accessibility permission."); return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        tap = nil
        observer = nil
        browser = nil
    }

    private func rememberFocus() {
        guard let current = browser?.element(kAXFocusedWindowAttribute), let title = current.standardTitle else { return }
        do {
            if regularProfileID(title: title, names: try profileNames()) != nil { cycle.focusedNormal(current) }
        } catch { log.error("Could not identify focused profile: \(error.localizedDescription, privacy: .public)") }
    }

    private func route(_ browser: AXUIElement, at point: CGPoint) {
        guard self.browser == browser, browser.belongs(to: NSWorkspace.shared.frontmostApplication?.processIdentifier),
              let current = browser.element(kAXFocusedWindowAttribute) else { return }
        do {
            let names = try profileNames()
            guard let windows = browser.value(kAXWindowsAttribute) as? [AXUIElement] else {
                throw CocoaError(.featureUnsupported)
            }
            var normal: [AXUIElement] = [], incognito: [AXUIElement] = []
            for window in windows {
                guard let title = window.standardTitle else { continue }
                if title.hasSuffix(" - Helium (Incognito)"),
                   !names.values.contains(where: { title.hasSuffix(" - Helium - " + $0) }) {
                    incognito.append(window)
                } else if regularProfileID(title: title, names: names) != nil { normal.append(window) }
            }
            guard let target = cycle.next(from: current, normal: normal, incognito: incognito),
                  browser.belongs(to: NSWorkspace.shared.frontmostApplication?.processIdentifier),
                  browser.element(kAXFocusedWindowAttribute) == current else { return }
            if target.value(kAXMinimizedAttribute) as? Bool == true {
                let result = AXUIElementSetAttributeValue(target, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                guard result == .success else { throw NSError(domain: "Accessibility", code: Int(result.rawValue)) }
            }
            try target.raise()
            onSwitch?(current, target, point)
        } catch { log.error("Incognito shortcut failed: \(error.localizedDescription, privacy: .public)") }
    }
}
