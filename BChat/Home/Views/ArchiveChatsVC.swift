// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit

class ArchiveChatsVC: BaseVC {
    
    private lazy var infoLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.textFieldPlaceHolderColor
        result.font = Fonts.regularOpenSans(ofSize: 13)
        result.textAlignment = .center
        result.numberOfLines = 0
        result.lineBreakMode = .byWordWrapping
        result.translatesAutoresizingMaskIntoConstraints = false
        result.isUserInteractionEnabled = true
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(bchatSettingsVC))
        result.addGestureRecognizer(tapGesture)
        return result
    }()
    
    private lazy var tableView: UITableView = {
        let result = UITableView()
        result.backgroundColor = Colors.mainBackGroundColor2
        result.separatorStyle = .none
        result.register(HomeTableViewCell.self, forCellReuseIdentifier: "HomeTableViewCell")
        result.showsVerticalScrollIndicator = false
        return result
    }()
    
    var syncedflag = false
    private var threads: YapDatabaseViewMappings!
    internal var threadViewModelCache: [String:ThreadViewModel] = [:]
    internal var threadCount: UInt {
        threads.numberOfItems(inGroup: TSArchiveGroup)
    }
    private lazy var dbConnection: YapDatabaseConnection = {
        let result = OWSPrimaryStorage.shared().newDatabaseConnection()
        result.objectCacheLimit = 500
        return result
    }()
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = Colors.mainBackGroundColor2
        self.title = NSLocalizedString("ARCHIVED_CHATS", comment: "")
        setUpTopCornerRadius()
        view.addSubview(infoLabel)
        NSLayoutConstraint.activate([
            infoLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            infoLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 19),
            infoLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -19),
        ])
        
        // Table view
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
        
        tableView.pin(.leading, to: .leading, of: view)
        tableView.pin(.top, to: .bottom, of: infoLabel, withInset: 26)
        tableView.pin(.trailing, to: .trailing, of: view)
        tableView.pin(.bottom, to: .bottom, of: view)
        
        // Add Setting Button In Navigationbar
        var rightBarButtonItems: [UIBarButtonItem] = []
        let settingButton = UIButton(type: .custom)
        settingButton.frame = CGRect(x: 0.0, y: 0.0, width: 24, height: 24)
        settingButton.widthAnchor.constraint(equalToConstant: 24).isActive = true
        settingButton.heightAnchor.constraint(equalToConstant: 24).isActive = true
        settingButton.setImage(UIImage(named:"ic_setting_archive"), for: .normal)
        settingButton.addTarget(self, action: #selector(showSettingScreen), for: .touchUpInside)
        let settingButtonBarItem = UIBarButtonItem(customView: settingButton)
        rightBarButtonItems.append(settingButtonBarItem)
        navigationItem.rightBarButtonItems = rightBarButtonItems
        
        let notificationCenter = NotificationCenter.default
        notificationCenter.addObserver(self, selector: #selector(handleYapDatabaseModifiedNotification(_:)), name: .YapDatabaseModified, object: OWSPrimaryStorage.shared().dbNotificationObject)
        
        dbConnection.beginLongLivedReadTransaction()
        
        threads = YapDatabaseViewMappings(groups: [ TSArchiveGroup ], view: TSThreadDatabaseViewExtensionName) // The extension should be registered at this point
        threads.setIsReversed(true, forGroup: TSArchiveGroup)
        dbConnection.read { transaction in
            self.threads.update(with: transaction) // Perform the initial update
        }
    }
    
//    override func viewWillAppear(_ animated: Bool) {
//        let status = SSKPreferences.keepChatArchive ? NSLocalizedString("ARCHIVE_STATUS_ARCHIVED", comment: "") : NSLocalizedString("ARCHIVE_STATUS_UNARCHIVED", comment: "")
//        infoLabel.text = String(format: NSLocalizedString("ARCHIVE_INFO_FORMAT", comment: ""), status)
//        reload()
//    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let status = SSKPreferences.keepChatArchive ? NSLocalizedString("ARCHIVE_STATUS_ARCHIVED", comment: "") : NSLocalizedString("ARCHIVE_STATUS_UNARCHIVED", comment: "")
        infoLabel.text = String(format: NSLocalizedString("ARCHIVE_INFO_FORMAT", comment: ""), status)
        reload()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS 26: the full-width back swipe takes the same drag as the row swipe in Arabic
        // (the Unarchive action is on the left, revealed by dragging left-to-right).
        // The edge back swipe still works.
        if #available(iOS 26.0, *), AppLocalization.isRTL {
            navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = false
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if #available(iOS 26.0, *) {
            navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = true
        }
    }
    
    func thread(at index: Int) -> TSThread? {
        var thread: TSThread? = nil
        dbConnection.read { transaction in
            // Note: Section needs to be '1' as we now have 'TSMessageRequests' as the 0th section
            let ext = transaction.ext(TSThreadDatabaseViewExtensionName) as! YapDatabaseViewTransaction
            thread = ext.object(atRow: UInt(index), inSection: 0, with: self.threads) as? TSThread
        }
        return thread
    }
    
    func threadViewModel(at index: Int) -> ThreadViewModel? {
        guard let thread = thread(at: index) else { return nil }
        if let cachedThreadViewModel = threadViewModelCache[thread.uniqueId!] {
            return cachedThreadViewModel
        } else {
            var threadViewModel: ThreadViewModel? = nil
            dbConnection.read { transaction in
                threadViewModel = ThreadViewModel(thread: thread, transaction: transaction)
            }
            threadViewModelCache[thread.uniqueId!] = threadViewModel
            return threadViewModel
        }
    }
    
    @objc private func bchatSettingsVC() {
        if let navController = UIWindow.keyWindow?.rootViewController as? UINavigationController {
            let settingsViewController = BChatSettingsNewVC()
            navController.pushViewController(settingsViewController, animated: true)
        }
    }
    
    private var isReloading = false
    private func reload() {
        AssertIsOnMainThread()
        guard !isReloading else { return }
        isReloading = true
        dbConnection.beginLongLivedReadTransaction() // Jump to the latest commit
        dbConnection.read { transaction in
            self.threads.update(with: transaction)
        }
        threadViewModelCache.removeAll()
        tableView.reloadData()
        isReloading = false
    }
    
    @objc func show(_ thread: TSThread, with action: ConversationViewAction, highlightedMessageID: String?, animated: Bool) {
        DispatchMainThreadSafe {
            if let presentedVC = self.presentedViewController {
                presentedVC.dismiss(animated: false, completion: nil)
            }
        }
        let conversationVC = ConversationVC(thread: thread)
        conversationVC.isSyncingStatus = syncedflag
        let transition = CATransition()
        transition.duration = 0.4
        transition.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeInEaseOut)
        transition.type = CATransitionType.push
        transition.subtype = CATransitionSubtype.fromRight
        self.navigationController?.view.layer.add(transition, forKey: kCATransition)
        self.navigationController?.pushViewController(conversationVC, animated: true)
    }
    
    @objc private func handleYapDatabaseModifiedNotification(_ yapDatabase: YapDatabase) {
        AssertIsOnMainThread()
        reload()
    }
    
    @objc private func showSettingScreen() {
        let vc = ArchiveChatsSettingVC()
        navigationController?.pushViewController(vc, animated: true)
    }
    
}


