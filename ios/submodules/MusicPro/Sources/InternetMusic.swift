import Foundation
import UIKit
import AVFoundation
import SwiftUI
import Combine

/// Music search. The user's Telegram bot is asked first (MusicProHooks.searchMusicBot, an inline query); when it has
/// no answer, the open libraries are searched: Audius (artists publish there themselves; some allow downloads), ccMixter (Creative
/// Commons music) and the Internet Archive (free and public-domain recordings), plus 30-second Apple Music previews
/// from the public iTunes Search API. The same sources as kx7 for Android.
public struct InternetTrack: Identifiable, Equatable {
    public enum Source: Equatable {
        case audius
        case archive
        case ccmixter
        case itunes
        /// The Telegram bot
        case bot

        public var name: String {
            switch self {
            case .audius: return "Audius"
            case .archive: return "Internet Archive"
            case .ccmixter: return "ccMixter"
            case .itunes: return "Apple Music"
            case .bot: return "@" + InternetMusicAPI.musicBot
            }
        }

        var prefix: String {
            switch self {
            case .audius: return "a:"
            case .archive: return "i:"
            case .ccmixter: return "c:"
            case .itunes: return "t:"
            case .bot: return "b:"
            }
        }
    }

    public var id: String { return self.source.prefix + self.sourceId }
    public let source: Source
    public let sourceId: String
    public let title: String
    public let artist: String
    public var durationSec: Int
    public var downloadable: Bool
    public let artworkUrl: URL?
    public var audioUrl: URL?
    /// Only a short preview plays here; the full track is in its service (`pageUrl`).
    public var previewOnly: Bool = false
    public var pageUrl: URL? = nil
    /// The bot can get the full version of this preview by this id (`MusicProHooks.loadFullMusicBotTrack`).
    public var fullId: String? = nil
    /// The bot had no full version when it was asked, so the 30-second preview plays.
    public var playsPreview: Bool = false
    /// The bot's file to load when it is not the one the track was found with: the full version of a preview.
    public var fullFileId: String? = nil

    /// The id the bot's file is loaded by.
    public var fileId: String { return self.fullFileId ?? self.sourceId }

    /// Whether to call the track a preview: one that turns into the full track when played is not.
    public var isShownAsPreview: Bool {
        return self.previewOnly && (self.fullId == nil || self.playsPreview)
    }

    /// "Artist - Title" without the characters file names cannot have.
    public var fileName: String {
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters)
        let name = (self.artist.isEmpty ? "" : self.artist + " - ") + self.title
        let base = String(name.components(separatedBy: unsafe).joined(separator: "_").prefix(100)).trimmingCharacters(in: .whitespaces)
        let own = self.audioUrl?.pathExtension.lowercased() ?? ""
        return (base.isEmpty ? "track" : base) + (own == "m4a" ? ".m4a" : ".mp3")
    }

    /// A track the Telegram bot answered with. The app downloads it through Telegram on first use (`resolve`).
    public static func fromBot(id: String, title: String, artist: String, durationSec: Int, previewOnly: Bool, artworkUrl: URL?, fullId: String?) -> InternetTrack {
        var track = InternetTrack(source: .bot, sourceId: id, title: title, artist: artist, durationSec: durationSec, downloadable: !previewOnly || fullId != nil, artworkUrl: artworkUrl, audioUrl: nil)
        track.previewOnly = previewOnly
        track.fullId = fullId
        return track
    }

    public var statsKey: String {
        return MusicTrack.makeKey(title: self.title, artist: self.artist, fileId: nil)
    }
}

public enum InternetMusicAPI {
    private static let audius = "https://api.audius.co/v1"
    private static let appName = "kx7"

    /// The Telegram bot the search goes through; it needs inline mode and audio results.
    public static let musicBot = "owhedsavebot"

