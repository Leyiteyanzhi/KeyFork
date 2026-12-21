import Core
import Foundation

let chord = Chord(38, 0x1b00)
precondition(chord.supported && chord.title == "⌃⌥⇧⌘J")
precondition(!Chord(38, 0).supported && !Chord(38, 512).supported && !Chord(53, 256).supported)
for (i, k) in ([18, 19, 20, 21, 23, 22, 26, 28, 25] as [UInt16]).enumerated() {
  precondition(Chord.number(k) == i)
  precondition(Chord.number([83, 84, 85, 86, 87, 88, 89, 91, 92][i]) == i)
}
precondition(Chord.number(29) == nil)
var g = Group("Demo", chord: chord)
precondition(g.next(0, -1) == 0 && !g.enabled)
precondition(g.add(Target("demo.app", "Demo")))
precondition(!g.add(Target("demo.app", "Other name")))
precondition(g.add(Target("demo.app", "Demo", menu: ["File", "Open"])))
precondition(g.next(0, -1) == 1 && g.next(1, 1) == 0)
for i in 3...9 { precondition(g.add(Target("demo.\(i)", "Target"))) }
precondition(!g.add(Target("tenth", "Target")))
g.enabled = true
let copy = try JSONDecoder().decode(Group.self, from: JSONEncoder().encode(g))
precondition(copy.id == g.id && copy.enabled && copy.items == g.items && copy.chord == chord)
print(
  "PASS — physical key mapping, modifier guards, selection, duplicate and capacity checks, persistence"
)
