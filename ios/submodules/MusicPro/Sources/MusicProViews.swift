import Foundation
import SwiftUI
import UIKit

/// Russian when the phone's first language is Russian-family, otherwise English.
func mpText(_ en: String, _ ru: String) -> String {
    return KxLanguage.isRussian ? ru : en
}

func mpDuration(_ ms: Int64) -> String {
    let seconds = max(0, ms / 1000)
    let hours = seconds / 3600
    let minutes = (seconds % 3600) / 60
    if hours == 0 && minutes == 0 {
        return "\(seconds) " + mpText("s", "с")
    }
    if hours == 0 {
        return "\(minutes) " + mpText("min", "мин")
    }
    return "\(hours) " + mpText("h", "ч") + " \(minutes) " + mpText("min", "мин")
}

func mpTracks(_ n: Int) -> String {
    let ru = mpText("en", "ru") == "ru"
    if !ru {
        return "\(n) " + (n == 1 ? "track" : "tracks")
    }
    let m100 = n % 100, m10 = n % 10
    let word = (11...14).contains(m100) ? "треков" : (m10 == 1 ? "трек" : ((2...4).contains(m10) ? "трека" : "треков"))
    return "\(n) \(word)"
}

private func periodName(_ p: MusicStatsPeriod) -> String {
    switch p {
    case .today: return mpText("Today", "Сегодня")
    case .month: return mpText("This month", "За месяц")
    case .year: return mpText("This year", "За год")
    case .allTime: return mpText("All time", "За всё время")
    }
}

private let cardGradients: [[Color]] = [
    [Color(red: 0.24, green: 0.55, blue: 1.0), Color(red: 0.15, green: 0.76, blue: 0.91)],
    [Color(red: 0.63, green: 0.36, blue: 1.0), Color(red: 0.94, green: 0.33, blue: 0.61)],
    [Color(red: 1.0, green: 0.54, blue: 0.24), Color(red: 0.95, green: 0.29, blue: 0.24)],
    [Color(red: 0.13, green: 0.70, blue: 0.42), Color(red: 0.09, green: 0.64, blue: 0.63)],
]

final class MusicStatsModel: ObservableObject {
    let owner: Int64
    @Published var snapshot = MusicStatsSnapshot()

    init(owner: Int64) {
        self.owner = owner
    }

    @Published var topPeriod: MusicStatsPeriod = .month
    private var timer: Timer?

    func start() {
        self.reload()
        self.timer?.invalidate()
        self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.reload()
        }
    }

    func stop() {
        self.timer?.invalidate()
        self.timer = nil
    }

    func reload() {
        let period = self.topPeriod
        MusicStatsStore.shared.snapshot(owner: self.owner, topPeriod: period) { [weak self] snapshot in
            guard let self = self, self.topPeriod == period else {
                return
            }
            self.snapshot = snapshot
        }
    }

    func select(_ period: MusicStatsPeriod) {
        self.topPeriod = period
        self.reload()
    }

    @Published var syncing = false
    @Published var syncResult: String?

    func syncNow() {
        guard let sync = MusicProHooks.syncNow, !self.syncing else {
            return
        }
        self.syncing = true
        sync { [weak self] result in
            DispatchQueue.main.async {
                self?.syncing = false
                self?.syncResult = result
                self?.reload()
            }
        }
    }
}

private let appGradients: [[Color]] = [
    [Color(red: 0.15, green: 0.65, blue: 0.60), Color(red: 0.30, green: 0.82, blue: 0.88)],
    [Color(red: 0.36, green: 0.42, blue: 0.75), Color(red: 0.26, green: 0.65, blue: 0.96)],
    [Color(red: 0.67, green: 0.28, blue: 0.74), Color(red: 0.49, green: 0.34, blue: 0.76)],
    [Color(red: 0.93, green: 0.25, blue: 0.48), Color(red: 1.0, green: 0.44, blue: 0.26)],
]

private func weekdayShort(_ weekday: Int) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: mpText("en", "ru"))
    let names = formatter.shortWeekdaySymbols ?? []
    return weekday >= 1 && weekday <= names.count ? names[weekday - 1] : ""
}