    private static func get(_ url: URL, completion: @escaping (Any?) -> Void) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("kx7-iOS", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0, options: []) }
            DispatchQueue.main.async {
                completion(json)
            }
        }.resume()
    }

    private static func query(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func firstString(_ value: Any?) -> String {
        if let array = value as? [Any] {
            return array.first.map { "\($0)" } ?? ""
        }
        if let string = value as? String {
            return string
        }
        return value.map { "\($0)" } ?? ""
    }

    /// Search pages of big streaming services for the "find in…" buttons; they open in that service's app or site.
    public static func externalSearchLinks(_ text: String) -> [(String, URL)] {
        let q = query(text.trimmingCharacters(in: .whitespacesAndNewlines))
        let pairs: [(String, String)] = [
            ("Spotify", "https://open.spotify.com/search/\(q)"),
            ("Яндекс Музыка", "https://music.yandex.ru/search?text=\(q)"),
            ("YouTube Music", "https://music.youtube.com/search?q=\(q)"),
            ("VK Музыка", "https://vk.com/audio?q=\(q)"),
            ("Apple Music", "https://music.apple.com/search?term=\(q)"),
            ("SoundCloud", "https://soundcloud.com/search/sounds?q=\(q)"),
        ]
        return pairs.compactMap { name, link in URL(string: link).map { (name, $0) } }
    }

    /// Asks the bot; the open sources are searched only when it found nothing or could not be asked.
    public static func search(_ text: String, completion: @escaping ([InternetTrack]) -> Void) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let searchBot = MusicProHooks.searchMusicBot else {
            self.searchOpenSources(text, completion: completion)
            return
        }
        searchBot(trimmed) { tracks in
            if let tracks = tracks, !tracks.isEmpty {
                completion(tracks)
            } else {
                self.searchOpenSources(text, completion: completion)
            }
        }
    }

    /// Searches all open sources; results arrive once all have answered (or failed): full tracks first, then previews.
    private static func searchOpenSources(_ text: String, completion: @escaping ([InternetTrack]) -> Void) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            completion([])
            return
        }
        var audiusResults: [InternetTrack] = []
        var archiveResults: [InternetTrack] = []
        var ccmixterResults: [InternetTrack] = []
        var itunesResults: [InternetTrack] = []
        let group = DispatchGroup()

        if let url = URL(string: "\(audius)/tracks/search?app_name=\(appName)&limit=25&query=\(query(trimmed))") {
            group.enter()
            get(url) { json in
                if let root = json as? [String: Any], let data = root["data"] as? [[String: Any]] {
                    for o in data {
                        guard let id = o["id"] as? String else {
                            continue
                        }
                        let user = o["user"] as? [String: Any]
                        let artwork = (o["artwork"] as? [String: Any])?["150x150"] as? String
                        audiusResults.append(InternetTrack(
                            source: .audius,
                            sourceId: id,
                            title: o["title"] as? String ?? "",
                            artist: user?["name"] as? String ?? "",
                            durationSec: (o["duration"] as? NSNumber)?.intValue ?? 0,
                            downloadable: (o["is_downloadable"] as? Bool) ?? false,
                            artworkUrl: artwork.flatMap(URL.init(string:)),
                            audioUrl: URL(string: "\(audius)/tracks/\(id)/stream?app_name=\(appName)")
                        ))
                    }
                }
                group.leave()
            }
        }

        let archiveQuery = "(title:(\(trimmed)) OR creator:(\(trimmed))) AND mediatype:audio"
        if let url = URL(string: "https://archive.org/advancedsearch.php?q=\(query(archiveQuery))&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=creator&rows=25&output=json") {
            group.enter()
            get(url) { json in
                if let root = json as? [String: Any], let response = root["response"] as? [String: Any], let docs = response["docs"] as? [[String: Any]] {
                    for o in docs {
                        guard let id = o["identifier"] as? String else {
                            continue
                        }
                        archiveResults.append(InternetTrack(
                            source: .archive,
                            sourceId: id,
                            title: firstString(o["title"]),
                            artist: firstString(o["creator"]),
                            durationSec: 0,
                            downloadable: true,
                            artworkUrl: URL(string: "https://archive.org/services/img/\(query(id))"),
                            audioUrl: nil
                        ))
                    }
                }
                group.leave()
            }
        }

        if let url = URL(string: "https://ccmixter.org/api/query?f=json&search_type=any&limit=20&search=\(query(trimmed))") {
            group.enter()
            get(url) { json in
                if let data = json as? [[String: Any]] {
                    for o in data {
                        guard let id = (o["upload_id"] as? NSNumber)?.stringValue, let files = o["files"] as? [[String: Any]] else {
                            continue
                        }
                        var audio: URL?
                        var duration = 0
                        for f in files {
                            let info = f["file_format_info"] as? [String: Any]
                            if (info?["mime_type"] as? String) == "audio/mpeg", let link = f["download_url"] as? String, let url = URL(string: link) {
                                audio = url
                                duration = parseLength(info?["ps"] as? String ?? "")
                                break
                            }
                        }
                        guard let audioUrl = audio else {
                            continue
                        }
                        var track = InternetTrack(
                            source: .ccmixter,
                            sourceId: id,
                            title: o["upload_name"] as? String ?? "",
                            artist: (o["user_real_name"] as? String) ?? (o["user_name"] as? String ?? ""),
                            durationSec: duration,
                            downloadable: true,
                            artworkUrl: nil,
                            audioUrl: audioUrl
                        )
                        track.pageUrl = (o["file_page_url"] as? String).flatMap(URL.init(string:))
                        ccmixterResults.append(track)
                    }
                }
                group.leave()
            }
        }

        if let url = URL(string: "https://itunes.apple.com/search?media=music&entity=song&limit=20&term=\(query(trimmed))") {
            group.enter()
            get(url) { json in
                if let root = json as? [String: Any], let data = root["results"] as? [[String: Any]] {
                    for o in data {
                        guard let id = (o["trackId"] as? NSNumber)?.stringValue, let preview = (o["previewUrl"] as? String).flatMap(URL.init(string:)) else {
                            continue
                        }
                        var track = InternetTrack(
                            source: .itunes,
                            sourceId: id,
                            title: o["trackName"] as? String ?? "",
                            artist: o["artistName"] as? String ?? "",
                            durationSec: ((o["trackTimeMillis"] as? NSNumber)?.intValue ?? 0) / 1000,
                            downloadable: false,
                            artworkUrl: (o["artworkUrl100"] as? String).flatMap(URL.init(string:)),
                            audioUrl: preview
                        )
                        track.previewOnly = true
                        track.pageUrl = (o["trackViewUrl"] as? String).flatMap(URL.init(string:))
                        itunesResults.append(track)
                    }
                }
                group.leave()
            }
        }

        group.notify(queue: .main) {
            completion(audiusResults + ccmixterResults + archiveResults + itunesResults)
        }
    }

    /// Finds the file to play (`audioUrl`), with the full version when the bot can get one: `previewOnly` of the
    /// resolved track tells whether it did. Gives nil on failure.
    public static func resolve(_ track: InternetTrack, completion: @escaping (InternetTrack?) -> Void) {
        guard let fullId = track.fullId, let loadFull = MusicProHooks.loadFullMusicBotTrack else {
            self.resolveFile(track, completion: completion)
            return
        }
        loadFull(fullId) { full in
            var updated = track
            if let full = full {
                updated.fullFileId = full.sourceId
                updated.fullId = nil
                updated.previewOnly = false
                updated.playsPreview = false
                updated.audioUrl = nil
                if full.durationSec > 0 {
                    updated.durationSec = full.durationSec
                }
            } else {
                updated.playsPreview = true
            }
            self.resolveFile(updated, completion: completion)
        }
    }

    /// Internet Archive items are folders: finds the MP3 to play.
    private static func resolveFile(_ track: InternetTrack, completion: @escaping (InternetTrack?) -> Void) {
        if track.audioUrl != nil {
            completion(track)
            return
        }
        if track.source == .bot {
            guard let loadFile = MusicProHooks.loadMusicBotFile else {
                completion(nil)
                return
            }
            loadFile(track.fileId) { url in
                guard let url = url else {
                    completion(nil)
                    return
                }
                var resolved = track
                resolved.audioUrl = url
                completion(resolved)
            }
            return
        }
        guard let url = URL(string: "https://archive.org/metadata/\(query(track.sourceId))/files") else {
            completion(nil)
            return
        }
        get(url) { json in
            guard let root = json as? [String: Any], let files = root["result"] as? [[String: Any]] else {
                completion(nil)
                return
            }
            var best: String?
            var duration = track.durationSec
            for f in files {
                let name = f["name"] as? String ?? ""
                if name.lowercased().hasSuffix(".mp3") {
                    if best == nil || (f["format"] as? String) == "VBR MP3" {
                        best = name
                    }
                    if duration == 0, let length = f["length"] as? String {
                        duration = parseLength(length)
                    }
                }
            }
            guard let file = best, let encoded = file.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let audioUrl = URL(string: "https://archive.org/download/\(query(track.sourceId))/\(encoded)") else {
                completion(nil)
                return
            }
            var resolved = track
            resolved.audioUrl = audioUrl
            resolved.durationSec = duration
            completion(resolved)
        }
    }

    static func parseLength(_ value: String) -> Int {
        if value.contains(":") {
            return value.split(separator: ":").reduce(0) { $0 * 60 + Int(Double($1) ?? 0) }
        }
        return Int(Double(value) ?? 0)
    }
}

