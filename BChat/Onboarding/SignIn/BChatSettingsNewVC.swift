// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit
import BChatUIKit
import SignalUtilitiesKit
import AVFAudio
import BChatMessagingKit
import BChatSnodeKit

typealias HopsSelectionVCNew = HopsSelectionViewController

class BChatSettingsNewVC: BaseVC, UITableViewDataSource, UITableViewDelegate {

    @objc private lazy var tableView: UITableView = {
        let result = UITableView()
        result.dataSource = self
        result.delegate = self
        result.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        result.separatorStyle = .none
        result.backgroundColor = .clear
        result.translatesAutoresizingMaskIntoConstraints = false
        result.rowHeight = UITableView.automaticDimension
        return result
    }()
    
    let sectionNames = [NSLocalizedString("APP_ACCESS", comment: ""), NSLocalizedString("COMMUNICATION", comment: "")]
    
    var appAccessTitleArray = [NSLocalizedString("SETTINGS_SCREEN_LOCK_TITLE", comment: ""), NSLocalizedString("SETTINGS_DISABLE_PREVIEW_APP_SWITCHER", comment: "")]
    var appAccessDescArray = [NSLocalizedString("SETTINGS_SCREEN_LOCK_DESCRIPTION", comment: ""), NSLocalizedString("SETTINGS_DISABLE_PREVIEW_APP_SWITCHER_DESCRIPTION", comment: "")]
    
    var communicationTitleArray = [
        NSLocalizedString("READ_RECEIPTS", comment: ""),
        NSLocalizedString("TYPING_INDICATORS", comment: ""),
        NSLocalizedString("SEND_LINK_PREVIEWS", comment: ""),
        NSLocalizedString("VOICE_VIDEO_CALLS", comment: ""),
        NSLocalizedString("ONION_ROUTING", comment: ""),
        NSLocalizedString("KEEP_CHATS_ARCHIVED", comment: ""),
        NSLocalizedString("CLEAR_CONVERSATION_HISTORY", comment: "")
    ]
    var communicationDescArray = [
        NSLocalizedString("READ_RECEIPTS_DESCRIPTION", comment: ""),
        NSLocalizedString("TYPING_INDICATORS_DESCRIPTION", comment: ""),
        NSLocalizedString("LINK_PREVIEWS_DESCRIPTION", comment: ""),
        NSLocalizedString("VOICE_VIDEO_CALLS_DESCRIPTION", comment: ""),
        NSLocalizedString("ONION_ROUTING_DESCRIPTION", comment: ""),
        NSLocalizedString("KEEP_CHATS_ARCHIVED_DESCRIPTION", comment: ""),
        ""
    ]
    
