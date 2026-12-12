import Foundation

/// Per-light setting inside a cue. Nil fields inherit the look's base.
public struct FixtureLevel: Codable, Equatable, Sendable {
    public var color: RGB?
    public var brightness: Double?

    public init(color: RGB? = nil, brightness: Double? = nil) {
        self.color = color
        self.brightness = brightness
    }
}

/// A saved lighting look, as stored in a show file.
public struct CueLook: Codable, Equatable, Sendable {
    public var name: String
    public var color: RGB
    /// 0...1
    public var brightness: Double
    public var strobe: Int
    /// Spots are only driven by looks that opt in.
    public var includeSpots: Bool
    /// Factory "all lights one color" looks shipped with the app.
    public var isBuiltIn: Bool
    /// Empty: one color on every light. Non-empty: only these lights.
    public var perFixture: [String: FixtureLevel]

    public init(
        name: String,
        color: RGB,
        brightness: Double,
        strobe: Int = 0,
        includeSpots: Bool = true,
        isBuiltIn: Bool = false,
        perFixture: [String: FixtureLevel] = [:]
    ) {
        self.name = name
        self.color = color
        self.brightness = brightness
        self.strobe = strobe
        self.includeSpots = includeSpots
        self.isBuiltIn = isBuiltIn
        self.perFixture = perFixture
    }
}

/// What one look does to one light.
public enum LightOutput: Equatable, Sendable {
    /// Leave the light's channels alone (whatever is there stays).
    case untouched
    /// Dark: RGB / dimmer / strobe 0, or shutter closed + dimmer 0.
    case off
    case lit(RGB, brightness: Double, strobe: Int)
}

/// Sparse DMX frame: only channels a look claims. A missing channel is
/// untouched, which is different from a channel written to 0.
public typealias DMXFrame = [Int: UInt8]

/// The one rule every output path shares (live output, seek / scrub, the
/// 3D room preview and the cue editor): a look that lists lights leaves
/// every light it does not list OFF. There is no "average color" fallback,
/// so patching a new light can never change what a saved show looks like.
public enum LookResolver {

    public static func output(for fixture: Fixture, in look: CueLook) -> LightOutput {
        if fixture.kind == .spot, !look.includeSpots { return .untouched }
        let strobe = fixture.kind == .spot ? 0 : look.strobe
        if look.perFixture.isEmpty {
            if look.isBuiltIn, !fixture.inBuiltInLooks { return .off }
            return .lit(look.color, brightness: clamp(look.brightness), strobe: strobe)
        }
        guard let level = look.perFixture[fixture.id] else { return .off }
        return .lit(level.color ?? look.color,
                    brightness: clamp(level.brightness ?? look.brightness),
                    strobe: strobe)
    }

    public static func frame(for look: CueLook, rig: Rig) -> DMXFrame {
        var frame = DMXFrame()
        for fixture in rig.fixtures {
            write(output(for: fixture, in: look), fixture: fixture, into: &frame)
        }
        return frame
    }

    static func write(_ output: LightOutput, fixture: Fixture, into frame: inout DMXFrame) {
        let s = fixture.startChannel
        switch (fixture.kind, output) {
        case (_, .untouched):
            return
        case (.rgbPar, .off):
            for offset in 0..<5 { frame[s + offset] = 0 }
        case (.spot, .off):
            // Closed and dark. The wheel is left where it is so the next
            // look doesn't see the color spin through on the way in.
            frame[s + SpotChannel.shutter] = 0
            frame[s + SpotChannel.dimmer] = 0
        case (.rgbPar, .lit(let c, let d, let strobe)):
            frame[s + ParChannel.red] = byte(Double(c.r) * d)
            frame[s + ParChannel.green] = byte(Double(c.g) * d)
            frame[s + ParChannel.blue] = byte(Double(c.b) * d)
            frame[s + ParChannel.dimmer] = byte(255 * d)
            frame[s + ParChannel.strobe] = byte(Double(max(0, strobe)))
        case (.spot, .lit(let c, var d, _)):
            // A wheel has no black slot (it reads as open white), so a
            // spot painted black is simply dark.
            if c.isBlack { d = 0 }
            frame[s + SpotChannel.shutter] = SpotChannel.shutterOpen
            frame[s + SpotChannel.dimmer] = byte(255 * d)
            if d > 0.001 { frame[s + SpotChannel.colorWheel] = ColorWheel.dmx(for: c) }
        }
    }

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func byte(_ x: Double) -> UInt8 { UInt8(clamping: Int(x)) }
}

enum ParChannel {
    static let red = 0, green = 1, blue = 2, dimmer = 3, strobe = 4
}

enum SpotChannel {
    static let shutter = 0, dimmer = 1, colorWheel = 2
    static let shutterOpen: UInt8 = 8
}

/// Nearest slot on a fixed color wheel.
enum ColorWheel {
    static let slots: [(color: RGB, dmx: UInt8)] = [
        (.white, 0), (RGB(255, 0, 0), 14), (RGB(255, 128, 0), 28), (RGB(255, 255, 0), 42),
        (RGB(0, 255, 0), 56), (RGB(0, 255, 255), 70), (RGB(0, 0, 255), 84), (RGB(255, 0, 255), 98),
    ]

    static func dmx(for c: RGB) -> UInt8 {
        func dist(_ a: RGB) -> Int {
            let dr = a.r - c.r, dg = a.g - c.g, db = a.b - c.b
            return dr * dr + dg * dg + db * db
        }
        return slots.min { dist($0.color) < dist($1.color) }!.dmx
    }
}
