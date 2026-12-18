
final class VisibleMessageCell : MessageCell, LinkPreviewViewDelegate {
    private var isHandlingLongPress: Bool = false
    private var unloadContent: (() -> Void)?
    private var previousX: CGFloat = 0
    var albumView: MediaAlbumView?
    var bodyTextView: UITextView?
    private lazy var reactionContainerView = ReactionContainerView()
    private lazy var reactionContainerViewHeightConstraint = reactionContainerView.set(.height, to: 22)
    
    // Constraints
    private lazy var headerViewTopConstraint = headerView.pin(.top, to: .top, of: self, withInset: 1)
    private lazy var authorLabelHeightConstraint = authorLabel.set(.height, to: 0)
    private lazy var profilePictureViewLeftConstraint = profilePictureView.pin(.leading, to: .leading, of: self, withInset: VisibleMessageCell.groupThreadHSpacing)
    private lazy var profilePictureViewWidthConstraint = profilePictureView.set(.width, to: Values.verySmallProfilePictureSize)
    private lazy var bubbleViewLeftConstraint1 = bubbleView.pin(.leading, to: .trailing, of: profilePictureView, withInset: VisibleMessageCell.groupThreadHSpacing)
    private lazy var bubbleViewLeftConstraint2 = bubbleView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: VisibleMessageCell.gutterSize)
    private lazy var bubbleViewTopConstraint = bubbleView.pin(.top, to: .bottom, of: authorLabel, withInset: VisibleMessageCell.authorLabelBottomSpacing)
    private lazy var bubbleViewRightConstraint1 = bubbleView.pin(.trailing, to: .trailing, of: self, withInset: -VisibleMessageCell.contactThreadHSpacing)
    private lazy var bubbleViewRightConstraint2 = bubbleView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -VisibleMessageCell.gutterSize)
    
    private lazy var reactionContainerViewLeftConstraint = reactionContainerView.pin(.leading, to: .leading, of: bubbleView, withInset: 4)
    private lazy var reactionContainerViewRightConstraint = reactionContainerView.pin(.trailing, to: .trailing, of: bubbleView, withInset: -4)
    
    private lazy var messageStatusImageViewTopConstraint = messageStatusImageView.pin(.top, to: .bottom, of: bubbleView, withInset: 0)
    private lazy var messageStatusImageViewWidthConstraint = messageStatusImageView.set(.width, to: VisibleMessageCell.messageStatusImageViewSize)
    private lazy var messageStatusImageViewHeightConstraint = messageStatusImageView.set(.height, to: VisibleMessageCell.messageStatusImageViewSize)
    private lazy var timerViewOutgoingMessageConstraint = timerView.pin(.leading, to: .leading, of: self, withInset: VisibleMessageCell.contactThreadHSpacing)
    private lazy var timerViewIncomingMessageConstraint = timerView.pin(.trailing, to: .trailing, of: self, withInset: -VisibleMessageCell.contactThreadHSpacing)

    private lazy var panGestureRecognizer: UIPanGestureRecognizer = {
        let result = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        result.delegate = self
        return result
    }()

    var lastSearchedText: String? { delegate?.lastSearchedText }
    
    private var positionInCluster: Position? {
        guard let viewItem = viewItem else { return nil }
        if viewItem.isFirstInCluster { return .top }
        if viewItem.isLastInCluster { return .bottom }
        return .middle
    }
    
    private var isOnlyMessageInCluster: Bool { viewItem?.isFirstInCluster == true && viewItem?.isLastInCluster == true }
    
    private var direction: Direction {
        guard let message = viewItem?.interaction as? TSMessage else { preconditionFailure() }
        switch message {
            case is TSIncomingMessage: return .incoming
            case is TSOutgoingMessage: return .outgoing
            default: preconditionFailure()
        }
    }
    
    private var shouldInsetHeader: Bool {
        guard let viewItem = viewItem else { preconditionFailure() }
        return (positionInCluster == .top || isOnlyMessageInCluster) && !viewItem.wasPreviousItemInfoMessage
    }
    
    // MARK: UI Components
    private lazy var profilePictureView: ProfilePictureView = {
        let result = ProfilePictureView()
        let size = Values.verySmallProfilePictureSize
        result.set(.height, to: size)
        result.size = size
        return result
    }()
    
    private lazy var moderatorIconImageView = UIImageView(image: #imageLiteral(resourceName: "Crown"))
    
    private lazy var messageTimeLableIncoming = messageTimeLabel.pin(.leading, to: .trailing, of: messageStatusImageViewNew, withInset: 7)
    private lazy var messageTimeLableOutgoing = messageTimeLabel.pin(.trailing, to: .leading, of: messageStatusImageViewNew, withInset: -7)
    
    private lazy var statusImageIncoming = messageStatusImageViewNew.pin(.leading, to: .trailing, of: bubbleView, withInset: 7)
    private lazy var statusImageOutgoing = messageStatusImageViewNew.pin(.trailing, to: .leading, of: bubbleView, withInset: -7)
    
    private lazy var bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -20)
    
    
    lazy var bubbleView: UIView = {
        let result = UIView()
        result.layer.cornerRadius = VisibleMessageCell.largeCornerRadius
        result.set(.width, greaterThanOrEqualTo: VisibleMessageCell.largeCornerRadius * 2 + 38)
        return result
    }()
    
    private let bubbleViewMaskLayer = CAShapeLayer()
    
    private lazy var headerView = UIView()
    
    private lazy var authorLabel: UILabel = {
        let result = UILabel()
        result.font = Fonts.boldOpenSans(ofSize: Values.smallFontSize)
        return result
    }()
    
    lazy var messageTimeLabel: UILabel = {
        let result = UILabel()
        result.font = Fonts.regularOpenSans(ofSize: 10)
        result.textColor = Colors.messageTimeLabelColor
        return result
    }()
    
    lazy var messageTimeBottomLabel: UILabel = {
        let result = UILabel()
        result.font = Fonts.regularOpenSans(ofSize: 9)
        result.textColor = UIColor(hex: 0xEBEBEB)
        result.textAlignment = AppLocalization.isRTL ? .left : .right
        return result
    }()
    
    lazy var messageTimeRightLabel: UILabel = {
        let result = UILabel()
        result.font = Fonts.regularOpenSans(ofSize: 9)
        result.textColor = UIColor(hex: 0xEBEBEB)
        result.textAlignment = AppLocalization.isRTL ? .left : .right
        return result
    }()
    
    lazy var verifiedImageView: UIImageView = {
        let result = UIImageView()
        result.set(.width, to: 11)
        result.set(.height, to: 11)
        result.contentMode = .scaleAspectFit
        result.image = UIImage(named: "ic_verified_image")
        return result
    }()
    
    private lazy var snContentView = UIView()
    
    internal lazy var messageStatusImageView: UIImageView = {
        let result = UIImageView()
        result.contentMode = .scaleAspectFit
        result.layer.cornerRadius = VisibleMessageCell.messageStatusImageViewSize / 2
        result.layer.masksToBounds = true
        return result
    }()
    
    internal lazy var messageStatusImageViewNew: UIImageView = {
        let result = UIImageView()
        result.contentMode = .scaleAspectFit
        result.layer.cornerRadius = VisibleMessageCell.messageStatusImageViewSize / 2
        result.layer.masksToBounds = true
        return result
    }()
    
    private lazy var replyButton: UIView = {
        let result = UIView()
        let size = VisibleMessageCell.replyButtonSize + 8
        result.set(.width, to: size)
        result.set(.height, to: size)
        result.layer.borderWidth = 1
        result.layer.borderColor = UIColor.clear.cgColor
        result.layer.cornerRadius = size / 2
        result.layer.masksToBounds = true
        result.alpha = 0
        return result
    }()
    
    private lazy var messageTailRightView: UIView = {
        let result = RightTriangleView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.backgroundColor = Colors.bothGreenColor
        result.set(.width, to: 12)
        result.set(.height, to: 8)
        return result
    }()
    
    private lazy var messageTailLeftView: UIView = {
        let result = LeftTriangleView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.backgroundColor = Colors.bothGreenColor
        result.set(.width, to: 12)
        result.set(.height, to: 8)
        return result
    }()
    
    private lazy var replyIconImageView: UIImageView = {
        let result = UIImageView()
        let size = VisibleMessageCell.replyButtonSize
        result.set(.width, to: size)
        result.set(.height, to: size)
        result.image = UIImage(named: "Forward")
        return result
    }()
    
    private lazy var timerView = OWSMessageTimerView()
    
    // MARK: Settings
    private static let messageStatusImageViewSize: CGFloat = 0
    private static let authorLabelBottomSpacing: CGFloat = 4
    private static let groupThreadHSpacing: CGFloat = 12
    private static let profilePictureSize = Values.verySmallProfilePictureSize
    private static let authorLabelInset: CGFloat = 12
    private static let replyButtonSize: CGFloat = 18
    private static let maxBubbleTranslationX: CGFloat = 40
    private static let swipeToReplyThreshold: CGFloat = 110
    static let smallCornerRadius: CGFloat = 4
    static let largeCornerRadius: CGFloat = 10
    static let contactThreadHSpacing = Values.mediumSpacingBChat
    
    static var gutterSize: CGFloat = {
        var result = groupThreadHSpacing + profilePictureSize + groupThreadHSpacing
        if UIDevice.current.isIPad {
            result += CGFloat(UIScreen.main.bounds.width / 2 - 88)
        }
        return result
    }()
    
    private var bodyLabelTextColor: UIColor {
        switch (direction, AppModeManager.shared.currentAppMode) {
        case (.outgoing, .dark): return .white
        case (.incoming, .dark): return .white
        case (.outgoing, .light): return .white
        case (.incoming, .light): return Colors.titleColor5
        default: return .white
        }
    }
    
    override class var identifier: String { "VisibleMessageCell" }
    
    // MARK: Direction & Position
    enum Direction { case incoming, outgoing }
    enum Position { case top, middle, bottom }
    
    // MARK: Lifecycle
    override func setUpViewHierarchy() {
        super.setUpViewHierarchy()
        // Header view
        addSubview(headerView)
        headerViewTopConstraint.isActive = true
        headerView.pin([ UIView.HorizontalEdge.leading, UIView.HorizontalEdge.trailing ], to: self)
        // Author label
        addSubview(authorLabel)
        authorLabelHeightConstraint.isActive = true
        authorLabel.pin(.top, to: .bottom, of: headerView)
        // Profile picture view
        addSubview(profilePictureView)
        addSubview(verifiedImageView)
        profilePictureViewLeftConstraint.isActive = true
        profilePictureViewWidthConstraint.isActive = true
        profilePictureView.pin(.bottom, to: .bottom, of: self, withInset: -1)
        profilePictureView.layer.masksToBounds = true
        profilePictureView.layer.cornerRadius = 13
        verifiedImageView.pin(.trailing, to: .trailing, of: profilePictureView, withInset: 0)
        verifiedImageView.pin(.bottom, to: .bottom, of: profilePictureView, withInset: 0)
        // Moderator icon image view
        moderatorIconImageView.set(.width, to: 20)
        moderatorIconImageView.set(.height, to: 20)
        addSubview(moderatorIconImageView)
        moderatorIconImageView.pin(.trailing, to: .trailing, of: profilePictureView, withInset: 1)
        moderatorIconImageView.pin(.bottom, to: .bottom, of: profilePictureView, withInset: 4.5)
        // Bubble view
        addSubview(bubbleView)
        addSubview(messageTailRightView)
        addSubview(messageTailLeftView)
        bubbleViewLeftConstraint1.isActive = true
        bubbleViewTopConstraint.isActive = true
        bubbleViewRightConstraint1.isActive = true
        // Timer view
        addSubview(timerView)
        timerView.center(.vertical, in: bubbleView)
        timerViewOutgoingMessageConstraint.isActive = true
        bubbleView.addSubview(snContentView)
        bubbleView.addSubview(messageTimeBottomLabel)
        snContentView.pin(.trailing, to: .trailing, of: bubbleView, withInset: -5)
        snContentView.pin(.leading, to: .leading, of: bubbleView, withInset: 5)
        snContentView.pin(.top, to: .top, of: bubbleView, withInset: 5)
        messageTimeBottomLabel.pin(.trailing, to: .trailing, of: bubbleView, withInset: -10)
        messageTimeBottomLabel.pin(.bottom, to: .bottom, of: bubbleView, withInset: -5)
        addSubview(messageStatusImageView)
        messageStatusImageViewTopConstraint.isActive = true
        messageStatusImageView.pin(.trailing, to: .trailing, of: bubbleView, withInset: -5)
        messageStatusImageView.pin(.bottom, to: .bottom, of: self, withInset: -5)
        messageStatusImageViewWidthConstraint.isActive = true
        messageStatusImageViewHeightConstraint.isActive = true
        // Reply button
        addSubview(replyButton)
        replyButton.addSubview(replyIconImageView)
        replyIconImageView.center(in: replyButton)
        replyButton.pin(.trailing, to: .leading, of: bubbleView, withInset: -5)
        replyButton.center(.vertical, in: bubbleView)
        addSubview(messageStatusImageViewNew)
        authorLabel.pin(.leading, to: .leading, of: bubbleView, withInset: VisibleMessageCell.authorLabelInset)
        statusImageIncoming.isActive = true
        statusImageOutgoing.isActive = true
        messageStatusImageViewNew.center(.vertical, in: bubbleView)
        profilePictureView.isHidden = true
        verifiedImageView.isHidden = true
        
        // Reaction view
        addSubview(reactionContainerView)
        reactionContainerView.pin(.top, to: .bottom, of: bubbleView, withInset: -7)
        reactionContainerView.pin(.bottom, to: .bottom, of: self, withInset: -13)
        reactionContainerViewLeftConstraint.isActive = true
        reactionContainerViewHeightConstraint.isActive = true
        
        messageTailRightView.pin(.trailing, to: .trailing, of: bubbleView, withInset: 0)
        messageTailRightView.pin(.top, to: .bottom, of: bubbleView, withInset: 0)
        messageTailLeftView.pin(.leading, to: .leading, of: bubbleView, withInset: 0)
        messageTailLeftView.pin(.top, to: .bottom, of: bubbleView, withInset: 0)
    }
    
    override func setUpGestureRecognizers() {
        let longPressRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        addGestureRecognizer(longPressRecognizer)
        let tapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tapGestureRecognizer.numberOfTapsRequired = 1
        addGestureRecognizer(tapGestureRecognizer)
        let doubleTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTapGestureRecognizer.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTapGestureRecognizer)
        tapGestureRecognizer.require(toFail: doubleTapGestureRecognizer)
    }
    
    // MARK: Updating
    override func update() {
        verifiedImageView.isHidden = true
        profilePictureView.isHidden = true
        guard let viewItem = viewItem, let message = viewItem.interaction as? TSMessage else { return }
        let isGroupThread = viewItem.isGroupThread
        // Profile picture view
        profilePictureViewLeftConstraint.constant = isGroupThread ? VisibleMessageCell.groupThreadHSpacing : 0
        profilePictureViewWidthConstraint.constant = isGroupThread ? VisibleMessageCell.profilePictureSize : 0
        let senderBChatID = (message as? TSIncomingMessage)?.authorId
        profilePictureView.isHidden = !VisibleMessageCell.shouldShowProfilePicture(for: viewItem)
        verifiedImageView.isHidden = !VisibleMessageCell.shouldShowProfilePicture(for: viewItem)
        if let senderBChatID = senderBChatID {
            profilePictureView.update(for: senderBChatID)
        }
        if let senderBChatID = senderBChatID, message.isOpenGroupMessage {
            if let openGroupV2 = Storage.shared.getV2OpenGroup(for: message.uniqueThreadId) {
                let isUserModerator = OpenGroupAPIV2.isUserModerator(senderBChatID, for: openGroupV2.room, on: openGroupV2.server)
                moderatorIconImageView.isHidden = !isUserModerator || profilePictureView.isHidden
            } else {
                moderatorIconImageView.isHidden = true
            }
        } else {
            moderatorIconImageView.isHidden = true
        }
        
        if let senderBChatID = senderBChatID {
            let contact: Contact? = Storage.shared.getContact(with: senderBChatID)
            if let _ = contact, let isBnsUser = contact?.isBnsHolder {
                profilePictureView.layer.borderWidth = isBnsUser ? Values.borderThickness : 0
                profilePictureView.layer.borderColor = isBnsUser ? Colors.bothGreenColor.cgColor : UIColor.clear.cgColor
                if VisibleMessageCell.shouldShowProfilePicture(for: viewItem) {
                    verifiedImageView.isHidden = isBnsUser ? false : true
                }
            }
        }
        
        // Bubble view
        bubbleViewLeftConstraint1.isActive = (direction == .incoming)
        bubbleViewLeftConstraint1.constant = isGroupThread ? VisibleMessageCell.groupThreadHSpacing : VisibleMessageCell.contactThreadHSpacing
        bubbleViewLeftConstraint2.isActive = (direction == .outgoing)
        bubbleViewTopConstraint.constant = (viewItem.senderName == nil) ? 0 : VisibleMessageCell.authorLabelBottomSpacing
        bubbleViewRightConstraint1.isActive = (direction == .outgoing)
        bubbleViewRightConstraint2.isActive = (direction == .incoming)
        bubbleView.backgroundColor = (direction == .incoming) ? Colors.incomingMessageColor : Colors.bothGreenColor
        messageTailRightView.backgroundColor = (direction == .incoming) ? Colors.incomingMessageColor : Colors.bothGreenColor
        messageTailLeftView.backgroundColor = (direction == .incoming) ? Colors.incomingMessageColor : Colors.bothGreenColor
        updateBubbleViewCorners()
        messageTimeBottomLabel.isHidden = false
        // Content view
        populateContentView(for: viewItem, message: message)
        // Reaction view
        reactionContainerView.isHidden = (message.reactions.count == 0)
        reactionContainerViewLeftConstraint.isActive = (direction == .incoming)
        reactionContainerViewRightConstraint.isActive = (direction == .outgoing)
        reactionContainerViewHeightConstraint.constant = message.reactions.count == 0 ? 0 : 22
        populateReaction(for: viewItem, message: message)
        // Date break
        headerViewTopConstraint.constant = shouldInsetHeader ? Values.mediumSpacing : 1
        headerView.subviews.forEach { $0.removeFromSuperview() }
        if viewItem.shouldShowDate {
            populateHeader(for: viewItem)
        }
        // Author label
        authorLabel.textColor = Colors.text
        authorLabel.isHidden = (viewItem.senderName == nil)
        authorLabel.text = viewItem.senderName?.string // Will only be set if it should be shown
        let authorLabelAvailableWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * VisibleMessageCell.authorLabelInset
        let authorLabelAvailableSpace = CGSize(width: authorLabelAvailableWidth, height: .greatestFiniteMagnitude)
        let authorLabelSize = authorLabel.sizeThatFits(authorLabelAvailableSpace)
        authorLabelHeightConstraint.constant = (viewItem.senderName != nil) ? authorLabelSize.height : 0
        // Message status image view
        let (image, tintColor, backgroundColor) = getMessageStatusImage(for: message)
        messageStatusImageView.image = image
        messageStatusImageView.tintColor = tintColor
        messageStatusImageView.backgroundColor = backgroundColor
        if let message = message as? TSOutgoingMessage {
            messageStatusImageView.isHidden = (message.isCallMessage || message.messageState == .sent && thread?.lastInteraction != message)
        } else {
            messageStatusImageView.isHidden = true
        }
        [ messageStatusImageViewWidthConstraint, messageStatusImageViewHeightConstraint ].forEach {
            $0.constant = (messageStatusImageView.isHidden) ? 0 : VisibleMessageCell.messageStatusImageViewSize
        }
        
        messageStatusImageViewNew.image = image
        messageStatusImageViewNew.tintColor = tintColor
        messageStatusImageViewNew.backgroundColor = backgroundColor
        if let message = message as? TSOutgoingMessage {
            messageStatusImageViewNew.isHidden = (message.isCallMessage || message.messageState == .sent && thread?.lastInteraction != message && thread?.lastInteraction == message)
        } else {
            messageStatusImageViewNew.isHidden = true
        }
        [ messageStatusImageViewWidthConstraint, messageStatusImageViewHeightConstraint ].forEach {
            $0.constant = (messageStatusImageViewNew.isHidden) ? 0 : VisibleMessageCell.messageStatusImageViewSize
        }
        
        // Timer
        if viewItem.isExpiringMessage {
            let expirationTimestamp = message.expiresAt
            let expiresInSeconds = message.expiresInSeconds
            timerView.configure(withExpirationTimestamp: expirationTimestamp, initialDurationSeconds: expiresInSeconds, tintColor: Colors.text)
        }
        timerView.isHidden = !viewItem.isExpiringMessage
        timerViewOutgoingMessageConstraint.isActive = (direction == .outgoing)
        timerViewIncomingMessageConstraint.isActive = (direction == .incoming)
        // Swipe to reply
        if (message.isDeleted || message.isCallMessage) {
            removeGestureRecognizer(panGestureRecognizer)
        } else {
            addGestureRecognizer(panGestureRecognizer)
        }
        if message.isDeleted {
            reactionContainerView.isHidden = true
            reactionContainerViewHeightConstraint.constant = 0
        }
    }
    
    func formatDate(_ date: Date) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = AppLocalization.currentLocale
        dateFormatter.dateFormat = "d MMMM yyyy, h:mm a"
        return dateFormatter.string(from: date)
    }
    
    private func populateHeader(for viewItem: ConversationViewItem) {
        guard viewItem.shouldShowDate else { return }
        let dateBreakLabel = UILabel()
        dateBreakLabel.font = Fonts.regularOpenSans(ofSize: 12)
        dateBreakLabel.textColor = Colors.messageTimeLabelColor
        dateBreakLabel.textAlignment = .center
        let date = viewItem.interaction.dateForUI()
        let formattedDate = formatDate(date)
        dateBreakLabel.text = formattedDate
        headerView.addSubview(dateBreakLabel)
        dateBreakLabel.pin(.top, to: .top, of: headerView, withInset: Values.smallSpacing)
        let additionalBottomInset = shouldInsetHeader ? Values.mediumSpacing : 1
        headerView.pin(.bottom, to: .bottom, of: dateBreakLabel, withInset: Values.smallSpacing + additionalBottomInset)
        dateBreakLabel.center(.horizontal, in: headerView)
        let availableWidth = VisibleMessageCell.getMaxWidth(for: viewItem)
        let availableSpace = CGSize(width: availableWidth, height: .greatestFiniteMagnitude)
        let dateBreakLabelSize = dateBreakLabel.sizeThatFits(availableSpace)
        dateBreakLabel.set(.height, to: dateBreakLabelSize.height)
    }
    
    private func populateContentView(for viewItem: ConversationViewItem, message: TSMessage) {
        snContentView.subviews.forEach { $0.removeFromSuperview() }
        func showMediaPlaceholder() {
            
            let inset: CGFloat = 8
            let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
            // Stack view
            let stackView = UIStackView(arrangedSubviews: [])
            stackView.axis = .vertical
            stackView.spacing = Values.smallSpacing
            // Quote View
            if viewItem.quotedReply != nil {
                let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                let hInset: CGFloat = 2
                
                var isSharedContact: Bool = false
                let jsonString = viewItem.quotedReply?.body ?? ""
                isSharedContact = jsonString.isSharedContactType
                
                let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: isSharedContact)
                let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                quoteView.layer.cornerRadius = 8
                stackView.addArrangedSubview(quoteViewContainer)
            }
            
            let mediaPlaceholderView = MediaPlaceholderView(viewItem: viewItem, textColor: bodyLabelTextColor)
            stackView.addArrangedSubview(mediaPlaceholderView)
            snContentView.addSubview(stackView)
            stackView.pin(to: snContentView)
        }
        albumView = nil
        bodyTextView = nil
        messageTimeBottomLabel.textColor = UIColor(hex: 0xEBEBEB)
        let isOutgoing = (viewItem.interaction.interactionType() == .outgoingMessage)
        let direction = isOutgoing ? "send" : "receive"
        if direction == "send" {
            statusImageIncoming.isActive = false
            statusImageOutgoing.isActive = true
        } else {
            statusImageOutgoing.isActive = false
            statusImageIncoming.isActive = true
            if isLightMode {
                messageTimeBottomLabel.textColor = Colors.noDataLabelColor
            }
        }
        let date = viewItem.interaction.dateForUI()
        let description = DateUtil.formatDate(forDisplay2: date)
        messageTimeBottomLabel.text = description
        
        switch viewItem.messageCellType {
            case .textOnlyMessage:
                bubbleViewBottomConstraint.isActive = false
                bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -8)
                let inset: CGFloat = 12
                let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
                if let linkPreview = viewItem.linkPreview {
                    let linkPreviewView = LinkPreviewView(for: viewItem, maxWidth: maxWidth, delegate: self)
                    linkPreviewView.layer.mask = bubbleViewMaskLayer
                    linkPreviewView.linkPreviewState = LinkPreviewSent(linkPreview: linkPreview, imageAttachment: viewItem.linkPreviewAttachment)
                    snContentView.addSubview(linkPreviewView)
                    linkPreviewView.pin(to: snContentView)
                    linkPreviewView.layer.mask = bubbleViewMaskLayer
                    self.bodyTextView = linkPreviewView.bodyTextView
                } else if let openGroupInvitationName = message.openGroupInvitationName, let openGroupInvitationURL = message.openGroupInvitationURL {
                    let openGroupInvitationView = OpenGroupInvitationView(name: openGroupInvitationName, url: openGroupInvitationURL, textColor: bodyLabelTextColor, isOutgoing: isOutgoing)
                    openGroupInvitationView.layer.mask = bubbleViewMaskLayer
                    snContentView.addSubview(openGroupInvitationView)
                    openGroupInvitationView.pin(to: snContentView)
                    openGroupInvitationView.layer.mask = bubbleViewMaskLayer
                } else if let paymentTxnid = message.paymentTxnid, let paymentAmount = message.paymentAmount {
                    bubbleViewBottomConstraint.isActive = false
                    bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: 0)
                    let paymentView = PaymentView(txnid: paymentTxnid, rawAmount: paymentAmount, textColor: bodyLabelTextColor, isOutgoing: isOutgoing, viewItem: viewItem)
                    paymentView.layer.cornerRadius = 18
                    snContentView.addSubview(paymentView)
                    bubbleView.backgroundColor = .clear
                    paymentView.pin(to: snContentView)
                    let direction = isOutgoing ? "send" : "receive"
                    if direction != "send" {
                        paymentView.backgroundColor = Colors.incomingMessageColor
                    } else {
                        paymentView.backgroundColor = Colors.bothGreenColor
                    }
                    messageTimeBottomLabel.isHidden = true
                    messageTailRightView.isHidden = true
                    messageTailLeftView.isHidden = true
                } else {
                    // Stack view
                    let stackView = UIStackView(arrangedSubviews: [])
                    stackView.axis = .vertical
                    stackView.spacing = 2
                    // Quote view
                    if viewItem.quotedReply != nil {
                        let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                        let hInset: CGFloat = 2
                        let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: message.sharedContactMessage != nil)
                        let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                        quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                        quoteView.layer.cornerRadius = 8
                        stackView.addArrangedSubview(quoteViewContainer)
                    }
                    // Body text view
                    let bodyTextView = VisibleMessageCell.getBodyTextView(for: viewItem, with: maxWidth - 12, textColor: bodyLabelTextColor, delegate: self, lastString: lastSearchedText)
                    self.bodyTextView = bodyTextView
                    let maxWidthOfTextViewText = widthOfLastLine(in: bodyTextView)
                    let maxWidthOfLine = maxWidth - 10
                    let widthOfLastLine = Int(maxWidthOfTextViewText) % Int(maxWidthOfLine)

                    let isOverLapping = isOverlapping(view1: bodyTextView, view2: messageTimeRightLabel)
                    guard let message = viewItem.interaction as? TSMessage else { preconditionFailure() }
                    if widthOfLastLine < 190 && viewItem.quotedReply == nil  && isOverLapping == false && (message.body?.count ?? 0 <= 26) {
                        messageTimeBottomLabel.text = ""
                        messageTimeBottomLabel.isHidden = true
                        
                        messageTimeRightLabel.isHidden = false
                        messageTimeRightLabel.textColor = UIColor(hex: 0xEBEBEB)
                        let isOutgoing = (viewItem.interaction.interactionType() == .outgoingMessage)
                        let direction = isOutgoing ? "send" : "receive"
                        if direction == "receive" {
                            if isLightMode {
                                messageTimeRightLabel.textColor = Colors.noDataLabelColor
                            }
                        }
                        let date = viewItem.interaction.dateForUI()
                        let description = DateUtil.formatDate(forDisplay2: date)
                        messageTimeRightLabel.text = description
                        
                        
                        if message.body?.count ?? 0 <= 26 || (Int(maxWidthOfTextViewText) < Int(maxWidthOfLine) && message.body?.count ?? 0 <= 31) {
                            let stackViewForMessageAndTime = UIStackView(arrangedSubviews: [])
                            stackViewForMessageAndTime.axis = .horizontal
                            stackViewForMessageAndTime.spacing = AppLocalization.isRTL ? 12 : 5
                            stackViewForMessageAndTime.alignment = .bottom
                            
                            let spacer1 = UIView.spacer(withWidth: 1)
                            stackViewForMessageAndTime.addArrangedSubview(spacer1)
                            stackViewForMessageAndTime.addArrangedSubview(bodyTextView)
                            stackViewForMessageAndTime.addArrangedSubview(messageTimeRightLabel)
                            stackView.addArrangedSubview(stackViewForMessageAndTime)
                        } else {
                            let backgroundView = UIView()
                            backgroundView.addSubview(bodyTextView)
                            backgroundView.addSubview(messageTimeRightLabel)
                            bodyTextView.pin(to: backgroundView)
                            messageTimeRightLabel.pin(.trailing, to: .trailing, of: backgroundView, withInset: AppLocalization.isRTL ? -6 : -2)
                            messageTimeRightLabel.pin(.bottom, to: .bottom, of: backgroundView, withInset: 0)
                            stackView.addArrangedSubview(backgroundView)
                        }

                        // Constraints
                        snContentView.addSubview(stackView)
                        stackView.pin(to: snContentView, withInset: 4)
                        
                    } else {
                        
                        let stackViewForSpacerAndbodyTextView = UIStackView(arrangedSubviews: [])
                        stackViewForSpacerAndbodyTextView.axis = .horizontal
                        stackViewForSpacerAndbodyTextView.spacing = 5
                        stackViewForSpacerAndbodyTextView.alignment = .leading
                        
                        let spacer1 = UIView.spacer(withWidth: 2)
                        stackViewForSpacerAndbodyTextView.addArrangedSubview(spacer1)
                        stackViewForSpacerAndbodyTextView.addArrangedSubview(bodyTextView)
                        
                        messageTimeBottomLabel.isHidden = false
                        stackView.addArrangedSubview(stackViewForSpacerAndbodyTextView)
                        snContentView.addSubview(stackView)
                        stackView.pin(.top, to: .top, of: snContentView, withInset: 2)
                        stackView.pin(.leading, to: .leading, of: snContentView, withInset: 0)
                        stackView.pin(.trailing, to: .trailing, of: snContentView, withInset: -2)
                        if viewItem.quotedReply != nil || message.body?.widthOfString(usingFont: Fonts.regularOpenSans(ofSize: VisibleMessageCell.getFontSize(for: viewItem))) ?? 0 > 100 {
                            stackView.pin(.bottom, to: .bottom, of: snContentView, withInset: -12)
                        } else {
                            stackView.pin(.bottom, to: .bottom, of: snContentView, withInset: -6)
                        }
                    }
                }
            case .mediaMessage:
                bubbleViewBottomConstraint.isActive = false
                bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -20)
                if viewItem.interaction is TSIncomingMessage,
                    let thread = thread as? TSContactThread,
                    Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                    showMediaPlaceholder()
                } else {
                    guard let cache = delegate?.getMediaCache() else { preconditionFailure() }
                    // Stack view
                    let stackView = UIStackView(arrangedSubviews: [])
                    stackView.axis = .vertical
                    stackView.spacing = Values.smallSpacing
                    // Quote View
                    if viewItem.quotedReply != nil {
                        let inset: CGFloat = 12
                        let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
                        let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                        let hInset: CGFloat = 2
                        let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: message.sharedContactMessage != nil)
                        let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                        quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                        quoteView.layer.cornerRadius = 8
                        stackView.addArrangedSubview(quoteViewContainer)
                    }
                    // Album view
                    let maxMessageWidth = VisibleMessageCell.getMaxWidth(for: viewItem)
                    let albumView = MediaAlbumView(mediaCache: cache, items: viewItem.mediaAlbumItems!, isOutgoing: isOutgoing, maxMessageWidth: maxMessageWidth)
                    self.albumView = albumView
                    let size = getSize(for: viewItem)
                    albumView.set(.width, to: size.width - 20)
                    albumView.set(.height, to: size.height)
                    albumView.loadMedia()
                    albumView.layer.mask = bubbleViewMaskLayer
                    stackView.addArrangedSubview(albumView)
                    // Body text view
                    if let message = viewItem.interaction as? TSMessage, let body = message.body, body.count > 0 {
                        bubbleViewBottomConstraint.isActive = false
                        // Arabic: a little more room between the caption and the time
                        let captionGap: CGFloat = body.count < 18 ? (AppLocalization.isRTL ? -8 : 0) : (AppLocalization.isRTL ? -16 : -8)
                        bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: captionGap)
                        let inset: CGFloat = 12
                        let maxWidth = size.width - 2 * inset
                        let bodyTextView = VisibleMessageCell.getBodyTextView(for: viewItem, with: maxWidth - 20, textColor: bodyLabelTextColor, delegate: self, lastString: lastSearchedText)
                        self.bodyTextView = bodyTextView
                        stackView.addArrangedSubview(UIView(wrapping: bodyTextView, withInsets: UIEdgeInsets(top: 0, left: inset, bottom: inset, right: inset)))
                    }
                    unloadContent = { albumView.unloadMedia() }
                    // Constraints
                    snContentView.addSubview(stackView)
                    stackView.pin(to: snContentView)
                    snContentView.layer.cornerRadius = 10
                    snContentView.layer.masksToBounds = true
                }
            case .audio:
                bubbleViewBottomConstraint.isActive = false
                if viewItem.interaction is TSIncomingMessage,
                    let thread = thread as? TSContactThread,
                    Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                    showMediaPlaceholder()
                    bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: AppLocalization.isRTL ? -26 : -20)
                } else {
                    bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: AppLocalization.isRTL ? -16 : -8)
                    let stackView = UIStackView(arrangedSubviews: [])
                    stackView.axis = .vertical
                    stackView.spacing = Values.smallSpacing
                    // Quote View
                    if viewItem.quotedReply != nil {
                        let inset: CGFloat = 12
                        let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
                        let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                        let hInset: CGFloat = 2
                        let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: message.sharedContactMessage != nil)
                        let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                        quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                        quoteView.layer.cornerRadius = 8
                        stackView.addArrangedSubview(quoteViewContainer)
                    }
                    
                    let voiceMessageView = VoiceMessageView(viewItem: viewItem)
                    stackView.addArrangedSubview(voiceMessageView)
                    snContentView.addSubview(stackView)
                    voiceMessageView.layer.mask = bubbleViewMaskLayer
                    viewItem.lastAudioMessageView = voiceMessageView
                    stackView.pin(to: snContentView)
                }
            case .genericAttachment:
                bubbleViewBottomConstraint.isActive = false
                bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -20)
                if viewItem.interaction is TSIncomingMessage,
                    let thread = thread as? TSContactThread,
                    Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                    showMediaPlaceholder()
                } else {
                    var inset: CGFloat = 12
                    let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
                    // Stack view
                    let stackView = UIStackView(arrangedSubviews: [])
                    stackView.axis = .vertical
                    stackView.spacing = Values.smallSpacing
                    // Quote View
                    if viewItem.quotedReply != nil {
                        inset = 4
                        let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                        let hInset: CGFloat = 2
                        let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: message.sharedContactMessage != nil)
                        let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                        quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                        quoteView.layer.cornerRadius = 8
                        stackView.addArrangedSubview(quoteViewContainer)
                    }
                    // Document view
                    let documentView = DocumentView(viewItem: viewItem, textColor: bodyLabelTextColor)
                    stackView.addArrangedSubview(documentView)
                    // Body text view
                    if let message = viewItem.interaction as? TSMessage, let body = message.body, body.count > 0 {
                        bubbleViewBottomConstraint.isActive = false
                        // Arabic: a little more room between the caption and the time
                        let captionGap: CGFloat = body.count < 18 ? (AppLocalization.isRTL ? -8 : 0) : (AppLocalization.isRTL ? -16 : -8)
                        bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: captionGap)
                        let bodyTextView = VisibleMessageCell.getBodyTextView(for: viewItem, with: maxWidth - 4, textColor: bodyLabelTextColor, delegate: self, lastString: lastSearchedText)
                        self.bodyTextView = bodyTextView
                        stackView.addArrangedSubview(bodyTextView)
                    }
                    // Constraints
                    snContentView.addSubview(stackView)
                    stackView.pin(to: snContentView, withInset: inset)
                }
            case .deletedMessage:
                bubbleViewBottomConstraint.isActive = false
                bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -8)
                let deletedMessageView = DeletedMessageView(viewItem: viewItem, textColor: bodyLabelTextColor)
                snContentView.addSubview(deletedMessageView)
                deletedMessageView.pin(to: snContentView)
            case .sharedContact:
                bubbleViewBottomConstraint.isActive = false
                bubbleViewBottomConstraint = snContentView.pin(.bottom, to: .bottom, of: bubbleView, withInset: -8)
                guard let sharedContactMessage = viewItem.sharedContactMessage else { return }
            var inset: CGFloat = 8
            let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * inset
            // Stack view
            let stackView = UIStackView(arrangedSubviews: [])
            stackView.axis = .vertical
            stackView.spacing = Values.smallSpacing
            // Quote View
            if viewItem.quotedReply != nil {
                inset = 4
                let direction: QuoteView.Direction = isOutgoing ? .outgoing : .incoming
                let hInset: CGFloat = 2
                
                var isSharedContact: Bool = false
                let jsonString = viewItem.quotedReply?.body ?? ""
                isSharedContact = jsonString.isSharedContactType
                
                let quoteView = QuoteView(for: viewItem, in: thread, direction: direction, hInset: hInset, maxWidth: maxWidth, isSharedContact: isSharedContact)
                let quoteViewContainer = UIView(wrapping: quoteView, withInsets: UIEdgeInsets(top: 0, leading: hInset, bottom: 0, trailing: 0))
                quoteView.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
                quoteView.layer.cornerRadius = 8
                stackView.addArrangedSubview(quoteViewContainer)
            }
            
            var countOfNames = 0
            countOfNames = sharedContactMessage.name?.toStringArrayFromJSON()?.count ?? 0
            
            var stringToShowAsName = ""
            let other = countOfNames == 2 ? "other" : "others"
            if countOfNames <= 1 {
                stringToShowAsName = convertJSONStringToCommaSeparatedString(sharedContactMessage.name ?? "") ?? ""
            } else {
                var firstName = sharedContactMessage.name?.toStringArrayFromJSON()?.first ?? ""
                if firstName.count == 66 {
                    firstName = firstName.truncateMiddle(with: 4, suffixLength: 3)
                }
                stringToShowAsName = String(format: NSLocalizedString("HOME_NAME_AND_OTHERS_FORMAT", comment: ""), firstName, "\(countOfNames - 1)")
            }
            
            let contactView = ContactView(bChatID: sharedContactMessage.address?.toStringArrayFromJSON()?.first ?? "", isOutgoing: isOutgoing, contactName: stringToShowAsName.firstCharacterUpperCase() ?? "", searchString: lastSearchedText ?? "", contactCount: countOfNames, bChatIDs: sharedContactMessage.address?.toStringArrayFromJSON() ?? [String]())
                stackView.addArrangedSubview(contactView)
            
                messageTimeBottomLabel.isHidden = true
                let timeLabel = UILabel()
                timeLabel.font = Fonts.regularOpenSans(ofSize: 9)
                timeLabel.textColor = isLightMode ? Colors.noDataLabelColor : UIColor(hex: 0xEBEBEB)
                timeLabel.text = description
                timeLabel.textAlignment = AppLocalization.isRTL ? .left : .right
                stackView.addArrangedSubview(timeLabel)
            
                let separatorView = UIView.spacer(withHeight: 0.5)
                separatorView.backgroundColor = UIColor(hex: isOutgoing ? 0x2FA62F : isLightMode ? 0xA7A7BA : 0x4B4B64)
                stackView.addArrangedSubview(separatorView)
            
                let bottomDiscriptionLabel = UILabel()
                bottomDiscriptionLabel.font = Fonts.regularOpenSans(ofSize: 15)
                bottomDiscriptionLabel.textColor = bodyLabelTextColor
                bottomDiscriptionLabel.textAlignment = .center
                if countOfNames <= 1 {
                    bottomDiscriptionLabel.text = NSLocalizedString("MESSAGE", comment: "")
                } else {
                    bottomDiscriptionLabel.text = NSLocalizedString("CONVERSATION_VIEW_ALL", comment: "")
                }
                stackView.addArrangedSubview(bottomDiscriptionLabel)
            
                snContentView.addSubview(stackView)
                stackView.pin(to: snContentView)
            default: return
        }
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        updateBubbleViewCorners()
        
        guard let viewItem = viewItem, let message = viewItem.interaction as? TSMessage else { return }
        profilePictureView.isHidden = !VisibleMessageCell.shouldShowProfilePicture(for: viewItem)
        verifiedImageView.isHidden = !VisibleMessageCell.shouldShowProfilePicture(for: viewItem)
        let senderBChatID = (message as? TSIncomingMessage)?.authorId
        if let senderBChatID = senderBChatID {
            let contact: Contact? = Storage.shared.getContact(with: senderBChatID)
            if let _ = contact, let isBnsUser = contact?.isBnsHolder {
                profilePictureView.layer.borderWidth = isBnsUser ? Values.borderThickness : 0
                profilePictureView.layer.borderColor = isBnsUser ? Colors.bothGreenColor.cgColor : UIColor.clear.cgColor
                if VisibleMessageCell.shouldShowProfilePicture(for: viewItem) {
                    verifiedImageView.isHidden = isBnsUser ? false : true
                }
            }
        }
    }
    
    private func populateReaction(for viewItem: ConversationViewItem, message: TSMessage) {
        let reactions: OrderedDictionary<EmojiWithSkinTones, (Int, Bool)> = OrderedDictionary()
        for reaction in message.reactions {
            if let reactMessage = reaction as? ReactMessage, let rawEmoji = reactMessage.emoji, let emoji = EmojiWithSkinTones(rawValue: rawEmoji) {
                let isSelfSend = (reactMessage.authorId! == getUserHexEncodedPublicKey())
                if let value = reactions.value(forKey: emoji) {
                    reactions.replace(key: emoji, value: (value.0 + 1, value.1 || isSelfSend))
                } else {
                    reactions.append(key: emoji, value: (1, isSelfSend))
                }
            }
        }
        reactionContainerView.update(reactions.orderedItems, isOutgoingMessage: direction == .outgoing, showNumbers: thread!.isGroupThread())
    }
    
    private func updateBubbleViewCorners() {
        let cornersToRound =  mirroredForRTL(getCornersToRound())  
        let maskPath = UIBezierPath(roundedRect: bubbleView.bounds, byRoundingCorners: cornersToRound,
            cornerRadii: CGSize(width: VisibleMessageCell.largeCornerRadius, height: VisibleMessageCell.largeCornerRadius))
        bubbleViewMaskLayer.path = maskPath.cgPath
        bubbleView.layer.cornerRadius = VisibleMessageCell.largeCornerRadius
        bubbleView.layer.maskedCorners = getCornerMask(from: cornersToRound)
    }
    
    //swaps left and right corners in rigth to left
    private func mirroredForRTL(_ corners: UIRectCorner) -> UIRectCorner {
        guard AppLocalization.isRTL, corners != .allCorners else { return corners }
        var result: UIRectCorner = []
        if corners.contains(.topLeft) { result.insert(.topRight) }
        if corners.contains(.topRight) { result.insert(.topLeft) }
        if corners.contains(.bottomLeft) {result.insert(.bottomRight) }
        if corners.contains(.bottomRight) {result.insert(.bottomLeft) }
        return result
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        unloadContent?()
        let viewsToMove = [ bubbleView, profilePictureView, replyButton, timerView, messageStatusImageViewNew, verifiedImageView, messageTailRightView, messageTailLeftView, reactionContainerView ]
        viewsToMove.forEach { $0.transform = .identity }
        replyButton.alpha = 0
        timerView.prepareForReuse()
    }
    
    // MARK: Interaction
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let bodyTextView = bodyTextView {
            let pointInBodyTextViewCoordinates = convert(point, to: bodyTextView)
            if bodyTextView.bounds.contains(pointInBodyTextViewCoordinates) {
                return bodyTextView
            }
        }
        return super.hitTest(point, with: event)
    }
    
    override func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true // Needed for the pan gesture recognizer to work with the table view's pan gesture recognizer
    }
    
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer == panGestureRecognizer {
            let translation = panGestureRecognizer.translation(in: self)
            // Only allow swipes towards the trailing edge (left to right, or right to left in RTL languages)
            let directedX = AppLocalization.isRTL ? -translation.x : translation.x
            return directedX > 0 && abs(translation.x) > abs(translation.y)
        } else {
            return true
        }
    }
    
    func highlight() {
        let shawdowColour = isLightMode ? UIColor.black.cgColor : Colors.bothGreenColor.cgColor
        let opacity : Float = isLightMode ? 0.5 : 1
        bubbleView.setShadow(radius: 10, opacity: opacity, offset: .zero, color: shawdowColour)
        DispatchQueue.main.async {
            UIView.animate(withDuration: 1.6) {
                self.bubbleView.setShadow(radius: 0, opacity: 0, offset: .zero, color: UIColor.clear.cgColor)
            }
        }
    }
    
    @objc func handleLongPress(_ gestureRecognizer: UITapGestureRecognizer) {
        if [ .ended, .cancelled, .failed ].contains(gestureRecognizer.state) {
            isHandlingLongPress = false
            return
        }
        guard !isHandlingLongPress else { return }
        guard let viewItem = viewItem else { return }
        let location = gestureRecognizer.location(in: self)
        if reactionContainerView.frame.contains(location) {
//            let convertedLocation = reactionContainerView.convert(location, from: self)
            for reactionView in reactionContainerView.reactionViews {
                //if reactionContainerView.convert(reactionView.frame, from: reactionView.superview).contains(convertedLocation) {
                    delegate?.showReactionList(viewItem, selectedReaction: reactionView.emoji)
                    break
                //}
            }
        } else {
            delegate?.handleViewItemLongPressed(viewItem)
        }
        isHandlingLongPress = true
    }

    @objc private func handleTap(_ gestureRecognizer: UITapGestureRecognizer) {
        guard let viewItem = viewItem else { return }
        let location = gestureRecognizer.location(in: self)
        if profilePictureView.frame.contains(location) && VisibleMessageCell.shouldShowProfilePicture(for: viewItem) {
            guard let message = viewItem.interaction as? TSIncomingMessage else { return }
            guard !message.isOpenGroupMessage else { return } // Do not show user details to prevent spam
            delegate?.showUserDetails(for: message.authorId)
        } else if replyButton.frame.contains(location) { // here tick mark option click means replay going i give hide
//            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
//            reply()
        } else if reactionContainerView.frame.contains(location) {
            let convertedLocation = reactionContainerView.convert(location, from: self)
            for reactionView in reactionContainerView.reactionViews {
                if reactionContainerView.convert(reactionView.frame, from: reactionView.superview).contains(convertedLocation) {
                    if reactionView.showBorder {
                        delegate?.cancelReact(viewItem, for: reactionView.emoji.rawValue)
                    } else {
                        delegate?.quickReact(viewItem, with: reactionView.emoji)
                    }
                    return
                }
            }
        } else {
            delegate?.handleViewItemTapped(viewItem, gestureRecognizer: gestureRecognizer, location: location)
        }
    }

    @objc private func handleDoubleTap() {
        guard let viewItem = viewItem else { return }
        delegate?.handleViewItemDoubleTapped(viewItem)
    }
    
    @objc private func handlePan(_ gestureRecognizer: UIPanGestureRecognizer) {
        guard let viewItem = viewItem else { return }
        var quoteDraftOrNil: OWSQuotedReplyModel?
        Storage.read { transaction in
            quoteDraftOrNil = OWSQuotedReplyModel.quotedReplyForSending(with: viewItem, threadId: viewItem.interaction.uniqueThreadId, transaction: transaction)
        }
        guard let quoteDraft = quoteDraftOrNil else { return }
        if quoteDraft.body == "" && quoteDraft.attachmentStream == nil && viewItem.sharedContactMessage == nil {
            if (viewItem.interaction as? TSMessage)?.openGroupInvitationURL == nil && (viewItem.interaction as? TSMessage)?.paymentTxnid == nil {
                return
            }
        }
        let viewsToMove = [ bubbleView, profilePictureView, replyButton, timerView, messageStatusImageViewNew, verifiedImageView, messageTailRightView, messageTailLeftView, reactionContainerView ]
        let directionSign: CGFloat = AppLocalization.isRTL ? -1 : 1
        let translationX = (gestureRecognizer.translation(in: self).x * directionSign).clamp(0, CGFloat.greatestFiniteMagnitude)
        switch gestureRecognizer.state {
            case .began:
                delegate?.handleViewItemSwiped(viewItem, state: .began)
            case .changed:
                // The idea here is to asymptotically approach a maximum drag distance
                let damping: CGFloat = 20
                let sign: CGFloat = directionSign
                let x = (damping * (sqrt(abs(translationX)) / sqrt(damping))) * sign
                viewsToMove.forEach { $0.transform = CGAffineTransform(translationX: x, y: 0) }
                if timerView.isHidden {
                    replyButton.alpha = abs(translationX) / VisibleMessageCell.maxBubbleTranslationX
                } else {
                    replyButton.alpha = 0 // Always hide the reply button if the timer view is showing, otherwise they can overlap
                }
                if abs(translationX) > VisibleMessageCell.swipeToReplyThreshold && abs(previousX) < VisibleMessageCell.swipeToReplyThreshold {
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred() // Let the user know when they've hit the swipe to reply threshold
                }
                previousX = translationX
                messageStatusImageViewNew.alpha = 0
            case .ended, .cancelled:
                if abs(translationX) > VisibleMessageCell.swipeToReplyThreshold {
                    delegate?.handleViewItemSwiped(viewItem, state: .ended)
                    reply()
                } else {
                    delegate?.handleViewItemSwiped(viewItem, state: .cancelled)
                    resetReply()
                }
                messageStatusImageViewNew.alpha = 1
            default: break
        }
    }
    
    func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        delegate?.showOpenURLView(URL)
        return false
    }
    
    private func resetReply() {
        let viewsToMove = [ bubbleView, profilePictureView, replyButton, timerView, messageStatusImageViewNew, verifiedImageView, messageTailRightView, messageTailLeftView, reactionContainerView ]
        UIView.animate(withDuration: 0.25) {
            viewsToMove.forEach { $0.transform = .identity }
            self.replyButton.alpha = 0
        }
    }
    
    private func reply() {
        guard let viewItem = viewItem else { return }
        resetReply()
        delegate?.handleReplyButtonTapped(for: viewItem)
    }

    func handleLinkPreviewCanceled() {
        // Not relevant in this case
    }
    
    // MARK: Convenience
    private func getCornersToRound() -> UIRectCorner {
        messageTailRightView.isHidden = true
        messageTailLeftView.isHidden = true
        guard !isOnlyMessageInCluster else {
            switch (direction) {
                case (.outgoing):
                messageTailRightView.isHidden = false
                hideMessageTailViewForPaymentView()
                return [ .topLeft, .topRight, .bottomLeft ]
                case (.incoming):
                messageTailLeftView.isHidden = false
                hideMessageTailViewForPaymentView()
                return [ .topLeft, .topRight, .bottomRight]
            }
        }
        let result: UIRectCorner
        switch (positionInCluster, direction) {
            case (.top, .outgoing): result = .allCorners
            case (.middle, .outgoing): result = .allCorners
        case (.bottom, .outgoing): result = [ .topLeft, .topRight, .bottomLeft ]
            messageTailRightView.isHidden = false
            case (.top, .incoming): result = .allCorners
            case (.middle, .incoming): result = .allCorners
        case (.bottom, .incoming): result = [ .topLeft, .topRight, .bottomRight]
            messageTailLeftView.isHidden = false
            case (nil, _): result = .allCorners
        }
        hideMessageTailViewForPaymentView()
        return result
    }
    
    private func getCornerMask(from rectCorner: UIRectCorner) -> CACornerMask {
        var cornerMask = CACornerMask()
        if rectCorner.contains(.allCorners) {
            cornerMask = [ .layerMaxXMinYCorner, .layerMinXMinYCorner, .layerMaxXMaxYCorner, .layerMinXMaxYCorner]
        } else {
            if rectCorner.contains(.topRight) { cornerMask.insert(.layerMaxXMinYCorner) }
            if rectCorner.contains(.topLeft) { cornerMask.insert(.layerMinXMinYCorner) }
            if rectCorner.contains(.bottomRight) { cornerMask.insert(.layerMaxXMaxYCorner) }
            if rectCorner.contains(.bottomLeft) { cornerMask.insert(.layerMinXMaxYCorner) }
        }
        return cornerMask
    }
    
    private static func getFontSize(for viewItem: ConversationViewItem) -> CGFloat {
        let baselineFontSize = Values.smallFontSize
        switch viewItem.displayableBodyText?.jumbomojiCount {
            case 1: return baselineFontSize + 30
            case 2: return baselineFontSize + 24
            case 3, 4, 5: return baselineFontSize + 18
            default: return baselineFontSize
        }
    }
    
    private func getMessageStatusImage(for message: TSMessage) -> (image: UIImage?, tintColor: UIColor?, backgroundColor: UIColor?) {
        guard let message = message as? TSOutgoingMessage else { return (nil, nil, nil) }
        
        let image: UIImage
        var tintColor: UIColor? = nil
        let backgroundColor: UIColor? = nil
        let status = MessageRecipientStatusUtils.recipientStatus(outgoingMessage: message)
        
        switch status {
            case .uploading, .sending:
                image = #imageLiteral(resourceName: "CircleDotDotDot").withRenderingMode(.alwaysTemplate)
                tintColor = Colors.text
                
            case .sent, .skipped, .delivered:
                image = #imageLiteral(resourceName: "newTickmark").withRenderingMode(.alwaysTemplate)
                tintColor = Colors.bothGreenColor
                
            case .read:
                image = #imageLiteral(resourceName: "ic_readRecipent").withRenderingMode(.alwaysTemplate)
                tintColor = Colors.bothGreenColor
                
            case .failed:
                image = #imageLiteral(resourceName: "message_status_failed").withRenderingMode(.alwaysTemplate)
                tintColor = Colors.destructive
        }
        
        return (image, tintColor, backgroundColor)
    }
    
    private func getSize(for viewItem: ConversationViewItem) -> CGSize {
        guard let albumItems = viewItem.mediaAlbumItems else { preconditionFailure() }
        let maxMessageWidth = VisibleMessageCell.getMaxWidth(for: viewItem)
        let defaultSize = MediaAlbumView.layoutSize(forMaxMessageWidth: maxMessageWidth, items: albumItems)
        guard albumItems.count == 1 else { return defaultSize }
        // Honor the content aspect ratio for single media
        let albumItem = albumItems.first!
        let size = albumItem.mediaSize
        guard size.width > 0 && size.height > 0 else { return defaultSize }
        var aspectRatio = (size.width / size.height)
        // Clamp the aspect ratio so that very thin/wide content still looks alright
        let minAspectRatio: CGFloat = 0.35
        let maxAspectRatio = 1 / minAspectRatio
        aspectRatio = aspectRatio.clamp(minAspectRatio, maxAspectRatio)
        let maxSize = CGSize(width: maxMessageWidth, height: maxMessageWidth)
        var width: CGFloat
        var height: CGFloat
        if aspectRatio > 1 {
            width = maxSize.width
            height = width / aspectRatio
        } else {
            height = maxSize.height
            width = height * aspectRatio
        }
        // Don't blow up small images unnecessarily
        let minSize: CGFloat = 150
        let shortSourceDimension = min(size.width, size.height)
        let shortDestinationDimension = min(width, height)
        if shortDestinationDimension > minSize && shortDestinationDimension > shortSourceDimension {
            let factor = minSize / shortDestinationDimension
            width *= factor; height *= factor
        }
        return CGSize(width: width, height: height)
    }

    static func getMaxWidth(for viewItem: ConversationViewItem) -> CGFloat {
        let screen = UIScreen.main.bounds
        switch viewItem.interaction.interactionType() {
        case .outgoingMessage: return screen.width - contactThreadHSpacing - gutterSize
        case .incomingMessage:
            let isGroupThread = viewItem.isGroupThread
            let leftGutterSize = isGroupThread ? gutterSize : contactThreadHSpacing
            return screen.width - leftGutterSize - gutterSize
        default: preconditionFailure()
        }
    }

    private static func shouldShowProfilePicture(for viewItem: ConversationViewItem) -> Bool {
        guard let message = viewItem.interaction as? TSMessage else { preconditionFailure() }
        let isGroupThread = viewItem.isGroupThread
        let senderBChatID = (message as? TSIncomingMessage)?.authorId
        return isGroupThread && viewItem.shouldShowSenderProfilePicture && senderBChatID != nil
    }
    
    static func getBodyTextView(for viewItem: ConversationViewItem, with availableWidth: CGFloat, textColor: UIColor, delegate: UITextViewDelegate & BodyTextViewDelegate, lastString: String?) -> UITextView {
        // Take care of:
        // • Highlighting mentions
        // • Linkification
        // • Highlighting search results
        guard let message = viewItem.interaction as? TSMessage else { preconditionFailure() }
        let isOutgoing = (message.interactionType() == .outgoingMessage)
        let result = BodyTextView(snDelegate: delegate)
        result.isEditable = false
        let attributes: [NSAttributedString.Key:Any] = [
            .foregroundColor : textColor,
            .font : Fonts.regularOpenSans(ofSize: getFontSize(for: viewItem))
        ]
        var text = message.body ?? ""
        let jsonString = message.body ?? ""
        if let name = jsonString.sharedContactNameIfAvailable() {
            text = name
        }
        let attributedText = NSMutableAttributedString(attributedString: MentionUtilities.highlightMentions(in: text, isOutgoingMessage: isOutgoing, threadID: viewItem.interaction.uniqueThreadId, attributes: attributes))
        
        let range = NSString(string: text).range(of: lastString ?? "", options: .caseInsensitive)
        let highlightColor = UIColor.systemOrange
        let highlightedAttributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key.backgroundColor: highlightColor]
        attributedText.addAttributes(highlightedAttributes, range: range)
        attributedText.addAttributesPreservingColor(clearText: true)
        applyListParagraphStyles(to: attributedText)
        result.attributedText = attributedText
        result.dataDetectorTypes = .link
        result.backgroundColor = .clear
        result.isOpaque = false
        result.textContainerInset = UIEdgeInsets.zero
        result.contentInset = UIEdgeInsets.zero
        result.textContainer.lineFragmentPadding = 0
        result.isScrollEnabled = false
        result.isUserInteractionEnabled = true
        result.delegate = delegate
        result.linkTextAttributes = [ .foregroundColor : textColor, .underlineStyle : NSUnderlineStyle.single.rawValue ]
        let availableSpace = CGSize(width: availableWidth + 10, height: .greatestFiniteMagnitude)
        let size = result.sizeThatFits(availableSpace)
        result.set(.height, to: size.height)
        let attachments = (viewItem.interaction as? TSMessage)?.quotedMessage?.quotedAttachments ?? []
        // For GenericAttachment with text
        if let genericAttachment = viewItem.attachmentStream ?? viewItem.attachmentPointer {
            let genericAttachmentNameText = genericAttachment.sourceFilename ?? "File"
            let bodyText = text
            let font = Fonts.regularOpenSans(ofSize: getFontSize(for: viewItem))
            let widthOfGenericAttachmentNameText = (genericAttachmentNameText as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: Values.smallFontSize, weight: .light)]).width
            let widthOfBodyText = (bodyText as NSString).size(withAttributes: [.font: font]).width
            result.set(.width, to: min(widthOfGenericAttachmentNameText + 40 > widthOfBodyText ? widthOfGenericAttachmentNameText + 40 : widthOfBodyText, availableWidth))
            return result
        }
        if viewItem.quotedReply != nil && attachments.isEmpty {
            let width = viewItem.quotedReply?.body?.widthOfString(usingFont: Fonts.regularOpenSans(ofSize: getFontSize(for: viewItem))) ?? 0
            let maxWidth = VisibleMessageCell.getMaxWidth(for: viewItem) - 2 * 12 - 20
            if width > maxWidth {
                result.set(.width, to: size.width > maxWidth ? size.width : maxWidth)
            } else {
                if width > size.width {
                    result.set(.width, to: width + 50)
                } else {
                    result.set(.width, to: size.width > 85 ? size.width : 85)
                }
            }
        }
        if viewItem.quotedReply == nil && attachments.isEmpty {
            result.set(.width, to: size.width)
        }
        return result
    }
    
    private static func applyListParagraphStyles(to attributedText: NSMutableAttributedString) {
        guard attributedText.length > 0 else { return }
        let fullText = attributedText.string as NSString
        let font = attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
            ?? UIFont.systemFont(ofSize: 16)
        
        fullText.enumerateSubstrings(in: NSRange(location: 0, length: fullText.length), options: .byLines) { (_, lineRange, _, _) in
            
            let line = fullText.substring(with: lineRange).trimmingCharacters(in: .whitespacesAndNewlines)
            
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineBreakMode = .byCharWrapping
            paragraphStyle.hyphenationFactor = 1.0
            
            // Bullet list
            if line.hasPrefix("• ") {
                let indent = ("• " as NSString).size(withAttributes: [.font: font]).width
                paragraphStyle.firstLineHeadIndent = 0
                paragraphStyle.headIndent = indent
                
                attributedText.addAttribute(.paragraphStyle, value: paragraphStyle, range: lineRange)
            }
            
            // Numbered list (e.g. 1. 2. 10.)
            else if let _ = line.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                let indent = ("99. " as NSString).size(withAttributes: [.font: font]).width
                paragraphStyle.firstLineHeadIndent = 0
                paragraphStyle.headIndent = indent
                
                attributedText.addAttribute(.paragraphStyle, value: paragraphStyle, range: lineRange)
            }
        }
    }
    
    func widthOfLastLine(in textView: UITextView) -> CGFloat {
        // Get the full text of the UITextView
        let text = textView.text ?? ""
        
        // Split the text into lines based on newlines
        let lines = text.split(separator: "\n")
        
        // Check if there are any lines in the text view
        guard let lastLine = lines.last else { return 0 }
        
        // Create an NSString from the last line to measure its width
        let lastLineString = NSString(string: String(lastLine))
        
        // Define the font of the UITextView (you can adjust this if needed)
        let font = textView.font ?? UIFont.systemFont(ofSize: 14)
        
        // Use boundingRect to measure the width of the last line
        let width = lastLineString.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin,
            attributes: [.font: font],
            context: nil
        ).width
        
        return width
    }
    
    
    func hideMessageTailViewForPaymentView() {
        if let message = viewItem?.interaction as? TSMessage {
            if let paymentTxnid = message.paymentTxnid, let paymentAmount = message.paymentAmount {
                messageTailRightView.isHidden = true
                messageTailLeftView.isHidden = true
            }
        }
    }
    
    func isOverlapping(view1: UIView, view2: UIView) -> Bool {
        // Convert frames to the same coordinate space (e.g., their common superview)
        guard let commonSuperview = view1.superview, view2.superview == commonSuperview else {
            return false
        }
        let frame1 = view1.frame
        let frame2 = view2.frame
        return frame1.intersects(frame2)
    }
    
}




struct ContactWrapper: Decodable {
    let kind: SharedContactKind
}

struct SharedContactKind: Decodable {
    let type: String
    let address: String
    let name: String

    private enum CodingKeys: String, CodingKey {
        case type = "@type"
        case address
        case name
    }
}

