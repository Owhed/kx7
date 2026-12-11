import Foundation

/// A track as the statistics see it.
public struct MusicTrack: Equatable {
    /// The account the track is heard on: statistics are kept per account.
    public let owner: Int64
    public let key: String
    public let title: String
    public let artist: String
    public let durationMs: Int64

    public init(owner: Int64, key: String, title: String, artist: String, durationMs: Int64) {
        self.owner = owner
        self.key = key
        self.title = title
        self.artist = artist
        self.durationMs = durationMs
    }

    /// Same song forwarded to many chats is one track: artist + title when both are known, else the file.
    public static func makeKey(title: String?, artist: String?, fileId: Int64?) -> String {
        func normalize(_ s: String) -> String {
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
                .lowercased()
        }
        if let title = title, let artist = artist, !title.isEmpty, !artist.isEmpty {
            return "t:\(normalize(artist))\u{1}\(normalize(title))"
        }
        if let fileId = fileId {
            return "d:\(fileId)"
        }
        return "u:\(title ?? "")"
    }
}

/// Counts how long a track is actually heard. Same rules as the Android version (ListeningClock.java):
/// only wall time between two ticks that both saw the track playing counts; pauses, buffering and
/// gaps longer than 5 s add nothing; a play counts after 30 s (or half of a short track).
final class MusicListeningClock {
    static let maxTickGapMs: Int64 = 5_000
    static let flushEveryMs: Int64 = 1_000
    static let playThresholdMs: Int64 = 30_000
    private static let restartWindowMs: Int64 = 5_000

    private let sink: (MusicTrack, Int64, Int) -> Void

    private var track: MusicTrack?
    private var lastTickAt: Int64 = -1
    private var lastPositionMs: Int64 = -1
    private var pendingMs: Int64 = 0
    private var pendingPlays = 0
    private var sessionMs: Int64 = 0
    private var sessionCounted = false

    init(sink: @escaping (MusicTrack, Int64, Int) -> Void) {
        self.sink = sink
    }

    func tick(nowMs: Int64, track current: MusicTrack?, positionMs: Int64, playing: Bool) {
        guard let current = current, playing else {
            self.pause()
            return
        }
        if self.track?.key != current.key || self.track?.owner != current.owner {
            self.flush()
            self.track = current
            self.startSession()
            self.lastTickAt = nowMs
            self.lastPositionMs = positionMs
            return
        }
        self.track = current
        if self.lastPositionMs >= 0 && positionMs >= 0 && positionMs < MusicListeningClock.restartWindowMs && positionMs + MusicListeningClock.restartWindowMs < self.lastPositionMs {
            self.flush()
            self.startSession()
        }
        if positionMs >= 0 {
            self.lastPositionMs = positionMs
        }
        if self.lastTickAt >= 0 {
            let delta = nowMs - self.lastTickAt
            if delta > 0 && delta <= MusicListeningClock.maxTickGapMs {
                self.pendingMs += delta
                self.sessionMs += delta
            }
        }
        self.lastTickAt = nowMs
        if !self.sessionCounted && self.sessionMs >= MusicListeningClock.playThreshold(current.durationMs) {
            self.sessionCounted = true
            self.pendingPlays += 1
        }
        if self.pendingMs >= MusicListeningClock.flushEveryMs {
            self.flush()
        }
    }

    func pause() {
        self.flush()
        self.lastTickAt = -1
    }

    func stop() {
        self.flush()
        self.lastTickAt = -1
        self.lastPositionMs = -1
        self.track = nil
        self.startSession()
    }

    static func playThreshold(_ durationMs: Int64) -> Int64 {
        if durationMs <= 0 {
            return playThresholdMs
        }
        return max(1_000, min(playThresholdMs, durationMs / 2))
    }

    private func startSession() {
        self.sessionMs = 0
        self.sessionCounted = false
    }

    private func flush() {
        if let track = self.track, self.pendingMs > 0 || self.pendingPlays > 0 {
            self.sink(track, self.pendingMs, self.pendingPlays)
        }
        self.pendingMs = 0
        self.pendingPlays = 0
    }
}
