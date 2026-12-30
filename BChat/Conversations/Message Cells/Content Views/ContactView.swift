
final class ContactView : UIView {
    
    private let bChatID: String
    private let contactName: String
    private let isOutgoing: Bool
    private let searchString: String
    private let contactCount: Int
    private let bChatIDs: [String]
        
    private lazy var backGroundView: UIView = {
        let result = UIView()
        result.layer.cornerRadius = 10
        result.layer.masksToBounds = true
        result.backgroundColor = isOutgoing ? UIColor(hex: 0x136515) : Colors.mainBackGroundColor2
        return result
    }()
    
    
    // MARK: Lifecycle
    init(bChatID: String, isOutgoing: Bool, contactName: String, searchString: String, contactCount: Int, bChatIDs: [String]) {
        self.bChatID = bChatID
        self.contactName = contactName
        self.isOutgoing = isOutgoing
        self.searchString = searchString
        self.contactCount = contactCount
        self.bChatIDs = bChatIDs
        super.init(frame: .zero)
        setUpViewHierarchy()
    }
    
    override init(frame: CGRect) {
        preconditionFailure("Use init(name:url:textColor:) instead.")
    }
    
    required init?(coder: NSCoder) {
        preconditionFailure("Use init(name:url:textColor:) instead.")
    }
    