/// Where the playing internet track is. Apart from the player, so that only the slider redraws twice a second.
public final class InternetPlaybackTime: ObservableObject {
    @Published public fileprivate(set) var position: Double = 0.0
    /// 0 until the length is known.
    @Published public fileprivate(set) var duration: Double = 0.0
}

/// Plays internet tracks and reports them to the listening statistics, like Telegram's own player does.
public final class InternetPlayer: ObservableObject {
    public static let shared = InternetPlayer()

    @Published public private(set) var current: InternetTrack?
    @Published public private(set) var isPlaying = false
    /// The tapped track whose file is still being got.
    @Published public private(set) var loadingId: String?
    public let time = InternetPlaybackTime()
    private var loadingToken = 0
    private var player: AVPlayer?
    private var timeObserver: Any?

    private init() {
    }

    public func toggle(_ track: InternetTrack) {
        if self.current?.id == track.id, let player = self.player {
            if self.isPlaying {
                player.pause()
                self.isPlaying = false
            } else {
                MusicProHooks.pauseTelegramMusic?()
                player.play()
                self.isPlaying = true
            }
            return
        }
        // a second tap while the track loads gives it up
        let givesUp = self.loadingId == track.id
        self.stop()
        if givesUp {
            return
        }
        self.loadingId = track.id
        let token = self.loadingToken
        InternetMusicAPI.resolve(track) { [weak self] resolved in
            guard let self = self, self.loadingToken == token else {
                return
            }
            self.loadingId = nil
            guard let resolved = resolved, let url = resolved.audioUrl else {
                return
            }
            self.play(resolved, url: url)
        }
    }

