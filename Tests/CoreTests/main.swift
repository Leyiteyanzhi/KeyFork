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

precondition(Chord.optionSpace == Chord(49, 2048))
precondition(Chord.optionSpace.supported && Chord.optionSpace.title == "⌥Space")
precondition(!Chord(49, 0).supported)
print("PASS — Option + Space recording and display")

let binding = Chord(35, 6912)
precondition(Chord.preference(#"{"carbonKeyCode":35,"carbonModifiers":6912}"#) == binding)
precondition(Chord.preference(["keyCode": 49, "modifierFlags": 524288]) == .optionSpace)
precondition(Chord.preference("invalid") == nil && Chord.preference(["carbonKeyCode": 49]) == nil)
var automatic = Discovery()
let one = Target("one", "One")
let two = Target("two", "Two")
automatic.insert(one, for: binding, source: .menu)
automatic.insert(one, for: binding, source: .preference)
precondition(automatic.choices.isEmpty)
automatic.insert(two, for: binding, source: .preference)
precondition(automatic.choices[binding]?.count == 2)
precondition(automatic.choices[binding]?.first?.source == .preference)
automatic.insert(one, for: Chord(8, 256), source: .menu)
automatic.insert(two, for: Chord(8, 256), source: .menu)
precondition(automatic.choices[Chord(8, 256)] == nil)
for i in 1...15 {
  automatic.insert(Target("id.\(i)", "Demo"), for: .optionSpace, source: .suggestion)
}
precondition(automatic.choices[.optionSpace]?.count == 9)
print("PASS — discovery, decoding, source precedence, menu filtering, candidate limit")
