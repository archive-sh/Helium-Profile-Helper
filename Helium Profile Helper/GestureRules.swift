import CoreGraphics

func isLeftRevealEdge(_ p: CGPoint, in window: CGRect) -> Bool {
    p.x >= window.minX - 6 && p.x < window.minX + 6 &&
        p.y >= window.minY + 6 && p.y < window.maxY
}

struct StripHandoff<Window: Equatable> {
    let source: Window
    let target: Window
    let point: CGPoint

    func keepsArm(focused: Window?, cursor: CGPoint) -> Bool {
        cursor == point && (focused == nil || focused == source || focused == target)
    }

    func continuing(from current: Window, to next: Window, cursor: CGPoint) -> Self? {
        guard current == target, cursor == point else { return nil }
        return Self(source: current, target: next, point: point)
    }
}

struct ScrollCapture {
    private var horizontal: Bool?

    mutating func intercept(x: Double, y: Double, began: Bool, momentum: Bool, overStrip: Bool) -> Bool {
        if began { horizontal = nil }
        if !momentum, horizontal == nil, x != 0 || y != 0 {
            horizontal = overStrip && abs(x) > 1.5 * abs(y)
        }
        return horizontal == true
    }
}

struct Swipe {
    private(set) var isListening = false
    private var dx = 0.0, dy = 0.0

    mutating func begin() { self = Swipe(); isListening = true }

    mutating func update(x: Double, y: Double) -> Int? {
        guard isListening else { return nil }
        dx += x
        dy += y
        if abs(dy) >= 12 && abs(dy) >= abs(dx) { isListening = false }
        guard isListening, abs(dx) >= 32, abs(dx) > 1.5 * abs(dy) else { return nil }
        isListening = false
        return dx < 0 ? -1 : 1
    }
}

func regularProfileID(title: String, names: [String: String]) -> String? {
    // Chromium appends the private-mode annotation after the entire browser title.
    guard ![" (Incognito)", " (Guest)", " (Isolated)"].contains(where: title.hasSuffix) else { return nil }
    let matches = names.filter { !$0.value.isEmpty && title.hasSuffix(" - Helium - " + $0.value) }
    if matches.isEmpty, names.count == 1, title.hasSuffix(" - Helium") { return names.first?.key }
    return matches.count == 1 ? matches.first?.key : nil
}

struct WindowOrder<ID: Equatable> {
    private(set) var windows: [ID] = []

    mutating func created(_ id: ID) {
        if !windows.contains(id) { windows.append(id) }
    }

    mutating func sync(frontToBack: [ID]) {
        windows.removeAll { !frontToBack.contains($0) }
        for id in frontToBack.reversed() { created(id) }
    }
}

func adjacentWindow<ID: Equatable>(_ current: ID, step: Int, windows: [(id: ID, profile: String)]) -> ID? {
    var ordered = windows
    if let firstDefault = ordered.firstIndex(where: { $0.profile == "Default" }) {
        let pinned = ordered.remove(at: firstDefault)
        ordered.insert(pinned, at: 0)
    }
    guard let i = ordered.firstIndex(where: { $0.id == current }),
          ordered.indices.contains(i + step) else { return nil }
    return ordered[i + step].id
}

struct PrivateCycle<ID: Equatable> {
    private var lastNormal: ID?
    private var visited: [ID] = []

    mutating func focusedNormal(_ window: ID) {
        lastNormal = window
        visited.removeAll()
    }

    mutating func next(from current: ID, normal: [ID], incognito: [ID]) -> ID? {
        if normal.contains(current) {
            focusedNormal(current)
        } else if incognito.contains(current) {
            if !visited.contains(current) { visited.append(current) }
        } else { return nil }
        if let next = incognito.first(where: { !visited.contains($0) }) { return next }
        guard let lastNormal, current != lastNormal, normal.contains(lastNormal) else { return nil }
        return lastNormal
    }
}
