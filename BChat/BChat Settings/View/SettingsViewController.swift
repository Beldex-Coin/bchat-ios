// Copyright © 2025 Beldex International Limited OU. All rights reserved.

import Foundation
import BChatUIKit
import SignalUtilitiesKit
import AVFAudio
import BChatMessagingKit
import BChatSnodeKit

typealias HopsSelectionVC = HopsSelectionViewController

final class SettingsViewController: BaseVC {
    
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let viewModel = SettingsViewModel()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        initializeView()
        setupUI()
        setObserver()
    }
    
    private func initializeView() {
        viewModel.delegate = self
    }
    
    private func setupUI() {
        title = NSLocalizedString("SETTINGS", comment: "")
        view.backgroundColor = Colors.viewBackgroundColorNew
        
        tableView.dataSource = self
        tableView.delegate = self
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.showsVerticalScrollIndicator = false
        tableView.sectionFooterHeight = 0
        tableView.register(SettingsTableViewCell.self, forCellReuseIdentifier: SettingsTableViewCell.identifier)
        
        view.addSubview(tableView)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    private func setObserver() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleCallPermissionCancelTapped), name: .reloadSettingScreenTableNotification, object: nil)
    }
    
    @objc func handleCallPermissionCancelTapped(notification: NSNotification) {
        tableView.reloadData()
    }
    
    private func clearConversations() {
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
                ThreadUtil.deleteAllContent()
            }
        )
        alert.addAction(deleteAction)
        presentAlert(alert)
    }
}

extension SettingsViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        SettingsSection.allCases.count
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        let sectionType = SettingsSection.allCases[section]
        return viewModel.settings[sectionType]?.count ?? 0
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {

        guard let cell = tableView.dequeueReusableCell(withIdentifier: SettingsTableViewCell.identifier, for: indexPath) as? SettingsTableViewCell else {
            return UITableViewCell()
        }
        let section = SettingsSection.allCases[indexPath.section]
        if let item = viewModel.settings[section]?[indexPath.row] {
            cell.updateContainerView(with: indexPath, item: item)
            cell.configure(with: item)
            cell.switchChanged = { [weak self] in
                self?.viewModel.toggleSwitch(for: indexPath) {
                    tableView.reloadRows(at: [indexPath], with: .none)
                    self?.viewModel.switchValueChanged(rowAt: indexPath)
                }
            }
        }
        
        return cell
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        50
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let headerView = UIView()
        headerView.backgroundColor = Colors.viewBackgroundColorNew
        
        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = SettingsSection.allCases[section].title
        titleLabel.font = Fonts.semiOpenSans(ofSize: 16)
        titleLabel.textColor = Colors.bothGreenColor
        
        headerView.addSubview(titleLabel)
        
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 10),
            titleLabel.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -14)
        ])
        
        return headerView
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let section = SettingsSection.allCases[indexPath.section]
        if let item = viewModel.settings[section]?[indexPath.row] {
            switch item.title {
            case SettingInfo.clearConversationHistory.title:
                clearConversations()
            case SettingInfo.onionRouting.title:
                presentHopsSelection()
            default:
                break
            }
        }
    }
    
    private func presentHopsSelection() {
        let popup = HopsSelectionVC(selectedHops: SSKPreferences.onionRoutingHops)
        popup.onConfirm = { [weak self] (hops: OnionRoutingHops) in
            guard let self = self else { return }
            // Turning onion routing off from an enabled state requires confirmation.
            if hops == .noHops, OnionRequestAPI.onionRoutingEnabled {
                self.showOnionRoutingDisableConfirmation { [weak self] in
                    self?.applyOnionRoutingHops(hops)
                }
            } else {
                self.applyOnionRoutingHops(hops)
            }
        }
        present(popup, animated: true, completion: nil)
    }
    
    private func showOnionRoutingDisableConfirmation(onConfirm: @escaping () -> Void) {
        let alert = UIAlertController(
            title: "Onion Routing",
            message: "Turning off onion routing exposes your IP address to the masternode and reveals to network observers that you're using BChat. Your messages remain encrypted either way. Turn off anyway ?",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in onConfirm() })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        present(alert, animated: true, completion: nil)
    }
    
    private func applyOnionRoutingHops(_ hops: OnionRoutingHops) {
        viewModel.selectOnionRoutingHops(hops) { [weak self] in
            self?.reloadOnionRoutingRow()
        }
    }
    
    private func reloadOnionRoutingRow() {
        let section = SettingsSection.communication
        guard let sectionIndex = SettingsSection.allCases.firstIndex(of: section),
              let row = viewModel.settings[section]?.firstIndex(where: { $0.title == SettingInfo.onionRouting.title }) else {
            return
        }
        tableView.reloadRows(at: [IndexPath(row: row, section: sectionIndex)], with: .none)
    }
}

extension SettingsViewController: SettingsViewModelDelegate {
    
    internal func voiceAndVideoCall(_ isEnabled: Bool) {
        let userDefaults = UserDefaults.standard
        if isEnabled && !userDefaults.bool(forKey: "hasSeenCallIPExposureWarning") {
            let modal = CallPermissionPopUp { [weak self] in
                guard let self = self else { return }
                let audioSession = AVAudioSession.sharedInstance()
                if audioSession.responds(to: #selector(AVAudioSession.requestRecordPermission(_:))) {
                    audioSession.requestRecordPermission({ granted in
                        if granted {
                            userDefaults.set(true, forKey: "hasSeenCallIPExposureWarning")
                            if let presentingViewController = self.presentingViewController {
                                DispatchQueue.main.async {
                                    presentingViewController.dismiss(animated: true, completion: nil)
                                }
                            }
                        } else {
                            debugPrint("Microphone access denied")
                        }
                    })
                }
            }
            present(modal, animated: true, completion: nil)
        } else {
            SSKPreferences.areCallsEnabled = isEnabled
        }
    }
}
