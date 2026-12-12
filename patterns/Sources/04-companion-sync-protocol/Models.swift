import Foundation

public enum CueJumpEdge: String, Codable, Equatable, Sendable, CaseIterable {
    /// Left edge of the cue: start of its fade-in ramp.
    case start
    /// Right edge of the ramp: the look is fully revealed.
    case end
}

/// One lighting cue as the remote shows it.
public struct CueSummary: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var lookName: String
    public var timeSeconds: Double
    public var fadeMs: Int

    public init(id: String, name: String, lookName: String, timeSeconds: Double, fadeMs: Int) {
        self.id = id
        self.name = name
        self.lookName = lookName
        self.timeSeconds = timeSeconds
        self.fadeMs = fadeMs
    }

    public var endSeconds: Double { timeSeconds + Double(max(0, fadeMs)) / 1000 }
}

/// Everything the remote draws, pushed by the Mac host. The host bumps
/// `revision` on every change; `hostSession` changes when the host app restarts.
public struct ShowSnapshot: Codable, Equatable, Sendable {
    public static let currentProtocolVersion = 2

    public var protocolVersion: Int
    public var hostSession: String
    public var revision: UInt64
    /// Host clock (seconds since 1970) when the playhead was sampled.
    public var timestamp: Double
    public var showName: String
    public var isPlaying: Bool
    public var masterSeconds: Double
    public var totalShowSeconds: Double
    /// Show seconds per host second: 0 parked, 1 playing.
    public var playheadRate: Double
    /// Next show time the extrapolated playhead must not cross (track end, hold).
    public var playheadStopSeconds: Double?
    public var focusedCueId: String?
    public var cues: [CueSummary]
    public var activeNote: String?

    public init(
        hostSession: String,
        revision: UInt64,
        timestamp: Double,
        showName: String,
        isPlaying: Bool = false,
        masterSeconds: Double = 0,
        totalShowSeconds: Double = 0,
        playheadRate: Double = 0,
        playheadStopSeconds: Double? = nil,
        focusedCueId: String? = nil,
        cues: [CueSummary] = [],
        activeNote: String? = nil
    ) {
        self.protocolVersion = ShowSnapshot.currentProtocolVersion
        self.hostSession = hostSession
        self.revision = revision
        self.timestamp = timestamp
        self.showName = showName
        self.isPlaying = isPlaying
        self.masterSeconds = masterSeconds
        self.totalShowSeconds = totalShowSeconds
        self.playheadRate = playheadRate
        self.playheadStopSeconds = playheadStopSeconds
        self.focusedCueId = focusedCueId
        self.cues = cues
        self.activeNote = activeNote
    }

    // Fields added after v1 decode with defaults, so a phone that updated
    // first still talks to an older Mac (and unknown keys are ignored).
    enum CodingKeys: String, CodingKey {
        case protocolVersion, hostSession, revision, timestamp, showName, isPlaying,
             masterSeconds, totalShowSeconds, playheadRate, playheadStopSeconds,
             focusedCueId, cues, activeNote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        protocolVersion = try c.decodeIfPresent(Int.self, forKey: .protocolVersion) ?? 1
        hostSession = try c.decodeIfPresent(String.self, forKey: .hostSession) ?? ""
        revision = try c.decode(UInt64.self, forKey: .revision)
        timestamp = try c.decode(Double.self, forKey: .timestamp)
        showName = try c.decode(String.self, forKey: .showName)
        isPlaying = try c.decode(Bool.self, forKey: .isPlaying)
        masterSeconds = try c.decode(Double.self, forKey: .masterSeconds)
        totalShowSeconds = try c.decode(Double.self, forKey: .totalShowSeconds)
        playheadRate = try c.decodeIfPresent(Double.self, forKey: .playheadRate) ?? (isPlaying ? 1 : 0)
        playheadStopSeconds = try c.decodeIfPresent(Double.self, forKey: .playheadStopSeconds)
        focusedCueId = try c.decodeIfPresent(String.self, forKey: .focusedCueId)
        cues = try c.decodeIfPresent([CueSummary].self, forKey: .cues) ?? []
        activeNote = try c.decodeIfPresent(String.self, forKey: .activeNote)
    }
}

/// Remote → Mac. The phone never edits show state directly; it asks.
public enum CompanionCommand: Codable, Equatable, Sendable {
    case requestSnapshot
    case play
    case pause
    case playPause
    /// End playback and park at the start of the show.
    case stop
    case jumpToCue(next: Bool, edge: CueJumpEdge)
    case selectCue(cueId: String)
    case seekMasterSeconds(Double)
    case setMasterDimmer(Double)
    case addNote(timeSeconds: Double?, text: String, showForSec: Double)
}

public enum WireMessage: Codable, Equatable, Sendable {
    case snapshot(ShowSnapshot)
    case command(CompanionCommand)
    case ping(Double)
    case pong(Double)
    /// Host clock, sent right after a pong: a fast clock exchange that is
    /// not biased by how long a heavy snapshot took to build.
    case hostClock(Double)
}
