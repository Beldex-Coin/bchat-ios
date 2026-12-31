
var isEmojiSheetPresented = false

class BaseVC : UIViewController {
    private var hasGradient = false
    private var keyboardObserverTokens: [NSObjectProtocol] = []

    override var preferredStatusBarStyle: UIStatusBarStyle { return isLightMode ? .default : .lightContent }

    lazy var navBarTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.text
        result.font = Fonts.boldOpenSans(ofSize: Values.veryLargeFontSize)
        result.alpha = 1
        result.textAlignment = .center
        return result
    }()

    lazy var crossfadeLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.text
        result.font = Fonts.boldOpenSans(ofSize: Values.veryLargeFontSize)
        result.alpha = 0
        result.textAlignment = .center
        return result
    }()

    override func viewDidLoad() {
        setNeedsStatusBarAppearanceUpdate()
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppModeChangedNotification(_:)),
            name: .appModeChanged,
            object: nil)
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive(_:)),
            name: .OWSApplicationDidBecomeActive,
            object: nil)
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterBackground(_:)),
            name: .OWSApplicationWillEnterForeground,
            object: nil)
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(backToHomeScreen),
            name: .joinedOpenGroup,
            object: nil)
        
        let tapGesture: UITapGestureRecognizer =  UITapGestureRecognizer(
            target: self,
            action: #selector(resignKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
    }
    
    @objc func resignKeyboard() {
        if isEmojiSheetPresented == false {
            view.endEditing(true)
        }
    }
    
    internal func ensureWindowBackground() {
        let appMode = AppModeManager.shared.currentAppMode
        UIApplication.shared.delegate?.window??.backgroundColor = appMode == .light ? .white : .black
    }

    internal func setUpGradientBackground() {
        hasGradient = true
        view.backgroundColor = .clear
        let gradient = Gradients.defaultBackground
        view.setGradient(gradient)
    }

    internal func setUpNavBarStyle() {
        let isAppThemeLight = CurrentAppContext().appUserDefaults().bool(forKey: appThemeIsLight)
        if #available(iOS 13.0, *) {
            overrideUserInterfaceStyle = isAppThemeLight ? .light : .dark
        } else {
            // Fallback on earlier versions
        }
        
        guard let navigationBar = navigationController?.navigationBar else { return }
        
        if #available(iOS 15.0, *) {
            let appearance = UINavigationBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = Colors.cancelButtonBackgroundColor
            appearance.shadowColor = .clear
            navigationBar.tintColor = Colors.text
            navigationBar.standardAppearance = appearance;
            navigationBar.scrollEdgeAppearance = navigationBar.standardAppearance
            (navigationBar as? OWSNavigationBar)?.respectsTheme = true
        } else {
            navigationBar.setBackgroundImage(UIImage(), for: UIBarMetrics.default)
            navigationBar.shadowImage = UIImage()
            navigationBar.isTranslucent = false
            navigationBar.barTintColor = Colors.navigationBarBackground
        }
        
        // Back button (to appear on pushed screen)
        let backButton = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        backButton.tintColor = Colors.text
        navigationItem.backBarButtonItem = backButton
    }

    internal func setNavBarTitle(_ title: String, customFontSize: CGFloat? = nil) {
        let container = UIView()
        navBarTitleLabel.text = title
        crossfadeLabel.text = title
        if let customFontSize = customFontSize {
            navBarTitleLabel.font = Fonts.boldOpenSans(ofSize: customFontSize)
            crossfadeLabel.font = Fonts.boldOpenSans(ofSize: customFontSize)
        }
        container.addSubview(navBarTitleLabel)
        navBarTitleLabel.pin(to: container)
        container.addSubview(crossfadeLabel)
        crossfadeLabel.pin(to: container)
        navigationItem.titleView = container
    }

    // MARK: - Keyboard Avoidance
    struct KeyboardAnimation {
        let duration: TimeInterval
        let options: UIView.AnimationOptions
    }

    internal func startKeyboardAvoidingForCenteredView(_ containerView: UIView, centerYConstraint: NSLayoutConstraint, minimumBottomPadding: CGFloat = 12) {
        startKeyboardAvoiding(onChange: { [weak self, weak containerView] height, animation in
            guard let self = self, let containerView = containerView else { return }
            self.view.layoutIfNeeded()
            let keyboardTop = self.view.bounds.maxY - height
            let overlap = containerView.frame.maxY + minimumBottomPadding - keyboardTop
            let shift = max(0, overlap)
            centerYConstraint.constant = -shift
            self.animateKeyboard(animation) {
                self.view.layoutIfNeeded()
            }
        }, onHide: { [weak self] animation in
            guard let self = self else { return }
            centerYConstraint.constant = 0
            self.animateKeyboard(animation) {
                self.view.layoutIfNeeded()
            }
        })
    }

    internal func startKeyboardAvoidingForBottomConstraint(_ bottomConstraint: NSLayoutConstraint, additionalPadding: CGFloat = 12) {
        startKeyboardAvoiding(onChange: { [weak self] height, animation in
            guard let self = self else { return }
            let safeBottom = self.view.safeAreaInsets.bottom
            let overlap = max(0, height - safeBottom)
            let shift = overlap > 0 ? overlap + additionalPadding : 0
            bottomConstraint.constant = -shift
            self.animateKeyboard(animation) {
                self.view.layoutIfNeeded()
            }
        }, onHide: { [weak self] animation in
            guard let self = self else { return }
            bottomConstraint.constant = 0
            self.animateKeyboard(animation) {
                self.view.layoutIfNeeded()
            }
        })
    }

    internal func stopKeyboardAvoiding() {
        if keyboardObserverTokens.isEmpty { return }
        let notificationCenter = NotificationCenter.default
        keyboardObserverTokens.forEach { notificationCenter.removeObserver($0) }
        keyboardObserverTokens.removeAll()
    }

    internal func animateKeyboard(_ animation: KeyboardAnimation, animations: @escaping () -> Void) {
        UIView.animate(withDuration: animation.duration, delay: 0, options: animation.options, animations: animations)
    }

    private func startKeyboardAvoiding(onChange: @escaping (CGFloat, KeyboardAnimation) -> Void, onHide: @escaping (KeyboardAnimation) -> Void) {
        stopKeyboardAvoiding()
        let notificationCenter = NotificationCenter.default
        let changeToken = notificationCenter.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            let animation = self.keyboardAnimation(from: notification)
            let height = self.keyboardHeight(from: notification)
            onChange(height, animation)
        }
        let hideToken = notificationCenter.addObserver(
            forName: UIResponder.keyboardWillHideNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            let animation = self.keyboardAnimation(from: notification)
            onHide(animation)
        }
        keyboardObserverTokens = [changeToken, hideToken]
    }

    private func keyboardAnimation(from notification: Notification) -> KeyboardAnimation {
        let userInfo = notification.userInfo ?? [:]
        let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25
        let curveValue = userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int ?? 7
        let options = UIView.AnimationOptions(rawValue: UInt(curveValue << 16))
        return KeyboardAnimation(duration: duration, options: options)
    }

    private func keyboardHeight(from notification: Notification) -> CGFloat {
        let userInfo = notification.userInfo ?? [:]
        let keyboardFrame = (userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
        let keyboardFrameInView = view.convert(keyboardFrame, from: nil)
        if keyboardFrameInView.intersects(view.bounds) {
            return max(0, view.bounds.maxY - keyboardFrameInView.minY)
        }
        return 0
    }
    
    internal func setUpNavBarSessionHeading() {
        // "Chats" title as translated text (it was an English-only image).
        // Long translations shrink to fit instead of being cut.
        let headingLabel = UILabel()
        headingLabel.text = NSLocalizedString("CHATS", comment: "")
        headingLabel.font = Fonts.boldOpenSans(ofSize: 24)
        headingLabel.textColor = Colors.text
        headingLabel.numberOfLines = 1
        headingLabel.adjustsFontSizeToFitWidth = true
        headingLabel.minimumScaleFactor = 0.5
        headingLabel.setContentHuggingPriority(.required, for: .horizontal)
        headingLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        headingLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 160).isActive = true
        if let statusView = view.viewWithTag(333222) {
            statusView.removeFromSuperview()
        }
        // Path status indicator
        let pathStatusView = PathStatusView()
        pathStatusView.tag = 333222
        pathStatusView.accessibilityLabel = "Current onion routing path indicator"
        pathStatusView.set(.width, to: 6)
        pathStatusView.set(.height, to: 6)
        pathStatusView.layer.cornerRadius = 3
        // Flexible spacer: takes whatever room the title doesn't use
        let spacer = UIView()
        spacer.set(.height, to: Values.mediumFontSize)
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        
        let spacer2 = UIView()
        spacer2.set(.width, to: 3)
        spacer2.set(.height, to: Values.mediumFontSize)
        
        let stack = UIStackView(arrangedSubviews: [headingLabel, spacer2, pathStatusView, spacer])
        stack.axis = .horizontal
        stack.alignment = .center
        // Same total width as before (old image 55 + 3 + dot 6 + old spacer), so the bar buttons stay where they were
        stack.set(.width, to: UIScreen.main.bounds.width - 261 + 20 + 55 + 3 + 6)
        navigationItem.titleView = stack
    }
    
    internal func setUpTopCornerRadius() {
        view.layer.cornerRadius = 22
        view.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMinXMinYCorner]
    }

    internal func setUpNavBarSessionIcon() {
        let logoImageView = UIImageView()
        logoImageView.image = #imageLiteral(resourceName: "192x192")
        logoImageView.contentMode = .scaleAspectFit
        logoImageView.set(.width, to: 32)
        logoImageView.set(.height, to: 32)
        navigationItem.titleView = logoImageView
    }

    deinit {
        stopKeyboardAvoiding()
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc
    func appDidBecomeActive(_ notification: Notification) {
        // To be implemented by child class
    }
    
    @objc
    func appWillEnterBackground(_ notification: Notification) {
        // To be implemented by child class
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        
        if #available(iOS 13.0, *) {
            SNLog("Current trait collection: \(UITraitCollection.current), previous trait collection: \(previousTraitCollection)")
        }
    }

    @objc internal func handleAppModeChangedNotification(_ notification: Notification) {
        if hasGradient {
            setUpGradientBackground() // Re-do the gradient
        }
        ensureWindowBackground()
    }
    
    // Back To BChat Home screen
    @objc func backToHomeScreen() {
        if let viewController = navigationController?.viewControllers.first(where: {$0 is HomeVC}) {
              navigationController?.popToViewController(viewController, animated: true)
        }
    }
    
    func showBlockedNUnblockedPopup(_ isBlocked: Bool) {
        let title = isBlocked ? NSLocalizedString("UNBLOCK_CONTACT", comment: "") : NSLocalizedString("BLOCK_CONTACT", comment: "")
        let message = isBlocked ? NSLocalizedString("UNBLOCK_CONTACT_CONFIRMATION", comment: "") : NSLocalizedString("BLOCK_CONTACT_CONFIRMATION", comment: "")
        let buttonTitle = isBlocked ? NSLocalizedString("UNBLOCK", comment: "") : NSLocalizedString("BLOCK", comment: "")
        let modalType: ConfirmationModalType = isBlocked ? .unblockContact : .blockContact
        // show confirmation modal
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: modalType,
                title: title,
                body: .text(message),
                showCondition: .disabled,
                confirmTitle: buttonTitle,
                onConfirm: { _ in
                    if isBlocked {
                        NotificationCenter.default.post(name: .unblockContactNotification, object: nil)
                    } else {
                        NotificationCenter.default.post(name: .blockContactNotification, object: nil)
                    }
                }, dismissHandler: {
                    debugPrint("block/unblock popup closed")
                }
            )
        )
        present(confirmationModal, animated: true, completion: nil)
    }
}


