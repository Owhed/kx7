"""Wires the MusicPro module (submodules/MusicPro) into Telegram-iOS.

Run from anywhere:  python3 musicpro_apply_patches.py
Each edit must match exactly the expected number of times; a file that already has the marker is skipped.
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent
S = "submodules/"
MARK = "MusicPro"


def edit(rel, pairs, marker):
    p = ROOT / rel
    text = p.read_text(encoding="utf-8")
    if marker in text:
        print(f"skip {rel}")
        return
    for old, new, count in pairs:
        n = text.count(old)
        if n != count:
            sys.exit(f"{rel}: expected {count} match(es), found {n}:\n{old}")
        text = text.replace(old, new)
    p.write_text(text, encoding="utf-8", newline="\n")
    print(f"ok   {rel}")


def add_dep(build_rel, after):
    edit(build_rel, [(after, after + '\n        "//submodules/MusicPro:MusicPro",', 1)], marker="//submodules/MusicPro")


def add_import(rel, after="import Foundation\n"):
    edit(rel, [(after, after + "import MusicPro\n", 1)], marker="import MusicPro")


# ---------------------------------------------------------------- player: listening statistics
add_dep(S + "TelegramUI/BUILD", '        "//submodules/AccountContext:AccountContext",')
add_import(S + "TelegramUI/Sources/SharedMediaPlayer.swift")
edit(S + "TelegramUI/Sources/SharedMediaPlayer.swift", [
    ("""    private let audioLevelDisposable = MetaDisposable()
""", """    private let audioLevelDisposable = MetaDisposable()

    // MusicPro: listening statistics
    private let musicProStatusDisposable = MetaDisposable()
    private var musicProLastStatus: MediaPlayerStatus?
    private var musicProTimer: SwiftSignalKit.Timer?

    private func musicProTick() {
        var track: MusicTrack?
        var positionMs: Int64 = -1
        var isPlaying = false
        if let item = self.stateValue?.item, let playbackData = item.playbackData, case .music = playbackData.type, case .audio? = self.playbackItem, let status = self.musicProLastStatus {
            var title: String?
            var performer: String?
            if case let .music(itemTitle, itemPerformer, _, _, _)? = item.displayData {
                title = itemTitle
                performer = itemPerformer
            }
            var fileId: Int64?
            switch playbackData.source {
            case let .telegramFile(fileReference, _, _):
                fileId = fileReference.media.fileId.id
            }
            if case .playing = status.status {
                isPlaying = true
            }
            let elapsed = isPlaying ? max(0.0, CACurrentMediaTime() - status.generationTimestamp) * status.baseRate : 0.0
            positionMs = Int64((status.timestamp + elapsed) * 1000.0)
            track = MusicTrack(key: MusicTrack.makeKey(title: title, artist: performer, fileId: fileId), title: title ?? "", artist: performer ?? "", durationMs: Int64(max(0.0, status.duration) * 1000.0))
        }
        MusicListeningTracker.shared.update(track: track, positionMs: positionMs, isPlaying: isPlaying)
    }
""", 1),
    ("""                case let .audio(player):
                    self.audioPlayerValue.set(.single(player))""", """                case let .audio(player):
                    self.musicProLastStatus = nil
                    self.musicProStatusDisposable.set((player.status |> deliverOnMainQueue).startStrict(next: { [weak self] status in
                        self?.musicProLastStatus = status
                    }))
                    if self.musicProTimer == nil {
                        let timer = SwiftSignalKit.Timer(timeout: 0.5, repeat: true, completion: { [weak self] in
                            self?.musicProTick()
                        }, queue: Queue.mainQueue())
                        self.musicProTimer = timer
                        timer.start()
                    }
                    self.audioPlayerValue.set(.single(player))""", 1),
    ("""                default:
                    self.audioPlayerValue.set(.single(nil))""", """                default:
                    self.musicProStatusDisposable.set(nil)
                    self.musicProLastStatus = nil
                    self.audioPlayerValue.set(.single(nil))""", 1),
    ("""    deinit {
        self.stateDisposable?.dispose()""", """    deinit {
        self.musicProTimer?.invalidate()
        self.musicProStatusDisposable.dispose()
        MusicListeningTracker.shared.stop()
        self.stateDisposable?.dispose()""", 1),
], marker="musicProTick")

# ---------------------------------------------------------------- Settings: two entries
P = S + "TelegramUI/Components/PeerInfo/PeerInfoScreen/"
add_dep(P + "BUILD", '        "//submodules/SettingsUI",')
edit(P + "Sources/PeerInfoScreen.swift", [
    ("""    case powerSaving
    case businessSetup""", """    case powerSaving
    case musicStats // MusicPro
    case musicPro
    case businessSetup""", 1),
], marker="case musicStats")
edit(P + "Sources/PeerInfoSettingsItems.swift", [
    ("""        interaction.openSettings(.language)
    }))
""", """        interaction.openSettings(.language)
    }))
    // MusicPro
    items[.advanced]!.append(PeerInfoScreenDisclosureItem(id: 50, text: MusicProText.localized("Music stats", "Музыкальная статистика"), icon: PresentationResourcesSettings.dataAndStorage, action: {
        interaction.openSettings(.musicStats)
    }))
    items[.advanced]!.append(PeerInfoScreenDisclosureItem(id: 51, text: "Music Pro", icon: PresentationResourcesSettings.premium, action: {
        interaction.openSettings(.musicPro)
    }))
