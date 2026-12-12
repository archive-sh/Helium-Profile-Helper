import CoreGraphics

func isLeftRevealEdge(_ p: CGPoint, in window: CGRect) -> Bool {
    p.x >= window.minX - 6 && p.x < window.minX + 6 &&
        p.y >= window.minY + 6 && p.y < window.maxY
}

struct Swipe {
    private var listening = false
    private var dx = 0.0, dy = 0.0

    mutating func begin() { self = Swipe(); listening = true }

    mutating func update(x: Double, y: Double) -> Int? {
        guard listening else { return nil }
        dx += x
        dy += y
        if abs(dy) >= 12 && abs(dy) >= abs(dx) { listening = false }
        guard listening, abs(dx) >= 32, abs(dx) > 1.5 * abs(dy) else { return nil }
        listening = false
        return dx < 0 ? -1 : 1
    }
}

func regularProfileID(title: String, names: [String: String]) -> String? {
    // Chromium appends the private-mode annotation after the entire browser title.
    guard ![" (Incognito)", " (Guest)", " (Isolated)"].contains(where: title.hasSuffix) else { return nil }
    let matches = names.filter { !$0.value.isEmpty && title.hasSuffix(" - Helium - " + $0.value) }
    return matches.count == 1 ? matches.first?.key : nil
}

func adjacentProfile(_ current: String, step: Int, ordered: [String], open: Set<String>) -> String? {
    let candidates = ordered.filter(open.contains)
    guard candidates.count > 1, let i = candidates.firstIndex(of: current) else { return nil }
    let next = candidates[(i + step + candidates.count) % candidates.count]
    return next == current ? nil : next
}
