import UIKit
import Foundation

final class ContextMenuVC : UIViewController {
    private let snapshot: UIView
    private let viewItem: ConversationViewItem
    private let frame: CGRect
    private let dismiss: () -> Void
    private weak var delegate: ContextMenuActionDelegate?
    
    private var recentEmoji: [EmojiWithSkinTones] = []

    // MARK: UI Components
    private lazy var blurView = UIVisualEffectView(effect: nil)

    private lazy var menuView: UIView = {
        let result = UIView()
        result.layer.shadowColor = UIColor.black.cgColor
        result.layer.shadowOffset = CGSize.zero
        result.layer.shadowOpacity = 0.4
        result.layer.shadowRadius = 4
        return result
    }()
    
    private lazy var timestampLabel: UILabel = {
        let result = UILabel()
        let date = viewItem.interaction.dateForUI()
        result.text = DateUtil.formatDate(forDisplay: date)
        result.font = .systemFont(ofSize: Values.verySmallFontSize)
        result.textColor = isLightMode ? .black : .white
        return result
    }()
    
    private lazy var emojiBarView: UIView = {
        let result = UIView()
        result.layer.shadowColor = UIColor.black.cgColor
        result.layer.shadowOffset = CGSize.zero
        result.layer.shadowOpacity = 0.4
        result.layer.shadowRadius = 4
        result.backgroundColor = isLightMode ? UIColor(hex: 0xF8F8F8) : UIColor(hex: 0x2C2C3B)
        result.layer.cornerRadius = 20
        return result
    }()
        