extension ArchiveChatsVC: UITableViewDataSource, UITableViewDelegate {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return Int(threadCount)
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "HomeTableViewCell") as! HomeTableViewCell
        cell.threadViewModel = threadViewModel(at: indexPath.row)
        return cell
    }
    
    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return true
    }
    
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let thread = self.thread(at: indexPath.row) else { return UISwipeActionsConfiguration(actions: []) }
        
        // UnArchive
        let isArchived = thread.isArchived
        let unarchive = UIContextualAction(style: .destructive, title: NSLocalizedString("ARCHIVE_UNARCHIVE", comment: ""), handler: { [weak self] (action, view, success) in
            guard let self = self else { success(false); return }
            thread.isArchived = false
            thread.save()
            self.threadViewModelCache.removeValue(forKey: thread.uniqueId!)
            success(true)   // tell iOS the action finished so the swipe closes cleanly
            self.reload()   // the row leaves the archived list
        })
        unarchive.backgroundColor = Colors.mainBackGroundColor2
        unarchive.image = UIImage(named: "ic_unarchive")
        
        
        return UISwipeActionsConfiguration(actions: [(isArchived ? unarchive : unarchive)])
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let thread = self.thread(at: indexPath.row) else { return }
        show(thread, with: ConversationViewAction.none, highlightedMessageID: nil, animated: true)
    }
    
}
