import Foundation
import UIKit
import UserNotifications
import BackgroundTasks
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import LocalizedPeerData
import PlatformRestrictionMatching

/// kx7: notifications on iPhone without opening the app.
///
/// Telegram's own iPhone app gets every message as a push that Telegram's servers send through Apple to the app
/// "ph.telegra.Telegraph". kx7 is installed with Sideloadly or AltStore: it carries another bundle id, a free Apple ID
/// cannot sign it for push at all, and there is no kx7 server. So no push ever reaches it, and before this change the
/// app showed messages only while it was open.
///
/// Instead kx7 now shows a message that arrives while the app runs in the background as a notification of its own
/// (`kxPostBackgroundNotifications`). The app runs in the background
/// - for about half a minute after you leave it,
/// - all the time while music plays in it,
/// - when iOS wakes it to refresh in the background (`KxBackgroundRefresh`): iOS chooses when, from every 15 minutes
///   to a few times a day, depending on how often you use the app, the battery and Low Power Mode. It does not wake
///   an app you closed by swiping it away in the app switcher.
enum KxBackgroundRefresh {
    /// The identifier must be one of Info.plist's BGTaskSchedulerPermittedIdentifiers (`<bundle id>.refresh`, written
    /// at build time). Sideloadly and AltStore change the bundle id but may leave that list as it was, so the
    /// identifier is taken from the list itself rather than built from the current bundle id: registering one that
    /// is not in the list would stop the app.
    static let taskIdentifier: String? = {
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        if let bundleId = Bundle.main.bundleIdentifier, permitted.contains("\(bundleId).refresh") {
            return "\(bundleId).refresh"
        }
        return permitted.first(where: { $0.hasSuffix(".refresh") })
    }()

    /// How soon after the last refresh kx7 asks iOS to wake it again. iOS treats it as "not before".
    static let interval: Double = 15.0 * 60.0

    /// Called once, while the app finishes launching (iOS requires the handler before launch ends). Returns whether
    /// iOS accepted it.
    static func register(handler: @escaping (BGAppRefreshTask) -> Void) -> Bool {
        guard let taskIdentifier = self.taskIdentifier else {
            return false
        }
        let isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: DispatchQueue.main, launchHandler: { task in
            if let task = task as? BGAppRefreshTask {
                handler(task)
            } else {
                task.setTaskCompleted(success: false)
            }
        })
        Logger.shared.log("kx7", "background refresh registered: \(isRegistered) (\(taskIdentifier))")
        return isRegistered
    }

    /// Asks iOS for the next wake-up; a newer request replaces the one already waiting.
    static func schedule() {
        guard let taskIdentifier = self.taskIdentifier else {
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: self.interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch let e {
            Logger.shared.log("kx7", "background refresh submit error: \(e)")
        }
    }
}

/// Shows the messages that `notificationMessages` reports while the app is not on screen as notifications.
/// Follows the chat's own notification settings: `notify` is false and the message is marked muted for a muted
/// chat, a chat type turned off in Notifications and Sounds, or a silent message. Message previews turned off for the
/// chat type, the chat or the topic leave the text out.
func kxPostBackgroundNotifications(context: AccountContext, messageList: [([EngineRawMessage], EnginePeerGroupId, Bool, MessageHistoryThreadData?)], isLocked: Bool) {
    var settingsPeerIds = Set<EnginePeer.Id>()
    for (messages, _, _, _) in messageList {
        for message in messages {
            settingsPeerIds.insert(kxNotificationSettingsPeerId(message: message))
        }
    }
    let _ = (context.engine.data.get(
        TelegramEngine.EngineData.Item.NotificationSettings.Global(),
        EngineDataMap(settingsPeerIds.map(TelegramEngine.EngineData.Item.Peer.NotificationSettings.init(id:)))
    )
    |> deliverOnMainQueue).start(next: { globalSettings, peerSettings in
        kxPostBackgroundNotifications(context: context, messageList: messageList, isLocked: isLocked, globalSettings: globalSettings, peerSettings: peerSettings)
    })
}

/// The chat whose notification settings apply to the message, as in TelegramCore's `messagesForNotification`: a
/// mention or a reply to you follows its author's.
private func kxNotificationSettingsPeerId(message: EngineRawMessage) -> EnginePeer.Id {
    for attribute in message.attributes {
        if let attribute = attribute as? NotificationInfoMessageAttribute, attribute.flags.contains(.personal), let author = message.author {
            return author.id
        }
    }
    return message.id.peerId
}