    override func viewDidLoad() {
        super.viewDidLoad()

        // Do any additional setup after loading the view.
        
        view.backgroundColor = Colors.viewBackgroundColorNew
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        self.title = NSLocalizedString("SETTINGS", comment: "")
        
        NotificationCenter.default.addObserver(self, selector: #selector(handleCallPermissionCancelTapped), name: .reloadSettingScreenTableNotification, object: nil)
        
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor, constant: -15),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -0),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -0)
        ])
        
    }
    
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tableView.reloadData()
    }
    
    
    @objc func handleCallPermissionCancelTapped(notification: NSNotification) {
        tableView.reloadData()
    }
    
    // MARK: - UITableViewDataSource
    func numberOfSections(in tableView: UITableView) -> Int {
        return 2
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 {
            if OWSScreenLock.shared.isScreenLockEnabled(){
                return 3 // Include ScreenLockTableCell
            }else {
                return 2 // Exclude ScreenLockTableCell
            }
        }else {
            return communicationTitleArray.count
        }
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            if indexPath.row == 0 {
                let cell = BChatSettingsTableCell2(style: .default, reuseIdentifier: "BChatSettingsTableCell2")
                cell.backGroundView.layer.cornerRadius = 16
                cell.backGroundView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                cell.backgroundColor = .clear
                cell.selectionStyle = .none
                cell.resultTitleLabel.isHidden = true
                cell.titleLabel.text = NSLocalizedString("SETTINGS_SCREEN_LOCK_TITLE", comment: "")
                cell.titleDescriptionLabel.text = NSLocalizedString("SETTINGS_SCREEN_LOCK_DESCRIPTION", comment: "")
                let logoImage = isLightMode ? "ic_screenLock_dark" : "ic_Screen_securityNew"
                cell.logoImage.image = UIImage(named: logoImage)
                //screen Lock
                let isScreenLockEnabled = OWSScreenLock.shared.isScreenLockEnabled()
                if isScreenLockEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(screenLockSwitchValueChanged(_:)), for: .valueChanged)
                return cell
            } else if indexPath.row == 1 && OWSScreenLock.shared.isScreenLockEnabled(){
                let cell = ScreenLockTableCell(style: .default, reuseIdentifier: "ScreenLockTableCell")
                cell.backgroundColor = .clear
                cell.selectionStyle = .none
                
                let screenLockTimeout = UInt32(round(OWSScreenLock.shared.screenLockTimeout()))
                let screenLockTimeoutString = formatScreenLockTimeout(Int(screenLockTimeout), useShortFormat: true)
                cell.resultTitleLabel.text = screenLockTimeoutString
                
                return cell
            } else {
                let cell = BChatSettingsTableCell2(style: .default, reuseIdentifier: "BChatSettingsTableCell2")
                cell.backGroundView.layer.cornerRadius = 16
                cell.backGroundView.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
                cell.backgroundColor = .clear
                cell.selectionStyle = .none
                cell.resultTitleLabel.isHidden = true
                cell.titleLabel.text = NSLocalizedString("SETTINGS_DISABLE_PREVIEW_APP_SWITCHER", comment: "")
                cell.titleDescriptionLabel.text = NSLocalizedString("SETTINGS_DISABLE_PREVIEW_APP_SWITCHER_DESCRIPTION", comment: "")
                let logoImage = isLightMode ? "ic_Disable_preview_dark" : "ic_Disable_preview_white"
                cell.logoImage.image = UIImage(named: logoImage)
                //disable Preview in App Switcher
                let isScreenSecurityEnabled = Environment.shared.preferences.screenSecurityIsEnabled()
                if isScreenSecurityEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(disablePreviewInAppSwitcherSwitchValueChanged(_:)), for: .valueChanged)
                return cell
            }
        } else {
            let cell = BChatSettingsTableCell(style: .default, reuseIdentifier: "BChatSettingsTableCell")
            cell.backgroundColor = .clear
            cell.selectionStyle = .none
            cell.titleLabel.text = communicationTitleArray[indexPath.row]
            cell.titleDescriptionLabel.text = communicationDescArray[indexPath.row]
            
            if indexPath.row == 0 {
                cell.backGroundView.layer.cornerRadius = 16
                cell.backGroundView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                let logoImage = isLightMode ? "ic_Read_receipet_dark" : "ic_Read_receipetNew"
                cell.logoImage.image = UIImage(named: logoImage)
                // Read Receipts
                let areReadReceiptsEnabled = OWSReadReceiptManager.shared().areReadReceiptsEnabled()
                if areReadReceiptsEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(readReceiptsSwitchValueChanged(_:)), for: .valueChanged)
            }
            if indexPath.row == 1 {
                let logoImage = isLightMode ? "ic_Type_indicater_dark" : "ic_Type_indicaterNew"
                cell.logoImage.image = UIImage(named: logoImage)
                // Type Indicators
                let areTypingIndicatorsEnabled = SSKEnvironment.shared.typingIndicators.areTypingIndicatorsEnabled()
                if areTypingIndicatorsEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(typeIndicatorsSwitchValueChanged(_:)), for: .valueChanged)
            }
            if indexPath.row == 2 {
                let logoImage = isLightMode ? "ic_send_link_dark" : "ic_send_linkNew"
                cell.logoImage.image = UIImage(named: logoImage)
                // Send Link Previews
                let areLinkPreviewsEnabled = SSKPreferences.areLinkPreviewsEnabled
                if areLinkPreviewsEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(sendLinkPreviewsSwitchValueChanged(_:)), for: .valueChanged)
            }
            if indexPath.row == 3 {
                let logoImage = isLightMode ? "ic_video_call_dark" : "ic_video_callNew"
                cell.logoImage.image = UIImage(named: logoImage)
                // Voice And Video Calls
                let areCallsEnabled = SSKPreferences.areCallsEnabled
                if areCallsEnabled{
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(voiceAndVideoCallsSwitchValueChanged(_:)), for: .valueChanged)
            }
            if indexPath.row == 4 {
                // `ic_onion_routing` only ships a light-on-dark glyph, so it was invisible on the
                // white theme. Render it as a template and tint it with the same colour the other
                // rows' icons use (light #333333 / dark #EBEBEB) so it shows in both themes.
                cell.logoImage.image = UIImage(named: "ic_onion_routing")?.withRenderingMode(.alwaysTemplate)
                cell.logoImage.tintColor = Colors.titleColor
                cell.titleLabel.text = communicationTitleArray[indexPath.row]
                cell.titleLabel.textColor = Colors.titleColor2
                cell.titleDescriptionLabel.text = communicationDescArray[indexPath.row]
                cell.toggleSwitch.isHidden = true
                // Show the currently selected option on the right, with a trailing chevron.
                cell.setDisplayValue(SSKPreferences.onionRoutingHops.settingsDisplayValue)
            }
            if indexPath.row == 5 {
                let logoImage = "ic_archive"
                cell.logoImage.image = UIImage(named: logoImage)
                // Keep Chats Archived
                let keepChatArchive = SSKPreferences.keepChatArchive
                if keepChatArchive {
                    cell.toggleSwitch.isOn = true
                    cell.toggleSwitch.thumbTintColor = Colors.bothGreenColor
                } else {
                    cell.toggleSwitch.isOn = false
                    cell.toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
                }
                cell.toggleSwitch.tag = indexPath.row
                cell.toggleSwitch.addTarget(self, action: #selector(keepChatsArchivedSwitchValueChanged(_:)), for: .valueChanged)
            }
            if indexPath.row == 6 {
                let logoImage = isLightMode ? "ic_clear_convo_dark" : "ic_clear_imgaes"
                cell.logoImage.image = UIImage(named: logoImage)
                cell.backGroundView.layer.cornerRadius = 16
                cell.backGroundView.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
                cell.toggleSwitch.isHidden = true
            }
            return cell
        }
    }
        
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if indexPath.section == 0 {
            if indexPath.row == 1 { //Screen Lock Time func
                let alert = UIAlertController(title: NSLocalizedString("SETTINGS_SCREEN_LOCK_ACTIVITY_TIMEOUT", comment: "Label for the 'screen lock activity timeout' setting of the privacy settings."),
                                              message: nil,
                                              preferredStyle: .actionSheet)
                for timeoutValue in OWSScreenLock.shared.screenLockTimeouts {
                    let screenLockTimeout = UInt32(round(timeoutValue))
                    let screenLockTimeoutString = formatScreenLockTimeout(Int(screenLockTimeout), useShortFormat: false)
                    let action = UIAlertAction(title: screenLockTimeoutString,
                                               accessibilityIdentifier: "settings.privacy.timeout.\(timeoutValue)",
                                               style: .default) { _ in
                        OWSScreenLock.shared.setScreenLockTimeout(TimeInterval(screenLockTimeout))
                        tableView.reloadData()
                    }
                    alert.addAction(action)
                }
                let cancelAction = UIAlertAction(title: NSLocalizedString("CANCEL", comment: "Cancel button title"),
                                                 style: .cancel,
                                                 handler: nil)
                alert.addAction(cancelAction)
                if let fromViewController = UIApplication.shared.frontmostViewController {
                    fromViewController.present(alert, animated: true, completion: nil)
                }
            }
        }
        if indexPath.section == 1 {
            if indexPath.row == 4 { // Onion Routing
                let popup = HopsSelectionVCNew(selectedHops: SSKPreferences.onionRoutingHops)
                popup.onConfirm = { [weak self] (hops: OnionRoutingHops) in
                    guard let self = self else { return }
                    // Turning onion routing off from an enabled state requires confirmation.
                    if hops == .noHops, OnionRequestAPI.onionRoutingEnabled {
                        self.showOnionRoutingDisableConfirmation { [weak self] in
                            self?.applyOnionRoutingHops(hops, at: indexPath)
                        }
                    } else {
                        self.applyOnionRoutingHops(hops, at: indexPath)
                    }
                }
                present(popup, animated: true, completion: nil)
            }
            if indexPath.row == 6 { // Clear Conversation History
                let alert = UIAlertController(
                    title: nil,
                    message: NSLocalizedString("CLEAR_CONVERSATION_HISTORY_CONFIRMATION", comment: "Alert message before user confirms clearing history"),
                    preferredStyle: .alert
                )
                alert.addAction(OWSAlerts.cancelAction)
                let deleteAction = UIAlertAction(
                    title: NSLocalizedString("SETTINGS_DELETE_HISTORYLOG_CONFIRMATION_BUTTON", comment: "Confirmation text for button which deletes all messages, calls, attachments, etc."),
                    style: .destructive,
                    handler: { [weak self] action in
                        guard let self = self else { return }
                        self.deleteThreadsAndMessages()
                    }
                )
                alert.addAction(deleteAction)
                presentAlert(alert)
            }
        }
    }
    
    // MARK: - UITableViewDelegate
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let rect = CGRect(x: 0, y: 0, width: tableView.frame.size.width, height: 50)
        let footerView = UIView(frame:rect)
        footerView.backgroundColor = Colors.viewBackgroundColorNew
        let label = UILabel()
        label.text = sectionNames[section]
        label.textColor = Colors.bothGreenColor
        label.frame = CGRect(x: 30, y: 10, width: tableView.frame.width - 60, height: 40)
        label.font = Fonts.semiOpenSans(ofSize: 16)
        footerView.addSubview(label)
        return footerView
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 50 // Set the height of the header view as needed
    }
    
    func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
        UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        UITableView.automaticDimension
    }
    
    // Screen Lock
    @objc func screenLockSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        if isSwitchOn == OWSScreenLock.shared.isScreenLockEnabled() {
            print("ignoring redundant screen lock.")
            return
        }
        print("trying to set is screen lock enabled:\(isSwitchOn)")
        OWSScreenLock.shared.setIsScreenLockEnabled(isSwitchOn)
        tableView.reloadData()
    }
    
    // Disable Preview in App Switcher
    @objc func disablePreviewInAppSwitcherSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        print("toggled screen security: \(isSwitchOn ? "true" : "false")")
        Environment.shared.preferences.setScreenSecurity(isSwitchOn)
    }
    
    // Read Receipts
    @objc func readReceiptsSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        print("toggled areReadReceiptsEnabled: \(isSwitchOn ? "true" : "false")")
        OWSReadReceiptManager.shared().setAreReadReceiptsEnabled(isSwitchOn)
    }
    // Type Indicators
    @objc func typeIndicatorsSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        print("toggled areTypingIndicatorsEnabled: \(isSwitchOn ? "true" : "false")")
        SSKEnvironment.shared.typingIndicators.setTypingIndicatorsEnabled(value: isSwitchOn)
    }
    // Send Link Previews
    @objc func sendLinkPreviewsSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        print("toggled to: \(isSwitchOn ? "true" : "false")")
        SSKPreferences.areLinkPreviewsEnabled = isSwitchOn
    }
    // Voice And Video Calls
    @objc func voiceAndVideoCallsSwitchValueChanged(_ sender: UISwitch) {
        let userDefaults = UserDefaults.standard
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        if isSwitchOn && !userDefaults.bool(forKey: "hasSeenCallIPExposureWarning") {
            userDefaults.set(true, forKey: "hasSeenCallIPExposureWarning")
            let modal = CallPermissionPopUp { [weak self] in
                guard let self = self else { return }
                print("toggled to: \(isSwitchOn ? "true" : "OFF")")
                let audioSession = AVAudioSession.sharedInstance()
                if audioSession.responds(to: #selector(AVAudioSession.requestRecordPermission(_:))) {
                    audioSession.requestRecordPermission({ granted in
                        if granted {
                            // Microphone access granted, you can now use the microphone.
                            print("Microphone access granted")
                            // Perform any additional actions you want here.
                            // Check if the view controller is still presented
                            if let presentingViewController = self.presentingViewController {
                                DispatchQueue.main.async {
                                    // Dismiss the presented view controller
                                    presentingViewController.dismiss(animated: true, completion: {
                                        // This block is optional and can be used to perform any tasks after the view controller is dismissed
                                    })
                                }
                            }
                        } else {
                            // Microphone access denied. Handle this case accordingly.
                            print("Microphone access denied")
                        }
                    })
                }
            }
            present(modal, animated: true, completion: nil)
        } else {
            print("toggled to: \(isSwitchOn ? "true" : "false")")
            SSKPreferences.areCallsEnabled = isSwitchOn
        }
    }
    
    // Keep Chats Archived
    @objc func keepChatsArchivedSwitchValueChanged(_ sender: UISwitch) {
        let isSwitchOn = sender.isOn
        sender.thumbTintColor = isSwitchOn ? Colors.bothGreenColor : Colors.switchOffBackgroundColor
        SSKPreferences.keepChatArchive = isSwitchOn
    }
    
    // MARK: Onion Routing
    private func showOnionRoutingDisableConfirmation(onConfirm: @escaping () -> Void) {
        let alert = UIAlertController(
            title: NSLocalizedString("ONION_ROUTING", comment: ""),
            message: NSLocalizedString("ONION_ROUTING_DISABLE_WARNING", comment: ""),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default) { _ in onConfirm() })
        alert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .cancel, handler: nil))
        present(alert, animated: true, completion: nil)
    }
    
    private func applyOnionRoutingHops(_ hops: OnionRoutingHops, at indexPath: IndexPath) {
        SSKPreferences.onionRoutingHops = hops
        OnionRequestAPI.onionRoutingEnabled = (hops != .noHops)
        switch hops {
        case .noHops:
            OnionRequestAPI.disableOnionRouting()
        case .oneHop, .threeHops:
            OnionRequestAPI.setOnionRequestPathCount(hops.rawValue)
        }
        self.tableView.reloadRows(at: [indexPath], with: .none)
    }
    
    // Clear Conversation History
    func deleteThreadsAndMessages() {
        ThreadUtil.deleteAllContent()
    }
    
    //Screen Lock Time func
    func formatScreenLockTimeout(_ value: Int, useShortFormat: Bool) -> String {
        if value <= 1 {
            return NSLocalizedString("SCREEN_LOCK_ACTIVITY_TIMEOUT_NONE",
                comment: "Indicates a delay of zero seconds, and that 'screen lock activity' will timeout immediately.")
        }
        return String(formatDurationSeconds(UInt32(value), useShortFormat: useShortFormat))
    }
    
    func formatDurationSeconds(_ durationSeconds: UInt32, useShortFormat: Bool) -> String {
        var amountFormat: String
        var duration: UInt32
        let secondsPerMinute: UInt32 = 60
        let secondsPerHour: UInt32 = secondsPerMinute * 60
        let secondsPerDay: UInt32 = secondsPerHour * 24
        let secondsPerWeek: UInt32 = secondsPerDay * 7
        if durationSeconds < secondsPerMinute { // XX Seconds
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SECONDS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of seconds}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5s' not '5 s'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SECONDS",
                    comment: "{{number of seconds}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{5 seconds}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds
        } else if durationSeconds < secondsPerMinute * UInt32(1.5) { // 1 Minute
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_MINUTES_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of minutes}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5m' not '5 m'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SINGLE_MINUTE",
                    comment: "{{1 minute}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{1 minute}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerMinute
        } else if durationSeconds < secondsPerHour { // Multiple Minutes
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_MINUTES_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of minutes}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5m' not '5 m'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_MINUTES",
                    comment: "{{number of minutes}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{5 minutes}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerMinute
        } else if durationSeconds < secondsPerHour * UInt32(1.5) { // 1 Hour
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_HOURS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of hours}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5h' not '5 h'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SINGLE_HOUR",
                    comment: "{{1 hour}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{1 hour}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerHour
        } else if durationSeconds < secondsPerDay { // Multiple Hours
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_HOURS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of hours}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5h' not '5 h'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_HOURS",
                    comment: "{{number of hours}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{5 hours}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerHour
        } else if durationSeconds < secondsPerDay * UInt32(1.5) { // 1 Day
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_DAYS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of days}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5d' not '5 d'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SINGLE_DAY",
                    comment: "{{1 day}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{1 day}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerDay
        } else if durationSeconds < secondsPerWeek { // Multiple Days
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_DAYS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of days}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5d' not '5 d'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_DAYS",
                    comment: "{{number of days}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{5 days}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerDay
        } else if durationSeconds < secondsPerWeek * UInt32(1.5) { // 1 Week
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_WEEKS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of weeks}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5w' not '5 w'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_SINGLE_WEEK",
                    comment: "{{1 week}} embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{1 week}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerWeek
        } else { // Multiple weeks
            if useShortFormat {
                amountFormat = NSLocalizedString("TIME_AMOUNT_WEEKS_SHORT_FORMAT",
                    comment: "Label text below navbar button, embeds {{number of weeks}}. Must be very short, like 1 or 2 " +
                        "characters, The space is intentionally omitted between the text and the embedded duration so that " +
                        "we get, e.g. '5w' not '5 w'. See other *_TIME_AMOUNT strings")
            } else {
                amountFormat = NSLocalizedString("TIME_AMOUNT_WEEKS",
                    comment: "{{number of weeks}}, embedded in strings, e.g. 'Alice updated disappearing messages " +
                        "expiration to {{5 weeks}}'. See other *_TIME_AMOUNT strings")
            }
            duration = durationSeconds / secondsPerWeek
        }
        return String(format: amountFormat, NumberFormatter.localizedString(from: NSNumber(value: duration), number: .none))
    }
}