    public func seek(to seconds: Double) {
        guard let player = self.player else {
            return
        }
        self.time.position = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func play(_ track: InternetTrack, url: URL) {
        self.stop()
        MusicProHooks.pauseTelegramMusic?()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        let player = AVPlayer(url: url)
        self.player = player
        self.current = track
        self.timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            self?.tick(time)
        }
        player.play()
        self.isPlaying = true
    }

    private func tick(_ time: CMTime) {
        guard let player = self.player, let track = self.current else {
            return
        }
        if time.isNumeric {
            self.time.position = time.seconds
        }
        if let duration = player.currentItem?.duration, duration.isNumeric, duration.seconds != self.time.duration {
            self.time.duration = duration.seconds
        }
        let playing = player.timeControlStatus == .playing
        if self.isPlaying && player.timeControlStatus == .paused && player.currentItem?.status == .readyToPlay,
           let duration = player.currentItem?.duration, duration.isNumeric, time.seconds >= duration.seconds - 0.5 {
            self.isPlaying = false
        }
        let owner = MusicProHooks.currentOwner?() ?? 0
        let statsTrack = MusicTrack(owner: owner, key: track.statsKey, title: track.title, artist: track.artist, durationMs: Int64(track.durationSec) * 1000)
        MusicListeningTracker.shared.update(track: playing ? statsTrack : nil, positionMs: time.isNumeric ? Int64(time.seconds * 1000) : -1, isPlaying: playing)
    }

