import CoreGraphics

let frame = CGRect(x: -1200, y: 120, width: 900, height: 600)
for (x, y, expected) in [(0, 6, true), (5, 200, true), (6, 200, false),
                         (-6, 200, true), (-7, 200, false), (0, 5, false), (0, 600, false)] {
    precondition(isLeftRevealEdge(CGPoint(x: -1200 + x, y: 120 + y), in: frame) == expected)
}

var swipe = Swipe()
let cursor = CGPoint(x: 18, y: 120)
let handoff = StripHandoff(source: "right", target: "left", point: cursor)
for focus: String? in ["right", nil, "left"] {
    precondition(handoff.keepsArm(focused: focus, cursor: cursor))
}
precondition(!handoff.keepsArm(focused: "other", cursor: cursor))
precondition(!handoff.keepsArm(focused: "left", cursor: CGPoint(x: 200, y: 120)))
let tabClose = StripHandoff(source: "same", target: "same", point: cursor)
precondition(tabClose.keepsArm(focused: nil, cursor: cursor))
precondition(tabClose.keepsArm(focused: "same", cursor: cursor))
precondition(!tabClose.keepsArm(focused: "different", cursor: cursor))
let privateStrip = StripHandoff(source: "private", target: "private", point: cursor)
let returned = privateStrip.continuing(from: "private", to: "normal", cursor: cursor)
precondition(returned?.keepsArm(focused: nil, cursor: cursor) == true)
precondition(returned?.keepsArm(focused: "normal", cursor: cursor) == true)
precondition(privateStrip.continuing(from: "other", to: "normal", cursor: cursor) == nil)
precondition(privateStrip.continuing(from: "private", to: "normal", cursor: .zero) == nil)
precondition(swipe.update(x: -40, y: 0) == nil)
swipe.begin()
precondition(swipe.update(x: -24, y: 1) == nil)
precondition(swipe.update(x: -8, y: 2) == -1)
precondition(swipe.update(x: -40, y: 0) == nil)
swipe.begin()
precondition(swipe.update(x: 4, y: 20) == nil)
precondition(swipe.update(x: 60, y: 0) == nil)
swipe.begin()
precondition(swipe.update(x: 40, y: -3) == 1)

let names = ["A": "Work", "B": "Personal", "C": "Helium (Incognito)"]
precondition(regularProfileID(title: "Budget - Helium - Work", names: names) == "A")
precondition(regularProfileID(title: "Budget - Work", names: names) == nil)
precondition(regularProfileID(title: "Budget - Helium - Helium (Incognito)", names: names) == nil)
precondition(regularProfileID(title: "Budget - Helium", names: ["A": "Work"]) == "A")
precondition(regularProfileID(title: "Budget - Helium (Incognito)", names: ["A": "Work"]) == nil)
let arranged = [("work2", frame.offsetBy(dx: 30, dy: 20)), ("personal", frame.offsetBy(dx: 30, dy: 0)),
                ("work1", frame), ("work3", frame)]
precondition(adjacentWindow("work1", step: -1, windows: arranged) == nil)
precondition(adjacentWindow("work1", step: 1, windows: arranged) == "work3")
precondition(adjacentWindow("work3", step: 1, windows: arranged) == "personal")
precondition(adjacentWindow("work2", step: -1, windows: arranged) == "personal")
precondition(adjacentWindow("work2", step: 1, windows: arranged) == nil)
print("Edge, gesture and window order checks passed.")

var cycle = PrivateCycle<String>()
let normal = ["one", "two"]
precondition(cycle.next(from: "two", normal: normal, incognito: []) == nil)
precondition(cycle.next(from: "two", normal: normal, incognito: ["a", "b"]) == "a")
precondition(cycle.next(from: "a", normal: normal, incognito: ["a", "b"]) == "b")
precondition(cycle.next(from: "b", normal: normal, incognito: ["b", "a"]) == "two")
precondition(cycle.next(from: "b", normal: ["one"], incognito: ["b", "a"]) == nil)
cycle.focusedNormal("one")
precondition(cycle.next(from: "b", normal: normal, incognito: ["b"]) == "one")
print("Incognito shortcut checks passed.")