class BChatSettingsTableCell: UITableViewCell {
    // MARK: - Properties
    lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.settingsCellBackgroundColor
        return view
    }()
    lazy var logoImage: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()
    lazy var titleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsCellLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        result.lineBreakMode = .byWordWrapping
        return result
    }()
    lazy var titleDescriptionLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsDescriptionCellLabelColor
        result.font = Fonts.semiOpenSans(ofSize: 12)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        return result
    }()
    lazy var toggleSwitch: UISwitch = {
        let toggle = UISwitch()
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.isEnabled = true
        toggle.onTintColor = Colors.switchBackgroundColor
        toggle.transform = CGAffineTransform(scaleX: 0.80, y: 0.75)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
        return toggle
    }()
    private lazy var stackView: UIStackView = {
        let result = UIStackView(arrangedSubviews: [ titleLabel, titleDescriptionLabel ])
        result.axis = .vertical
        result.spacing = 5
        result.distribution = .fill
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    /// Selected value shown on the right of the row (e.g. "3 Hops"). Hidden unless set.
    private lazy var valueLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsResultTitleCellLabelColor
        result.font = Fonts.semiOpenSans(ofSize: 13)
        result.textAlignment = .right
        result.numberOfLines = 2
        result.translatesAutoresizingMaskIntoConstraints = false
        result.isHidden = true
        return result
    }()
    /// Chevron shown on the right of the row, next to `valueLabel`.
    private lazy var arrowImageView: UIImageView = {
        let result = UIImageView(image: UIImage(named: "ic_arrow")?.bchatFlippedIfRTL()) // points left in Arabic
        result.contentMode = .scaleAspectFit
        result.translatesAutoresizingMaskIntoConstraints = false
        result.isHidden = true
        return result
    }()
    private lazy var trailingStackView: UIStackView = {
        let result = UIStackView(arrangedSubviews: [ valueLabel, arrowImageView, toggleSwitch ])
        result.axis = .horizontal
        result.alignment = .center
        result.spacing = 8
        result.translatesAutoresizingMaskIntoConstraints = false
        result.setContentCompressionResistancePriority(.required, for: .horizontal)
        result.setContentHuggingPriority(.required, for: .horizontal)
        return result
    }()
    /// Vertically centres the trailing content for the switch rows.
    private var trailingCenterYConstraint: NSLayoutConstraint?
    /// Vertically centres the selected value within the row for the onion routing row.
    private var trailingValueCenterYConstraint: NSLayoutConstraint?
    /// Pins `valueLabel` to the width of its widest line (see `setDisplayValue`).
    private var valueLabelWidthConstraint: NSLayoutConstraint?
    
    /// Shows (or hides) the selected value and the trailing chevron.
    func setDisplayValue(_ value: String?) {
        valueLabel.text = value
        valueLabel.isHidden = (value == nil)
        arrowImageView.isHidden = (value == nil)
        valueLabelWidthConstraint?.isActive = false
        valueLabelWidthConstraint = nil
        if let value = value {
            let font = valueLabel.font ?? UIFont.systemFont(ofSize: 13)
            let widestLine = value
                .components(separatedBy: "\n")
                .map { ($0 as NSString).size(withAttributes: [.font: font]).width }
                .max() ?? 0
            // Round up (plus a point of slack) so the widest line can never wrap onto an extra line.
            let constraint = valueLabel.widthAnchor.constraint(equalToConstant: ceil(widestLine) + 1)
            constraint.isActive = true
            valueLabelWidthConstraint = constraint
        }
        // With a value the row is split in two parts: [icon + title + subtitle] and
        // [selected value + chevron], the value being vertically centred.
        trailingValueCenterYConstraint?.isActive = (value != nil)
        trailingCenterYConstraint?.isActive = (value == nil)
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        setDisplayValue(nil)
        toggleSwitch.isHidden = false
        logoImage.tintColor = nil
    }
    
    // MARK: - Initialization
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        
        // Add subviews to the cell
        contentView.addSubview(backGroundView)
        backGroundView.addSubview(logoImage)
        backGroundView.addSubview(trailingStackView)
        backGroundView.addSubview(stackView)
        
        if toggleSwitch.isOn == true {
            toggleSwitch.thumbTintColor = Colors.bothGreenColor
        }else {
            toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
        }
        
        // Set up constraints
        NSLayoutConstraint.activate([
            backGroundView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 0),
            backGroundView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            backGroundView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -0),
            backGroundView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            logoImage.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 24),
            logoImage.widthAnchor.constraint(equalToConstant: 18),
            logoImage.heightAnchor.constraint(equalToConstant: 18),
            logoImage.centerYAnchor.constraint(equalTo: backGroundView.centerYAnchor, constant: -5),
            trailingStackView.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            arrowImageView.widthAnchor.constraint(equalToConstant: 14),
            arrowImageView.heightAnchor.constraint(equalToConstant: 14),
            stackView.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 22),
            stackView.leadingAnchor.constraint(equalTo: logoImage.trailingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: trailingStackView.leadingAnchor, constant: -10),
            stackView.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -22),
        ])
        
        // One of these two is active at a time (see `setDisplayValue`).
        trailingCenterYConstraint = trailingStackView.centerYAnchor.constraint(equalTo: logoImage.centerYAnchor)
        trailingValueCenterYConstraint = trailingStackView.centerYAnchor.constraint(equalTo: backGroundView.centerYAnchor)
        trailingCenterYConstraint?.isActive = true
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