    public func pause() {
        self.player?.pause()
        self.isPlaying = false
    }

    public func stop() {
        self.loadingToken += 1
        self.loadingId = nil
        self.time.position = 0.0
        self.time.duration = 0.0
        if let observer = self.timeObserver {
            self.player?.removeTimeObserver(observer)
        }
        self.timeObserver = nil
        self.player?.pause()
        self.player = nil
        self.current = nil
        self.isPlaying = false
        MusicListeningTracker.shared.update(track: nil, positionMs: -1, isPlaying: false)
    }
}

/// Pauses any music after the chosen time.
public final class MusicSleepTimer {
    public static let shared = MusicSleepTimer()
    private var fireDate: Date?
    private var timer: Timer?

    private init() {
    }

    public var minutesLeft: Int {
        guard let date = self.fireDate else {
            return 0
        }
        return max(0, Int(ceil(date.timeIntervalSinceNow / 60.0)))
    }

    public func start(minutes: Int) {
        self.cancel()
        self.fireDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        self.timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
            MusicProHooks.pauseTelegramMusic?()
            InternetPlayer.shared.pause()
            self?.fireDate = nil
            self?.timer = nil
        }
    }

    public func cancel() {
        self.timer?.invalidate()
        self.timer = nil
        self.fireDate = nil
        self.endOfTrackKey = nil
        self.endOfTrackArmed = false
    }

    /// "When this track ends": the key of the track to wait for (set on the next tick if nothing is known yet).
    private var endOfTrackKey: String?
    private var endOfTrackArmed = false
    private var lastTrackKey: String?

    public var isEndOfTrack: Bool {
        return self.endOfTrackArmed
    }

    /// Pauses Telegram's player when the playing track ends; false when nothing plays there.
    public func startEndOfTrack() -> Bool {
        self.cancel()
        guard let key = self.lastTrackKey else {
            return false
        }
        self.endOfTrackKey = key
        self.endOfTrackArmed = true
        return true
    }

    /// Called by the listening tracker twice a second on the main queue with what Telegram's player plays.
    func observe(track: MusicTrack?, positionMs: Int64, isPlaying: Bool) {
        self.lastTrackKey = track?.key
        guard self.endOfTrackArmed, let key = self.endOfTrackKey else {
            return
        }
        guard let track = track else {
            self.endOfTrackArmed = false
            self.endOfTrackKey = nil
            return
        }
        let ended = track.key != key || (track.durationMs > 0 && positionMs >= track.durationMs - 700)
        if ended {
            self.endOfTrackArmed = false
            self.endOfTrackKey = nil
            if isPlaying {
                MusicProHooks.pauseTelegramMusic?()
            }
        }
    }
}

final class InternetMusicModel: ObservableObject {
    @Published var query = ""
    @Published var results: [InternetTrack] = []
    @Published var loading = false
    @Published var message: String?
    @Published var downloading: Set<String> = []
    @Published var searchedQuery = ""

    func search() {
        let text = self.query
        self.loading = true
        self.searchedQuery = text.trimmingCharacters(in: .whitespacesAndNewlines)
        InternetMusicAPI.search(text) { [weak self] results in
            guard let self = self, self.query == text else {
                return
            }
            self.loading = false
            self.results = results
            self.message = results.isEmpty ? mpText("Nothing found", "Ничего не найдено") : nil
        }
    }