    private func setUpViewHierarchy() {
        // addressLabel
        let addressLabel = UILabel()
        addressLabel.text = bChatID.truncateMiddle()
        addressLabel.textColor = isOutgoing ? Colors.noDataLabelColor : Colors.textFieldPlaceHolderColor
        addressLabel.font = Fonts.regularOpenSans(ofSize: 10)
        addressLabel.isHidden = contactCount >= 2
        
        // contactNameLabel
        let contactNameLabel = UILabel()
        contactNameLabel.text = contactName
        contactNameLabel.textColor = isOutgoing ? Colors.callCellTitle : Colors.titleColor
        contactNameLabel.font = Fonts.semiOpenSans(ofSize: 12)
        contactNameLabel.attributedText = highlight(text: contactName, search: searchString)
        contactNameLabel.numberOfLines = 0

        // profileImageView
        let profileImageView = UIImageView()
        let profilePictureViewSize = CGFloat(40)
        profileImageView.set(.width, to: profilePictureViewSize)
        profileImageView.set(.height, to: profilePictureViewSize)
        profileImageView.layer.masksToBounds = true
        profileImageView.layer.cornerRadius = 20
        profileImageView.image = getProfilePicture(of: profilePictureViewSize, for: bChatID)
        
        // 2nd contact imageView
        let contactImageView = UIImageView()
        let contactPictureViewSize = CGFloat(34)
        contactImageView.set(.width, to: contactPictureViewSize)
        contactImageView.set(.height, to: contactPictureViewSize)
        contactImageView.layer.masksToBounds = true
        contactImageView.layer.cornerRadius = 17
        contactImageView.isHidden = contactCount == 1
                
        // BNS verified user tag
        lazy var verifiedImageView: UIImageView = {
            let result = UIImageView()
            result.set(.width, to: 18)
            result.set(.height, to: 18)
            result.contentMode = .center
            result.image = UIImage(named: "ic_verified_image")
            return result
        }()
        
        // BNS verified 2nd user tag
        lazy var contactVerifiedImageView: UIImageView = {
            let result = UIImageView()
            result.set(.width, to: 18)
            result.set(.height, to: 18)
            result.contentMode = .center
            result.image = UIImage(named: "ic_verified_image")
            result.isHidden = true
            return result
        }()
        
        addSubview(backGroundView)
        backGroundView.pin(.trailing, to: .trailing, of: self, withInset: -6)
        backGroundView.pin(.top, to: .top, of: self, withInset: 6)
        backGroundView.pin(.leading, to: .leading, of: self, withInset: 6)
        backGroundView.pin(.bottom, to: .bottom, of: self, withInset: 0)
        backGroundView.set(.width, to: (UIScreen.main.bounds.width / 2) + 50 )
        
        let contactIconImageView = UIImageView(image: #imageLiteral(resourceName: "ic_contact"))
        contactIconImageView.contentMode = .scaleAspectFit
        contactIconImageView.set(.width, to: 10)
        contactIconImageView.set(.height, to: 10)
        
        backGroundView.addSubViews([contactImageView, contactVerifiedImageView, profileImageView, verifiedImageView, contactNameLabel, contactIconImageView, addressLabel])
        profileImageView.pin(.top, to: .top, of: backGroundView, withInset: 10)
        profileImageView.pin(.trailing, to: .trailing, of: backGroundView, withInset: -10)
        profileImageView.pin(.bottom, to: .bottom, of: backGroundView, withInset: -10)
        
        contactImageView.pin(.top, to: .top, of: backGroundView, withInset: 8)
        contactImageView.pin(.trailing, to: .trailing, of: backGroundView, withInset: -5)
        
        contactNameLabel.pin(.top, to: .top, of: backGroundView, withInset: 11)
        contactNameLabel.pin(.leading, to: .leading, of: contactIconImageView, withInset: 16)
        contactNameLabel.pin(.trailing, to: .leading, of: profileImageView, withInset: -16)
    
        contactIconImageView.pin(.top, to: .top, of: contactNameLabel, withInset: 3)
        contactIconImageView.pin(.leading, to: .leading, of: backGroundView, withInset: 13)
        
        addressLabel.pin(.top, to: .bottom, of: contactNameLabel, withInset: 4)
        addressLabel.pin(.leading, to: .leading, of: backGroundView, withInset: 13)
        addressLabel.pin(.leading, to: .trailing, of: contactIconImageView, withInset: 4)
        addressLabel.pin(.bottom, to: .bottom, of: backGroundView, withInset: -10)
        addressLabel.pin(.trailing, to: .leading, of: profileImageView, withInset: -16)
        
        verifiedImageView.pin(.trailing, to: .trailing, of: profileImageView, withInset: 2)
        verifiedImageView.pin(.bottom, to: .bottom, of: profileImageView, withInset: 3)
        
        if contactCount != 1 {
            contactIconImageView.pin([ VerticalEdge.top, VerticalEdge.bottom ], to: backGroundView)
            contactNameLabel.pin([ VerticalEdge.top, VerticalEdge.bottom ], to: backGroundView)
            contactNameLabel.pin(.bottom, to: .bottom, of: backGroundView, withInset: -2)
        }
        
        let contact: Contact? = Storage.shared.getContact(with: bChatID)
        if let _ = contact, let isBnsUser = contact?.isBnsHolder {
            profileImageView.layer.borderWidth = isBnsUser ? Values.borderThickness : 0
            profileImageView.layer.borderColor = isBnsUser ? Colors.bothGreenColor.cgColor : UIColor.clear.cgColor
            verifiedImageView.isHidden = isBnsUser ? false : true
        } else {
            verifiedImageView.isHidden = true
        }
        
        if contactCount >= 2 {
            let contactIsBnsUser = contact?.isBnsHolder ?? false
            profileImageView.layer.borderWidth =  Values.borderThickness
            profileImageView.layer.borderColor = contactIsBnsUser ? Colors.bothGreenColor.cgColor : isOutgoing ? UIColor(hex: 0x136515).cgColor : Colors.mainBackGroundColor2.cgColor
            verifiedImageView.isHidden = !contactIsBnsUser
            
            let contactImage: Contact? = Storage.shared.getContact(with: bChatIDs[1])
            let isBnsUser = contactImage?.isBnsHolder ?? false
            contactImageView.image = getProfilePicture(of: contactPictureViewSize, for: bChatIDs[1])
            contactImageView.layer.borderWidth = Values.borderThickness
            contactImageView.layer.borderColor = isBnsUser ? Colors.bothGreenColor.cgColor : isOutgoing ? UIColor(hex: 0x136515).cgColor : Colors.mainBackGroundColor2.cgColor
            contactVerifiedImageView.isHidden = isBnsUser ? false : true
            
            contactVerifiedImageView.pin(.trailing, to: .trailing, of: contactImageView, withInset: 2)
            contactVerifiedImageView.pin(.bottom, to: .bottom, of: contactImageView, withInset: 3)
        }
    }
    
    func highlight(text: String, search: String) -> NSAttributedString {
        let attributed = NSMutableAttributedString(string: text)
        guard !search.isEmpty else { return attributed }
        let lowercasedText = text.lowercased()
        let lowercasedSearch = search.lowercased()
        var searchRange = lowercasedText.startIndex..<lowercasedText.endIndex
        while let foundRange = lowercasedText.range(of: lowercasedSearch, options: [], range: searchRange) {
            let nsRange = NSRange(foundRange, in: text)
            attributed.addAttribute(.backgroundColor, value: UIColor.systemOrange, range: nsRange)
            
            searchRange = foundRange.upperBound..<lowercasedText.endIndex
        }
        return attributed
    }
    
    func getProfilePicture(of size: CGFloat, for publicKey: String) -> UIImage? {
        guard !publicKey.isEmpty else { return nil }
        if let profilePicture = OWSProfileManager.shared().profileAvatar(forRecipientId: publicKey) {
            return profilePicture
        } else {
            let displayName = Storage.shared.getContact(with: publicKey)?.displayName(for: .regular) ?? contactName
            return Identicon.generatePlaceholderIcon(seed: publicKey, text: displayName, size: size)
        }
    }
    
}