/// Whether the notification may show the message's text: the chat type's setting, then the chat's, then the topic's,
/// as TelegramCore's `resolveNotificationSettings` does.
private func kxDisplaysPreview(message: EngineRawMessage, chatPeer: EnginePeer, threadData: MessageHistoryThreadData?, globalSettings: EngineGlobalNotificationSettings, peerSettings: EnginePeer.NotificationSettings?) -> Bool {
    var displaysPreview: Bool
    var isMonoForum = false
    if message.id.peerId.namespace == Namespaces.Peer.CloudUser {
        displaysPreview = globalSettings.privateChats.displayPreviews
    } else if case let .channel(channel) = chatPeer {
        isMonoForum = channel.isMonoForum
        if case .broadcast = channel.info {
            displaysPreview = globalSettings.channels.displayPreviews
        } else {
            displaysPreview = globalSettings.groupChats.displayPreviews
        }
    } else {
        displaysPreview = globalSettings.groupChats.displayPreviews
    }
    if let peerSettings {
        switch peerSettings.displayPreviews {
        case .default:
            break
        case .show:
            displaysPreview = true
        case .hide:
            displaysPreview = false
        }
    }
    if let threadData, !isMonoForum {
        switch threadData.notificationSettings.displayPreviews {
        case .default:
            break
        case .show:
            displaysPreview = true
        case .hide:
            displaysPreview = false
        }
    }
    return displaysPreview
}

private func kxPostBackgroundNotifications(context: AccountContext, messageList: [([EngineRawMessage], EnginePeerGroupId, Bool, MessageHistoryThreadData?)], isLocked: Bool, globalSettings: EngineGlobalNotificationSettings, peerSettings: [EnginePeer.Id: EnginePeer.NotificationSettings]) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let contentSettings = context.currentContentSettings.with { $0 }
    let accountPeerId = context.account.peerId

    for (messages, _, notify, threadData) in messageList {
        guard notify else {
            continue
        }
        for message in messages {
            if message.flags.contains(.Incoming) == false && !message.flags.contains(.WasScheduled) {
                continue
            }
            let isMuted = message.attributes.contains(where: { attribute in
                if let attribute = attribute as? NotificationInfoMessageAttribute {
                    return attribute.flags.contains(.muted)
                }
                return false
            })
            if isMuted {
                continue
            }
            if let forwardInfo = message.forwardInfo, forwardInfo.flags.contains(.isImported) {
                continue
            }
            var isSkippedAction = false
            for media in message.media {
                if let action = media as? TelegramMediaAction {
                    if case .messageAutoremoveTimeoutUpdated = action.action {
                        isSkippedAction = true
                    } else if case .conferenceCall = action.action {
                        isSkippedAction = true
                    }
                }
            }
            if isSkippedAction {
                continue
            }
            if message.restrictionReason(platform: "ios", contentSettings: contentSettings) != nil {
                continue
            }
            guard let chatPeer = message.peers[message.id.peerId] else {
                continue
            }
            if EnginePeer(chatPeer).restrictionText(platform: "ios", contentSettings: contentSettings) != nil {
                continue
            }

            let content = UNMutableNotificationContent()
            if isLocked || message.id.peerId.namespace == Namespaces.Peer.SecretChat {
                // A passcode-locked app and secret chats show no names and no text, like Telegram's own notifications.
                content.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "kx7"
                content.body = presentationData.strings.Watch_MessageView_Title
            } else {
                let chatTitle = EnginePeer(chatPeer).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                var title = chatTitle
                if let author = message.author, author.id != chatPeer.id {
                    let authorTitle = EnginePeer(author).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                    if let threadData {
                        title = "\(authorTitle) → \(threadData.info.title)"
                    } else {
                        title = "\(authorTitle) @ \(chatTitle)"
                    }
                } else if let threadData {
                    title = "\(threadData.info.title) (\(chatTitle))"
                }
                content.title = title
                if kxDisplaysPreview(message: message, chatPeer: EnginePeer(chatPeer), threadData: threadData, globalSettings: globalSettings, peerSettings: peerSettings[kxNotificationSettingsPeerId(message: message)]) {
                    let (text, _, _) = descriptionStringForMessage(contentSettings: contentSettings, message: EngineMessage(message), strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId)
                    content.body = text.string
                } else {
                    content.body = presentationData.strings.Watch_MessageView_Title
                }
            }
            content.sound = .default
            content.threadIdentifier = "\(message.id.peerId.toInt64())"
            // The keys AppDelegate reads when the notification is tapped: it opens this chat in this account.
            var userInfo: [AnyHashable: Any] = [
                "accountId": context.account.id.int64,
                "peerId": message.id.peerId.toInt64()
            ]
            if let threadId = message.threadId, threadData != nil {
                userInfo["threadId"] = threadId
            }
            content.userInfo = userInfo

            // "m<peer>:<namespace>:<id>": ClearNotificationsManager removes the notification once the chat is read.
            let identifier = "m\(message.id.peerId.toInt64()):\(message.id.namespace):\(message.id.id)"
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil), withCompletionHandler: { error in
                if let error {
                    Logger.shared.log("kx7", "background notification error: \(error)")
                }
            })
        }
    }
}
