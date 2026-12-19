import ApplicationServices
import AppKit
import Foundation
import OSLog

extension AXUIElement {
    func belongs(to pid: pid_t?) -> Bool {
        var owner: pid_t = 0
        return AXUIElementGetPid(self, &owner) == .success && owner == pid
    }

    func value(_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &result) == .success else { return nil }
        return result
    }

    func element(_ key: String) -> AXUIElement? {
        guard let item = value(key), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        return (item as! AXUIElement)
    }

    var frame: CGRect? {
        guard let p = value(kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func hit(at point: CGPoint) -> AXUIElement? {
        var node: AXUIElement?
        guard AXUIElementCopyElementAtPosition(self, Float(point.x), Float(point.y), &node) == .success
        else { return nil }
        return node
    }

    func leftTabStrip(in window: AXUIElement, frame: CGRect, at point: CGPoint,
                      known: AXUIElement?) -> AXUIElement? {
        var node: AXUIElement? = self
        var region: AXUIElement?
        for _ in 0..<32 {
            guard let item = node else { break }
            if item == window { return region }
            let role = item.value(kAXRoleAttribute) as? String
            if role == "AXWebArea" || role == kAXWindowRole { return nil }
            if item == known, item.frame?.contains(point) == true { return item }
            if region == nil, let r = item.frame, r.contains(point),
               r.minX <= frame.minX + 24, r.maxX < frame.maxX,
               (r.height > frame.height / 2 ||
                (role == kAXTabGroupRole && r.height > r.width)),
               item.containsBrowserTabGroup(in: r) {
                region = item
            }
            node = item.element(kAXParentAttribute)
        }
        return nil
    }

    private func containsBrowserTabGroup(in region: CGRect) -> Bool {
        var queue = [self], index = 0
        while index < queue.count && index < 100 {
            let item = queue[index]
            index += 1
            let role = item.value(kAXRoleAttribute) as? String
            if role == kAXTabGroupRole, let tabs = item.frame,
               abs(tabs.minX - region.minX) <= 24, abs(tabs.maxX - region.maxX) <= 24 {
                return true
            }
            if role != "AXWebArea", let children = item.value(kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: children.prefix(100 - min(100, queue.count)))
            }
        }
        return false
    }
}

private struct LocalState: Decodable {
    struct Profiles: Decodable {
        struct Entry: Decodable { let name: String }
        let info_cache: [String: Entry]
    }
    let profile: Profiles
}

private func visibleFrames(for pid: pid_t) -> [CGRect]? {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                kCGNullWindowID) as? [[String: Any]] else { return nil }
    var frames: [CGRect] = []
    for row in list {
        guard row[kCGWindowOwnerPID as String] as? Int32 == pid,
              row[kCGWindowLayer as String] as? Int == 0,
              row[kCGWindowAlpha as String] as? Double != 0 else { continue }
        guard let bounds = row[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
        frames.append(frame)
    }
    return frames
}

func profileNames() throws -> [String: String] {
    let url = URL.applicationSupportDirectory
        .appending(path: "net.imput.helium/Local State")
    let profiles = try JSONDecoder().decode(LocalState.self, from: Data(contentsOf: url)).profile
    return profiles.info_cache.mapValues(\.name)
}

extension AXUIElement {
    var standardTitle: String? {
        guard value(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole else { return nil }
        return value(kAXTitleAttribute) as? String
    }

    func raise() throws { try check(AXUIElementPerformAction(self, kAXRaiseAction as CFString)) }
}

func cycleWindow(_ step: Int, browser: AXUIElement, current: AXUIElement,
                 discovery: inout WindowOrder<AXUIElement>) throws -> AXUIElement? {
    guard let app = NSWorkspace.shared.frontmostApplication, browser.belongs(to: app.processIdentifier),
          let visible = visibleFrames(for: app.processIdentifier) else { return nil }
    let names = try profileNames()
    func profile(_ window: AXUIElement) -> String? {
        window.standardTitle.flatMap { regularProfileID(title: $0, names: names) }
    }
    guard profile(current) != nil else {
        log.notice("Focused window has no unambiguous regular profile label.")
        return nil
    }
    guard let windows = browser.value(kAXWindowsAttribute) as? [AXUIElement] else {
        throw CocoaError(.featureUnsupported)
    }
    discovery.sync(frontToBack: windows)
    let frames = discovery.windows.compactMap { window -> (id: AXUIElement, frame: CGRect)? in
        guard window.value(kAXMinimizedAttribute) as? Bool == false,
              let frame = window.frame else { return nil }
        return (window, frame)
    }
    let eligible = frames.compactMap { entry -> (id: AXUIElement, profile: String)? in
        // AX also lists other Spaces. If equal frames cannot be reconciled, skip the group.
        guard visible.filter({ $0 == entry.frame }).count == frames.filter({ $0.frame == entry.frame }).count,
              let key = profile(entry.id) else { return nil }
        return (entry.id, key)
    }
    guard let target = adjacentWindow(current, step: step, windows: eligible),
          app.isActive, browser.element(kAXFocusedWindowAttribute) == current else { return nil }
    try target.raise()
    return target
}

private func check(_ error: AXError) throws {
    if error != .success { throw NSError(domain: "Accessibility", code: Int(error.rawValue)) }
}
