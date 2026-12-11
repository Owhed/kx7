import Foundation
import UIKit
import AVFoundation
import SwiftUI

/// Music from open libraries: Audius (artists publish there themselves; some allow downloads) and the Internet
/// Archive (free and public-domain recordings). The same sources as kx7 for Android.
public struct InternetTrack: Identifiable, Equatable {
    public enum Source: Equatable {
        case audius
        case archive
    }

    public var id: String { return (self.source == .audius ? "a:" : "i:") + self.sourceId }
    public let source: Source
    public let sourceId: String
    public let title: String
    public let artist: String
    public var durationSec: Int
    public let downloadable: Bool
    public let artworkUrl: URL?
    public var audioUrl: URL?

    public var statsKey: String {
        return MusicTrack.makeKey(title: self.title, artist: self.artist, fileId: nil)
    }
}

public enum InternetMusicAPI {
    private static let audius = "https://api.audius.co/v1"
    private static let appName = "kx7"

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

    /// Searches both libraries; results arrive once both have answered (or failed).
    public static func search(_ text: String, completion: @escaping ([InternetTrack]) -> Void) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            completion([])
            return
        }
        var audiusResults: [InternetTrack] = []
        var archiveResults: [InternetTrack] = []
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

        group.notify(queue: .main) {
            completion(audiusResults + archiveResults)
        }
    }

    /// Internet Archive items are folders: finds the MP3 to play.
    public static func resolve(_ track: InternetTrack, completion: @escaping (InternetTrack?) -> Void) {
        if track.audioUrl != nil {
            completion(track)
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

/// Plays internet tracks and reports them to the listening statistics, like Telegram's own player does.
public final class InternetPlayer: ObservableObject {
    public static let shared = InternetPlayer()

    @Published public private(set) var current: InternetTrack?
    @Published public private(set) var isPlaying = false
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
        InternetMusicAPI.resolve(track) { [weak self] resolved in
            guard let self = self, let resolved = resolved, let url = resolved.audioUrl else {
                return
            }
            self.play(resolved, url: url)
        }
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
    }
}

final class InternetMusicModel: ObservableObject {
    @Published var query = ""
    @Published var results: [InternetTrack] = []
    @Published var loading = false
    @Published var message: String?
    @Published var downloading: Set<String> = []

    func search() {
        let text = self.query
        self.loading = true
        InternetMusicAPI.search(text) { [weak self] results in
            guard let self = self, self.query == text else {
                return
            }
            self.loading = false
            self.results = results
            self.message = results.isEmpty ? mpText("Nothing found", "Ничего не найдено") : nil
        }
    }

    /// Downloads into Documents/kx7 Music and hands the file to the share sheet ("Save to Files").
    func download(_ track: InternetTrack, present: @escaping (URL) -> Void) {
        if self.downloading.contains(track.id) {
            return
        }
        self.downloading.insert(track.id)
        InternetMusicAPI.resolve(track) { [weak self] resolved in
            guard let self = self else {
                return
            }
            guard let url = resolved?.audioUrl else {
                self.downloading.remove(track.id)
                self.message = mpText("Could not get the file", "Не удалось получить файл")
                return
            }
            URLSession.shared.downloadTask(with: url) { location, _, _ in
                var saved: URL?
                if let location = location, let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let folder = documents.appendingPathComponent("kx7 Music", isDirectory: true)
                    let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>")
                    let base = "\(track.artist) - \(track.title)".components(separatedBy: unsafe).joined(separator: "_")
                    let target = folder.appendingPathComponent(String(base.prefix(120)) + ".mp3")
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: target)
                    if (try? FileManager.default.moveItem(at: location, to: target)) != nil {
                        saved = target
                    }
                }
                DispatchQueue.main.async {
                    self.downloading.remove(track.id)
                    if let saved = saved {
                        present(saved)
                    } else {
                        self.message = mpText("Download failed", "Не удалось скачать")
                    }
                }
            }.resume()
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

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text(mpText(
                    "Searches Audius and the Internet Archive: music that artists and libraries publish openly. Downloads are offered only where the author allows them; other tracks can be listened to here. Listening counts in your statistics.",
                    "Поиск по Audius и Internet Archive — музыка, которую авторы и библиотеки выкладывают открыто. Скачать можно там, где автор это разрешил, остальное можно слушать здесь. Прослушивание идёт в статистику."))) {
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
                    ForEach(self.model.results) { track in
                        HStack(spacing: 12) {
                            Button(action: { self.player.toggle(track) }) {
                                Image(systemName: self.player.current?.id == track.id && self.player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 30))
                            }
                            .buttonStyle(.plain)
                            .foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title.isEmpty ? mpText("Untitled", "Без названия") : track.title).lineLimit(1)
                                Text([track.artist, track.source == .audius ? "Audius" : "Internet Archive", self.durationText(track.durationSec)].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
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
                            } else {
                                Text(mpText("listen only", "только слушать")).font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationBarTitle(mpText("Music from the internet", "Музыка из интернета"), displayMode: .inline)
            .navigationBarItems(trailing: Button(mpText("Close", "Закрыть"), action: self.close))
        }
    }
}
