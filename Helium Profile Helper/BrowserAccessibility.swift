import ApplicationServices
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
        let profiles_order: [String]
        let info_cache: [String: Entry]
    }
    let profile: Profiles
}

func cycleProfile(_ step: Int, browser: AXUIElement, current: AXUIElement) throws -> AXUIElement? {
    let url = URL.applicationSupportDirectory
        .appending(path: "net.imput.helium/Local State")
    let profiles = try JSONDecoder().decode(LocalState.self, from: Data(contentsOf: url)).profile
    guard profiles.profiles_order.count > 1 else { return nil }
    let names = profiles.info_cache.mapValues(\.name)
    func profile(of window: AXUIElement) -> String? {
        guard window.value(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
              let title = window.value(kAXTitleAttribute) as? String else { return nil }
        return regularProfileID(title: title, names: names)
    }
    guard let active = profile(of: current) else {
        log.notice("Focused window has no unambiguous regular profile label.")
        return nil
    }
    guard let windows = browser.value(kAXWindowsAttribute) as? [AXUIElement] else {
        throw CocoaError(.featureUnsupported)
    }
    var open: [String: AXUIElement] = [:]
    for window in windows {
        if let key = profile(of: window), open[key] == nil { open[key] = window }
    }
    guard let key = adjacentProfile(active, step: step, ordered: profiles.profiles_order, open: Set(open.keys)),
          let target = open[key], browser.element(kAXFocusedWindowAttribute) == current,
          profile(of: current) == active, profile(of: target) == key else { return nil }
    if target.value(kAXMinimizedAttribute) as? Bool == true {
        try check(AXUIElementSetAttributeValue(target, kAXMinimizedAttribute as CFString, kCFBooleanFalse))
    }
    try check(AXUIElementPerformAction(target, kAXRaiseAction as CFString))
    try check(AXUIElementSetAttributeValue(target, kAXMainAttribute as CFString, kCFBooleanTrue))
    return target
}

private func check(_ error: AXError) throws {
    if error != .success { throw NSError(domain: "Accessibility", code: Int(error.rawValue)) }
}
