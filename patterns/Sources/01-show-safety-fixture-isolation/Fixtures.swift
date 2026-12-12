import Foundation

/// 8-bit RGB color.
public struct RGB: Codable, Equatable, Hashable, Sendable {
    public var r: Int
    public var g: Int
    public var b: Int

    public init(_ r: Int, _ g: Int, _ b: Int) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let white = RGB(255, 255, 255)
    public static let black = RGB(0, 0, 0)

    public var isBlack: Bool { r <= 0 && g <= 0 && b <= 0 }
}

/// The two fixture families a small show rig mixes.
public enum FixtureKind: String, Codable, Sendable {
    /// RGB wash PAR. Channels: red, green, blue, dimmer, strobe.
    case rgbPar
    /// Compact moving spot. Channels: shutter, dimmer, color wheel.
    case spot

    /// Number of DMX channels the fixture occupies.
    public var footprint: Int {
        switch self {
        case .rgbPar: return 5
        case .spot: return 3
        }
    }
}

/// One patched light: where it lives in the 512-channel DMX universe.
public struct Fixture: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var kind: FixtureKind
    /// First DMX channel (1-based, as on the fixture's address display).
    public var startChannel: Int
    /// Built-in "all lights" looks paint this light. Lights patched after
    /// the show was built default to `false`, so they stay dark.
    public var inBuiltInLooks: Bool

    public init(id: String, label: String, kind: FixtureKind, startChannel: Int, inBuiltInLooks: Bool) {
        self.id = id
        self.label = label
        self.kind = kind
        self.startChannel = startChannel
        self.inBuiltInLooks = inBuiltInLooks
    }

    public var channels: ClosedRange<Int> {
        startChannel...(startChannel + kind.footprint - 1)
    }
}

/// The patched rig. Patching is the only way to add a light, and it
/// refuses anything that would collide with a light already in use.
public struct Rig: Codable, Equatable, Sendable {
    public enum PatchError: Error, Equatable {
        case duplicateId(String)
        case outOfUniverse(String)
        case overlaps(new: String, existing: String)
    }

    public static let universeSize = 512

    public private(set) var fixtures: [Fixture] = []

    public init() {}

    /// Patch a light. `inBuiltInLooks` defaults to false: a light added
    /// after a show exists must not light up in any saved cue until a
    /// person edits that cue to include it.
    @discardableResult
    public mutating func patch(
        id: String,
        label: String,
        kind: FixtureKind,
        startChannel: Int,
        inBuiltInLooks: Bool = false
    ) throws -> Fixture {
        let fixture = Fixture(id: id, label: label, kind: kind,
                              startChannel: startChannel, inBuiltInLooks: inBuiltInLooks)
        if fixtures.contains(where: { $0.id == id }) { throw PatchError.duplicateId(id) }
        guard fixture.channels.lowerBound >= 1,
              fixture.channels.upperBound <= Rig.universeSize
        else { throw PatchError.outOfUniverse(id) }
        if let clash = fixtures.first(where: { $0.channels.overlaps(fixture.channels) }) {
            throw PatchError.overlaps(new: id, existing: clash.id)
        }
        fixtures.append(fixture)
        fixtures.sort { $0.startChannel < $1.startChannel }
        return fixture
    }
}
