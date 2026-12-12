import Foundation

/// Length-prefixed JSON over a LAN TCP socket (advertised over Bonjour).
/// Frame = 4-byte big-endian length + JSON payload.
public enum WireFraming {
    public static let serviceType = "_techdeck._tcp"
    public static let maxFrameBytes = 8 * 1024 * 1024

    public struct InvalidFrameLength: Error, Equatable {
        public let length: Int
    }

    public static func encode(_ message: WireMessage) throws -> Data {
        let payload = try JSONEncoder().encode(message)
        let n = UInt32(payload.count)
        var frame = Data([UInt8(n >> 24 & 0xFF), UInt8(n >> 16 & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n & 0xFF)])
        frame.append(payload)
        return frame
    }

    /// Pulls every complete frame out of `buffer` and removes the bytes it used.
    /// A partial frame stays in the buffer for the next read. A frame that
    /// does not decode is dropped on its own; good frames around it survive.
    /// An impossible length means the stream is out of sync: clear and throw.
    public static func drainFrames(from buffer: inout Data) throws -> [WireMessage] {
        var messages: [WireMessage] = []
        let decoder = JSONDecoder()
        while buffer.count >= 4 {
            let s = buffer.startIndex
            let length = Int(buffer[s]) << 24 | Int(buffer[s + 1]) << 16
                | Int(buffer[s + 2]) << 8 | Int(buffer[s + 3])
            guard length <= maxFrameBytes else {
                buffer.removeAll()
                throw InvalidFrameLength(length: length)
            }
            guard buffer.count >= 4 + length else { break }
            let payloadEnd = s + 4 + length
            let payload = buffer.subdata(in: (s + 4)..<payloadEnd)
            // Decode before dropping the bytes; then drop them either way.
            let decoded = try? decoder.decode(WireMessage.self, from: payload)
            buffer.removeSubrange(s..<payloadEnd)
            if let decoded { messages.append(decoded) }
        }
        return messages
    }
}

/// Keeps the newest snapshot. Snapshots can arrive out of order (a slow,
/// heavy one overtaken by a quick one); a stale one must never roll the
/// remote back. A new host session (app restart) resets the revision count.
public struct SnapshotGate: Sendable {
    public private(set) var latest: ShowSnapshot?

    public init() {}

    @discardableResult
    public mutating func accept(_ next: ShowSnapshot) -> Bool {
        guard next.protocolVersion <= ShowSnapshot.currentProtocolVersion else { return false }
        if let current = latest, current.hostSession == next.hostSession, next.revision <= current.revision {
            return false
        }
        latest = next
        return true
    }
}
