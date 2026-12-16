import Foundation
import UIKit
import Display

/// The indices kx7 stores its own accent choice under, one per background (`KxAccountBridge.applyDiscordStyle`): accent
/// colors are compared without their wallpaper, so the index is what makes a new background show. The wallpaper color is
/// the color of the whole interface.
let kxInterfaceAccentIndices: ClosedRange<Int32> = 7701 ... 7704

/// kx7: the whole dark theme on a page of another color: lists, settings, chats, panels and your own messages take
/// shades of `page` in place of black and gray.
func kxInterfaceTheme(_ theme: PresentationTheme, page pageRgb: UInt32) -> PresentationTheme {
    // Pure black reads as "no page of its own" to `bubblelessPageColor`, which would turn chats gray.
    let page = UIColor(rgb: pageRgb & 0xffffff == 0 ? 0x010101 : pageRgb & 0xffffff)
    func raised(_ alpha: CGFloat) -> UIColor {
        return page.mixedWith(UIColor(rgb: 0xffffff), alpha: alpha)
    }
    let well = page.mixedWith(UIColor(rgb: 0x000000), alpha: 0.3)
    let separator = UIColor(rgb: 0xffffff, alpha: 0.1)
    // Gray text and red buttons fade on a colored page: they take lighter shades there.
    let isColored = page.hsb.s > 0.2 && page.hsb.b > 0.15
    let secondaryText: UIColor? = isColored ? raised(0.65) : nil
    let destructive: UIColor? = isColored ? UIColor(rgb: 0xff8a7a) : nil

    let root = theme.rootController
    let rootController = root.withUpdated(
        tabBar: root.tabBar.withUpdated(backgroundColor: raised(0.04).withAlphaComponent(0.9), separatorColor: separator),
        navigationBar: root.navigationBar.withUpdated(blurredBackgroundColor: raised(0.04).withAlphaComponent(0.9), opaqueBackgroundColor: raised(0.04), separatorColor: separator),
        navigationSearchBar: root.navigationSearchBar.withUpdated(backgroundColor: raised(0.07), separatorColor: separator)
    )

    let list = theme.list.withUpdated(
        blocksBackgroundColor: page,
        modalBlocksBackgroundColor: raised(0.04),
        plainBackgroundColor: page,
        modalPlainBackgroundColor: raised(0.04),
        itemSecondaryTextColor: secondaryText,
        itemDestructiveColor: destructive,
        itemPlaceholderTextColor: raised(0.4),
        itemBlocksBackgroundColor: raised(0.07),
        itemModalBlocksBackgroundColor: raised(0.11),
        itemHighlightedBackgroundColor: raised(0.15),
        itemBlocksSeparatorColor: separator,
        itemPlainSeparatorColor: separator,
        sectionHeaderTextColor: secondaryText,
        freeTextColor: secondaryText,
        freeInputField: theme.list.freeInputField.withUpdated(backgroundColor: raised(0.1), strokeColor: raised(0.1)),
        freePlainInputField: theme.list.freePlainInputField.withUpdated(backgroundColor: raised(0.1), strokeColor: raised(0.1)),
        mediaPlaceholderColor: raised(0.12),
        itemInputField: theme.list.itemInputField.withUpdated(backgroundColor: well, strokeColor: well)
    )

    let chatList = theme.chatList.withUpdated(
        backgroundColor: page,
        itemSeparatorColor: separator,
        itemBackgroundColor: page,
        pinnedItemBackgroundColor: raised(0.05),
        itemHighlightedBackgroundColor: raised(0.09),
        pinnedItemHighlightedBackgroundColor: raised(0.12),
        itemSelectedBackgroundColor: raised(0.09),
        dateTextColor: secondaryText,
        messageTextColor: secondaryText,
        pinnedSearchBarColor: raised(0.1),
        regularSearchBarColor: raised(0.1),
        sectionHeaderFillColor: page,
        sectionHeaderTextColor: secondaryText
    )

    let message = theme.chat.message
    let incoming = message.incoming.bubble.withoutWallpaper.withUpdated(fill: [page], highlightedFill: raised(0.07), stroke: raised(0.18))
    let outgoing = message.outgoing.bubble.withoutWallpaper.withUpdated(fill: [raised(0.12)], highlightedFill: raised(0.18))
    let service = theme.chat.serviceMessage
    let serviceComponents = service.components
    let floatingFill = raised(0.08).withAlphaComponent(0.9)
    let inputMediaBackground = raised(0.1).withAlphaComponent(0.67)

    let chat = theme.chat.withUpdated(
        message: message.withUpdated(
            incoming: message.incoming.withUpdated(bubble: message.incoming.bubble.withUpdated(withWallpaper: incoming, withoutWallpaper: incoming)),
            outgoing: message.outgoing.withUpdated(bubble: message.outgoing.bubble.withUpdated(withWallpaper: outgoing, withoutWallpaper: outgoing))
        ),
        serviceMessage: service.withUpdated(
            components: serviceComponents.withUpdated(
                withDefaultWallpaper: serviceComponents.withDefaultWallpaper.withUpdated(primaryText: secondaryText, dateFillFloating: floatingFill),
                withCustomWallpaper: serviceComponents.withCustomWallpaper.withUpdated(primaryText: secondaryText, dateFillFloating: floatingFill)
            ),
            dateTextColor: secondaryText.flatMap { PresentationThemeVariableColor(color: $0) }
        ),
        inputPanel: theme.chat.inputPanel.withUpdated(
            panelBackgroundColor: raised(0.04).withAlphaComponent(0.9),
            panelBackgroundColorNoWallpaper: page,
            panelSeparatorColor: separator,
            inputBackgroundColor: raised(0.1).withAlphaComponent(0.95)
        ),
        inputMediaPanel: theme.chat.inputMediaPanel.withUpdated(
            panelSeparatorColor: separator,
            stickersBackgroundColor: inputMediaBackground,
            stickersSearchBackgroundColor: raised(0.07),
            gifsBackgroundColor: inputMediaBackground,
            backgroundColor: inputMediaBackground
        ),
        inputButtonPanel: theme.chat.inputButtonPanel.withUpdated(panelBackgroundColor: page.withAlphaComponent(0.85)),
        historyNavigation: theme.chat.historyNavigation.withUpdated(fillColor: raised(0.07), strokeColor: separator)
    )

    let actionSheet = theme.actionSheet.withUpdated(
        opaqueItemBackgroundColor: raised(0.07),
        itemBackgroundColor: raised(0.07).withAlphaComponent(0.8),
        opaqueItemHighlightedBackgroundColor: raised(0.15),
        opaqueItemSeparatorColor: separator,
        destructiveActionTextColor: destructive,
        secondaryTextColor: secondaryText,
        inputBackgroundColor: well,
        inputHollowBackgroundColor: well,
        inputBorderColor: well
    )
    let contextMenu = theme.contextMenu.withUpdated(
        backgroundColor: raised(0.1).withAlphaComponent(0.8),
        destructiveColor: destructive
    )
    let expanded = theme.inAppNotification.expandedNotification
    let inAppNotification = theme.inAppNotification.withUpdated(
        fillColor: raised(0.08),
        expandedNotification: expanded.withUpdated(navigationBar: expanded.navigationBar.withUpdated(backgroundColor: raised(0.08)))
    )

    return PresentationTheme(
        name: theme.name,
        index: theme.index,
        referenceTheme: theme.referenceTheme,
        overallDarkAppearance: theme.overallDarkAppearance,
        intro: theme.intro,
        passcode: theme.passcode,
        rootController: rootController,
        list: list,
        chatList: chatList,
        chat: chat,
        actionSheet: actionSheet,
        contextMenu: contextMenu,
        inAppNotification: inAppNotification,
        chart: theme.chart,
        preview: theme.preview
    )
}
