// Copyright © 2026 Beldex International Limited OU. All rights reserved.
import UIKit
import BChatUIKit
import BChatMessagingKit
import PromiseKit

public enum PinFlowStep {
    case enterOldPin
    case enterNewPin
    case confirmNewPin
    case createPin
    case confirmCreatePin
    case verifyPin
}

public enum CreatePinDestination {
    case restoreSeed
    case home
}

class PinViewController: BaseVC {
    
    // MARK: - UI elements
    
    private lazy var iconView: UIImageView = {
        let result = UIImageView()
        result.image = UIImage(named: "ic_lock")
        result.translatesAutoresizingMaskIntoConstraints = false
        result.layer.masksToBounds = true
        result.contentMode = .scaleAspectFit
        return result
    }()
    
    private lazy var pinLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.titleNewColor
        result.font = Fonts.semiOpenSans(ofSize: 16)
        result.textAlignment = .center
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        return result
    }()
    
    /// "6 Digit PIN →" / "4 Digit PIN →" switch, shown only while choosing a new PIN.
    private lazy var pinLengthToggleButton: UIButton = {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.titleLabel?.font = Fonts.semiOpenSans(ofSize: 12)
        button.setTitleColor(Colors.titleNewColor, for: .normal)
        button.backgroundColor = .clear
        button.layer.borderWidth = 1
        button.layer.borderColor = Colors.borderColorNew.cgColor
        button.layer.cornerRadius = 8
        button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        button.addTarget(self, action: #selector(pinLengthToggleTapped), for: .touchUpInside)
        return button
    }()
    
    private lazy var keypadView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = Colors.mainBackGroundColor2
        stackView.layer.cornerRadius = 28
        return stackView
    }()
    
    private lazy var nextButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("NEXT", comment: ""), for: .normal)
        button.layer.cornerRadius = Values.buttonRadius
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.bothGreenColor
        button.titleLabel!.font = Fonts.regularOpenSans(ofSize: 16)
        button.setTitleColor(Colors.bothWhiteColor, for: .normal)
        button.addTarget(self, action: #selector(nextButtonTapped), for: .touchUpInside)
        return button
    }()
    
    // MARK: - Properties
    
    /// Supported PIN lengths. 4 is the default / legacy length.
    private enum PinLength: Int, CaseIterable {
        case four = 4
        case six = 6
        var other: PinLength { self == .four ? .six : .four }
    }
    
    private var pinLabels: [UILabel] = []
    private var selectedPinLength: PinLength = .four
    private var pinLength: Int { selectedPinLength.rawValue }
    
    private var pinStackView: UIStackView?
    /// Gap between `pinLabel` and the toggle. Set to 0 when the toggle is hidden.
    private var labelToToggleConstraint: NSLayoutConstraint?
    /// Gap between the toggle and the keypad.
    private var toggleToKeypadConstraint: NSLayoutConstraint?
    
    public var hidesSeedBackButton = false
    
    private var currentPin = ""
    private var firstPinEntry: String?
    public var flowStep: PinFlowStep = .verifyPin
    public var createPinDestination: CreatePinDestination = .restoreSeed
    
    // MARK: - View life cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupView()
        setupKeypad()
        configureFlow()   // builds the PIN boxes for the resolved length
    }
    
    // MARK: - Setup View
    
    private func setupView() {
        view.backgroundColor = Colors.cancelButtonBackgroundColor
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        
        view.addSubview(iconView)
        view.addSubview(pinLabel)
        view.addSubview(pinLengthToggleButton)
        view.addSubview(keypadView)
        view.addSubview(nextButton)
        
        enableNextButton(false)
        
        let labelToToggle = pinLabel.bottomAnchor.constraint(equalTo: pinLengthToggleButton.topAnchor, constant: -14)
        let toggleToKeypad = pinLengthToggleButton.bottomAnchor.constraint(equalTo: keypadView.topAnchor, constant: -20)
        labelToToggleConstraint = labelToToggle
        toggleToKeypadConstraint = toggleToKeypad
        
        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: view.topAnchor, constant: 0),
            iconView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            iconView.widthAnchor.constraint(equalTo: iconView.heightAnchor),
            iconView.heightAnchor.constraint(lessThanOrEqualToConstant: 120),
            
            pinLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            pinLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            labelToToggle,
            
            pinLengthToggleButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toggleToKeypad,
            
            keypadView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            keypadView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            keypadView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0),
            keypadView.heightAnchor.constraint(equalToConstant: view.frame.height * 0.57),
            
            nextButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 21),
            nextButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -21),
            nextButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -33),
            nextButton.heightAnchor.constraint(equalToConstant: 58),
        ])
        
        // Preferred icon size is 120, but it may shrink (down to 64) so it never overlaps the PIN boxes.
        let iconPreferredHeight = iconView.heightAnchor.constraint(equalToConstant: 120)
        iconPreferredHeight.priority = .defaultHigh   // 750, gives way to the spacing rule below
        let iconMinHeight = iconView.heightAnchor.constraint(greaterThanOrEqualToConstant: 64)
        iconMinHeight.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([iconPreferredHeight, iconMinHeight])
        // The label and the 4/6 switch must never be squashed; only the icon may shrink.
        pinLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        pinLabel.setContentHuggingPriority(.required, for: .vertical)
        pinLengthToggleButton.setContentCompressionResistancePriority(.required, for: .vertical)
        pinLengthToggleButton.setContentHuggingPriority(.required, for: .vertical)
    }
    
    // MARK: - Setup PIN Boxes
    
    /// (Re)creates the PIN boxes for the current `pinLength` and clears any typed digits.
    private func buildPinFields() {
        pinStackView?.removeFromSuperview()
        pinStackView = nil
        pinLabels.removeAll()
        currentPin = ""
        
        let isSixDigit = (selectedPinLength == .six)
        let boxWidth: CGFloat  = isSixDigit ? 40 : 56
        let boxHeight: CGFloat = isSixDigit ? 48 : 56
        let spacing: CGFloat   = isSixDigit ? 8 : 18
        
        let stackView = UIStackView()
        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = spacing
        stackView.distribution = .fill
        stackView.translatesAutoresizingMaskIntoConstraints = false
        
        for index in 0..<pinLength {
            // Separator between the two groups of three on a 6-digit PIN.
            if isSixDigit && index == 3 {
                let dash = UILabel()
                dash.text = "-"
                dash.font = Fonts.boldOpenSans(ofSize: 20)
                dash.textColor = Colors.titleNewColor
                dash.textAlignment = .center
                dash.translatesAutoresizingMaskIntoConstraints = false
                dash.widthAnchor.constraint(equalToConstant: 12).isActive = true
                stackView.addArrangedSubview(dash)
            }
            
            let label = UILabel()
            label.textAlignment = .center
            label.font = Fonts.boldOpenSans(ofSize: isSixDigit ? 22 : 26)
            label.textColor = Colors.titleNewColor
            label.backgroundColor = .clear
            label.layer.borderWidth = 1
            label.layer.borderColor = Colors.borderColorNew.cgColor
            label.layer.cornerRadius = isSixDigit ? 10 : Values.buttonRadius
            label.clipsToBounds = true
            label.translatesAutoresizingMaskIntoConstraints = false
            label.widthAnchor.constraint(equalToConstant: boxWidth).isActive = true
            label.heightAnchor.constraint(equalToConstant: boxHeight).isActive = true
            pinLabels.append(label)
            stackView.addArrangedSubview(label)
        }
        
        view.addSubview(stackView)
        pinStackView = stackView
        
        NSLayoutConstraint.activate([
            stackView.bottomAnchor.constraint(equalTo: pinLabel.topAnchor, constant: -16),
            stackView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            // Always keep a gap between the lock and the PIN boxes.
            stackView.topAnchor.constraint(greaterThanOrEqualTo: iconView.bottomAnchor, constant: 16)
        ])
        
        updatePinLengthToggleTitle()
        enableNextButton(false)
    }
    
    // MARK: - Setup Keypad
    
    private func setupKeypad() {
        let keypadStack = UIStackView()
        keypadStack.axis = .vertical
        keypadStack.spacing = 18
        
        let numbers = [
            ["1","2","3"],
            ["4","5","6"],
            ["7","8","9"],
            ["","0","⌫"]
        ]
        
        for row in numbers {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = 18
            rowStack.distribution = .fillEqually
            
            for value in row {
                let button = UIButton(type: .system)
                button.setTitle(value, for: .normal)
                button.titleLabel?.font = Fonts.regularOpenSans(ofSize: 26)
                button.backgroundColor = Colors.cellGroundColor2
                button.setTitleColor(Colors.titleColor3, for: .normal)
                button.layer.cornerRadius = Values.buttonRadius
                button.heightAnchor.constraint(equalToConstant: 60).isActive = true
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
                
                if value.isEmpty {
                    button.isEnabled = false
                    button.backgroundColor = .clear
                }
                
                rowStack.addArrangedSubview(button)
            }
            
            keypadStack.addArrangedSubview(rowStack)
        }
        
        keypadView.addSubview(keypadStack)
        keypadStack.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            keypadStack.topAnchor.constraint(equalTo: keypadView.topAnchor, constant: 40),
            keypadStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 50),
            keypadStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -50)
        ])
    }
    
    // MARK: - Configure pin flow
    
    private func configureFlow() {
        switch flowStep {
        case .createPin:
            flowStep = .createPin
            title = NSLocalizedString("CREATE_PASSWORD", comment: "")
            pinLabel.text = NSLocalizedString("ENTER_PIN", comment: "")
            selectedPinLength = .four
            setPinLengthToggleVisible(true)
            
        case .enterNewPin:
            flowStep = .enterOldPin
            title = NSLocalizedString("CHANGE_PASSWORD", comment: "")
            pinLabel.text = NSLocalizedString("ENTER_OLD_PIN", comment: "")
            selectedPinLength = storedPinLength()
            setPinLengthToggleVisible(false)
            
        case .verifyPin:
            flowStep = .verifyPin
            title = NSLocalizedString("VERIFY_PIN", comment: "")
            selectedPinLength = storedPinLength()
            pinLabel.text = String(format: NSLocalizedString("ENTER_N_DIGIT_PIN", comment: ""), Int32(pinLength))
            setPinLengthToggleVisible(false)
            
        case .enterOldPin, .confirmNewPin, .confirmCreatePin:
            break
        }
        buildPinFields()
    }
    
    /// Length of the PIN already saved on this device (4 for legacy / unset).
    private func storedPinLength() -> PinLength {
        let stored = SaveUserDefaultsData.BChatPassword
        return PinLength(rawValue: stored.count) ?? .four
    }
    
    private func setPinLengthToggleVisible(_ isVisible: Bool) {
        pinLengthToggleButton.isHidden = !isVisible
        // A hidden view still takes part in layout, so collapse the surrounding gaps as well.
        labelToToggleConstraint?.constant = isVisible ? -14 : 0
        toggleToKeypadConstraint?.constant = isVisible ? -20 : -26
    }
    
    private func updatePinLengthToggleTitle() {
        pinLengthToggleButton.setTitle(String(format: NSLocalizedString("PIN_LENGTH_TOGGLE_FORMAT", comment: ""), Int32(selectedPinLength.other.rawValue)), for: .normal)
    }
    
    /// Returns the user to the "enter a new PIN" step with the length toggle available again.
    private func restartNewPinEntry(step: PinFlowStep, labelText: String) {
        flowStep = step
        firstPinEntry = nil
        pinLabel.text = labelText
        setPinLengthToggleVisible(true)
        buildPinFields()
    }
    
    // MARK: - Actions
    
    @objc private func pinLengthToggleTapped() {
        selectedPinLength = selectedPinLength.other
        firstPinEntry = nil
        buildPinFields()
    }
    
    // Keypad action
    @objc private func keyTapped(_ sender: UIButton) {
        guard let value = sender.title(for: .normal) else { return }
        
        if value == "⌫" {
            deleteDigit()
        } else {
            addDigit(value)
        }
    }
    
    // Next button action
    @objc private func nextButtonTapped() {
        guard currentPin.count == pinLength else { return }
        handlePinCompletion()
    }
    
    // MARK: - Private methods
    
    // Add digit to PIN
    private func addDigit(_ digit: String) {
        guard currentPin.count < pinLength, currentPin.count < pinLabels.count else { return }
        
        currentPin.append(digit)
        
        let index = currentPin.count - 1
        pinLabels[index].text = "*"
        pinLabels[index].layer.borderColor = Colors.bothGreenColor.cgColor
        
        if currentPin.count == pinLength {
            enableNextButton(true)
        }
    }
    
    // Delete last digit from PIN
    private func deleteDigit() {
        guard !currentPin.isEmpty else { return }
        
        let index = currentPin.count - 1
        if index < pinLabels.count {
            pinLabels[index].text = ""
            pinLabels[index].layer.borderColor = Colors.borderColorNew.cgColor
        }
        currentPin.removeLast()
        enableNextButton(false)
    }
    
    // Handle pin completion
    private func handlePinCompletion() {
        switch flowStep {
        case .verifyPin:
            validateExistingPin()
            
        case .enterOldPin:
            validateOldPin()
            
        case .enterNewPin:
            firstPinEntry = currentPin
            flowStep = .confirmNewPin
            pinLabel.text = NSLocalizedString("RE_ENTER_PIN", comment: "")
            setPinLengthToggleVisible(false)   // length is locked once the first entry is captured
            resetPinUI()
            
        case .confirmNewPin:
            validateNewPinConfirmation()
            
        case .createPin:
            firstPinEntry = currentPin
            flowStep = .confirmCreatePin
            pinLabel.text = NSLocalizedString("RE_ENTER_PIN", comment: "")
            setPinLengthToggleVisible(false)
            resetPinUI()
            
        case .confirmCreatePin:
            validateCreatePinConfirmation()
        }
    }
    
    // Reset pin UI (keeps the current length)
    private func resetPinUI() {
        currentPin = ""
        pinLabels.forEach {
            $0.text = ""
            $0.layer.borderColor = Colors.borderColorNew.cgColor
        }
        enableNextButton(false)
    }
    
    // Validate existing pin
    private func validateExistingPin() {
        if currentPin == SaveUserDefaultsData.BChatPassword {
            gotoSeedView()
        } else {
            showErrorMessage(NSLocalizedString(Alert.Alert_BChat_Enter_Pin_Message2, comment: ""))
            resetPinUI()
        }
    }
    
    // Validate old pin
    private func validateOldPin() {
        if currentPin == SaveUserDefaultsData.BChatPassword {
            selectedPinLength = .four   // new PIN starts at 4; the user may switch to 6
            restartNewPinEntry(step: .enterNewPin, labelText: NSLocalizedString("ENTER_NEW_PIN", comment: ""))
        } else {
            showErrorMessage(NSLocalizedString(Alert.Alert_BChat_Enter_Pin_Message2, comment: ""))
            resetPinUI()
        }
    }
    
    // Validate new pin confirmation
    private func validateNewPinConfirmation() {
        guard let firstPin = firstPinEntry else { return }
        
        if currentPin == SaveUserDefaultsData.BChatPassword {
            showErrorMessage(NSLocalizedString("NEW_PASSWORD_NOT_SAME", comment: ""))
            restartNewPinEntry(step: .enterNewPin, labelText: NSLocalizedString("ENTER_NEW_PIN", comment: ""))
            return
        }
        
        if currentPin == firstPin {
            SaveUserDefaultsData.BChatPassword = currentPin
            showConfirmationModal(NSLocalizedString("PASSWORD_CHANGED_SUCCESSFULLY", comment: ""))
        } else {
            showErrorMessage(NSLocalizedString("PASSWORD_DOES_NOT_MATCH", comment: ""))
            restartNewPinEntry(step: .enterNewPin, labelText: NSLocalizedString("ENTER_NEW_PIN", comment: ""))
        }
    }
    
    // Validate create pin confirmation
    private func validateCreatePinConfirmation() {
        guard let firstPin = firstPinEntry else { return }
        
        if currentPin == firstPin {
            SaveUserDefaultsData.BChatPassword = currentPin
            showConfirmationModal(NSLocalizedString("PIN_SETUP_SUCCESS", comment: ""))
            
            switch createPinDestination {
            case .restoreSeed:
                gotoRestoreSeedView()
            case .home:
                gotoHome()
            }
        } else {
            showErrorMessage(NSLocalizedString("PASSWORD_DOES_NOT_MATCH", comment: ""))
            restartNewPinEntry(step: .createPin, labelText: NSLocalizedString("ENTER_PIN", comment: ""))
        }
    }
    
    // Enable/disable next button
    private func enableNextButton(_ isEnabled: Bool) {
        nextButton.isEnabled = isEnabled
        nextButton.backgroundColor = isEnabled ? Colors.bothGreenColor : Colors.cellGroundColor2
        nextButton.setTitleColor(isEnabled ? Colors.bothWhiteColor : Colors.buttonDisableColor, for: .normal)
    }
    
    // Go to home view
    private func gotoHome() {
        UserDefaults.standard[.isUsingFullAPNs] = true
        TSAccountManager.sharedInstance().didRegister()
        let homeVC = HomeVC()
        navigationController?.setViewControllers([ homeVC ], animated: true)
        let syncTokensJob = SyncPushTokensJob(accountManager: AppEnvironment.shared.accountManager, preferences: Environment.shared.preferences)
        syncTokensJob.uploadOnlyIfStale = false
        let _: Promise<Void> = syncTokensJob.run()
    }
    
    // Go to recovery seed view
    private func gotoSeedView() {
        let vc = RecoverySeedViewController()
        self.navigationController?.pushViewController(vc, animated: true)
    }
    
    // Go to restore seed view
    private func gotoRestoreSeedView() {
        let vc = NewRestoreSeedVC()
        vc.hidesBackNavigation = true
        self.navigationController?.pushViewController(vc, animated: true)
    }
    
    // Show error msg
    private func showErrorMessage(_ message: String) {
        _ = CustomAlertController.alert(title: NSLocalizedString(Alert.Alert_BChat_title, comment: ""), message: String(format: message) , acceptMessage:NSLocalizedString(Alert.Alert_BChat_Ok, comment: "") , acceptBlock: { })
    }
    
    // Show confirmation modal
    private func showConfirmationModal(_ title: String) {
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: .pwdUpdateSuccess,
                title: title,
                body: .text(""),
                showCondition: .disabled,
                confirmEnabled: false,
                cancelTitle: NSLocalizedString("OK", comment: ""),
                cancelEnabled: true,
                onConfirm: { _ in
                }, dismissHandler: {
                    if self.flowStep == .confirmNewPin {
                        self.navigationController?.popViewController(animated: true)
                    }
                }
            )
        )
        present(confirmationModal, animated: true, completion: nil)
    }
}

