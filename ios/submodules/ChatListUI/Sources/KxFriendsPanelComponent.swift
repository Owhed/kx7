import Foundation
import UIKit
import Display
import ComponentFlow
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import LocalizedPeerData
import MusicPro

/// kx7: Discord's friends row in the chat list header: the people you chat with, the ones online first (green dot),
/// the others with a gray ring. A tap opens the chat. The stories stay where Telegram keeps them: folded into the
/// title, shown when the list is pulled down.
public final class KxFriendsPanelComponent: Component {
    let context: AccountContext
    let theme: PresentationTheme
    let friends: [KxFriend]
    let openPeer: (EnginePeer) -> Void

    public init(context: AccountContext, theme: PresentationTheme, friends: [KxFriend], openPeer: @escaping (EnginePeer) -> Void) {
        self.context = context
        self.theme = theme
        self.friends = friends
        self.openPeer = openPeer
    }

    public static func ==(lhs: KxFriendsPanelComponent, rhs: KxFriendsPanelComponent) -> Bool {
        if lhs.context !== rhs.context {
            return false
        }
        if lhs.theme !== rhs.theme {
            return false
        }
        if lhs.friends != rhs.friends {
            return false
        }
        return true
    }

    private final class Card: UIView {
        let avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 18.0))
        let ring = UIView()
        let plate = CAGradientLayer()
        let frameView = KxFrameView(frame: CGRect())
        let dot = UIView()
        let label = UILabel()
        var peer: EnginePeer?
        var action: ((EnginePeer) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            // kx7: their nameplate, a gradient behind the card
            self.plate.startPoint = CGPoint(x: 0.0, y: 0.0)
            self.plate.endPoint = CGPoint(x: 1.0, y: 1.0)
            self.plate.cornerRadius = 16.0
            self.plate.isHidden = true
            self.layer.addSublayer(self.plate)
            self.ring.isUserInteractionEnabled = false
            self.ring.layer.borderWidth = 2.0
            self.ring.layer.cornerRadius = 29.0
            self.addSubview(self.ring)
            self.avatarNode.isUserInteractionEnabled = false
            self.addSubview(self.avatarNode.view)
            self.addSubview(self.frameView)
            self.dot.isUserInteractionEnabled = false
            self.dot.layer.cornerRadius = 8.0
            self.dot.layer.borderWidth = 3.0
            self.addSubview(self.dot)
            self.label.font = Font.regular(12.0)
            self.label.textAlignment = .center
            self.label.lineBreakMode = .byTruncatingTail
            self.addSubview(self.label)
            self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
            self.isAccessibilityElement = true
            self.accessibilityTraits = .button
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        @objc private func tapped() {
            if let peer = self.peer {
                self.action?(peer)
            }
        }

        func update(context: AccountContext, theme: PresentationTheme, friend: KxFriend) {
            self.peer = friend.peer
            if KxDecor.isValidNameplate(friend.nameplate) {
                self.plate.isHidden = false
                self.plate.colors = KxDecor.nameplates[friend.nameplate].map { KxDecor.color($0).withAlphaComponent(0.55).cgColor }
                self.plate.frame = self.bounds.insetBy(dx: 3.0, dy: 1.0)
            } else {
                self.plate.isHidden = true
            }
            let avatarSize: CGFloat = 52.0
            let width = self.bounds.width
            let avatarFrame = CGRect(x: floor((width - avatarSize) / 2.0), y: 6.0, width: avatarSize, height: avatarSize)
            self.avatarNode.frame = avatarFrame
            self.avatarNode.setPeer(context: context, theme: theme, peer: friend.peer, emptyColor: theme.list.mediaPlaceholderColor, displayDimensions: avatarFrame.size)
            self.ring.frame = avatarFrame.insetBy(dx: -3.0, dy: -3.0)
            self.ring.layer.borderColor = (friend.isOnline || friend.frame != 0 ? UIColor.clear : theme.list.itemSecondaryTextColor.withAlphaComponent(0.45)).cgColor
            // kx7: their avatar frame, for kx7 users
            let outset = KxFrameView.outset(avatarSize: avatarSize)
            self.frameView.frame = avatarFrame.insetBy(dx: -outset, dy: -outset)
            self.frameView.update(frameId: friend.frame, avatarSize: avatarSize)
            self.dot.isHidden = !friend.isOnline
            self.dot.backgroundColor = UIColor(rgb: 0x23A55A)
            self.dot.layer.borderColor = theme.list.plainBackgroundColor.cgColor
            self.dot.frame = CGRect(x: avatarFrame.maxX - 15.0, y: avatarFrame.maxY - 15.0, width: 16.0, height: 16.0)
            let name = friend.peer.compactDisplayTitle
            self.label.text = name
            self.label.textColor = theme.list.itemPrimaryTextColor
            self.label.frame = CGRect(x: 2.0, y: avatarFrame.maxY + 6.0, width: width - 4.0, height: 16.0)
            self.accessibilityLabel = name
        }
    }

    public final class View: UIView {
        private let scrollView = UIScrollView()
        private var cards: [Card] = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            self.scrollView.showsHorizontalScrollIndicator = false
            self.scrollView.showsVerticalScrollIndicator = false
            self.scrollView.alwaysBounceHorizontal = true
            self.scrollView.scrollsToTop = false
            self.addSubview(self.scrollView)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func update(component: KxFriendsPanelComponent, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
            let size = CGSize(width: availableSize.width, height: 92.0)
            let cardSize = CGSize(width: 72.0, height: 88.0)
            let sideInset: CGFloat = 8.0

            while self.cards.count < component.friends.count {
                let card = Card(frame: CGRect(origin: CGPoint(), size: cardSize))
                self.scrollView.addSubview(card)
                self.cards.append(card)
            }
            while self.cards.count > component.friends.count {
                self.cards.removeLast().removeFromSuperview()
            }
            for (i, friend) in component.friends.enumerated() {
                let card = self.cards[i]
                card.frame = CGRect(origin: CGPoint(x: sideInset + CGFloat(i) * cardSize.width, y: 2.0), size: cardSize)
                card.action = component.openPeer
                card.update(context: component.context, theme: component.theme, friend: friend)
            }
            self.scrollView.frame = CGRect(origin: CGPoint(), size: size)
            self.scrollView.contentSize = CGSize(width: sideInset * 2.0 + CGFloat(component.friends.count) * cardSize.width, height: size.height)
            return size
        }
    }

    public func makeView() -> View {
        return View(frame: CGRect())
    }

    public func update(view: View, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
        return view.update(component: self, availableSize: availableSize, state: state, environment: environment, transition: transition)
    }
}