struct WeekBars: View {
    let values: [Int64]
    let days: [Int]
    let colors: [Color]

    var body: some View {
        let maxValue = max(1, self.values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(0 ..< 7, id: \.self) { i in
                VStack(spacing: 4) {
                    Text(self.values[i] > 0 ? (self.values[i] >= 3_600_000 ? "\(self.values[i] / 3_600_000)" + mpText("h", "ч") : "\(max(1, self.values[i] / 60_000))" + mpText("m", "м")) : "")
                        .font(.system(size: 10)).foregroundColor(.secondary)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(i == 6 ? self.colors[1] : self.colors[0])
                        .opacity(self.values[i] > 0 ? 1.0 : 0.25)
                        .frame(height: self.values[i] > 0 ? max(6, 90 * CGFloat(self.values[i]) / CGFloat(maxValue)) : 3)
                    Text(i == 6 ? mpText("today", "сег.") : weekdayShort(self.days[i]))
                        .font(.system(size: 11)).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 130, alignment: .bottom)
        .padding(.vertical, 6)
    }
}

struct MusicStatsView: View {
    @ObservedObject var model: MusicStatsModel
    let close: () -> Void
    @State private var confirmReset = false

    var body: some View {
        NavigationView {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mpText("Listened in total", "Всего прослушано")).font(.subheadline).foregroundColor(.white.opacity(0.85))
                        Text(String(format: "%.1f ", Double(self.model.snapshot.listenedMs[3]) / 3_600_000.0) + mpText("h", "ч"))
                            .font(.system(size: 40, weight: .bold)).foregroundColor(.white)
                        Text(mpDuration(self.model.snapshot.listenedMs[3]) + " · " + mpTracks(self.model.snapshot.trackCount[3]))
                            .font(.subheadline).foregroundColor(.white.opacity(0.85))
                        Text("🔥 " + mpText("Streak: ", "Дней подряд: ") + "\(self.model.snapshot.streakDays) · " + mpText("plays: ", "прослушиваний: ") + "\(self.model.snapshot.plays[3])")
                            .font(.subheadline).foregroundColor(.white.opacity(0.85))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [Color(red: 0.36, green: 0.36, blue: 0.94), Color(red: 0.71, green: 0.30, blue: 0.91)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .cornerRadius(18)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(MusicStatsPeriod.allCases, id: \.rawValue) { period in
                            Button(action: { self.model.select(period) }) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(periodName(period)).font(.footnote).foregroundColor(.white.opacity(0.9))
                                    Text(mpDuration(self.model.snapshot.listenedMs[period.rawValue])).font(.system(size: 21, weight: .bold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
                                    Text(mpTracks(self.model.snapshot.trackCount[period.rawValue])).font(.caption).foregroundColor(.white.opacity(0.8))
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                                .background(LinearGradient(colors: cardGradients[period.rawValue], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .cornerRadius(16)
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white, lineWidth: self.model.topPeriod == period ? 2.5 : 0).padding(3))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(mpText(
                        "Statistics belong to the account you are signed in with. Only time while a track is actually playing is counted: pauses and loading are skipped. A play counts after 30 seconds. Tap a card to see its top tracks.",
                        "Статистика привязана к аккаунту, в который вы вошли. Считается только время, когда трек реально играет: пауза и загрузка не учитываются. Прослушивание засчитывается через 30 секунд. Нажмите на карточку, чтобы увидеть её топ треков."))
                }

                Section {
                    Button(action: {
                        KxWrapped.share(snapshot: self.model.snapshot, periodTitle: periodName(self.model.topPeriod), period: self.model.topPeriod.rawValue)
                    }) {
                        HStack(spacing: 10) {
                            Image(systemName: "square.and.arrow.up")
                            Text(mpText("Share my music summary", "Поделиться итогами музыки"))
                        }
                    }
                } footer: {
                    Text(mpText("A picture with your time, top artists and tracks for the selected card, for a chat or a story.", "Картинка с вашим временем, топом исполнителей и треков за выбранный период: для чата или сторис."))
                }

                Section(header: Text(mpText("Last 7 days", "Последние 7 дней"))) {
                    WeekBars(values: self.model.snapshot.lastWeekMs, days: self.model.snapshot.lastWeekDays, colors: [cardGradients[0][0], cardGradients[1][0]])
                }

                if !self.model.snapshot.topArtists.isEmpty {
                    Section(header: Text(mpText("Top artists", "Топ исполнителей") + " · " + periodName(self.model.topPeriod))) {
                        ForEach(Array(self.model.snapshot.topArtists.enumerated()), id: \.element.name) { index, artist in
                            HStack(spacing: 12) {
                                Text("\(index + 1)").font(.headline).frame(width: 26).foregroundColor(index < 3 ? cardGradients[index][0] : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(artist.name).lineLimit(1)
                                    Text(mpTracks(artist.tracks)).font(.footnote).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(mpDuration(artist.listenedMs)).font(.subheadline.bold()).foregroundColor(.accentColor)
                            }
                        }
                    }
                }

                Section(header: Text(mpText("Time in kx7", "Время в kx7")), footer: Text(mpText(
                    "Counted while kx7 is open on the screen, separately for every account.",
                    "Считается, пока kx7 открыт на экране, отдельно для каждого аккаунта."))) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(MusicStatsPeriod.allCases, id: \.rawValue) { period in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(periodName(period)).font(.footnote).foregroundColor(.white.opacity(0.9))
                                Text(mpDuration(self.model.snapshot.appMs[period.rawValue])).font(.system(size: 21, weight: .bold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                            .background(LinearGradient(colors: appGradients[period.rawValue], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .cornerRadius(16)
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    WeekBars(values: self.model.snapshot.appLastWeekMs, days: self.model.snapshot.lastWeekDays, colors: [appGradients[0][0], appGradients[1][0]])
                }

                Section(header: Text(mpText("Account", "Аккаунт")), footer: Text(mpText(
                    "Statistics are saved as a file in Saved Messages (tagged #kx7sync) and come back automatically on any iPhone or Android phone with kx7 after you sign in. Do not delete that message.",
                    "Статистика сохраняется файлом в «Избранном» (с меткой #kx7sync) и сама возвращается на любом iPhone или Android с kx7 после входа в аккаунт. Не удаляйте это сообщение."))) {
                    Toggle(mpText("Keep statistics in the account", "Хранить статистику в аккаунте"), isOn: Binding(get: { MusicProSettings.cloudSync }, set: { value in
                        MusicProSettings.cloudSync = value
                        if value {
                            self.model.syncNow()
                        }
                        self.model.objectWillChange.send()
                    }))
                    Button(action: { self.model.syncNow() }) {
                        HStack {
                            Text(mpText("Sync now", "Синхронизировать сейчас"))
                            Spacer()
                            if self.model.syncing {
                                ProgressView()
                            } else if let result = self.model.syncResult {
                                Text(result).foregroundColor(.secondary).font(.footnote)
                            }
                        }
                    }
                }

                Section(header: Text(mpText("Top 10", "Топ-10") + " · " + periodName(self.model.topPeriod))) {
                    if self.model.snapshot.top.isEmpty {
                        Text(mpText("Nothing here yet. Play any track and it will show up within a second.", "Пока пусто. Включите любой трек, и он появится здесь через секунду."))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(Array(self.model.snapshot.top.enumerated()), id: \.element.key) { index, track in
                            HStack(spacing: 12) {
                                Text("\(index + 1)").font(.headline).frame(width: 26).foregroundColor(index < 3 ? cardGradients[index][0] : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title).lineLimit(1)
                                    Text((track.artist.isEmpty ? mpText("Unknown artist", "Неизвестный исполнитель") : track.artist) + " · \(track.plays)×")
                                        .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text(mpDuration(track.listenedMs)).font(.subheadline.bold()).foregroundColor(.accentColor)
                            }
                        }
                    }
                }

                Section {
                    Button(mpText("Reset statistics", "Сбросить статистику")) {
                        self.confirmReset = true
                    }
                    .foregroundColor(.red)
                }
            }
            .navigationBarTitle(mpText("Statistics", "Статистика"), displayMode: .inline)
            .navigationBarItems(trailing: Button(mpText("Close", "Закрыть"), action: self.close))
            .alert(isPresented: self.$confirmReset) {
                Alert(
                    title: Text(mpText("Reset statistics?", "Сбросить статистику?")),
                    message: Text(mpText("All listening time and the top tracks will be deleted. This cannot be undone.", "Всё время прослушивания и топ треков будут удалены. Отменить это нельзя.")),
                    primaryButton: .destructive(Text(mpText("Reset", "Сбросить"))) {
                        MusicStatsStore.shared.reset(owner: self.model.owner) { self.model.reload() }
                    },
                    secondaryButton: .cancel()
                )
            }
        }
        .onAppear { self.model.start() }
        .onDisappear { self.model.stop() }
    }
}

struct MusicProSettingsView: View {
    let owner: Int64
    let openStats: () -> Void
    let openInternetMusic: () -> Void
    let openHiddenSettings: () -> Void
    let openAppIcon: () -> Void
    let close: () -> Void
    @State private var proEnabled = MusicProSettings.isProEnabled
    @State private var musicTabFirst = MusicProSettings.musicTabFirst
    @State private var sharing = KxPublicStyle.isSharing
    @State private var gradient = KxPublicStyle.ownGradient
    @State private var styleSaving = false
    @State private var styleResult: String?
    @State private var sleepLeft = MusicSleepTimer.shared.minutesLeft
    @State private var showSleepPicker = false
    @State private var discordResult: String?
    @State private var profileColor = KxPublicStyle.ownColor
    @State private var colorResult: String?
    @State private var decorFrame = KxPublicStyle.ownFrame
    @State private var decorBanner = KxPublicStyle.ownBanner
    @State private var decorEffect = KxPublicStyle.ownEffect
    @State private var decorNameplate = KxPublicStyle.ownNameplate
    @State private var uiAccentMode = KxTheme.accentMode
    @State private var uiCustom = KxTheme.uiColor(KxTheme.customColor)
    @State private var uiBackground = KxTheme.background
    @State private var uiSaved = KxTheme.savedIcon
    @State private var uiMusic = KxTheme.musicReactive
    @State private var layoutFriends = KxTheme.friendsRow
    @State private var layoutFriendsBelow = KxTheme.friendsBelowFolders
    @State private var profileOrder = KxTheme.profileOrder
    @State private var language = KxLanguage.choice

    private func applyInterface() {
        MusicProHooks.applyDiscordStyle?({ error in
            DispatchQueue.main.async {
                self.discordResult = error ?? mpText("Done", "Готово")
            }
        })
    }

    private func saveStyle() {
        guard let update = MusicProHooks.updatePublicStyle else {
            return
        }
        self.styleSaving = true
        update { error in
            DispatchQueue.main.async {
                self.styleSaving = false
                self.styleResult = error ?? mpText("Saved", "Сохранено")
            }
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text(mpText("kx7 language", "Язык kx7")), footer: Text(mpText(
                    "The language of kx7's own screens and settings. Telegram's texts follow Telegram's language.",
                    "Язык экранов и настроек kx7. Тексты Telegram идут по языку Telegram."))) {
                    Picker(mpText("Language", "Язык"), selection: Binding(get: { self.language }, set: { value in
                        self.language = value
                        KxLanguage.choice = value
                    })) {
                        ForEach(0 ..< 3, id: \.self) { id in
                            Text(KxLanguage.name(id)).tag(id)
                        }
                    }
                }
                Section(header: Text(mpText("Discord style", "Стиль Discord")), footer: Text(mpText(
                    "On by default: a dark gray theme, messages as a list with names instead of bubbles, the blurple accent. Another look: Settings > Appearance.",
                    "Включено по умолчанию: тёмно-серая тема, сообщения списком с именами вместо пузырей, фирменный сине-фиолетовый цвет. Другой вид: Настройки → Оформление."))) {
                    Button(mpText("Discord look again", "Снова включить вид Discord")) {
                        MusicProHooks.applyDiscordStyle?({ error in
                            DispatchQueue.main.async {
                                self.discordResult = error ?? mpText("Done", "Готово")
                            }
                        })
                    }
                    if let result = self.discordResult {
                        Text(result).font(.footnote).foregroundColor(.secondary)
                    }
                }
                Section(header: Text(mpText("Interface color", "Цвет интерфейса")), footer: Text(mpText(
                    "The accent colors buttons, links, switches and icons; the background colors chats, lists and settings. \"As my profile\" takes your profile color.",
                    "Акцент красит кнопки, ссылки, переключатели и иконки, фон — чаты, списки и настройки. «Как профиль» берёт цвет вашего профиля."))) {
                    Picker(mpText("Accent", "Акцент"), selection: Binding(get: { self.uiAccentMode }, set: { value in
                        self.uiAccentMode = value
                        KxTheme.accentMode = value
                        self.uiBackground = KxTheme.background
                        self.applyInterface()
                    })) {
                        Text("Discord").tag(KxTheme.accentDiscord)
                        Text(mpText("As my profile", "Как профиль")).tag(KxTheme.accentProfile)
                        Text(mpText("My color", "Свой цвет")).tag(KxTheme.accentCustom)
                    }
                    if self.uiAccentMode == KxTheme.accentCustom {
                        if #available(iOS 14.0, *) {
                            ColorPicker(mpText("Any color", "Любой цвет"), selection: Binding(get: { Color(self.uiCustom) }, set: { value in
                                let color = UIColor(value)
                                self.uiCustom = color
                                KxTheme.customColor = KxTheme.argb(color)
                                self.applyInterface()
                            }), supportsOpacity: false)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(0 ..< KxTheme.palette.count, id: \.self) { i in
                                    Circle().fill(Color(KxTheme.uiColor(KxTheme.palette[i]))).frame(width: 30, height: 30)
                                        .onTapGesture {
                                            self.uiCustom = KxTheme.uiColor(KxTheme.palette[i])
                                            KxTheme.customColor = KxTheme.palette[i]
                                            self.applyInterface()
                                        }
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                    Picker(mpText("Background", "Фон"), selection: Binding(get: { self.uiBackground }, set: { value in
                        self.uiBackground = value
                        KxTheme.background = value
                        self.applyInterface()
                    })) {
                        ForEach(0 ..< 4, id: \.self) { id in
                            Text(KxTheme.backgroundName(id)).tag(id)
                        }
                    }
                    Picker(mpText("Saved Messages icon", "Иконка «Избранного»"), selection: Binding(get: { self.uiSaved }, set: { value in
                        self.uiSaved = value
                        KxTheme.savedIcon = value
                    })) {
                        ForEach(0 ..< 3, id: \.self) { id in
                            Text(KxTheme.savedIconName(id)).tag(id)
                        }
                    }
                    Toggle(mpText("Gradients move with the music", "Градиенты двигаются под музыку"), isOn: Binding(get: { self.uiMusic }, set: { value in
                        self.uiMusic = value
                        KxTheme.musicReactive = value
                    }))
                }
                Section(header: Text(mpText("Layout", "Расположение")), footer: Text(mpText("The Saved Messages icon and the layout change after the app restarts.", "Иконка «Избранного» и расположение меняются после перезапуска приложения."))) {
                    Toggle(mpText("People row at the top", "Ряд собеседников сверху"), isOn: Binding(get: { self.layoutFriends }, set: { value in
                        self.layoutFriends = value
                        KxTheme.friendsRow = value
                    }))
                    Picker(mpText("Profile rows", "Строки в профиле"), selection: Binding(get: { self.profileOrder }, set: { value in
                        self.profileOrder = value
                        KxTheme.profileOrder = value
                    })) {
                        ForEach(KxTheme.profileOrders, id: \.self) { order in
                            Text(KxTheme.profileOrderName(order)).tag(order)
                        }
                    }
                    Toggle(mpText("People row below the folders", "Ряд собеседников под папками"), isOn: Binding(get: { self.layoutFriendsBelow }, set: { value in
                        self.layoutFriendsBelow = value
                        KxTheme.friendsBelowFolders = value
                    }))
                }
                Section(header: Text(mpText("Name and profile color", "Цвет имени и профиля")), footer: Text(mpText(
                    "Any of Telegram's colors, with or without Premium: everybody with kx7 sees it (it is saved in your bio as invisible characters). With Premium it is also set as your real Telegram color.",
                    "Любой цвет Telegram, с Premium и без: его видят все, у кого kx7 (он хранится в описании профиля невидимыми символами). С Premium он ставится и как настоящий цвет Telegram."))) {
                    Picker(mpText("Color", "Цвет"), selection: Binding(get: { self.profileColor }, set: { value in
                        self.profileColor = value
                        MusicProHooks.setProfileColor?(value, { error in
                            DispatchQueue.main.async {
                                self.colorResult = error ?? mpText("Saved", "Сохранено")
                                if KxTheme.accentMode == KxTheme.accentProfile {
                                    self.applyInterface()
                                }
                            }
                        })
                    })) {
                        ForEach(-1 ..< KxPublicStyle.basicColorNames.count, id: \.self) { id in
                            Text(KxPublicStyle.colorName(id)).tag(id)
                        }
                    }
                    if let result = self.colorResult {
                        Text(result).font(.footnote).foregroundColor(.secondary)
                    }
                }
                Section(header: Text(mpText("Profile decorations", "Оформление профиля")), footer: Text(mpText(
                    "Like Discord's avatar decorations and profile themes. Everybody with kx7 (iPhone or Android) sees the frame around your avatar and the background of your profile. It is saved in your bio as invisible characters, without Premium.",
                    "Как украшения аватарки и темы профиля в Discord. Все, у кого kx7 (iPhone или Android), видят рамку вокруг вашей аватарки и фон вашего профиля. Хранится в описании профиля невидимыми символами, Premium не нужен."))) {
                    Picker(mpText("Avatar decoration", "Украшение аватарки"), selection: Binding(get: { self.decorFrame }, set: { value in
                        self.decorFrame = value
                        KxPublicStyle.ownFrame = value
                        self.saveStyle()
                    })) {
                        ForEach(0 ..< KxDecor.frames.count, id: \.self) { id in
                            Text(KxDecor.frameName(id)).tag(id)
                        }
                    }
                    Picker(mpText("Profile banner", "Баннер профиля"), selection: Binding(get: { self.decorBanner }, set: { value in
                        self.decorBanner = value
                        KxPublicStyle.ownBanner = value
                        self.saveStyle()
                    })) {
                        ForEach(0 ..< KxDecor.banners.count, id: \.self) { id in
                            Text(KxDecor.bannerName(id)).tag(id)
                        }
                        Text(KxDecor.bannerName(KxDecor.bannerPhoto)).tag(KxDecor.bannerPhoto)
                    }
                    if self.decorBanner == KxDecor.bannerPhoto {
                        Text(mpText("The banner is your public profile photo: Settings > Privacy and Security > Profile Photos > Set Public Photo.", "Баннер — ваше публичное фото профиля: Настройки → Конфиденциальность → Фотографии профиля → «Установить публичное фото».")).font(.footnote).foregroundColor(.secondary)
                    }
                    Picker(mpText("Profile effect", "Эффект профиля"), selection: Binding(get: { self.decorEffect }, set: { value in
                        self.decorEffect = value
                        KxPublicStyle.ownEffect = value
                        self.saveStyle()
                    })) {
                        ForEach(0 ..< KxDecor.effectNames.count, id: \.self) { id in
                            Text(KxDecor.effectName(id)).tag(id)
                        }
                    }
                    Picker(mpText("Nameplate", "Плашка имени"), selection: Binding(get: { self.decorNameplate }, set: { value in
                        self.decorNameplate = value
                        KxPublicStyle.ownNameplate = value
                        self.saveStyle()
                    })) {
                        ForEach(0 ..< KxDecor.nameplates.count, id: \.self) { id in
                            Text(KxDecor.nameplateName(id)).tag(id)
                        }
                    }
                    if self.styleSaving {
                        ProgressView()
                    } else if let result = self.styleResult {
                        Text(result).font(.footnote).foregroundColor(.secondary)
                    }
                }
                Section(header: Text(mpText("Chat partners", "Собеседники"))) {
                    NavigationLink(destination: KxPresencePeopleView(owner: self.owner)) {
                        Text(mpText("When they were here", "Когда заходили"))
                    }
                }
                Section(header: Text(mpText("Seen by other kx7 users", "Видят другие пользователи kx7")), footer: Text(mpText(
                    "Your name is drawn with this gradient in the chat header for everyone who uses kx7 (iPhone or Android). There is no kx7 server, so the style is saved in your profile bio as a few invisible characters; other apps show the bio as usual.",
                    "Ваше имя рисуется этим градиентом в шапке чата у всех, кто пользуется kx7 (iPhone или Android). Своего сервера у kx7 нет, поэтому стиль записывается в описание профиля несколькими невидимыми символами. Другие приложения показывают описание как обычно."))) {
                    Toggle(mpText("Gradient name for kx7 users", "Градиентный ник для пользователей kx7"), isOn: Binding(get: { self.sharing }, set: { value in
                        self.sharing = value
                        KxPublicStyle.isSharing = value
                        self.saveStyle()
                    }))
                    Picker(mpText("Name style", "Стиль ника"), selection: Binding(get: { self.gradient }, set: { value in
                        self.gradient = value
                        KxPublicStyle.ownGradient = value
                        self.saveStyle()
                    })) {
                        ForEach(1 ..< KxPublicStyle.gradientNames.count, id: \.self) { index in
                            Text(KxPublicStyle.gradientName(index)).tag(index)
                        }
                    }
                    if self.styleSaving {
                        ProgressView()
                    } else if let result = self.styleResult {
                        Text(result).font(.footnote).foregroundColor(.secondary)
                    }
                }
                Section(header: Text(mpText("Music", "Музыка")), footer: Text(mpText(
                    "The sleep timer pauses any music at the set time. Music search looks through all your chats and channels at once.",
                    "Таймер сна ставит любую музыку на паузу в заданное время. Поиск музыки идёт сразу по всем чатам и каналам."))) {
                    Button(mpText("Statistics", "Статистика"), action: self.openStats)
                    Button(mpText("Music from the internet", "Музыка из интернета"), action: self.openInternetMusic)
                    Button(action: { self.showSleepPicker = true }) {
                        HStack {
                            Text(mpText("Sleep timer", "Таймер сна"))
                            Spacer()
                            Text(self.sleepLeft > 0 ? "\(self.sleepLeft) " + mpText("min left", "мин осталось") : mpText("Off", "Выкл.")).foregroundColor(.secondary)
                        }
                    }
                    .actionSheet(isPresented: self.$showSleepPicker) {
                        ActionSheet(title: Text(mpText("Pause music in…", "Поставить музыку на паузу через…")), buttons: [15, 30, 45, 60, 90, 120].map { minutes in
                            ActionSheet.Button.default(Text("\(minutes) " + mpText("min", "мин"))) {
                                MusicSleepTimer.shared.start(minutes: minutes)
                                self.sleepLeft = MusicSleepTimer.shared.minutesLeft
                            }
                        } + [ActionSheet.Button.destructive(Text(mpText("Turn off", "Выключить"))) {
                            MusicSleepTimer.shared.cancel()
                            self.sleepLeft = 0
                        }, .cancel()])
                    }
                    Toggle(mpText("Music tab first in search", "Вкладка «Музыка» первой в поиске"), isOn: Binding(get: { self.musicTabFirst }, set: { value in
                        self.musicTabFirst = value
                        MusicProSettings.musicTabFirst = value
                    }))
                }
                Section(header: Text("Pro"), footer: Text(mpText(
                    "Unlocks what the app decides on this phone: all app icons, a 4th account slot and the hidden debug menu. Premium features that Telegram's servers check are not affected.",
                    "Открывает то, что приложение решает само на телефоне: все иконки приложения, 4-й слот для аккаунта и скрытое debug-меню. Функции Premium, которые проверяют серверы Telegram, это не включает."))) {
                    Toggle(mpText("Pro mode", "Pro-режим"), isOn: Binding(get: { self.proEnabled }, set: { value in
                        self.proEnabled = value
                        MusicProSettings.isProEnabled = value
                    }))
                    Button(mpText("App icon", "Иконка приложения"), action: self.openAppIcon)
                    Button(mpText("Hidden settings", "Скрытые настройки"), action: self.openHiddenSettings)
                }
                Section(footer: Text(mpText(
                    "Notifications: iPhone delivers them only through Apple's push service, which this self-signed build cannot use. Open kx7 to receive new messages.",
                    "Уведомления: iPhone доставляет их только через push-сервис Apple, а эта сборка с самодельной подписью им пользоваться не может. Новые сообщения приходят при открытии kx7."))) {
                    EmptyView()
                }
            }
            .navigationBarTitle("kx7 Settings", displayMode: .inline)
            .navigationBarItems(trailing: Button(mpText("Close", "Закрыть"), action: self.close))
            .onAppear { self.sleepLeft = MusicSleepTimer.shared.minutesLeft }
        }
    }
}

/// Client-side switches, kept in UserDefaults.
public enum MusicProSettings {
    private static let defaults = UserDefaults.standard

    public static var isProEnabled: Bool {
        get { return defaults.object(forKey: "musicpro.enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "musicpro.enabled") }
    }

    public static var musicTabFirst: Bool {
        get { return defaults.object(forKey: "musicpro.musicTabFirst") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "musicpro.musicTabFirst") }
    }

    public static var cloudSync: Bool {
        get { return defaults.object(forKey: "kx7.cloudSync") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "kx7.cloudSync") }
    }
}

/// Screens for the app to present modally.
public enum MusicProScreens {
    public static func musicStats(owner: Int64) -> UIViewController {
        weak var weakHost: UIViewController?
        let view = MusicStatsView(model: MusicStatsModel(owner: owner), close: {
            weakHost?.dismiss(animated: true)
        })
        let host = UIHostingController(rootView: view)
        weakHost = host
        return host
    }

    public static func internetMusic() -> UIViewController {
        weak var weakHost: UIViewController?
        let view = InternetMusicView(model: InternetMusicModel(), presentFile: { url in
            let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            weakHost?.present(share, animated: true)
        }, close: {
            weakHost?.dismiss(animated: true)
        })
        let host = UIHostingController(rootView: view)
        weakHost = host
        return host
    }

    /// The closures run after this screen has closed, so they can push the app's own screens.
    public static func settings(owner: Int64, openHiddenSettings: @escaping () -> Void, openAppIcon: @escaping () -> Void) -> UIViewController {
        weak var weakHost: UIViewController?
        let view = MusicProSettingsView(
            owner: owner,
            openStats: {
                weakHost?.present(MusicProScreens.musicStats(owner: owner), animated: true)
            },
            openInternetMusic: {
                weakHost?.present(MusicProScreens.internetMusic(), animated: true)
            },
            openHiddenSettings: {
                weakHost?.dismiss(animated: true, completion: openHiddenSettings)
            },
            openAppIcon: {
                weakHost?.dismiss(animated: true, completion: openAppIcon)
            },
            close: {
                weakHost?.dismiss(animated: true)
            }
        )
        let host = UIHostingController(rootView: view)
        weakHost = host
        return host
    }
}

/// Localized text for MusicPro entries placed inside Telegram's own screens.
public enum MusicProText {
    public static func localized(_ en: String, _ ru: String) -> String {
        return mpText(en, ru)
    }
}
