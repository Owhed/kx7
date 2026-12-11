import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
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
    private static var styleCheckedThisLaunch = false

    public static func attach(context: AccountContext) {
        self.context = context
        MusicProHooks.currentOwner = {
            return KxAccountBridge.context?.account.peerId.id._internalGetInt64Value() ?? 0
        }
        MusicProHooks.syncNow = { completion in
            KxAccountBridge.sync(upload: true, force: true, completion: completion)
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
        KxAppTime.shared.start()
        self.sync(upload: false, force: false, completion: nil)
        self.ensurePublicStyle()
    }

    private static func owner(_ context: AccountContext) -> Int64 {
        return context.account.peerId.id._internalGetInt64Value()
    }

    private static func defaultsKey(_ name: String, _ context: AccountContext) -> String {
        return "kx7.sync.\(name).\(owner(context))"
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

    // MARK: the name style other kx7 users see

    private static func ensurePublicStyle() {
        if self.styleCheckedThisLaunch || !KxPublicStyle.isSharing {
            return
        }
        self.styleCheckedThisLaunch = true
        self.writeBio(completion: { _ in })
    }

    private static func writeBio(completion: @escaping (String?) -> Void) {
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
