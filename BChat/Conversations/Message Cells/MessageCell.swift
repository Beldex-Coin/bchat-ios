import UIKit
import BChatMessagingKit

public enum SwipeState {
    case began
    case ended
    case cancelled
}

class MessageCell: UITableViewCell {
    weak var delegate: MessageCellDelegate?
    var thread: TSThread? {
        didSet {
            if viewItem != nil { update() }
        }
    }
    var viewItem: ConversationViewItem? {
        didSet {
            if thread != nil { update() }
        }
    }
    
    // MARK: - Identifier
    
    class var identifier: String { preconditionFailure("Must be overridden by subclasses.") }
    
    // MARK: - Initialize
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        
        setUpViewHierarchy()
        setUpGestureRecognizers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        
        setUpViewHierarchy()
        setUpGestureRecognizers()
    }

    func setUpViewHierarchy() {
        // Set the direction on the cell itself before any constraints are added, so leading/trailing
        // resolve per the in-app language: in Arabic, sent messages go on the left and received on the right.
        let direction: UISemanticContentAttribute = AppLocalization.isRTL ? .forceRightToLeft : .forceLeftToRight
        semanticContentAttribute = direction
        contentView.semanticContentAttribute = direction
        backgroundColor = .clear
        let selectedBackgroundView = UIView()
        selectedBackgroundView.backgroundColor = .clear
        self.selectedBackgroundView = selectedBackgroundView
    }
    
    func setUpGestureRecognizers() {
        // To be overridden by subclasses
    }
    
    // MARK: Updating
    func update() {
        preconditionFailure("Must be overridden by subclasses.")
    }
    
    // MARK: - Get cell type
    
    static func getCellType(for viewItem: ConversationViewItem) -> MessageCell.Type {
        switch viewItem.interaction {
            case is TSIncomingMessage: fallthrough
            case is TSOutgoingMessage: return VisibleMessageCell.self
            case is TSInfoMessage:
//                if let message = viewItem.interaction as? TSInfoMessage, message.messageType == .call {
//                    return CallTableViewCell.self
//                }
                return InfoMessageCell.self
            case is TypingIndicatorInteraction: return TypingIndicatorCell.self
            default: preconditionFailure()
        }
    }
}

// MARK: - Message cell delegate

protocol MessageCellDelegate : ReactionDelegate {
    var lastSearchedText: String? { get }
    
    func getMediaCache() -> NSCache<NSString, AnyObject>
    func handleViewItemLongPressed(_ viewItem: ConversationViewItem)
    func handleViewItemTapped(_ viewItem: ConversationViewItem, gestureRecognizer: UITapGestureRecognizer, location: CGPoint)
    func handleViewItemDoubleTapped(_ viewItem: ConversationViewItem)
    func handleViewItemSwiped(_ viewItem: ConversationViewItem, state: SwipeState)
    func showFullText(_ viewItem: ConversationViewItem)
    func handleReplyButtonTapped(for viewItem: ConversationViewItem)
    func showUserDetails(for bchatID: String)
    func handleTapToCallback()
    func showOpenURLView(_ url: URL)
    
    func showReactionList(_ viewItem: ConversationViewItem, selectedReaction: EmojiWithSkinTones?)
    func needsLayout()
}