    private var playerObserver: AnyCancellable?

    init() {
        self.playerObserver = InternetPlayer.shared.$current.sink { [weak self] track in
            if let track = track {
                self?.update(track)
            }
        }
    }

    /// A played or downloaded track may have turned from a preview into the full one.
    private func update(_ track: InternetTrack) {
        if let index = self.results.firstIndex(where: { $0.id == track.id }) {
            self.results[index] = track
        }
    }

    /// Downloads into Saved Messages and Documents/kx7 Music, and hands the file to the share sheet ("Save to Files").
    func download(_ track: InternetTrack, present: @escaping (URL) -> Void) {
        if self.downloading.contains(track.id) {
            return
        }
        self.downloading.insert(track.id)
        InternetMusicAPI.resolve(track) { [weak self] resolved in
            guard let self = self else {
                return
            }
            guard let resolved = resolved, let url = resolved.audioUrl else {
                self.downloading.remove(track.id)
                self.message = mpText("Could not get the file", "Не удалось получить файл")
                return
            }
            self.update(resolved)
            if resolved.previewOnly {
                self.downloading.remove(track.id)
                self.message = mpText("The bot could not get the full track. Try again later.", "Бот не смог достать полный трек. Попробуйте позже.")
                return
            }
            let fileName = resolved.fileName
            URLSession.shared.downloadTask(with: url) { location, _, _ in
                var saved: URL?
                if let location = location, let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let folder = documents.appendingPathComponent("kx7 Music", isDirectory: true)
                    let target = folder.appendingPathComponent(fileName)
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: target)
                    if (try? FileManager.default.moveItem(at: location, to: target)) != nil {
                        saved = target
                    }
                }
                DispatchQueue.main.async {
                    self.downloading.remove(track.id)
                    if let saved = saved {
                        MusicProHooks.sendToSavedMessages?(resolved, saved)
                        self.message = mpText("Sent to Saved Messages", "Отправлено в «Избранное»")
                        present(saved)
                    } else {
                        self.message = mpText("Download failed", "Не удалось скачать")
                    }
                }
            }.resume()
        }
    }
}

/// The place in the playing track; drag to move.
private struct InternetSeekBar: View {
    @ObservedObject var time: InternetPlaybackTime
    let seek: (Double) -> Void
    @State private var dragged: Double?

