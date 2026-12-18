
final class QuoteView : UIView {
    private let mode: Mode
    private let thread: TSThread
    private let direction: Direction
    private let hInset: CGFloat
    private let maxWidth: CGFloat
    private let delegate: QuoteViewDelegate?
    var viewitem : ConversationViewItem? = nil
    var isSharedContact: Bool
    
    var showContactIcon: Bool = false

    private var maxBodyLabelHeight: CGFloat {
        switch mode {
        case .regular: return 60
        case .draft: return 40
        }
    }

    private var attachments: [OWSAttachmentInfo] {
        switch mode {
        case .regular(let viewItem): return (viewItem.interaction as? TSMessage)?.quotedMessage!.quotedAttachments ?? []
        case .draft(let model): return given(model.attachmentStream) { [ OWSAttachmentInfo(attachmentStream: $0) ] } ?? []
        }
    }

    private var thumbnail: UIImage? {
        switch mode {
        case .regular(let viewItem): return viewItem.quotedReply!.thumbnailImage
        case .draft(let model): return model.thumbnailImage
        }
    }
    
    private var thumbnailType: String? {
        switch mode {
        case .regular(let viewItem): return viewItem.quotedReply!.contentType
        case .draft(let model): return model.contentType
        }
    }

    private var body: String? {
        switch mode {
        case .regular(let viewItem): return (viewItem.interaction as? TSMessage)?.quotedMessage!.body
        case .draft(let model): return model.body
        }
    }

    private var authorID: String {
        switch mode {
        case .regular(let viewItem): return viewItem.quotedReply!.authorId
        case .draft(let model): return model.authorId
        }
    }

    private var lineColor: UIColor {
        switch (mode, AppModeManager.shared.currentAppMode) {
        case (.regular, .light): return (direction == .incoming) ? Colors.cellGroundColor2 : Colors.bothGreenColor
        case (.regular, .dark): return (direction == .incoming) ? Colors.cellGroundColor2 : Colors.bothGreenColor
        case (.draft, .dark): return Colors.cellGroundColor2
        case (.draft, .light): return Colors.cellGroundColor2
        }
    }

    private var textColor: UIColor {
        if case .draft = mode { return Colors.text }
        switch (direction) {
        case (.outgoing): return Colors.callCellTitle
        case (.incoming): return Colors.replyMessageColor
        default: return .white
        }
    }
    
    private var bodyColor: UIColor {
        if case .draft = mode { return Colors.text }
        switch (direction) {
        case (.outgoing): return Colors.bothWhiteWithAlpha60
        case (.incoming): return Colors.WhiteBlackWithAlpha60
        default: return .white
        }
    }

    // MARK: Mode
    enum Mode {
        case regular(ConversationViewItem)
        case draft(OWSQuotedReplyModel)
    }

    // MARK: Direction
    enum Direction { case incoming, outgoing }

    // MARK: Settings
    static let thumbnailSize: CGFloat = 48
    static let iconSize: CGFloat = 24
    static let labelStackViewSpacing: CGFloat = 2
    static let labelStackViewVMargin: CGFloat = 4
    static let cancelButtonSize: CGFloat = 33
    static let cancelButtonSizeNew: CGFloat = 43
    static let cancelBackgroundSize: CGFloat = 15

    // MARK: Lifecycle
    init(for viewItem: ConversationViewItem, in thread: TSThread?, direction: Direction, hInset: CGFloat, maxWidth: CGFloat, isSharedContact: Bool) {
        self.mode = .regular(viewItem)
        self.thread = thread ?? TSThread.fetch(uniqueId: viewItem.interaction.uniqueThreadId)!
        self.maxWidth = maxWidth
        self.direction = direction
        self.hInset = hInset
        self.delegate = nil
        self.viewitem = viewItem
        self.isSharedContact = isSharedContact
        super.init(frame: CGRect.zero)
        setUpViewHierarchy()
    }