class BChatSettingsTableCell2: UITableViewCell {
    // MARK: - Properties
    lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.settingsCellBackgroundColor
        return view
    }()
    lazy var logoImage: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()
    lazy var titleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsCellLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        return result
    }()
    lazy var resultTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsResultTitleCellLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    lazy var titleDescriptionLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsDescriptionCellLabelColor
        result.font = Fonts.semiOpenSans(ofSize: 12)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        return result
    }()
    lazy var toggleSwitch: UISwitch = {
        let toggle = UISwitch()
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.isEnabled = true
        toggle.onTintColor = Colors.switchBackgroundColor
        toggle.transform = CGAffineTransform(scaleX: 0.80, y: 0.75)
        return toggle
    }()
    lazy var dropDownView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = .red//UIColor(hex: 0x1C1C26)
        return view
    }()
    
    // MARK: - Initialization
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        
        // Add subviews to the cell
        contentView.addSubview(backGroundView)
        backGroundView.addSubview(logoImage)
        backGroundView.addSubview(toggleSwitch)
        backGroundView.addSubview(titleLabel)
        backGroundView.addSubview(titleDescriptionLabel)
        backGroundView.addSubview(resultTitleLabel)
        backGroundView.addSubview(dropDownView)
        
        if toggleSwitch.isOn == true {
            toggleSwitch.thumbTintColor = Colors.bothGreenColor
        }else {
            toggleSwitch.thumbTintColor = Colors.switchOffBackgroundColor
        }
        
        // Set up constraints
        NSLayoutConstraint.activate([
            backGroundView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 0),
            backGroundView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            backGroundView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -0),
            backGroundView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            logoImage.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 24),
            logoImage.widthAnchor.constraint(equalToConstant: 18),
            logoImage.heightAnchor.constraint(equalToConstant: 18),
            logoImage.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 24),
            toggleSwitch.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            toggleSwitch.centerYAnchor.constraint(equalTo: logoImage.centerYAnchor),
            resultTitleLabel.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            resultTitleLabel.centerYAnchor.constraint(equalTo: logoImage.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: logoImage.trailingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -28 - toggleSwitch.width()),
            titleLabel.centerYAnchor.constraint(equalTo: logoImage.centerYAnchor),
            titleDescriptionLabel.leadingAnchor.constraint(equalTo: logoImage.leadingAnchor),
            titleDescriptionLabel.trailingAnchor.constraint(equalTo: toggleSwitch.trailingAnchor),
            titleDescriptionLabel.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -24),
            titleDescriptionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
        ])
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}


class ScreenLockTableCell: UITableViewCell {
    // MARK: - Properties
    lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.settingsCellBackgroundColor
        return view
    }()
    lazy var titleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsCellLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.textAlignment = .natural
        result.text = NSLocalizedString("SETTINGS_SCREEN_LOCK_ACTIVITY_TIMEOUT", comment: "")
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    lazy var resultTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.settingsResultTitleCellLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    // MARK: - Initialization
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        
        // Add subviews to the cell
        contentView.addSubview(backGroundView)
        backGroundView.addSubview(titleLabel)
        backGroundView.addSubview(resultTitleLabel)
        
        // Set up constraints
        NSLayoutConstraint.activate([
            backGroundView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 0),
            backGroundView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            backGroundView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -0),
            backGroundView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            titleLabel.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 20),
            titleLabel.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 5),
            titleLabel.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -5),
            resultTitleLabel.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            resultTitleLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
        ])
        
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