""", 1),
], marker="id: 50")
add_import(P + "Sources/PeerInfoSettingsItems.swift")
add_import(P + "Sources/PeerInfoScreenSettingsActions.swift")
edit(P + "Sources/PeerInfoScreenSettingsActions.swift", [
    ("""        case .powerSaving:
            push(energySavingSettingsScreen(context: self.context))""", """        case .powerSaving:
            push(energySavingSettingsScreen(context: self.context))
        case .musicStats:
            // MusicPro
            self.controller?.present(MusicProScreens.musicStats(), animated: true, completion: nil)
        case .musicPro:
            let context = self.context
            self.controller?.present(MusicProScreens.settings(openHiddenSettings: {
                if let debugController = context.sharedContext.makeDebugSettingsController(context: context) {
                    push(debugController)
                }
            }, openAppIcon: {
                push(themeSettingsController(context: context))
            }), animated: true, completion: nil)""", 1),
], marker="case .musicStats")

# ---------------------------------------------------------------- Search: Music tab first
C = S + "ChatListUI/"
add_dep(C + "BUILD", '        "//submodules/TelegramUIPreferences:TelegramUIPreferences",\n        "//submodules/AccountContext:AccountContext",')  # the library target, not its tests
add_import(C + "Sources/ChatListSearchPaneContainerNode.swift")
edit(C + "Sources/ChatListSearchPaneContainerNode.swift", [
    ("""        result.removeAll(where: { $0 == .downloads })
    }
""", """        result.removeAll(where: { $0 == .downloads })
    }
    // MusicPro: the Music tab right after Chats
    if !isForum && MusicProSettings.musicTabFirst, let index = result.firstIndex(of: .music) {
        result.remove(at: index)
        result.insert(.music, at: 1)
    }
""", 1),
], marker="MusicPro: the Music tab")

# ---------------------------------------------------------------- Pro: all app icons
T = S + "SettingsUI/"
add_dep(T + "BUILD", '        "//submodules/AccountContext:AccountContext",')
add_import(T + "Sources/Themes/ThemeSettingsController.swift")
edit(T + "Sources/Themes/ThemeSettingsController.swift", [
    ("""            let isPremium = peer?.isPremium ?? false
            if icon.isPremium && !isPremium {""", """            let isPremium = (peer?.isPremium ?? false) || MusicProSettings.isProEnabled // MusicPro
            if icon.isPremium && !isPremium {""", 1),
    ("let isPremium = peerView.peers[peerView.peerId]?.isPremium ?? false",
     "let isPremium = (peerView.peers[peerView.peerId]?.isPremium ?? false) || MusicProSettings.isProEnabled // MusicPro", 1),
], marker="|| MusicProSettings.isProEnabled")
# ---------------------------------------------------------------- kx7: account bridge, player hooks, name style
edit(S + "TelegramUI/Sources/SharedMediaPlayer.swift", [
    ("""    private func musicProTick() {
""", """    private func musicProTick() {
        // kx7: the sleep timer and the internet player pause this player; this player pauses the internet one
        MusicProHooks.pauseTelegramMusic = { [weak self] in
            self?.control(.playback(.pause))
        }
""", 1),
    ("""        MusicListeningTracker.shared.update(track: track, positionMs: positionMs, isPlaying: isPlaying)""",
     """        MusicListeningTracker.shared.update(track: track, positionMs: positionMs, isPlaying: isPlaying)
        if isPlaying {
            DispatchQueue.main.async {
                if InternetPlayer.shared.isPlaying {
                    InternetPlayer.shared.pause()
                }
            }
        }""", 1),
], marker="kx7: the sleep timer")

edit(C + "Sources/ChatListController.swift", [
    ("""        self.animationCache = context.animationCache
        self.animationRenderer = context.animationRenderer
""", """        self.animationCache = context.animationCache
        self.animationRenderer = context.animationRenderer
        KxAccountBridge.attach(context: context) // kx7: statistics in the account, time in the app, name style
""", 1),
], marker="KxAccountBridge.attach")

V = S + "TelegramUI/Components/ChatTitleView/"
add_dep(V + "BUILD", '        "//submodules/AccountContext",')
edit(V + "Sources/ChatTitleView.swift", [
    ("import AccountContext\n", "import AccountContext\nimport MusicPro\n", 1),
    ("""                                        segments = [.text(0, NSAttributedString(string: EnginePeer(peer).displayTitle(strings: self.strings, displayOrder: self.nameDisplayOrder), font: titleFont, textColor: titleTheme.rootController.navigationBar.primaryTextColor))]
                                    }
                                }""", """                                        // kx7: the name style a kx7 user keeps in their bio
                                        let kxName = NSAttributedString(string: EnginePeer(peer).displayTitle(strings: self.strings, displayOrder: self.nameDisplayOrder), font: titleFont, textColor: titleTheme.rootController.navigationBar.primaryTextColor)
                                        segments = [.text(0, KxPublicStyle.styledName(kxName, about: (peerView.cachedData as? CachedUserData)?.about))]
                                    }
                                }""", 1),
], marker="import MusicPro")

print("iOS patches applied")