    init(for model: OWSQuotedReplyModel, direction: Direction, hInset: CGFloat, maxWidth: CGFloat, delegate: QuoteViewDelegate, isSharedContact: Bool, viewItem: ConversationViewItem?) {
        self.mode = .draft(model)
        self.thread = TSThread.fetch(uniqueId: model.threadId)!
        self.maxWidth = maxWidth
        self.direction = direction
        self.hInset = hInset
        self.delegate = delegate
        self.isSharedContact = isSharedContact
        self.viewitem = viewItem
        super.init(frame: CGRect.zero)
        setUpViewHierarchy()
        
    }
    //additional Background View
    private lazy var additionalBackgroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = .red
        return view
    }()

    override init(frame: CGRect) {
        preconditionFailure("Use init(for:maxMessageWidth:) instead.")
    }

    required init?(coder: NSCoder) {
        preconditionFailure("Use init(for:maxMessageWidth:) instead.")
    }

    
    private let textStorage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private let textContainer = NSTextContainer(size: .zero)
    private weak var bodyLabelRef: UILabel?
    
    override func draw(_ rect: CGRect) {
        super.draw(rect)
        drawBlockQuoteBars()
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        setupTextKit()
        setNeedsDisplay()
    }
    
    private func setUpViewHierarchy() {
        // There's quite a bit of calculation going on here. It's a bit complex so don't make changes
        // if you don't need to. If you do then test:
        // • Quoted text in both private chats and group chats
        // • Quoted images and videos in both private chats and group chats
        // • Quoted voice messages and documents in both private chats and group chats
        // • All of the above in both dark mode and light mode
        let hasAttachments = !attachments.isEmpty
        let thumbnailSize = QuoteView.thumbnailSize
        let iconSize = QuoteView.iconSize
        let labelStackViewSpacing = QuoteView.labelStackViewSpacing
        let labelStackViewVMargin = QuoteView.labelStackViewVMargin
        let smallSpacing = Values.smallSpacing
        let cancelButtonSize = QuoteView.cancelButtonSize
        let cancelButtonSizeNew = QuoteView.cancelButtonSizeNew
        var availableWidth: CGFloat
        // Subtract smallSpacing twice; once for the spacing in between the stack view elements and
        // once for the trailing margin.
        if !hasAttachments {
            availableWidth = maxWidth - 2 * hInset - Values.accentLineThickness - 2 * smallSpacing
        } else {
            availableWidth = maxWidth - 2 * hInset - thumbnailSize - 2 * smallSpacing
        }
        if case .draft = mode {
            availableWidth -= cancelButtonSize
        }
        let availableSpace = CGSize(width: availableWidth, height: .greatestFiniteMagnitude)
        var body = self.body
        // Main stack view
        let mainStackView = UIStackView(arrangedSubviews: [])
        mainStackView.axis = .horizontal
        mainStackView.spacing = 8
        mainStackView.isLayoutMarginsRelativeArrangement = true
        mainStackView.layoutMargins = UIEdgeInsets(top: 0, leading: smallSpacing, bottom: 0, trailing: smallSpacing)
        mainStackView.alignment = .center
        mainStackView.distribution = .fill
        mainStackView.translatesAutoresizingMaskIntoConstraints = false
        // Content view
        let contentView = UIView()
        addSubview(contentView)
        contentView.pin([ UIView.HorizontalEdge.leading, UIView.VerticalEdge.top, UIView.VerticalEdge.bottom ], to: self)
        contentView.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor).isActive = true
        // Line view
        let lineView = UIView()
        lineView.backgroundColor = .clear
        lineView.set(.width, to: Values.accentLineThickness)
        if !hasAttachments || isSharedContact {
            mainStackView.addArrangedSubview(lineView)
            mainStackView.spacing = 0
        } else {
            let isAudio = MIMETypeUtil.isAudio(attachments.first!.contentType ?? "")
            let isImage = MIMETypeUtil.isImage(attachments.first!.contentType ?? "")
            let isVideo = MIMETypeUtil.isVideo(attachments.first!.contentType ?? "")
            if (body ?? "").isEmpty {
                let imageText = NSLocalizedString("MEDIA_IMAGE", comment: "")
                let videoText = NSLocalizedString("MEDIA_VIDEO", comment: "")
                body = (thumbnail != nil) ? imageText : (isAudio ? NSLocalizedString("CONVERSATION_AUDIO", comment: "") : (isImage ? imageText : (isVideo ? videoText : NSLocalizedString("DOCUMENT", comment: ""))))
                if thumbnailType?.lowercased().range(of:"video") != nil {
                    body = videoText
                }
            }
        }
        // Body label
        let bodyLabel = UILabel()
        bodyLabel.numberOfLines = 0
        bodyLabel.lineBreakMode = .byTruncatingTail
        let isOutgoing = (direction == .outgoing)
        bodyLabel.font = Fonts.regularOpenSans(ofSize: 11)
        if case .draft = mode {
            if (viewitem?.interaction as? TSMessage)?.openGroupInvitationURL != nil {
                body = NSLocalizedString("view_open_group_invitation_description", comment: "")
            }
            if (viewitem?.interaction as? TSMessage)?.paymentAmount != nil {
                let amount = (viewitem?.interaction as? TSMessage)?.paymentAmount ?? "0"
                if isOutgoing {
                    body = "Payment Sent : \(amount) BDX"
                } else {
                    body = "Payment Received : \(amount) BDX"
                }
            }
        }
        var text = body ?? ""
        let jsonString = body ?? ""
        if let jsonData = jsonString.data(using: .utf8) {
            do {
                let contact = try JSONDecoder().decode(ContactWrapper.self, from: jsonData)
                if contact.kind.type == "SharedContact" {
                    let names = contact.kind.name.toStringArrayFromJSON() ?? []
                    let other = names.count == 2 ? "other" : "others"
                    text = names.count <= 1
                        ? (convertJSONStringToCommaSeparatedString(contact.kind.name) ?? "")
                        : "\(names.first ?? "") and \(names.count - 1) \(other)"
                    showContactIcon = true
                }
            } catch {
                if case .draft = mode {
                    showContactIcon = isSharedContact
                    let names = viewitem?.sharedContactMessage?.name?.toStringArrayFromJSON() ?? []
                    let other = names.count == 2 ? "other" : "others"
                    text = names.count <= 1
                        ? (convertJSONStringToCommaSeparatedString(viewitem?.sharedContactMessage?.name ?? "") ?? body ?? "")
                        : "\(names.first ?? "") and \(names.count - 1) \(other)"
                }
                print("Failed to decode JSON: \(error)")
            }
        }
        if showContactIcon {
            let imageAttachment = NSTextAttachment()
            imageAttachment.image = UIImage(named: "ic_contact")
            let imageOffsetY: CGFloat = -4.0
            imageAttachment.bounds = CGRect(x: 0, y: imageOffsetY, width: 16, height: 16)
            let attachmentString = NSAttributedString(attachment: imageAttachment)
            let fullString = NSMutableAttributedString(string: "")
            fullString.append(attachmentString)
            fullString.append(NSAttributedString(string: " "))
            fullString.append(NSAttributedString(string: text))
            bodyLabel.attributedText = fullString
        } else {
            let baseAttributes: [NSAttributedString.Key: Any] = [ .font: bodyLabel.font as Any ]
            let attributedText = NSMutableAttributedString(
                attributedString: given(text) {
                    MentionUtilities.highlightMentions(in: $0, isOutgoingMessage: isOutgoing, threadID: thread.uniqueId!, attributes: baseAttributes)
                } ?? given(attachments.first?.contentType) {
                    NSAttributedString(string: MIMETypeUtil.isAudio($0) ? NSLocalizedString("CONVERSATION_AUDIO", comment: "") : "Document", attributes: baseAttributes)
                } ?? NSAttributedString(string: "Document", attributes: baseAttributes)
            )
            attributedText.addAttributesPreservingColor(clearText: true)
            applyBlockQuoteStyling(attributedText)
            bodyLabel.attributedText = attributedText
            self.bodyLabelRef = bodyLabel
        }
        bodyLabel.textColor = bodyColor
        let bodyLabelSize = bodyLabel.systemLayoutSizeFitting(availableSpace)
        // Label stack view
        var authorLabelHeight: CGFloat?
        if let groupThread = thread as? TSGroupThread {
            let authorLabel = UILabel()
            authorLabel.lineBreakMode = .byTruncatingTail
            let context: Contact.Context = groupThread.isOpenGroup ? .openGroup : .regular
            authorLabel.text = authorID == getUserHexEncodedPublicKey() ? NSLocalizedString("YOU", comment: "") : Storage.shared.getContact(with: authorID)?.displayName(for: context)?.capitalized ?? authorID
            authorLabel.textColor = textColor
            authorLabel.font = Fonts.semiOpenSans(ofSize: 12)
            let authorLabelSize = authorLabel.systemLayoutSizeFitting(availableSpace)
            authorLabel.set(.height, to: authorLabelSize.height)
            authorLabelHeight = authorLabelSize.height
            let labelStackView = UIStackView(arrangedSubviews: [ authorLabel, bodyLabel ])
            labelStackView.axis = .vertical
            labelStackView.spacing = labelStackViewSpacing
            labelStackView.distribution = .equalCentering
            labelStackView.set(.width, to: max(bodyLabelSize.width, authorLabelSize.width))
            labelStackView.isLayoutMarginsRelativeArrangement = true
            labelStackView.layoutMargins = UIEdgeInsets(top: labelStackViewVMargin, left: 0, bottom: labelStackViewVMargin, right: 0)
            mainStackView.addArrangedSubview(labelStackView)
        } else {
            let authorLabel = UILabel()
            authorLabel.lineBreakMode = .byTruncatingTail
            let context: Contact.Context = .regular
            authorLabel.text = authorID == getUserHexEncodedPublicKey() ? NSLocalizedString("YOU", comment: "") : Storage.shared.getContact(with: authorID)?.displayName(for: context)?.capitalized ?? authorID
            authorLabel.textColor = textColor
            authorLabel.font = Fonts.semiOpenSans(ofSize: 12)
            let authorLabelSize = authorLabel.systemLayoutSizeFitting(availableSpace)
            authorLabel.set(.height, to: authorLabelSize.height)
            authorLabelHeight = authorLabelSize.height
            let labelStackView = UIStackView(arrangedSubviews: [ authorLabel, bodyLabel ])
            labelStackView.axis = .vertical
            labelStackView.spacing = labelStackViewSpacing
            labelStackView.distribution = .equalCentering
            labelStackView.set(.width, to: max(bodyLabelSize.width, authorLabelSize.width))
            labelStackView.isLayoutMarginsRelativeArrangement = true
            labelStackView.layoutMargins = UIEdgeInsets(top: labelStackViewVMargin, left: 0, bottom: labelStackViewVMargin, right: 0)
            mainStackView.addArrangedSubview(labelStackView)
        }
        // Cancel button
        let cancelButton = UIButton(type: .custom)
        let tint: UIColor = isLightMode ? .black : .white
        cancelButton.setImage(UIImage(named: "close_new")?.withTint(tint), for: .normal)
        cancelButton.set(.width, to: cancelButtonSizeNew)
        cancelButton.set(.height, to: cancelButtonSizeNew)
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        
        let cancelBackgroundView = UIView()
        cancelBackgroundView.backgroundColor = Colors.homeScreenFloatingbackgroundColor.withAlphaComponent(0.5)
        cancelBackgroundView.set(.width, to: QuoteView.cancelBackgroundSize)
        cancelBackgroundView.set(.height, to: QuoteView.cancelBackgroundSize)
        cancelBackgroundView.layer.cornerRadius = (QuoteView.cancelBackgroundSize / 2)
        
        if hasAttachments {
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            mainStackView.addArrangedSubview(spacer)

            
            let isAudio = MIMETypeUtil.isAudio(attachments.first!.contentType ?? "")
            let isImage = MIMETypeUtil.isImage(attachments.first!.contentType ?? "")
            let isVideo = MIMETypeUtil.isVideo(attachments.first!.contentType ?? "")
            let fallbackImageName = isAudio ? "ic_reply_audio" : isImage ? "ic_imageAttachment" : isVideo ? "ic_videoImage" : "ic_reply_document"
            var tintColor: UIColor?
            if (isLightMode && direction == .incoming) {
                tintColor = .black
            } else {
                tintColor = .white
                if isLightMode {
                    if case .draft = mode {
                        tintColor = .black
                    }
                }
            }
            let fallbackImage = UIImage(named: fallbackImageName)?.withTint(tintColor!)?.resizedImage(to: CGSize(width: iconSize, height: iconSize))
            let imageView = UIImageView(image: thumbnail ?? fallbackImage)
            imageView.contentMode = (thumbnail != nil) ? .scaleAspectFill : .center
            imageView.backgroundColor = lineColor
            imageView.layer.cornerRadius = VisibleMessageCell.largeCornerRadius
            imageView.layer.masksToBounds = true
            imageView.set(.width, to: thumbnailSize)
            imageView.set(.height, to: thumbnailSize)
            mainStackView.addArrangedSubview(imageView)
        }
        
        // Constraints
        contentView.addSubview(mainStackView)
        mainStackView.pin(to: contentView)
        if !thread.isGroupThread() {
            bodyLabel.set(.width, to: bodyLabelSize.width)
        }
        let bodyLabelHeight = bodyLabelSize.height.clamp(0, maxBodyLabelHeight)
        let contentViewHeight: CGFloat
        if hasAttachments || showContactIcon {
            contentViewHeight = thumbnailSize + 8 // Add a small amount of spacing above and below the thumbnail
            bodyLabel.set(.height, to: 18) // Experimentally determined
        } else {
            if let authorLabelHeight = authorLabelHeight { // Group thread
                contentViewHeight = bodyLabelHeight + (authorLabelHeight + labelStackViewSpacing) + 2 * labelStackViewVMargin
            } else {
                contentViewHeight = bodyLabelHeight + 2 * smallSpacing
            }
        }
        contentView.set(.height, to: contentViewHeight)
        if let attachment = viewitem?.attachmentStream ?? viewitem?.attachmentPointer {
            let documentTextLabel = UILabel()
            documentTextLabel.numberOfLines = 0
            documentTextLabel.lineBreakMode = .byTruncatingTail
            documentTextLabel.font = Fonts.regularOpenSans(ofSize: 11)
            documentTextLabel.text = attachment.sourceFilename
            let documentSizeLabel = documentTextLabel.systemLayoutSizeFitting(availableSpace)
            if bodyLabelSize.width < (documentSizeLabel.width + 80) {
                contentView.set(.width, to: documentSizeLabel.width + 80)
            }
        }
        if viewitem?.interaction is TSIncomingMessage,
            let thread = thread as? TSContactThread,
            Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
            if bodyLabelSize.width < (150) {
                contentView.set(.width, to: 150)
            }
        }
        lineView.set(.height, to: contentViewHeight - 8) // Add a small amount of spacing above and below the line
        if case .draft = mode {
            addSubview(cancelBackgroundView)
            addSubview(cancelButton)
            cancelButton.pin(.top, to: .top, of: self, withInset: -5)
            cancelButton.pin(.trailing, to: .trailing, of: self, withInset: 5)
            cancelBackgroundView.center(in: cancelButton)
        }
        NSLayoutConstraint.activate([
            contentView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            contentView.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    // MARK: Interaction
    @objc private func cancel() {
        delegate?.handleQuoteViewCancelButtonTapped()
    }
    
    private func applyBlockQuoteStyling(_ attributed: NSMutableAttributedString) {
        let fullRange = NSRange(location: 0, length: attributed.length)
        attributed.removeAttribute(.snBlockQuote, range: fullRange)
        
        let lines = attributed.string.components(separatedBy: "\n")
        var offset = 0
        
        for (index, line) in lines.enumerated() {
            let lineLength = (line as NSString).length
            var renderedLength = lineLength
            
            let isValidSingleSpaceQuote =
                line.hasPrefix("> ") &&
                !line.hasPrefix(">  ") &&
                lineLength >= 3
            
            if isValidSingleSpaceQuote {
                attributed.replaceCharacters(
                    in: NSRange(location: offset, length: 2),
                    with: ""
                )
                renderedLength = lineLength - 2
                
                let quoteRange = NSRange(location: offset, length: renderedLength)
                attributed.addAttribute(.snBlockQuote, value: true, range: quoteRange)
                
                let paragraphStyle = NSMutableParagraphStyle()
                paragraphStyle.firstLineHeadIndent = 10
                paragraphStyle.headIndent = 10
                attributed.addAttribute(.paragraphStyle, value: paragraphStyle, range: quoteRange)
            }
            
            offset += renderedLength
            if index < lines.count - 1 {
                offset += 1
            }
        }
    }
    
    private func drawBlockQuoteBars() {
        guard let label = bodyLabelRef,
              let attributed = label.attributedText,
              attributed.length > 0 else { return }
        
        setupTextKit()
        layoutManager.ensureLayout(for: textContainer)
        let nsText = attributed.string as NSString
        let fullRange = NSRange(location: 0, length: attributed.length)

        attributed.enumerateAttribute(.snBlockQuote, in: fullRange, options: []) { value, range, _ in
            guard let isQuote = value as? Bool, isQuote, range.length > 0 else { return }
            if range.location + 3 <= nsText.length {
                let prefix = nsText.substring(with: NSRange(location: range.location, length: 3))
                if prefix == ">  " { return }
            }
            // If block quote start from third line then no need to show block quote
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: range.location)
            var lineIndex = 0
            var blockQuoteFoundLine: Int?
            layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: textContainer)) { _, _, _, glyphRange, stop in
                if NSLocationInRange(glyphIndex, glyphRange) {
                    blockQuoteFoundLine = lineIndex
                    stop.pointee = true
                }
                lineIndex += 1
            }
            guard let blockQuoteStartLine = blockQuoteFoundLine else { return }
            if blockQuoteStartLine >= 2 {
                return
            }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)

            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { _, usedRect, _, _, _ in

                let barX = label.frame.minX + 2
                let barY = label.frame.minY + usedRect.minY + 1

                let barHeight = max(usedRect.height + 1, 5)

                let barRect = CGRect(x: barX + 10, y: barY, width: 3, height: barHeight)

                let path = UIBezierPath(roundedRect: barRect, cornerRadius: 1.5)
                UIColor.systemGray.setFill()
                path.fill()
            }
        }
    }
    
    private func setupTextKit() {
        guard let label = bodyLabelRef,
              let attributedText = label.attributedText else { return }

        textStorage.setAttributedString(attributedText)

        if layoutManager.textContainers.isEmpty {
            layoutManager.addTextContainer(textContainer)
            textStorage.addLayoutManager(layoutManager)
        }

        textContainer.lineFragmentPadding = 0
        textContainer.maximumNumberOfLines = label.numberOfLines
        textContainer.lineBreakMode = .byWordWrapping
        let containerWidth = max(label.bounds.width, 1)
        textContainer.size = CGSize(width: containerWidth, height: .greatestFiniteMagnitude)
    }
    
}

// MARK: Delegate
protocol QuoteViewDelegate {

    func handleQuoteViewCancelButtonTapped()
}