extension BaseVC {
    
    func showCallScreen() {
        if SSKPreferences.areCallsEnabled {
            requestMicrophonePermissionIfNeeded { }
            guard let call = AppEnvironment.shared.callManager.currentCall else { return }
            guard MiniCallView.current == nil else { return }
            if let callVC = CurrentAppContext().frontmostViewController() as? CallVC, callVC.bChatCall == call { return }
            guard let presentingVC = CurrentAppContext().frontmostViewController() else { preconditionFailure() } // FIXME: Handle more gracefully
            let callVC = CallVC(for: call)
            if let conversationVC = presentingVC as? ConversationVC, let contactThread = conversationVC.thread as? TSContactThread, contactThread.contactBChatID() == call.bchatID {
                callVC.conversationVC = conversationVC
                if let viewController = callVC.conversationVC {
                    hideInputAccessoryView(viewController.inputAccessoryView)
                }
            }
            presentingVC.present(callVC, animated: true) {
                callVC.setupStateChangeCallbacks()
            }
        } else {
            showCallPermissionModal {
                Logger.debug("On Confirmed")
            } onAfterClosed: {
                Logger.debug("On After Closed")
            } onModalPresented: {
                Logger.debug("On Modal Presented")
            }
        }
    }
    
    func showCallPermissionModal(
        onConfirmed: (() -> Void)? = nil,
        onAfterClosed: (() -> Void)? = nil,
        onModalPresented: (() -> Void)? = nil) {
        
        let title = NSLocalizedString("modal_call_permission_request_title", comment: "")
        let description = callPermisionDescription()
        // show confirmation modal
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: .callPermission,
                title: title,
                body: .attributedText(description),
                showCondition: .disabled,
                confirmTitle: NSLocalizedString("SETTINGS", comment: ""),
                onConfirm: { _ in
                    onConfirmed?()
                }, dismissHandler: {
                    onAfterClosed?()
                }
            )
        )
        present(confirmationModal, animated: true, completion:  {
            onModalPresented?()
        })
    }
    
    func hideInputAccessoryView(_ view: UIView?) {
        guard let aView = view else { return }
        aView.isHidden = true
        aView.alpha = 0
    }
    
    func callPermisionDescription() -> NSAttributedString {
        let string = NSLocalizedString("ENABLE_VOICE_VIDEO_CALLS", comment: "")
        let attributedString = NSMutableAttributedString(string: string)
        // Apply bold font to the call permission label
        let boldFontAttribute: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: Fonts.boldOpenSans(ofSize: 14)]
        attributedString.addAttributes(boldFontAttribute, range: (string as NSString).range(of: NSLocalizedString("VOICE_VIDEO_CALLS", comment: "")))
        // Apply bold font to "Privacy Settings"
        attributedString.addAttributes(boldFontAttribute, range: (string as NSString).range(of: "Privacy Settings"))
        // The attributed string
        return attributedString
    }
}

extension BaseVC {
    // Get Profile Picture
    func getProfilePicture(of size: CGFloat, for publicKey: String) -> UIImage? {
        guard !publicKey.isEmpty else { return nil }
        if let profilePicture = OWSProfileManager.shared().profileAvatar(forRecipientId: publicKey) {
            return profilePicture
        } else {
            // TODO: Pass in context?
            let displayName = Storage.shared.getContact(with: publicKey)?.displayName(for: .regular) ?? publicKey
            return Identicon.generatePlaceholderIcon(seed: publicKey, text: displayName, size: size)
        }
    }
}
