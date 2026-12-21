import Foundation

public struct Chord: Codable, Hashable {
  public let code: UInt32
  public let mods: UInt32
  public init(_ code: UInt32, _ mods: UInt32) {
    self.code = code
    self.mods = mods
  }
  public static let optionSpace = Chord(49, 2048)
  public static let names: [UInt32: String] = [
    0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
    12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
    18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "−",
    28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J",
    39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 49: "Space",
    50: "`",
  ]
  public var supported: Bool {
    Self.names[code] != nil && mods & 0x1900 != 0 && mods & ~0x1b00 == 0
  }
  public var title: String {
    let symbols: [(UInt32, String)] = [(4096, "⌃"), (2048, "⌥"), (512, "⇧"), (256, "⌘")]
    return symbols.filter { mods & $0.0 != 0 }.map { $0.1 }.joined() + (Self.names[code] ?? "?")
  }
  public static func number(_ code: UInt16) -> Int? {
    for keys: [UInt16] in [
      [18, 19, 20, 21, 23, 22, 26, 28, 25], [83, 84, 85, 86, 87, 88, 89, 91, 92],
    ] {
      if let n = keys.firstIndex(of: code) { return n }
    }
    return nil
  }
}

public struct Target: Codable, Hashable, Identifiable {
  public var id = UUID()
  public var bundle: String
  public var name: String
  public var menu: [String]
  public init(_ bundle: String, _ name: String, menu: [String] = []) {
    self.bundle = bundle
    self.name = name
    self.menu = menu
  }
}

public struct Group: Codable, Identifiable {
  public var id = UUID()
  public var name: String
  public var chord: Chord?
  public var enabled = false
  public var items: [Target]
  public init(_ name: String, chord: Chord? = nil, items: [Target] = []) {
    self.name = name
    self.chord = chord
    self.items = items
  }
  public mutating func add(_ target: Target) -> Bool {
    guard items.count < 9,
      !items.contains(where: { $0.bundle == target.bundle && $0.menu == target.menu })
    else { return false }
    items.append(target)
    return true
  }
  public func next(_ current: Int, _ direction: Int) -> Int {
    items.isEmpty ? 0 : (current + direction + items.count) % items.count
  }
}
