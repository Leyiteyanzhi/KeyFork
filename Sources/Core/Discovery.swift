import Foundation

extension Chord {
  // A menu shortcut is scoped to one app. Avoid claiming ordinary editing
  // combinations just because multiple menu bars advertise them.
  public var eligibleForMenuDiscovery: Bool {
    supported && (self == .optionSpace || (mods.nonzeroBitCount >= 2 && mods & 0x1800 != 0))
  }

  public static func preference(_ value: Any) -> Chord? {
    let dict: [String: Any]?
    if let data = (value as? Data) ?? (value as? String)?.data(using: .utf8) {
      guard data.count < 4096 else { return nil }
      dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    } else {
      dict = value as? [String: Any]
    }
    guard let d = dict else { return nil }
    let chord: Chord
    if let key = (d["carbonKeyCode"] as? Int).flatMap(UInt32.init(exactly:)),
      let flags = (d["carbonModifiers"] as? Int).flatMap(UInt32.init(exactly:))
    {
      chord = Chord(key, flags)
    } else if let key = (d["keyCode"] as? Int).flatMap(UInt32.init(exactly:)),
      let flags = (d["modifierFlags"] as? Int).flatMap(UInt32.init(exactly:))
    {
      var m: UInt32 = 0
      if flags & (1 << 20) != 0 { m |= 256 }
      if flags & (1 << 19) != 0 { m |= 2048 }
      if flags & (1 << 18) != 0 { m |= 4096 }
      if flags & (1 << 17) != 0 { m |= 512 }
      chord = Chord(key, m)
    } else {
      return nil
    }
    return chord.supported ? chord : nil
  }
}

public struct Discovery {
  public enum Source: Int { case preference, menu, suggestion }
  public struct Match {
    public let target: Target
    public let source: Source
  }
  private var index: [Chord: [Match]] = [:]
  public init() {}
  public mutating func insert(_ target: Target, for chord: Chord, source: Source) {
    guard chord.supported, source != .menu || chord.eligibleForMenuDiscovery else { return }
    let match = Match(target: target, source: source)
    if let i = index[chord]?.firstIndex(where: { $0.target.bundle == target.bundle }) {
      if let old = index[chord]?[i], old.source.rawValue > source.rawValue {
        index[chord]?[i] = match
      }
    } else {
      index[chord, default: []].append(match)
    }
  }
  public var choices: [Chord: [Match]] {
    index.filter { $0.value.count >= 2 }.mapValues { matches in
      Array(matches.sorted { $0.source.rawValue < $1.source.rawValue }.prefix(9))
    }
  }
}
