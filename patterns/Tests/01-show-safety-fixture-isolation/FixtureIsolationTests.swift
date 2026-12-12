import Foundation
import XCTest
@testable import FixtureIsolation

final class FixtureIsolationTests: XCTestCase {

    /// The rig the show was built on: three PARs and one spot.
    private func originalRig() throws -> Rig {
        var rig = Rig()
        try rig.patch(id: "SL", label: "Stage Left Wash", kind: .rgbPar, startChannel: 1, inBuiltInLooks: true)
        try rig.patch(id: "SR", label: "Stage Right Wash", kind: .rgbPar, startChannel: 6, inBuiltInLooks: true)
        try rig.patch(id: "FK", label: "Front Key", kind: .rgbPar, startChannel: 11, inBuiltInLooks: true)
        try rig.patch(id: "HS", label: "House Spot", kind: .spot, startChannel: 20, inBuiltInLooks: true)
        return rig
    }

    /// Same rig after two lights are patched the week of the show.
    private func grownRig() throws -> Rig {
        var rig = try originalRig()
        try rig.patch(id: "BK", label: "Back Truss PAR", kind: .rgbPar, startChannel: 300)
        try rig.patch(id: "S2", label: "Balcony Spot", kind: .spot, startChannel: 450)
        return rig
    }

    /// A cue saved before the new lights existed: every original light listed.
    private let openingLook = CueLook(
        name: "Act I — Opening",
        color: RGB(128, 0, 0),
        brightness: 0.5,
        perFixture: [
            "SL": FixtureLevel(color: RGB(255, 0, 0), brightness: 1),
            "SR": FixtureLevel(color: RGB(255, 0, 0), brightness: 1),
            "FK": FixtureLevel(color: .white, brightness: 0.8),
            "HS": FixtureLevel(color: RGB(0, 0, 255), brightness: 1),
        ]
    )

    func testUnlistedNewPar_isOff_notAFallbackColor() throws {
        let frame = LookResolver.frame(for: openingLook, rig: try grownRig())
        for ch in 300...304 {
            XCTAssertEqual(frame[ch], 0, "new PAR channel \(ch) must be written to 0")
        }
    }

    func testUnlistedNewSpot_shutterClosedDimmerZero_wheelLeftAlone() throws {
        let frame = LookResolver.frame(for: openingLook, rig: try grownRig())
        XCTAssertEqual(frame[450], 0, "shutter closed")
        XCTAssertEqual(frame[451], 0, "dimmer 0")
        XCTAssertNil(frame[452], "color wheel untouched")
    }

    func testExistingLights_areByteIdenticalAfterPatchingNewLights() throws {
        let before = LookResolver.frame(for: openingLook, rig: try originalRig())
        let after = LookResolver.frame(for: openingLook, rig: try grownRig())
        let originalChannels = try originalRig().fixtures.flatMap { Array($0.channels) }
        for ch in originalChannels {
            XCTAssertEqual(before[ch], after[ch], "channel \(ch) changed after patching")
        }
        XCTAssertEqual(after[1], 255, "Stage Left red at full")
        XCTAssertEqual(after[4], 255, "Stage Left dimmer at full")
    }

    func testBuiltInLook_leavesLaterLightsDark() throws {
        let builtIn = CueLook(name: "Full Amber", color: RGB(255, 160, 0), brightness: 1, isBuiltIn: true)
        let frame = LookResolver.frame(for: builtIn, rig: try grownRig())
        XCTAssertEqual(frame[1], 255, "original PAR is painted")
        XCTAssertEqual(frame[303], 0, "new PAR dimmer stays at 0")
        XCTAssertEqual(frame[451], 0, "new spot dimmer stays at 0")
    }

    func testOneColorCustomLook_stillPaintsEveryLight() throws {
        let allBlue = CueLook(name: "All Blue", color: RGB(0, 0, 255), brightness: 1)
        let frame = LookResolver.frame(for: allBlue, rig: try grownRig())
        XCTAssertEqual(frame[302], 255, "new PAR blue")
        XCTAssertEqual(frame[303], 255, "new PAR dimmer")
    }

    func testSpotsOptedOut_areUntouchedNotOff() throws {
        var look = openingLook
        look.includeSpots = false
        let frame = LookResolver.frame(for: look, rig: try grownRig())
        XCTAssertNil(frame[20], "House Spot shutter not claimed")
        XCTAssertNil(frame[21], "House Spot dimmer not claimed")
        XCTAssertNil(frame[451], "Balcony Spot not claimed")
    }

    func testBrightness_premultipliesRGB_andBlackSpotIsDark() throws {
        var rig = Rig()
        try rig.patch(id: "SL", label: "Stage Left Wash", kind: .rgbPar, startChannel: 1, inBuiltInLooks: true)
        try rig.patch(id: "HS", label: "House Spot", kind: .spot, startChannel: 20, inBuiltInLooks: true)
        let half = CueLook(name: "Half", color: RGB(200, 100, 0), brightness: 0.5,
                           perFixture: ["SL": FixtureLevel(), "HS": FixtureLevel(color: .black)])
        let frame = LookResolver.frame(for: half, rig: rig)
        XCTAssertEqual(frame[1], 100)
        XCTAssertEqual(frame[2], 50)
        XCTAssertEqual(frame[4], 127)
        XCTAssertEqual(frame[21], 0, "black has no wheel slot, so the spot is dark")
        XCTAssertNil(frame[22])
    }

    func testSavedShowJSON_isUnchangedByPatchingLights() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let savedBefore = try encoder.encode([openingLook])
        _ = LookResolver.frame(for: openingLook, rig: try grownRig())
        let savedAfter = try encoder.encode([openingLook])
        XCTAssertEqual(savedBefore, savedAfter)
        let decoded = try JSONDecoder().decode([CueLook].self, from: savedAfter)
        XCTAssertEqual(decoded, [openingLook])
    }

    func testPatch_refusesOverlapDuplicateAndOutOfUniverse() throws {
        var rig = try originalRig()
        XCTAssertThrowsError(try rig.patch(id: "X", label: "Clash", kind: .rgbPar, startChannel: 8)) {
            XCTAssertEqual($0 as? Rig.PatchError, .overlaps(new: "X", existing: "SR"))
        }
        XCTAssertThrowsError(try rig.patch(id: "SL", label: "Dup", kind: .rgbPar, startChannel: 100)) {
            XCTAssertEqual($0 as? Rig.PatchError, .duplicateId("SL"))
        }
        XCTAssertThrowsError(try rig.patch(id: "Y", label: "Edge", kind: .rgbPar, startChannel: 510)) {
            XCTAssertEqual($0 as? Rig.PatchError, .outOfUniverse("Y"))
        }
        XCTAssertEqual(rig.fixtures.count, 4, "a refused patch leaves the rig as it was")
    }
}
