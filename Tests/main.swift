import CoreGraphics

let frame = CGRect(x: -1200, y: 120, width: 900, height: 600)
for (x, y, expected) in [(0, 6, true), (5, 200, true), (6, 200, false),
                         (-6, 200, true), (-7, 200, false), (0, 5, false), (0, 600, false)] {
    precondition(isLeftRevealEdge(CGPoint(x: -1200 + x, y: 120 + y), in: frame) == expected)
}

var swipe = Swipe()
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

let picker = ["B", "closed", "A", "C"]
let open: Set<String> = ["A", "B", "C"]
precondition(adjacentProfile("B", step: 1, ordered: picker, open: open) == "A")
precondition(adjacentProfile("B", step: -1, ordered: picker, open: open) == "C")
precondition(adjacentProfile("C", step: 1, ordered: picker, open: open) == "B")
precondition(adjacentProfile("A", step: -1, ordered: picker, open: ["A"]) == nil)
let names = ["A": "Work", "B": "Personal", "C": "Helium (Incognito)"]
precondition(regularProfileID(title: "Budget - Helium - Work", names: names) == "A")
precondition(regularProfileID(title: "Budget - Work", names: names) == nil)
precondition(regularProfileID(title: "Budget - Helium - Helium (Incognito)", names: names) == nil)
let sameProfileWindows = ["Budget - Helium - Work", "Calendar - Helium - Work",
                          "Private - Helium (Incognito)"]
let sameProfileOpen = Set(sameProfileWindows.compactMap { regularProfileID(title: $0, names: names) })
precondition(adjacentProfile("A", step: 1, ordered: picker, open: sameProfileOpen) == nil)
precondition(adjacentProfile("A", step: 1, ordered: ["A", "A"], open: sameProfileOpen) == nil)
print("Edge, gesture and profile-order checks passed.")