    private func text(_ seconds: Double) -> String {
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    var body: some View {
        if self.time.duration > 0.0 {
            HStack(spacing: 8) {
                Text(self.text(self.dragged ?? self.time.position))
                Slider(value: Binding(get: {
                    return min(self.dragged ?? self.time.position, self.time.duration)
                }, set: { value in
                    self.dragged = value
                }), in: 0.0 ... self.time.duration, onEditingChanged: { editing in
                    if !editing, let value = self.dragged {
                        self.seek(value)
                        self.dragged = nil
                    }
                })
                Text(self.text(self.time.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundColor(.secondary)
        }
    }
}

struct InternetMusicView: View {
    @ObservedObject var model: InternetMusicModel
    @ObservedObject var player = InternetPlayer.shared
    let presentFile: (URL) -> Void
    let close: () -> Void

    private func durationText(_ seconds: Int) -> String {
        return seconds > 0 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : ""
    }

    private func subtitle(_ track: InternetTrack) -> String {
        if track.fullId != nil && (self.player.loadingId == track.id || self.model.downloading.contains(track.id)) {
            return [track.artist, mpText("loading the full track…", "загружаю полный трек…")].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return [track.artist, track.source.name, self.durationText(track.isShownAsPreview ? 30 : track.durationSec)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    private func cover(_ track: InternetTrack) -> some View {
        AsyncImage(url: track.artworkUrl) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.secondary.opacity(0.18)
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text(mpText(
                    "The search goes through @\(InternetMusicAPI.musicBot). If the bot finds nothing, kx7 looks in open sources: full tracks from Audius, ccMixter and the Internet Archive: download where the author allows it. Apple Music gives 30-second previews; the arrow opens the full track. Below the results the same search opens in Spotify, Yandex Music, YouTube Music, VK and others. The download button sends the track to Saved Messages. Listening counts in your statistics.",
                    "Поиск идёт через @\(InternetMusicAPI.musicBot). Если бот ничего не нашёл, kx7 ищет в открытых источниках: полные треки — из Audius, ccMixter и Internet Archive: скачать можно, если автор разрешил. Из Apple Music — отрывки по 30 секунд, стрелка открывает полный трек. Под результатами тот же поиск можно открыть в Spotify, Яндекс Музыке, YouTube Music, VK и других. Кнопка скачивания отправляет трек в «Избранное». Прослушивание идёт в статистику."))) {
                    HStack {
                        TextField(mpText("Artist or track", "Исполнитель или трек"), text: self.$model.query, onCommit: { self.model.search() })
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        if self.model.loading {
                            ProgressView()
                        } else {
                            Button(mpText("Search", "Найти")) { self.model.search() }
                        }
                    }
                    if let message = self.model.message {
                        Text(message).foregroundColor(.secondary)
                    }
                }
                Section {
                    if let first = self.model.results.first, first.source != .bot {
                        Text("@\(InternetMusicAPI.musicBot)" + mpText(" gave no tracks for this search, so these are from the open sources.", " не дал треков по этому запросу, поэтому здесь результаты из открытых источников."))
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    ForEach(self.model.results) { track in
                        VStack(spacing: 6) {
                            HStack(spacing: 12) {
                                self.cover(track)
                                Button(action: { self.player.toggle(track) }) {
                                    Image(systemName: self.player.loadingId == track.id ? "stop.circle" : self.player.current?.id == track.id && self.player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 30))
                                }
                                .buttonStyle(.plain)
                                .foregroundColor(.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title.isEmpty ? mpText("Untitled", "Без названия") : track.title).lineLimit(1)
                                    Text(self.subtitle(track))
                                        .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if track.isShownAsPreview && track.fullId != nil {
                                    Text(mpText("preview", "отрывок")).font(.caption2).foregroundColor(.secondary)
                                }
                                if track.downloadable {
                                    if self.model.downloading.contains(track.id) {
                                        ProgressView()
                                    } else {
                                        Button(action: { self.model.download(track, present: self.presentFile) }) {
                                            Image(systemName: "arrow.down.circle")
                                                .font(.system(size: 22))
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundColor(.accentColor)
                                    }
                                } else if track.previewOnly {
                                    Text(mpText("preview", "отрывок")).font(.caption2).foregroundColor(.secondary)
                                    if let page = track.pageUrl {
                                        Button(action: { UIApplication.shared.open(page) }) {
                                            Image(systemName: "arrow.up.forward.app")
                                                .font(.system(size: 22))
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundColor(.accentColor)
                                    }
                                } else {
                                    Text(mpText("listen only", "только слушать")).font(.caption2).foregroundColor(.secondary)
                                }
                            }
                            if self.player.current?.id == track.id {
                                InternetSeekBar(time: self.player.time, seek: { self.player.seek(to: $0) })
                            }
                        }
                    }
                }
                if !self.model.searchedQuery.isEmpty {
                    Section(header: Text(mpText("Find in other services", "Найти в других сервисах"))) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(InternetMusicAPI.externalSearchLinks(self.model.searchedQuery), id: \.0) { item in
                                    Button(item.0) { UIApplication.shared.open(item.1) }
                                        .buttonStyle(.plain)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(Color.secondary.opacity(0.18)))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationBarTitle(mpText("Music from the internet", "Музыка из интернета"), displayMode: .inline)
            .navigationBarItems(trailing: Button(mpText("Close", "Закрыть"), action: self.close))
        }
    }
}
