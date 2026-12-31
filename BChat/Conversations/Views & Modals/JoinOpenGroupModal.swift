
final class JoinOpenGroupModal : Modal {
    private let name: String
    private let url: String
    
    var onDismiss: (() -> Void)?
    
    // MARK: Lifecycle
    init(name: String, url: String) {
        self.name = name
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }
    
    override init(nibName: String?, bundle: Bundle?) {
        preconditionFailure("Use init(name:url:) instead.")
    }
    
    required init?(coder: NSCoder) {
        preconditionFailure("Use init(name:url:) instead.")
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        onDismiss?()
    }
    
    override func populateContentView() {
        // Title
        let titleLabel = UILabel()
        titleLabel.textColor = Colors.text
        titleLabel.font = Fonts.boldOpenSans(ofSize: Values.mediumFontSize)
        titleLabel.text = String(format: NSLocalizedString("JOIN_GROUP_TITLE_FORMAT", comment: ""), name)
        titleLabel.textAlignment = .center
        // Message
        let messageLabel = UILabel()
        messageLabel.textColor = Colors.text
        messageLabel.font = Fonts.regularOpenSans(ofSize: Values.smallFontSize)
        let message = String(format: NSLocalizedString("JOIN_GROUP_CONFIRM_FORMAT", comment: ""), name);
        let attributedMessage = NSMutableAttributedString(string: message)
        attributedMessage.addAttributes([ .font : Fonts.boldOpenSans(ofSize: Values.smallFontSize) ], range: (message as NSString).range(of: name))
        messageLabel.attributedText = attributedMessage
        messageLabel.numberOfLines = 0
        messageLabel.lineBreakMode = .byWordWrapping
        messageLabel.textAlignment = .center
        // Join button
        let joinButton = UIButton()
        joinButton.set(.height, to: Values.mediumButtonHeight)
        joinButton.layer.cornerRadius = 17//Modal.buttonCornerRadius
        if isDarkMode {
            joinButton.backgroundColor = Colors.bchatJoinOpenGpBackgroundGreen
            joinButton.setTitleColor(UIColor.white, for: UIControl.State.normal)
        }else {
            joinButton.backgroundColor = Colors.bchatJoinOpenGpBackgroundGreen
            joinButton.setTitleColor(UIColor.white, for: UIControl.State.normal)
        }
        
        joinButton.titleLabel!.font = Fonts.regularOpenSans(ofSize: Values.smallFontSize)
        joinButton.setTitle(NSLocalizedString("JOIN_GROUP_BUTTON", comment: ""), for: UIControl.State.normal)
        joinButton.addTarget(self, action: #selector(joinOpenGroup), for: .touchUpInside)
        // Button stack view
        cancelButton.layer.cornerRadius = 17
        let buttonStackView = UIStackView(arrangedSubviews: [ cancelButton, joinButton ])
        buttonStackView.axis = .horizontal
        buttonStackView.spacing = Values.mediumSpacing
        buttonStackView.distribution = .fillEqually
        // Content stack view
        let contentStackView = UIStackView(arrangedSubviews: [ titleLabel, messageLabel ])
        contentStackView.axis = .vertical
        contentStackView.spacing = Values.largeSpacing
        // Main stack view
        let spacing = Values.largeSpacing - Values.smallFontSize / 2
        let mainStackView = UIStackView(arrangedSubviews: [ contentStackView, buttonStackView ])
        mainStackView.axis = .vertical
        mainStackView.spacing = spacing
        contentView.addSubview(mainStackView)
        mainStackView.pin(.leading, to: .leading, of: contentView, withInset: Values.largeSpacing)
        mainStackView.pin(.top, to: .top, of: contentView, withInset: Values.largeSpacing)
        contentView.pin(.trailing, to: .trailing, of: mainStackView, withInset: Values.largeSpacing)
        contentView.pin(.bottom, to: .bottom, of: mainStackView, withInset: spacing)
    }
    
    // MARK: Interaction
    @objc private func joinOpenGroup() {
        guard let (room, server, publicKey) = OpenGroupManagerV2.parseV2OpenGroup(from: url) else {
            let alert = UIAlertController(title: NSLocalizedString("COULDN_NOT_JOIN", comment: ""), message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
            return presentingViewController!.presentAlert(alert)
        }
        presentingViewController!.dismiss(animated: true, completion: nil)
        Storage.shared.write { [presentingViewController = self.presentingViewController!] transaction in
            OpenGroupManagerV2.shared.add(room: room, server: server, publicKey: publicKey, using: transaction)
            .done(on: DispatchQueue.main) { _ in
                MessageSender.syncConfiguration(forceSyncNow: true).retainUntilComplete() // FIXME: It's probably cleaner to do this inside addOpenGroup(...)
                NotificationCenter.default.post(name: .joinedOpenGroup, object: nil)
            }
            .catch(on: DispatchQueue.main) { error in
                let alert = UIAlertController(title: NSLocalizedString("COULDN_NOT_JOIN", comment: ""), message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
                presentingViewController.presentAlert(alert)
            }
        }
    }
}
