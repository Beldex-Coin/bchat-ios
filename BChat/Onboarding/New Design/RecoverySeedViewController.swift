// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit

class RecoverySeedViewController: BaseVC {
    
    private var blurView: UIVisualEffectView?
    
    lazy var iconImageView: UIImageView = {
        let result = UIImageView()
        result.image = UIImage(named: "ic_recovery_seed")
        result.set(.width, to: 148)
        result.set(.height, to: 120)
        result.layer.masksToBounds = true
        result.contentMode = .scaleAspectFit
        return result
    }()
    
    private lazy var infoLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.yellowColor
        result.font = Fonts.semiOpenSans(ofSize: 18)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.text = NSLocalizedString("COPY_RECOVERY_SEED_DESCRIPTION", comment: "")
        result.lineBreakMode = .byWordWrapping
        result.numberOfLines = 0
        result.textAlignment = .center
        return result
    }()
    
    private lazy var seedView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = Colors.seedBackgroundColor
        stackView.layer.cornerRadius = Values.buttonRadius
         stackView.layer.borderWidth = 1
        stackView.layer.borderColor = Colors.noBorderColor2.cgColor
        return stackView
    }()
    
    private lazy var seedLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.bothGreenColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.text = ""
        result.adjustsFontSizeToFitWidth = true
        result.lineBreakMode = .byWordWrapping
        result.numberOfLines = 0
        result.textAlignment = .center
        return result
    }()
    
    private lazy var copyButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("COPY", comment: ""), for: .normal)
        let image = UIImage(named: "ic_copy_recovery")?.scaled(to: CGSize(width: 18.0, height: 18.0))
        button.setImage(image, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 4, left: 12, bottom: 0, right: 0).mirrorForInAppLanguage
        button.semanticContentAttribute = AppLanguage.manager.current.isRTL ? .forceLeftToRight : .forceRightToLeft
        button.layer.cornerRadius = Values.buttonRadius
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.bothGreenColor
        button.titleLabel!.font = Fonts.regularOpenSans(ofSize: 16)
        button.setTitleColor(Colors.bothWhiteColor, for: .normal)
        button.addTarget(self, action: #selector(copyButtonTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var copyImageView: UIImageView = {
        let result = UIImageView()
        result.image = UIImage(named: "ic_copy")
        result.set(.width, to: 18)
        result.set(.height, to: 18)
        result.layer.masksToBounds = true
        result.contentMode = .scaleAspectFit
        return result
    }()
    
    private let mnemonic: String = {
        let identityManager = OWSIdentityManager.shared()
        let databaseConnection = identityManager.value(forKey: "dbConnection") as! YapDatabaseConnection
        var hexEncodedSeed: String! = databaseConnection.object(forKey: "BeldexSeed", inCollection: OWSPrimaryStorageIdentityKeyStoreCollection) as! String?
        if hexEncodedSeed == nil {
            hexEncodedSeed = identityManager.identityKeyPair()!.hexEncodedPrivateKey // Legacy account
        }
        return Mnemonic.encode(hexEncodedString: hexEncodedSeed)
    }()
    

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = Colors.mainBackGroundColor2
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        self.title = NSLocalizedString("RECOVERY_SEED", comment: "")
        setUpTopCornerRadius()
        let image = UIImage(named: "NavBarBack")?.withRenderingMode(.alwaysTemplate)
        let leftBarItem = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(backToHomeScreen))
        navigationItem.leftBarButtonItem = leftBarItem
        leftBarItem.imageInsets = UIEdgeInsets(top: -1, leading: -6, bottom: 0, trailing: 0)
        
        view.addSubViews(iconImageView, infoLabel, seedView)
        seedView.addSubview(seedLabel)
        view.addSubview(copyButton)
        self.seedLabel.text = mnemonic
        
        NSLayoutConstraint.activate([
            iconImageView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            iconImageView.topAnchor.constraint(equalTo: view.topAnchor, constant: 60),
            infoLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            infoLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            infoLabel.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 33),
            seedView.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 19),
            seedView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            seedView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            seedLabel.topAnchor.constraint(equalTo: seedView.topAnchor, constant: 16),
            seedLabel.leadingAnchor.constraint(equalTo: seedView.leadingAnchor, constant: 26),
            seedLabel.trailingAnchor.constraint(equalTo: seedView.trailingAnchor, constant: -25),
            seedLabel.bottomAnchor.constraint(equalTo: seedView.bottomAnchor, constant: -26),
            copyButton.topAnchor.constraint(equalTo: seedView.bottomAnchor, constant: 14),
            copyButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            copyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            copyButton.heightAnchor.constraint(equalToConstant: 58)
            ])
        
        // Observe screen capture (Live recording)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenCapturedChanged),
            name: UIScreen.capturedDidChangeNotification,
            object: nil
        )
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        navigationController?.interactivePopGestureRecognizer?.isEnabled = false
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        let views = [iconImageView, infoLabel, seedView, copyButton]
        views.forEach { view in
            view.screenShotPrevention()
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
       super.viewWillDisappear(animated)
        
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        NotificationCenter.default.removeObserver(self, name: UIScreen.capturedDidChangeNotification, object: nil)
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc   
    func screenCapturedChanged() {
        if UIScreen.main.isCaptured {
            addBlur()
        } else {
            removeBlur()
        }
    }
    
    @objc private func copyButtonTapped(_ sender: UIButton) {
        UIPasteboard.general.string = mnemonic
        copyButton.isUserInteractionEnabled = false
        UIView.transition(with: copyButton, duration: 0.25, options: .transitionCrossDissolve, animations: {
            self.copyButton.setTitle(NSLocalizedString("COPIED_TO_CLIPBOARD", comment: ""), for: UIControl.State.normal)
        }, completion: nil)
        Timer.scheduledTimer(timeInterval: 4, target: self, selector: #selector(enableCopyButton), userInfo: nil, repeats: false)
    }

    @objc private func enableCopyButton() {
        copyButton.isUserInteractionEnabled = true
        UIView.transition(with: copyButton, duration: 0.25, options: .transitionCrossDissolve, animations: {
            self.copyButton.setTitle(NSLocalizedString("COPY", comment: ""), for: UIControl.State.normal)
        }, completion: nil)
    }
    
    private func addBlur() {
        guard blurView == nil else { return }
        let blurEffect = UIBlurEffect(style: .light)
        blurView = UIVisualEffectView(effect: blurEffect)
        blurView?.frame = view.bounds
        blurView?.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(blurView!)
    }
    
    private func removeBlur() {
        blurView?.removeFromSuperview()
        blurView = nil
    }
}
