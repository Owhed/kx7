import Foundation
import SwiftUI
import UIKit

/// "When they were here": when your chat partners were online, written down on this phone as Telegram reports their
/// status (the app fills it in from the chat list). Kept 30 days in Application Support/MusicPro/presence.json.
public final class KxPresenceStore: @unchecked Sendable {
    public static let shared = KxPresenceStore()

    public struct Session: Codable, Equatable {
        public var owner: Int64
        public var peer: Int64
        public var name: String
        public var start: Double
        public var end: Double
        /// nil or 1: online session; 2: opened the chat and read your messages (start = end = that moment)
        public var type: Int?

        public var isRead: Bool {
            return self.type == 2
        }
    }

    private let queue = DispatchQueue(label: "KxPresenceStore")
    private var sessions: [Session]?
    private static let keepSeconds: Double = 30 * 24 * 60 * 60
    /// The whole history is one file read into memory, so it must stay small on any account.
    private static let maxSessions = 20000
    /// Changes not written yet (on `queue`).
    private var saveScheduled = false

    private init() {
        // iOS may end the app any time after it leaves the screen
        let _ = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil, using: { [weak self] _ in
            guard let self else {
                return
            }
            self.queue.sync {
                self.saveIfNeeded()
            }
        })
    }

    private var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("MusicPro", isDirectory: true).appendingPathComponent("presence.json")
    }

    private func loaded() -> [Session] {
        if let sessions = self.sessions {
            return sessions
        }
        var result: [Session] = []
        if let url = self.fileURL, let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([Session].self, from: data) {
            result = decoded
        }
        let cutoff = Date().timeIntervalSince1970 - KxPresenceStore.keepSeconds
        result.removeAll(where: { $0.start < cutoff })
        if result.count > KxPresenceStore.maxSessions {
            result.removeFirst(result.count - KxPresenceStore.maxSessions)
        }
        self.sessions = result
        return result
    }

    /// Writes the file at most every 15 seconds: each write encodes the whole history.
    private func scheduleSave() {
        if self.saveScheduled {
            return
        }
        self.saveScheduled = true
        self.queue.asyncAfter(deadline: .now() + 15.0) {
            self.saveIfNeeded()
        }
    }

    private func saveIfNeeded() {
        if self.saveScheduled {
            self.saveScheduled = false
            self.save()
        }
    }

    private func save() {
        guard let sessions = self.sessions, let url = self.fileURL else {
            return
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(sessions) {
            // who was online when is personal: encrypted by iOS until the phone is first unlocked, and kept out of
            // iCloud and computer backups
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var excluded = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? excluded.setResourceValues(values)
        }
    }

    public func add(owner: Int64, peer: Int64, name: String, start: Double, end: Double, read: Bool = false) {
        self.queue.async {
            let _ = self.loaded()
            // in place: a local copy would duplicate the whole history on every event
            self.sessions?.append(Session(owner: owner, peer: peer, name: name, start: start, end: max(start, end), type: read ? 2 : 1))
            if let count = self.sessions?.count, count > KxPresenceStore.maxSessions + 1000 {
                self.sessions?.removeFirst(count - KxPresenceStore.maxSessions)
            }
            self.scheduleSave()
        }
    }

    /// One row per chat partner (newest session first), for the list screen.
    public func people(owner: Int64, completion: @escaping ([Session]) -> Void) {
        self.queue.async {
            var latest: [Int64: Session] = [:]
            for session in self.loaded() where session.owner == owner {
                if let current = latest[session.peer], current.start >= session.start {
                    continue
                }
                latest[session.peer] = session
            }
            let result = latest.values.sorted(by: { $0.start > $1.start })
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    public func sessions(owner: Int64, peer: Int64, completion: @escaping ([Session]) -> Void) {
        self.queue.async {
            let result = self.loaded().filter { $0.owner == owner && $0.peer == peer }.sorted(by: { $0.start > $1.start })
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
}

private func kxClock(_ time: Double) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: time))
}

private func kxDay(_ time: Double) -> String {
    let date = Date(timeIntervalSince1970: time)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) {
        return mpText("Today", "Сегодня")
    }
    if calendar.isDateInYesterday(date) {
        return mpText("Yesterday", "Вчера")
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: mpText("en", "ru"))
    formatter.dateFormat = "d MMMM"
    return formatter.string(from: date)
}

struct KxPresencePeopleView: View {
    let owner: Int64
    @State private var people: [KxPresenceStore.Session] = []

    var body: some View {
        List {
            Section(footer: Text(mpText(
                "Kept on this phone for 30 days, from the moment kx7 is open: when people were online and when they read your last message. Online times are known only for people who let you see their last seen.",
                "Хранится на этом телефоне 30 дней, пока kx7 открыт: когда собеседник был в сети и когда прочитал ваше последнее сообщение. Время в сети известно, только если человек не скрыл от вас «последний визит»."))) {
                if self.people.isEmpty {
                    Text(mpText("Nothing yet.", "Пока пусто.")).foregroundColor(.secondary)
                }
                ForEach(self.people, id: \.peer) { session in
                    NavigationLink(destination: KxPresenceDetailView(owner: self.owner, peer: session.peer, name: session.name)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.name).lineLimit(1)
                            Text(kxDay(session.start) + ", " + (session.isRead ? mpText("read your messages at ", "прочитал(а) в ") + kxClock(session.start) : kxClock(session.start) + " – " + kxClock(session.end)))
                                .font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .navigationBarTitle(mpText("When they were here", "Когда заходили"), displayMode: .inline)
        .onAppear {
            KxPresenceStore.shared.people(owner: self.owner) { self.people = $0 }
        }
    }
}

struct KxPresenceDetailView: View {
    let owner: Int64
    let peer: Int64
    let name: String
    @State private var sessions: [KxPresenceStore.Session] = []

    var body: some View {
        List {
            ForEach(Array(self.sessions.enumerated()), id: \.offset) { _, session in
                VStack(alignment: .leading, spacing: 2) {
                    if session.isRead {
                        Text(mpText("Opened the chat and read your messages", "Заходил(а) в чат и прочитал(а) ваши сообщения") + " · " + kxDay(session.start))
                        Text(kxClock(session.start)).font(.footnote).foregroundColor(.secondary)
                    } else {
                        Text(mpText("Was online", "Был(а) в сети") + " · " + kxDay(session.start))
                        Text(kxClock(session.start) + " – " + kxClock(session.end) + " · " + "\(max(1, Int((session.end - session.start) / 60))) " + mpText("min", "мин"))
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
        .navigationBarTitle(self.name, displayMode: .inline)
        .onAppear {
            KxPresenceStore.shared.sessions(owner: self.owner, peer: self.peer) { self.sessions = $0 }
        }
    }
}
