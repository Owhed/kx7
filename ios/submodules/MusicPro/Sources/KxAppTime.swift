import Foundation
import UIKit

/// Things only the app can do (it has the Telegram account); it fills these in at startup.
public enum MusicProHooks {
    /// Downloads the account's cloud copy, merges it and uploads a fresh one. The callback gets a short result.
    public static var syncNow: ((@escaping (String) -> Void) -> Void)?
    /// Called when the app goes to the background, to upload the cloud copy if it is due.
    public static var onAppBackground: (() -> Void)?
    /// Called when the app becomes active, to restore the cloud copy once per install and account.
    public static var onAppActive: (() -> Void)?
    /// Writes the name style into the bio (or removes it). The callback gets nil or an error text.
    public static var updatePublicStyle: ((@escaping (String?) -> Void) -> Void)?
    /// Pauses music in Telegram's own player (sleep timer, internet player).
    public static var pauseTelegramMusic: (() -> Void)?
    /// Asks the music bot with an inline query. The callback gets its tracks, or nil when it could not be asked.
    public static var searchMusicBot: ((String, @escaping ([InternetTrack]?) -> Void) -> Void)?
    /// Downloads a track of the bot's last answers through Telegram; gives a local file.
    public static var loadMusicBotFile: ((String, @escaping (URL?) -> Void) -> Void)?
    /// Waits for the full version of a preview by its `fullId`; gives the bot's file, or nil when there will be none.
    public static var loadFullMusicBotTrack: ((String, @escaping (InternetTrack?) -> Void) -> Void)?
    /// Sends a downloaded track (and its local file) to Saved Messages.
    public static var sendToSavedMessages: ((InternetTrack, URL) -> Void)?
    /// The account statistics belong to right now.
    public static var currentOwner: (() -> Int64)?
    /// Switches the app to the Discord look (dark neutral theme without bubbles, blurple accent). nil or an error text.
    public static var applyDiscordStyle: ((@escaping (String?) -> Void) -> Void)?
    /// Sets your name and profile color (Telegram's color id, -1 for none): into the bio for kx7 users and, with
    /// Premium, as the real Telegram color. The callback gets nil or an error text.
    public static var setProfileColor: ((Int, @escaping (String?) -> Void) -> Void)?
}

/// Counts the time the app is on screen, per account: while it is active, the elapsed time is written every
/// 10 seconds to the account that is current at that moment.
public final class KxAppTime {
    public static let shared = KxAppTime()

    private var lastMark: TimeInterval?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    private init() {
    }

    /// Safe to call more than once.
    public func start() {
        if !self.observers.isEmpty {
            return
        }
        let center = NotificationCenter.default
        self.observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.becameActive()
        })
        self.observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.resignedActive()
        })
        if UIApplication.shared.applicationState == .active {
            self.becameActive()
        }
    }

    private func becameActive() {
        if self.lastMark != nil {
            return
        }
        self.lastMark = ProcessInfo.processInfo.systemUptime
        self.timer?.invalidate()
        self.timer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.flush()
        }
        MusicProHooks.onAppActive?()
    }

    private func resignedActive() {
        self.flush()
        self.lastMark = nil
        self.timer?.invalidate()
        self.timer = nil
        MusicStatsStore.shared.flushToDisk()
        MusicProHooks.onAppBackground?()
    }

    private func flush() {
        guard let mark = self.lastMark else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        self.lastMark = now
        let delta = Int64((now - mark) * 1000.0)
        if delta > 0 && delta <= 60_000, let owner = MusicProHooks.currentOwner?(), owner != 0 {
            MusicStatsStore.shared.recordAppTime(owner: owner, ms: delta)
        }
    }
}
