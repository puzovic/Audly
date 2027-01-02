public struct Model: Equatable, Sendable {
    public enum Shape: String, CaseIterable, Sendable {
        case overEar, onEar, earbuds
        case xm5, ch720, ultWear
        case xm4Buds, xm6Buds, c700, c510
        case linkBudsS, linkBudsOpen, linkBudsClip
    }
    public enum Support: Equatable, Sendable {
        case tested
        case untested
        case tooOld
        case unknown
    }

    public let name: String

    public init(_ name: String) { self.name = name }

    private static let tested: Set = ["WH-1000XM6"]
    private static let tooOld: Set = [
        "MDR-1000X", "WH-1000XM2", "WH-1000XM3", "WH-1000XM4", "WF-1000X", "WF-1000XM3", "WI-1000X", "WI-1000XM2",
    ]
    private static let shapes: [String: Shape] = [
        "WH-1000XM6": .overEar, "WH-1000XM5": .xm5, "WH-CH720N": .ch720, "ULT WEAR": .ultWear, "WH-ULT900N": .ultWear, "WH-CH520": .onEar,
        "WF-1000XM6": .xm6Buds, "WF-1000XM5": .earbuds, "WF-1000XM4": .xm4Buds, "WF-C700N": .c700, "WF-C510": .c510,
        "LINKBUDS S": .linkBudsS, "WF-LS900N": .linkBudsS, "LINKBUDS OPEN": .linkBudsOpen, "WF-L910": .linkBudsOpen,
        "LINKBUDS CLIP": .linkBudsClip, "WF-LC900": .linkBudsClip,
    ]
    private static let families = ["WH-", "WF-", "WI-", "LINKBUDS", "ULT WEAR"]

    public var support: Support {
        let name = name.uppercased()
        if Self.tooOld.contains(name) { return .tooOld }
        if Self.tested.contains(name) { return .tested }
        return Self.families.contains { name.hasPrefix($0) } ? .untested : .unknown
    }

    public var shape: Shape {
        let name = name.uppercased()
        if let shape = Self.shapes[name] { return shape }
        return name.hasPrefix("WF-") || name.hasPrefix("LINKBUDS") ? .earbuds : .overEar
    }
}
