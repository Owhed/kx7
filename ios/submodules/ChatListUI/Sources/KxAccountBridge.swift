import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import AccountContext
import MusicPro

/// Connects kx7's own features (MusicPro) to the signed-in account:
/// - statistics kept in the account: a JSON file in Saved Messages tagged #kx7sync, the same format as kx7 for
///   Android. The newest copy is merged in (each day keeps the larger value) before every upload, so a phone never
///   overwrites what another one saved;
/// - the name style other kx7 users see, written into the bio as invisible characters (KxPublicStyle);
/// - the account the time-in-app counter and the statistics belong to.
public enum KxAccountBridge {
    private static let tag = "#kx7sync"
    private static let caption = "#kx7sync\nkx7: статистика музыки и времени в приложении. Не удаляйте — так она сохраняется в аккаунте и переносится на другие устройства."
    private static let uploadInterval: TimeInterval = 30 * 60

    private static weak var context: AccountContext?
    private static var busy = false
    private static var uploadedStamp: Int64 = -1
    private static var styleCheckedAccounts = Set<Int64>()

    public static func attach(context: AccountContext) {
        self.context = context
        // kx7's screens follow Telegram's language
        KxLanguage.telegramLanguage = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        MusicProHooks.currentOwner = {
            return KxAccountBridge.context?.account.peerId.id._internalGetInt64Value() ?? 0
        }
        MusicProHooks.syncNow = { completion in
            KxAccountBridge.sync(upload: true, force: true, completion: completion)
        }
        MusicProHooks.searchMusicBot = { query, completion in
            KxAccountBridge.searchMusicBot(query, completion: completion)
        }
        MusicProHooks.loadMusicBotFile = { id, completion in
            KxAccountBridge.loadMusicBotFile(id, completion: completion)
        }
        MusicProHooks.loadFullMusicBotTrack = { id, completion in
            KxAccountBridge.loadFullMusicBotTrack(id, deadline: Date().addingTimeInterval(90.0), completion: completion)
        }
        MusicProHooks.sendToSavedMessages = { track, url in
            KxAccountBridge.sendToSavedMessages(track, url: url)
        }
        MusicProHooks.onAppActive = {
            KxAccountBridge.sync(upload: false, force: false, completion: nil)
            KxAccountBridge.ensurePublicStyle()
        }
        MusicProHooks.onAppBackground = {
            KxAccountBridge.sync(upload: true, force: false, completion: nil)
        }
        MusicProHooks.updatePublicStyle = { completion in
            KxAccountBridge.writeBio(completion: completion)
        }
        MusicProHooks.applyDiscordStyle = { completion in
            KxAccountBridge.applyDiscordStyle(completion: completion)
        }
        MusicProHooks.setProfileColor = { colorId, completion in
            KxPublicStyle.ownColor = colorId
            KxAccountBridge.setPremiumColor(colorId)
            KxAccountBridge.writeBio(completion: completion)
        }
        KxAppTime.shared.start()
        // every signed-in account carries the same kx7 style: write it to this one's bio too
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            KxAccountBridge.ensurePublicStyle()
        }
        // kx7 users' name and profile colors, everywhere Telegram draws a user's color
        KxPublicStyle.addOwnId(self.owner(context))
        KxPeerColorOverride.provider = { userId in
            return KxPublicStyle.colorOverride(userId: userId)
        }
        // kx7 profile backgrounds (Discord's profile themes), for you and the kx7 users whose bios were read
        KxPeerColorOverride.bannerProvider = { userId in
            let banner = KxPublicStyle.bannerOf(userId: userId)
            return banner > 0 ? Int32(banner) : nil
        }
        KxProfileBanner.colors = { id in
            guard let colors = KxDecor.bannerColors(id), colors.count >= 2 else {
                return nil
            }
            return (edge: colors[0], center: colors[1])
        }
        // the Discord look is kx7's default: applied once, so a theme chosen later in Appearance stays
        if !UserDefaults.standard.bool(forKey: "kx7.discordDefaultsApplied") {
            UserDefaults.standard.set(true, forKey: "kx7.discordDefaultsApplied")
            self.applyDiscordStyle(completion: { _ in })
        } else if !UserDefaults.standard.bool(forKey: "kx7.interfacePageApplied") {
            // 1.1 colored only buttons: the color chosen there now covers the whole interface
            self.applyDiscordStyle(onlyIfInUse: true, completion: { _ in })
        }
        UserDefaults.standard.set(true, forKey: "kx7.interfacePageApplied")
        let dailyChanged = KxTheme.takeDailyColorIfNeeded()
        let nightChanged = KxTheme.takeNightBlackIfNeeded()
        if dailyChanged || nightChanged {
            // kx7 "Color of the day" and "Black at night", only while the kx7 look is in use
            self.applyDiscordStyle(onlyIfInUse: true, completion: { _ in })
        }
        self.sync(upload: false, force: false, completion: nil)
        self.ensurePublicStyle()
        self.startPresenceTracking(context)
    }

    private static func owner(_ context: AccountContext) -> Int64 {
        return context.account.peerId.id._internalGetInt64Value()
    }

    private static func defaultsKey(_ name: String, _ context: AccountContext) -> String {
        return "kx7.sync.\(name).\(owner(context))"
    }

    // MARK: music search through the Telegram bot

    /// What the bot answered with, by track id: a file in Telegram, or a web link Telegram fetches for us.
    private static var musicBotMedia: [String: (media: EngineRawMedia, resource: TelegramMediaResource, fileExtension: String)] = [:]

    /// What @owhedsavebot and kx7 agreed on. The offset of a query tells the bot this kx7 asks for full versions
    /// itself: a track it has no file of yet comes as a 30-second preview with the id "dz…" and the full track's
    /// length, and the caption of every track is a link to its cover. "kx7:full:dz…" then asks for that one track: the
    /// answer is the file, or the preview when there will be no full version, or nothing while the bot is still
    /// getting it.
    private static let musicBotOffset = "kx7"
    private static let musicBotFullQuery = "kx7:full:"
    private static let musicBotFullIdPrefix = "dz"

    private static func loadFullMusicBotTrack(_ id: String, deadline: Date, completion: @escaping (InternetTrack?) -> Void) {
        self.searchMusicBot(self.musicBotFullQuery + id) { tracks in
            if let track = tracks?.first {
                completion(track.previewOnly ? nil : track)
            } else if Date() < deadline {
                Queue.mainQueue().after(1.0) {
                    KxAccountBridge.loadFullMusicBotTrack(id, deadline: deadline, completion: completion)
                }
            } else {
                completion(nil)
            }
        }
    }

    /// The bot's file goes as it is; a track from the open sources is uploaded.
    private static func sendToSavedMessages(_ track: InternetTrack, url: URL) {
        guard let context = self.context else {
            return
        }
        let file: TelegramMediaFile
        if track.source == .bot, let botFile = self.musicBotMedia[track.fileId]?.media as? TelegramMediaFile {
            file = botFile
        } else {
            guard let data = try? Data(contentsOf: url) else {
                return
            }
            let id = Int64.random(in: Int64.min ... Int64.max)
            let resource = LocalFileMediaResource(fileId: id, size: Int64(data.count), isSecretRelated: false)
            context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)
            file = TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: url.pathExtension == "m4a" ? "audio/mp4" : "audio/mpeg", size: Int64(data.count), attributes: [.FileName(fileName: url.lastPathComponent), .Audio(isVoice: false, duration: track.durationSec, title: track.title, performer: track.artist, waveform: nil)], alternativeRepresentations: [])
        }
        let message: EnqueueMessage = .message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: file), threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
        let _ = enqueueMessages(account: context.account, peerId: context.account.peerId, messages: [message]).start()
    }

    private static func searchMusicBot(_ query: String, completion: @escaping ([InternetTrack]?) -> Void) {
        guard let context = self.context else {
            completion(nil)
            return
        }
        var answered = false
        let finish: ([InternetTrack]?) -> Void = { tracks in
            if answered {
                return
            }
            answered = true
            completion(tracks)
        }
        let results: Signal<ChatContextResultCollection?, NoError> = context.engine.peers.resolvePeerByName(name: InternetMusicAPI.musicBot, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else {
                return .complete()
            }
            return .single(peer)
        }
        |> take(1)
        |> mapToSignal { peer -> Signal<ChatContextResultCollection?, NoError> in
            guard let peer = peer else {
                return .single(nil)
            }
            return context.engine.messages.requestChatContextResults(botId: peer.id, peerId: context.account.peerId, query: query, offset: KxAccountBridge.musicBotOffset)
            |> map { results -> ChatContextResultCollection? in
                return results?.results
            }
            |> `catch` { _ -> Signal<ChatContextResultCollection?, NoError> in
                return .single(nil)
            }
        }
        let disposable = (results
        |> take(1)
        |> deliverOnMainQueue).start(next: { collection in
            guard let collection = collection else {
                finish(nil)
                return
            }
            finish(collection.results.compactMap { KxAccountBridge.musicBotTrack($0) })
        })
        Queue.mainQueue().after(15.0) {
            disposable.dispose()
            finish(nil)
        }
    }

    private static func musicBotTrack(_ result: ChatContextResult) -> InternetTrack? {
        let id: String
        let media: EngineRawMedia
        let resource: TelegramMediaResource
        let attributes: [TelegramMediaFileAttribute]
        let mimeType: String
        let resultTitle: String?
        let resultDescription: String?
        var previewOnly = false
        var fullId: String?
        var isAudio = false
        switch result {
        case let .internalReference(reference):
            guard let file = reference.file else {
                return nil
            }
            id = "\(file.fileId.id)"
            media = file
            resource = file.resource
            attributes = file.attributes
            mimeType = file.mimeType
            resultTitle = reference.title
            resultDescription = reference.description
        case let .externalReference(reference):
            guard let content = reference.content, reference.type == "audio" || content.mimeType.hasPrefix("audio/") else {
                return nil
            }
            let link: String
            if let web = content.resource as? WebFileReferenceMediaResource {
                link = web.url
            } else if let web = content.resource as? HttpReferenceMediaResource {
                link = web.url
            } else {
                return nil
            }
            guard link.hasPrefix("https://") else {
                return nil
            }
            id = link
            media = content
            resource = content.resource
            attributes = content.attributes
            mimeType = content.mimeType
            resultTitle = reference.title
            resultDescription = reference.description
            // Deezer's and Apple's catalogue links play 30 seconds only
            let host = URL(string: link)?.host ?? ""
            previewOnly = host.hasSuffix("dzcdn.net") || host.hasSuffix("itunes.apple.com")
            if previewOnly && result.id.hasPrefix(self.musicBotFullIdPrefix) {
                fullId = result.id
            }
            isAudio = true
        }
        var title = ""
        var artist = ""
        var duration = 0
        for attribute in attributes {
            if case let .Audio(isVoice, seconds, audioTitle, performer, _) = attribute {
                if isVoice {
                    return nil
                }
                isAudio = true
                title = audioTitle ?? ""
                artist = performer ?? ""
                duration = seconds
            }
        }
        if !isAudio {
            return nil
        }
        if title.isEmpty {
            title = resultTitle ?? ""
        }
        if artist.isEmpty {
            artist = resultDescription ?? ""
        }
        var artworkUrl: URL?
        if case let .auto(caption, _, _) = result.message, caption.hasPrefix("https://") {
            artworkUrl = URL(string: caption)
        }
        let isMp4 = mimeType.contains("mp4") || mimeType.contains("m4a") || mimeType.contains("aac")
        self.musicBotMedia[id] = (media: media, resource: resource, fileExtension: isMp4 ? "m4a" : "mp3")
        return InternetTrack.fromBot(id: id, title: title, artist: artist, durationSec: duration, previewOnly: previewOnly, artworkUrl: artworkUrl, fullId: fullId)
    }

    private static func loadMusicBotFile(_ id: String, completion: @escaping (URL?) -> Void) {
        guard let context = self.context, let item = self.musicBotMedia[id] else {
            completion(nil)
            return
        }
        let reference = AnyMediaReference.standalone(media: item.media)
        let fetch = context.engine.resources.fetch(reference: reference.resourceReference(item.resource), userLocation: .other, userContentType: .audio).start()
        var finished = false
        let finish: (Data?) -> Void = { data in
            if finished {
                return
            }
            finished = true
            fetch.dispose()
            guard let data = data, !data.isEmpty else {
                completion(nil)
                return
            }
            // the player goes by the file's extension, and Telegram's own copy has none
            let target = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("kx7-bot-track-\(UInt32.random(in: 0 ... UInt32.max)).\(item.fileExtension)")
            completion((try? data.write(to: target)) != nil ? target : nil)
        }
        let _ = (context.engine.resources.data(resource: EngineMediaResource(item.resource))
        |> filter { $0.isComplete }
        |> take(1)
        |> deliverOnMainQueue).start(next: { data in
            finish(data.read())
        })
        Queue.mainQueue().after(120.0) {
            finish(nil)
        }
    }

    // MARK: statistics in the account

    private static func findSyncMessages(_ context: AccountContext, completion: @escaping ([EngineMessage]?) -> Void) {
        let peerId = context.account.peerId
        let _ = (context.engine.messages.searchMessages(location: .peer(peerId: peerId, fromId: nil, tags: nil, reactions: nil, threadId: nil, minDate: nil, maxDate: nil), query: tag, state: nil, limit: 20)
        |> take(1)
        |> timeout(20.0, queue: Queue.mainQueue(), alternate: .complete())
        |> deliverOnMainQueue).start(next: { result, _ in
            let messages = result.messages.map { EngineMessage($0) }.filter { message in
                return message.text.hasPrefix(tag) && message.media.contains(where: { $0 is TelegramMediaFile })
            }.sorted(by: { $0.id.id > $1.id.id })
            completion(messages)
        }, completed: {
            // completion is called once from next; a completion without a value means the search failed
        })
    }

    private static func download(_ context: AccountContext, message: EngineMessage, completion: @escaping (Data?) -> Void) {
        guard let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile else {
            completion(nil)
            return
        }
        let reference = AnyMediaReference.message(message: MessageReference(message._asMessage()), media: file)
        let fetch = context.engine.resources.fetch(reference: reference.resourceReference(file.resource), userLocation: .peer(message.id.peerId), userContentType: .file).start()
        var finished = false
        let _ = (context.engine.resources.data(resource: EngineMediaResource(file.resource))
        |> filter { $0.isComplete }
        |> take(1)
        |> deliverOnMainQueue).start(next: { data in
            if finished {
                return
            }
            finished = true
            fetch.dispose()
            completion(data.read())
        })
        Queue.mainQueue().after(60.0) {
            if !finished {
                finished = true
                fetch.dispose()
                completion(nil)
            }
        }
    }

    /// Merges the newest cloud copy (if it is new to this phone), then uploads a fresh one when asked and due.
    private static func sync(upload: Bool, force: Bool, completion: ((String) -> Void)?) {
        guard let context = self.context else {
            completion?(MusicProText.localized("Sign in first", "Сначала войдите в аккаунт"))
            return
        }
        if !MusicProSettings.cloudSync && !force {
            return
        }
        let owner = self.owner(context)
        let defaults = UserDefaults.standard
        if upload && !force {
            let last = defaults.double(forKey: defaultsKey("uploaded", context))
            if self.uploadedStamp == MusicStatsStore.shared.changeStamp || Date().timeIntervalSince1970 - last < uploadInterval {
                return
            }
        }
        if !upload && defaults.bool(forKey: defaultsKey("restored", context)) {
            return
        }
        if self.busy {
            completion?(MusicProText.localized("Sync is already running", "Синхронизация уже идёт"))
            return
        }
        self.busy = true
        var answered = false
        let finish: (String) -> Void = { text in
            if answered {
                return
            }
            answered = true
            KxAccountBridge.busy = false
            completion?(text)
        }
        // a search that never answers must not keep sync blocked
        Queue.mainQueue().after(90.0) {
            finish(MusicProText.localized("No answer from Telegram, try later", "Telegram не ответил, попробуйте позже"))
        }
        self.findSyncMessages(context) { found in
            guard let found = found else {
                finish(MusicProText.localized("Could not reach the account, try later", "Не удалось связаться с аккаунтом, попробуйте позже"))
                return
            }
            let afterMerge: () -> Void = {
                defaults.set(true, forKey: KxAccountBridge.defaultsKey("restored", context))
                if !upload {
                    finish(MusicProText.localized("Up to date", "Актуально"))
                    return
                }
                KxAccountBridge.uploadCopy(context, owner: owner, replacing: found, finish: finish)
            }
            let seenKey = KxAccountBridge.defaultsKey("seenMessage", context)
            if let newest = found.first, defaults.integer(forKey: seenKey) != Int(newest.id.id) {
                KxAccountBridge.download(context, message: newest) { data in
                    guard let data = data else {
                        finish(MusicProText.localized("Could not download the saved copy", "Не удалось скачать сохранённую копию"))
                        return
                    }
                    MusicStatsStore.shared.importBackup(owner: owner, json: data) { count in
                        if count < 0 {
                            finish(MusicProText.localized("The saved copy is damaged", "Сохранённая копия повреждена"))
                            return
                        }
                        defaults.set(Int(newest.id.id), forKey: seenKey)
                        afterMerge()
                    }
                }
            } else {
                afterMerge()
            }
        }
    }

    private static func uploadCopy(_ context: AccountContext, owner: Int64, replacing old: [EngineMessage], finish: @escaping (String) -> Void) {
        let stamp = MusicStatsStore.shared.changeStamp
        MusicStatsStore.shared.export(owner: owner) { data in
            guard let data = data, !data.isEmpty else {
                finish(MusicProText.localized("Nothing to save", "Нечего сохранять"))
                return
            }
            let id = Int64.random(in: Int64.min ... Int64.max)
            let resource = LocalFileMediaResource(fileId: id, size: Int64(data.count), isSecretRelated: false)
            context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)
            let file = TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "application/json", size: Int64(data.count), attributes: [.FileName(fileName: "kx7-stats.json")], alternativeRepresentations: [])
            let message: EnqueueMessage = .message(text: caption, attributes: [], inlineStickers: [:], mediaReference: .standalone(media: file), threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
            let _ = enqueueMessages(account: context.account, peerId: context.account.peerId, messages: [message]).start()

            KxAccountBridge.uploadedStamp = stamp
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: KxAccountBridge.defaultsKey("uploaded", context))
            if !old.isEmpty {
                let ids = old.map { $0.id }
                // the new copy uploads first; the old ones go once it has had time to arrive
                Queue.mainQueue().after(30.0) {
                    let _ = context.engine.messages.deleteMessagesInteractively(messageIds: ids, type: .forEveryone).start()
                }
            }
            finish(MusicProText.localized("Saved to your account", "Сохранено в аккаунте"))
        }
    }

    // MARK: the Discord look

    /// Discord desktop: a dark neutral theme without bubbles (messages as a list with names), the blurple accent and
    /// Discord's dark chat gray as the background. All through the app's own theme settings, so Appearance can undo it.
    private static func applyDiscordStyle(onlyIfInUse: Bool = false, completion: @escaping (String?) -> Void) {
        guard let context = self.context else {
            completion(MusicProText.localized("Sign in first", "Сначала войдите в аккаунт"))
            return
        }
        let neutralNight = PresentationThemeReference.builtin(.neutralNight)
        // kx7 interface color: Discord blue, your profile color or your own color, on the chosen background
        var accent: UInt32 = KxTheme.discordBlue
        if KxTheme.accentMode == KxTheme.accentCustom {
            accent = KxTheme.customColor
        } else if KxTheme.accentMode == KxTheme.accentProfile, KxPublicStyle.ownColor >= 0 {
            accent = KxTheme.argb(context.peerNameColors.get(PeerNameColor(rawValue: Int32(KxPublicStyle.ownColor)), dark: true).main)
        }
        KxTheme.resolvedAccent = accent
        // one index per background: colors are compared without their wallpaper (see KxPageTheme)
        let discord = PresentationThemeAccentColor(index: 7701 + Int32(max(0, min(3, KxTheme.background))), baseColor: .preset, accentColor: KxTheme.controlColor(accent: accent), bubbleColors: [], wallpaper: .color(KxTheme.backgroundColor(accent: accent)))
        let _ = (updatePresentationThemeSettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
            if onlyIfInUse {
                let index = settings.themeSpecificAccentColors[neutralNight.index]?.index ?? 0
                if settings.chatBubbleSettings.bubbleMode || !(7701 ... 7704).contains(index) {
                    return settings
                }
            }
            var chatBubbleSettings = settings.chatBubbleSettings
            chatBubbleSettings.bubbleMode = false
            chatBubbleSettings.bubblelessTheme = neutralNight
            chatBubbleSettings.bubblelessAutomaticTheme = neutralNight
            var accentColors = settings.themeSpecificAccentColors
            accentColors[neutralNight.index] = discord
            return settings
                .withUpdatedChatBubbleSettings(chatBubbleSettings)
                .withUpdatedThemeSpecificAccentColors(accentColors)
        })
        |> deliverOnMainQueue).start(completed: {
            completion(nil)
        })
    }

    // MARK: profile color

    /// With Premium the chosen color also becomes the real Telegram name and profile color.
    private static func setPremiumColor(_ colorId: Int) {
        guard let context = self.context, context.isPremium, colorId >= 0 else {
            return
        }
        let color = PeerNameColor(rawValue: Int32(colorId))
        let _ = context.engine.accountData.updateNameColorAndEmoji(nameColor: .preset(color: color, backgroundEmojiId: nil), profileColor: color, profileBackgroundEmojiId: nil).start()
    }

    // MARK: when chat partners were here

    private static let presenceListDisposable = MetaDisposable()
    private static let presenceDisposable = MetaDisposable()
    private static var presenceNames: [EnginePeer.Id: String] = [:]
    private static var lastPresences: [EnginePeer.Id: EnginePeer.Presence?] = [:]
    /// The people you chat with, in chat list order (no bots, not yourself, not deleted, not the service account).
    private static var friendPeers: [EnginePeer] = []
    /// The friends row on top of the chat list: those people, the ones online first.
    public static let friends = ValuePromise<[KxFriend]>([], ignoreRepeated: true)
    private static var onlineSince: [EnginePeer.Id: Double] = [:]
    private static var presenceTimer: SwiftSignalKit.Timer?
    private static var lastOutgoingReads: [EnginePeer.Id: KxOutgoingRead] = [:]

    /// Watches the online status of the private chats in the chat list and writes down each online session.
    private static func startPresenceTracking(_ context: AccountContext) {
        let selfId = context.account.peerId
        self.presenceListDisposable.set((context.engine.messages.chatList(group: .root, count: 100)
        |> mapToThrottled { list -> Signal<EngineChatList, NoError> in
            // a busy group changes the list many times a second: look at the latest one once a second
            return .single(list) |> then(.complete() |> delay(1.0, queue: Queue.concurrentDefaultQueue()))
        }
        |> map { list -> ([EnginePeer.Id: String], [EnginePeer.Id: KxOutgoingRead], [EnginePeer]) in
            var result: [EnginePeer.Id: String] = [:]
            var reads: [EnginePeer.Id: KxOutgoingRead] = [:]
            var people: [EnginePeer] = []
            // newest chats first, as the chat list shows them
            let ordered = list.items.sorted(by: { $0.index > $1.index })
            for item in ordered {
                if let peer = item.renderedPeer.peers[item.renderedPeer.peerId], case let .user(user) = peer, user.botInfo == nil, user.id != selfId {
                    result[user.id] = [user.firstName, user.lastName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !peer.isDeleted && user.id.id._internalGetInt64Value() != 777000 && people.count < 30 {
                        people.append(peer)
                    }
                    // your last message in the chat, and whether they have read it
                    if let message = item.messages.max(by: { $0.id.id < $1.id.id }), !message.flags.contains(.Incoming) {
                        reads[user.id] = KxOutgoingRead(messageId: message.id.id, read: item.readCounters?.isOutgoingMessageIndexRead(message.index) ?? false)
                    }
                }
            }
            return (result, reads, people)
        }
        |> deliverOnMainQueue).start(next: { names, reads, people in
            KxAccountBridge.noteReads(context, reads, names: names)
            let changedPeople = people.map { $0.id } != KxAccountBridge.friendPeers.map { $0.id }
            KxAccountBridge.friendPeers = people
            KxAccountBridge.publishFriends()
            if changedPeople {
                KxAccountBridge.watchFriendDecor(context, people.map { $0.id })
            }
            let changed = Set(names.keys) != Set(KxAccountBridge.presenceNames.keys)
            KxAccountBridge.presenceNames = names
            if changed {
                KxAccountBridge.subscribePresences(context, Array(names.keys))
            }
        }))
        if self.presenceTimer == nil {
            // a status that simply expires sends no update: look again now and then
            let timer = SwiftSignalKit.Timer(timeout: 30.0, repeat: true, completion: {
                if let context = KxAccountBridge.context {
                    KxAccountBridge.evaluatePresences(context)
                }
            }, queue: Queue.mainQueue())
            self.presenceTimer = timer
            timer.start()
        }
    }

    /// "Opened the chat and read your messages": your last message there went from unread to read.
    private static func noteReads(_ context: AccountContext, _ reads: [EnginePeer.Id: KxOutgoingRead], names: [EnginePeer.Id: String]) {
        let now = Date().timeIntervalSince1970
        let owner = self.owner(context)
        for (peerId, current) in reads {
            if let previous = self.lastOutgoingReads[peerId], previous.messageId == current.messageId, !previous.read, current.read {
                KxPresenceStore.shared.add(owner: owner, peer: peerId.id._internalGetInt64Value(), name: names[peerId] ?? "", start: now, end: now, read: true)
            }
        }
        self.lastOutgoingReads = reads
    }

    private static func subscribePresences(_ context: AccountContext, _ ids: [EnginePeer.Id]) {
        self.presenceDisposable.set((context.engine.data.subscribe(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Presence.init)))
        |> deliverOnMainQueue).start(next: { presences in
            KxAccountBridge.lastPresences = presences
            KxAccountBridge.evaluatePresences(context)
        }))
    }

    private static let friendAboutDisposable = MetaDisposable()
    private static var fetchedAbout: Set<EnginePeer.Id> = []

    /// Reads the bios of the people you chat with, so their kx7 frames, backgrounds and colors show (in the friends
    /// row, the chats and their profiles), and asks the server once for those not read yet.
    private static func watchFriendDecor(_ context: AccountContext, _ ids: [EnginePeer.Id]) {
        self.friendAboutDisposable.set((context.engine.data.subscribe(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.AboutText.init)))
        |> deliverOnMainQueue).start(next: { abouts in
            var changed = false
            for (peerId, about) in abouts {
                if case let .known(value) = about {
                    let userId = peerId.id._internalGetInt64Value()
                    let before = (KxPublicStyle.frameOf(userId: userId), KxPublicStyle.nameplateOf(userId: userId))
                    KxPublicStyle.remember(userId: userId, about: value)
                    if KxPublicStyle.frameOf(userId: userId) != before.0 || KxPublicStyle.nameplateOf(userId: userId) != before.1 {
                        changed = true
                    }
                } else if !KxAccountBridge.fetchedAbout.contains(peerId) {
                    KxAccountBridge.fetchedAbout.insert(peerId)
                    let _ = context.engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId).start()
                }
            }
            if changed {
                KxAccountBridge.publishFriends()
            }
        }))
    }

    private static func publishFriends() {
        let now = Date().timeIntervalSince1970
        var online: [KxFriend] = []
        var others: [KxFriend] = []
        for peer in self.friendPeers {
            var isOnline = false
            if let presence = self.lastPresences[peer.id] ?? nil, case let .present(until) = presence.status {
                isOnline = Double(until) > now
            }
            if isOnline {
                online.append(KxFriend(peer: peer, isOnline: true, frame: KxPublicStyle.frameOf(userId: peer.id.id._internalGetInt64Value()), nameplate: KxPublicStyle.nameplateOf(userId: peer.id.id._internalGetInt64Value())))
            } else {
                others.append(KxFriend(peer: peer, isOnline: false, frame: KxPublicStyle.frameOf(userId: peer.id.id._internalGetInt64Value()), nameplate: KxPublicStyle.nameplateOf(userId: peer.id.id._internalGetInt64Value())))
            }
        }
        self.friends.set(online + others)
    }

    private static func evaluatePresences(_ context: AccountContext) {
        self.publishFriends()
        let now = Date().timeIntervalSince1970
        let owner = self.owner(context)
        for (peerId, presence) in self.lastPresences {
            var online = false
            if let presence = presence, case let .present(until) = presence.status {
                online = Double(until) > now
            }
            if online {
                if self.onlineSince[peerId] == nil {
                    self.onlineSince[peerId] = now
                }
            } else if let since = self.onlineSince.removeValue(forKey: peerId) {
                var end = now
                if let presence = presence, presence.lastActivity > 0 {
                    end = min(now, Double(presence.lastActivity))
                }
                KxPresenceStore.shared.add(owner: owner, peer: peerId.id._internalGetInt64Value(), name: self.presenceNames[peerId] ?? "", start: since, end: end)
            }
        }
    }

    // MARK: the name style other kx7 users see

    private static func ensurePublicStyle() {
        guard let accountId = self.context?.account.peerId.id._internalGetInt64Value() else {
            return
        }
        if self.styleCheckedAccounts.contains(accountId) || !KxPublicStyle.isSharing && KxPublicStyle.ownColor < 0 && KxPublicStyle.ownFrame == 0 && KxPublicStyle.ownBanner == 0 && KxPublicStyle.ownEffect == 0 && KxPublicStyle.ownNameplate == 0 {
            return
        }
        self.styleCheckedAccounts.insert(accountId)
        self.writeBio(completion: { _ in })
    }

    private static func writeBio(completion: @escaping (String?) -> Void) {
        // the style changed: the other signed-in accounts get it when they are next opened
        if let accountId = self.context?.account.peerId.id._internalGetInt64Value() {
            self.styleCheckedAccounts = [accountId]
        }
        guard let context = self.context else {
            completion(MusicProText.localized("Sign in first", "Сначала войдите в аккаунт"))
            return
        }
        let peerId = context.account.peerId
        let _ = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.AboutText(id: peerId))
        |> filter { about in
            if case .known = about {
                return true
            }
            return false
        }
        |> take(1)
        |> timeout(15.0, queue: Queue.mainQueue(), alternate: .single(.unknown))
        |> deliverOnMainQueue).start(next: { about in
            guard case let .known(value) = about else {
                // never write a bio we have not read: that would erase the user's text
                completion(MusicProText.localized("Open your profile once and try again", "Откройте свой профиль и попробуйте снова"))
                return
            }
            let current = value ?? ""
            let wanted = KxPublicStyle.withMarker(current)
            if wanted == current {
                completion(nil)
                return
            }
            let _ = (context.engine.accountData.updateAbout(about: wanted)
            |> deliverOnMainQueue).start(error: { _ in
                completion(MusicProText.localized("Telegram did not accept the change (is the bio too long?)", "Telegram не принял изменение (описание слишком длинное?)"))
            }, completed: {
                completion(nil)
            })
        })
    }
}

/// Your last message in a chat and whether it has been read, to notice the moment it is.
private struct KxOutgoingRead: Equatable {
    let messageId: Int32
    let read: Bool
}

/// One person in the friends row: someone you chat with, and whether they are online now.
public struct KxFriend: Equatable {
    public let peer: EnginePeer
    public let isOnline: Bool
    /// Their kx7 avatar frame (`KxDecor`), 0 for none.
    public let frame: Int
    /// Their kx7 nameplate (`KxDecor.nameplates`), 0 for none.
    public let nameplate: Int
}