    private let emojiPlusButton: UIButton = {
        let result = UIButton()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.layer.masksToBounds = true
        result.layer.cornerRadius = 20
        let image = UIImage(named: "more_reactions")?.withRenderingMode(.alwaysTemplate)
        result.setImage(image, for: .normal)
        result.addTarget(self, action: #selector(addEmojiButtonTapped), for: .touchUpInside)
        result.tintColor = Colors.textFieldPlaceHolderColor
        return result
    }()
    
    // MARK: Settings
    private static let actionViewHeight: CGFloat = 40
    private static let menuCornerRadius: CGFloat = 8

    // MARK: Lifecycle
    init(snapshot: UIView, viewItem: ConversationViewItem, frame: CGRect, delegate: ContextMenuActionDelegate, dismiss: @escaping () -> Void) {
        self.snapshot = snapshot
        self.viewItem = viewItem
        self.frame = frame
        self.delegate = delegate
        self.dismiss = dismiss
        super.init(nibName: nil, bundle: nil)
        
        Storage.read { transaction in
            self.recentEmoji = Array(Storage.shared.getRecentEmoji(withDefaultEmoji: true, transaction: transaction))
        }
    }

    override init(nibName: String?, bundle: Bundle?) {
        preconditionFailure("Use init(snapshot:) instead.")
    }

    required init?(coder: NSCoder) {
        preconditionFailure("Use init(coder:) instead.")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Background color
        view.backgroundColor = .clear
        // Blur
        view.addSubview(blurView)
        blurView.pin(to: view)
        
        // Emoji view
        view.addSubview(emojiBarView)
        
        // Snapshot
        snapshot.layer.shadowColor = UIColor.black.cgColor
        snapshot.layer.shadowOffset = CGSize.zero
        snapshot.layer.shadowOpacity = 0.4
        snapshot.layer.shadowRadius = 4
        view.addSubview(snapshot)
        if snapshot.height() > (UIScreen.main.bounds.height / 2 - 160) {
            snapshot.centerWithInset(.vertical, in: view, inset: -40)
        } else {
            if viewItem.messageCellType == .sharedContact {
                if frame.origin.y < 170 {
                    snapshot.pin(.top, to: .top, of: view, withInset: frame.origin.y + 80)
                } else {
                    snapshot.pin(.top, to: .top, of: view, withInset: frame.origin.y - 70)
                }
            } else {
                let actionViews = ContextMenuVC.actions(for: viewItem, delegate: delegate).map { ActionView(for: $0, dismiss: snDismiss) }
                let menuHeight = CGFloat(actionViews.count) * ContextMenuVC.actionViewHeight
                let spacing: CGFloat = Values.smallSpacing
                let targetFrame = calculateFrame(menuHeight: menuHeight, spacing: spacing)
                self.snapshot.pin(.top, to: .top, of: view, withInset: targetFrame.origin.y)
            }
        }
        if snapshot.height > 440 {
            if frame.origin.x < 30 {
                snapshot.pin(.leading, to: .leading, of: view, withInset: frame.origin.x)
            } else {
                snapshot.pin(.leading, to: .leading, of: view, withInset: (UIScreen.main.bounds.width/2) - 16)
            }
            snapshot.set(.width, to: UIScreen.main.bounds.width/2)
            snapshot.set(.height, to: 440)
        } else {
            snapshot.pin(.leading, to: .leading, of: view, withInset: frame.origin.x)
            snapshot.set(.width, to: frame.width)
            snapshot.set(.height, to: frame.height)
        }
        // Timestamp
        view.addSubview(timestampLabel)
        timestampLabel.center(.vertical, in: snapshot)
        let isOutgoing = (viewItem.interaction.interactionType() == .outgoingMessage)
        if isOutgoing {
            timestampLabel.pin(.trailing, to: .leading, of: snapshot, withInset: -Values.smallSpacing)
        } else {
            timestampLabel.pin(.leading, to: .trailing, of: snapshot, withInset: Values.smallSpacing)
        }
        timestampLabel.alpha = 0
        // Menu
        let menuBackgroundView = UIView()
        menuBackgroundView.backgroundColor = isLightMode ? UIColor(hex: 0xF8F8F8) : UIColor(hex: 0x2C2C3B)
        menuBackgroundView.layer.cornerRadius = ContextMenuVC.menuCornerRadius
        menuBackgroundView.layer.masksToBounds = true
        menuView.addSubview(menuBackgroundView)
        menuBackgroundView.pin(to: menuView)
        let actionViews = ContextMenuVC.actions(for: viewItem, delegate: delegate).map { ActionView(for: $0, dismiss: snDismiss) }
        let menuStackView = UIStackView(arrangedSubviews: actionViews)
        menuStackView.axis = .vertical
        menuStackView.alignment = .fill
        menuStackView.distribution = .fillEqually
        menuView.addSubview(menuStackView)
        menuStackView.pin(to: menuView)
        view.addSubview(menuView)
        let menuHeight = CGFloat(actionViews.count) * ContextMenuVC.actionViewHeight
        let spacing = Values.smallSpacing
        menuView.set(.height, to: CGFloat(actionViews.count) * 33)
        let margin = max(UIWindow.keyWindow?.safeAreaInsets.bottom  ?? 0, Values.mediumSpacing)
        if frame.maxY + spacing + menuHeight > UIScreen.main.bounds.height - margin && snapshot.height < 440 {
            if frame.height > 350 {
                menuView.pin(.top, to: .bottom, of: snapshot, withInset: spacing)
                emojiBarView.pin(.bottom, to: .top, of: snapshot, withInset: -spacing)
            } else {
                menuView.pin(.bottom, to: .top, of: snapshot, withInset: -spacing)
                emojiBarView.pin(.top, to: .bottom, of: snapshot, withInset: spacing)
            }
        } else {
            menuView.pin(.top, to: .bottom, of: snapshot, withInset: spacing)
            emojiBarView.pin(.bottom, to: .top, of: snapshot, withInset: -spacing)
        }
        switch viewItem.interaction.interactionType() {
            case .outgoingMessage:
                menuView.pin(.trailing, to: .trailing, of: snapshot)
                emojiBarView.pin(.trailing, to: .trailing, of: snapshot)
            case .incomingMessage:
                menuView.pin(.leading, to: .leading, of: snapshot)
                emojiBarView.pin(.leading, to: .leading, of: snapshot)
            default: break // Should never occur
        }
        
        // Tap gesture
        let mainTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        view.addGestureRecognizer(mainTapGestureRecognizer)
        
        emojiBarView.set(.height, to: 40)
        
        emojiPlusButton.set(.width, to: 40)
        emojiPlusButton.set(.height, to: 40)
        emojiBarView.addSubview(emojiPlusButton)
        emojiPlusButton.pin(.trailing, to: .trailing, of: emojiBarView)
        
        let emojiLabels = recentEmoji.map { emoji -> EmojiReactsView in
            EmojiReactsView(for: emoji, dismiss: snDismiss) {
                self.delegate?.react(self.viewItem, with: emoji)
            }
        }
        
        let emojiBarStackView = UIStackView(arrangedSubviews: Array(emojiLabels.prefix(6)))
        emojiBarStackView.axis = .horizontal
        emojiBarStackView.spacing = Values.smallSpacing
        emojiBarStackView.layoutMargins = UIEdgeInsets(top: 0, left: Values.smallSpacing, bottom: 0, right: 0)
        emojiBarStackView.isLayoutMarginsRelativeArrangement = true
        emojiBarView.addSubview(emojiBarStackView)
        emojiBarStackView.pin([ UIView.HorizontalEdge.leading, UIView.VerticalEdge.top, UIView.VerticalEdge.bottom ], to: emojiBarView)
        emojiBarStackView.pin(.trailing, to: .leading, of: emojiPlusButton)
        if let groupThread = viewItem.interaction.thread as? TSGroupThread {
            if groupThread.isOpenGroup {
                emojiBarView.isHidden = true
            }
            if groupThread.isClosedGroup && !groupThread.isCurrentUserMemberInGroup() {
                emojiBarView.isHidden = true
            }
            guard let message = viewItem.interaction as? TSOutgoingMessage else { return }
            if message.messageState == .sending || message.messageState == .failed {
                emojiBarView.isHidden = true
            }
        }
        if let thread = viewItem.interaction.thread as? TSContactThread {
            if thread.isBlocked() {
                emojiBarView.isHidden = true
            }
            guard let message = viewItem.interaction as? TSOutgoingMessage else { return }
            if message.messageState == .sending || message.messageState == .failed {
                emojiBarView.isHidden = true
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIView.animate(withDuration: 0.25) {
            self.blurView.effect = UIBlurEffect(style: .regular)
            self.menuView.alpha = 1
        }
    }

    // MARK: Updating
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        menuView.layer.shadowPath = UIBezierPath(roundedRect: menuView.bounds, cornerRadius: ContextMenuVC.menuCornerRadius).cgPath
        emojiBarView.layer.shadowPath = UIBezierPath(roundedRect: emojiBarView.bounds, cornerRadius: (ContextMenuVC.actionViewHeight / 2)).cgPath
    }

    // MARK: Interaction
    @objc private func handleTap() {
        snDismiss()
    }
    
    func snDismiss() {
        UIView.animate(withDuration: 0.25, animations: {
            self.blurView.effect = nil
            self.menuView.alpha = 0
            self.timestampLabel.alpha = 0
        }, completion: { _ in
            self.dismiss()
            self.delegate?.contextMenuDismissed()
        })
    }
    
    @objc
    private func addEmojiButtonTapped() {
        snDismiss()
        delegate?.showFullEmojiKeyboard(viewItem)
    }
    
    func calculateFrame(menuHeight: CGFloat, spacing: CGFloat) -> CGRect {
        var finalFrame: CGRect = frame
        let ratio: CGFloat = (frame.width / frame.height)
        
        let topMargin = max((UIApplication.shared.keyWindow?.safeAreaInsets.top ?? 0), Values.mediumSpacing)
        let bottomMargin = max((UIApplication.shared.keyWindow?.safeAreaInsets.bottom ?? 0), Values.mediumSpacing)
        let diffY = finalFrame.height + menuHeight + Self.actionViewHeight + 2 * spacing + topMargin + bottomMargin - UIScreen.main.bounds.height
        
        if diffY > 0 {
            finalFrame.size.height -= diffY
            let newWidth = ratio * finalFrame.size.height
            if viewItem.interaction.interactionType() == .outgoingMessage {
                finalFrame.origin.x += finalFrame.size.width - newWidth
            }
            finalFrame.size.width = newWidth
            finalFrame.origin.y = UIScreen.main.bounds.height - finalFrame.size.height - menuHeight - bottomMargin - spacing
        } else {
            if finalFrame.origin.y - Self.actionViewHeight - spacing < topMargin {
                finalFrame.origin.y = topMargin + Self.actionViewHeight + spacing
            }
            if finalFrame.origin.y + finalFrame.size.height + spacing + menuHeight + bottomMargin > UIScreen.main.bounds.height {
                finalFrame.origin.y = UIScreen.main.bounds.height - bottomMargin - menuHeight - spacing - finalFrame.size.height
            }
        }
        return finalFrame
    }
    
}
