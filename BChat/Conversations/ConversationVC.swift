import BChatUIKit
import AVFAudio
import BChatMessagingKit
import UIKit
import PromiseKit
import BChatUtilitiesKit
import NVActivityIndicatorView
// TODO:
// • Slight paging glitch when scrolling up and loading more content
// • Photo rounding (the small corners don't have the correct rounding)
// • Remaining search glitchiness

// Required globle variable for audio is playing or not.
var isAudioPlaying = false
var isAudioRecording = false

final class ConversationVC : BaseVC, ConversationViewModelDelegate, OWSConversationSettingsViewDelegate, ConversationSearchControllerDelegate, UITableViewDataSource, UITableViewDelegate {
    func conversationSettingsDidRequestConversationSearch(_ conversationSettingsViewController: ChatSettingsVC) {
        popAllConversationSettingsViews {
                self.showSearchUI()
        }
    }
    
    func popAllConversationSettingsViewsWithCompletion(_ completionBlock: (() -> Void)?) {
        print("")
    }
    
    let thread: TSThread
    let threadStartedAsMessageRequest: Bool
    let focusedMessageID: String? // This is used for global search
    var focusedMessageIndexPath: IndexPath?
    var initialUnreadCount: UInt = 0
    var unreadViewItems: [ConversationViewItem] = []
    var lastScreenshotNotificationTime: TimeInterval = 0
    var scrollButtonBottomConstraint: NSLayoutConstraint?
    var scrollButtonMessageRequestsBottomConstraint: NSLayoutConstraint?
    var messageRequestsViewBotomConstraint: NSLayoutConstraint?
    // Search
    var isShowingSearchUI = false
    var lastSearchedText: String?
    // Audio playback & recording
    var audioPlayer: OWSAudioPlayer?
    var audioRecorder: AVAudioRecorder?
    var audioTimer: Timer?
    // Context menu
    var contextMenuWindow: ContextMenuWindow?
    var contextMenuVC: ContextMenuVC?
    // Mentions
    var oldText = ""
    var currentMentionStartIndex: String.Index?
    var mentions: [Mention] = []
    // Scrolling & paging
    var isUserScrolling = false
    var didFinishInitialLayout = false
    var isLoadingMore = false
    var scrollDistanceToBottomBeforeUpdate: CGFloat?
    var baselineKeyboardHeight: CGFloat = 0
    var isSyncingStatus = false
    var emojiPickersheet: EmojiPickerSheet?
    // Reaction
    var showingReactionListForMessageId: String?
    var isInputViewShow: Bool = true
    var wasAtBottomBeforeDisappear = false
    /// Set when the input bar is hidden because a call screen opens; cleared when the bar comes back.
    var keepsInputBarSpaceForCall = false
    var audioSession: OWSAudioSession { Environment.shared.audioSession }
    var dbConnection: YapDatabaseConnection { OWSPrimaryStorage.shared().uiDatabaseConnection }
    var viewItems: [ConversationViewItem] { viewModel.viewState.viewItems }
    override var canBecomeFirstResponder: Bool { true }
    
    override var inputAccessoryView: UIView? {
        if let thread = thread as? TSGroupThread, thread.groupModel.groupType == .closedGroup && !thread.isCurrentUserMemberInGroup() {
            return nil
        } else {
            return isShowingSearchUI ? searchController.resultsBar : snInputView
        }
    }
    
    /// The height of the visible part of the table view, i.e. the distance from the navigation bar (where the table view's origin is)
    /// to the top of the input view (`messagesTableView.adjustedContentInset.bottom`).
    var tableViewUnobscuredHeight: CGFloat {
        let bottomInset = messagesTableView.adjustedContentInset.bottom
        return messagesTableView.bounds.height - bottomInset
    }
    
    /// The offset at which the table view is exactly scrolled to the bottom.
    var lastPageTop: CGFloat {
        return messagesTableView.contentSize.height - tableViewUnobscuredHeight
    }
    
    var isCloseToBottom: Bool {
        let margin = (self.lastPageTop - self.messagesTableView.contentOffset.y)
        return margin <= ConversationVC.scrollToBottomMargin
    }
    
    lazy var mnemonic: String = {
        let identityManager = OWSIdentityManager.shared()
        let databaseConnection = identityManager.value(forKey: "dbConnection") as! YapDatabaseConnection
        var hexEncodedSeed: String! = databaseConnection.object(forKey: "BeldexSeed", inCollection: OWSPrimaryStorageIdentityKeyStoreCollection) as! String?
        if hexEncodedSeed == nil {
            hexEncodedSeed = identityManager.identityKeyPair()!.hexEncodedPrivateKey // Legacy account
        }
        return Mnemonic.encode(hexEncodedString: hexEncodedSeed)
    }()
    
    lazy var viewModel = ConversationViewModel(thread: thread, focusMessageIdOnOpen: nil, delegate: self)
    
    lazy var mediaCache: NSCache<NSString, AnyObject> = {
        let result = NSCache<NSString, AnyObject>()
        result.countLimit = 40
        return result
    }()
    
    lazy var recordVoiceMessageActivity = AudioActivity(audioDescription: "Voice message", behavior: .playAndRecord)
    
    lazy var searchController: ConversationSearchController = {
        let result = ConversationSearchController(thread: thread)
        result.delegate = self
        if #available(iOS 13, *) {
            result.uiSearchController.obscuresBackgroundDuringPresentation = false
        } else {
            result.uiSearchController.dimsBackgroundDuringPresentation = false
        }
        return result
    }()
    
    // MARK: - UI
    
    private static let messageRequestButtonHeight: CGFloat = 34
    
    lazy var titleView: ConversationTitleView = {
        let result = ConversationTitleView(thread: thread)
        result.delegate = self
        return result
    }()
    
    lazy var messagesTableView: MessagesTableView = {
        let result: MessagesTableView = MessagesTableView()
        result.dataSource = self
        result.delegate = self
        result.contentInsetAdjustmentBehavior = .never
        // Table views pass their direction to their cells; match the in-app language (Arabic = right-to-left).
        result.semanticContentAttribute = AppLocalization.isRTL ? .forceRightToLeft : .forceLeftToRight
        result.contentInset = UIEdgeInsets(
            top: 0,
            leading: 0,
            bottom: Values.mediumSpacing,
            trailing: 0
        )
        
        result.register(OutgoingCallTableViewCell.self, forCellReuseIdentifier: "OutgoingCallTableViewCell")
        return result
    }()
        
    lazy var unreadCountView: UIView = {
        let result = UIView()
        result.backgroundColor = Colors.text.withAlphaComponent(Values.veryLowOpacity)
        let size = ConversationVC.unreadCountViewSize
        result.set(.width, greaterThanOrEqualTo: size)
        result.set(.height, to: size)
        result.layer.masksToBounds = true
        result.layer.cornerRadius = size / 2
        return result
    }()
    
    lazy var unreadCountLabel: UILabel = {
        let result = UILabel()
        result.font = Fonts.boldOpenSans(ofSize: Values.verySmallFontSize)
        result.textColor = Colors.text
        result.textAlignment = .center
        return result
    }()
    
    lazy var footerControlsStackView: UIStackView = {
        let result: UIStackView = UIStackView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.axis = .vertical
        result.alignment = .trailing
        result.distribution = .equalSpacing
        result.spacing = 10
        result.layoutMargins = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        result.isLayoutMarginsRelativeArrangement = true
        
        return result
    }()
    
    lazy var scrollButton = ScrollToBottomButton(delegate: self)
    
    lazy var messageRequestView: UIView = {
        let result: UIView = UIView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.isHidden = !thread.isMessageRequest()
        result.backgroundColor = Colors.smallBackGroundColor
        result.layer.cornerRadius = 20
        result.layer.borderWidth = 1
        result.layer.borderColor = Colors.borderColorNew.cgColor
        return result
    }()
    
    private let messageRequestTitleLabel: UILabel = {
        let result: UILabel = UILabel()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.font = Fonts.boldOpenSans(ofSize: 18)
        result.text = NSLocalizedString("MESSAGE_REQUEST", comment: "")
        result.textColor = Colors.titleColor
        result.textAlignment = .center
        return result
    }()
    
    private let messageRequestDescriptionLabel: UILabel = {
        let result: UILabel = UILabel()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.text = NSLocalizedString("MESSAGE_REQUEST_INFO", comment: "")
        result.textColor = Colors.titleColor
        result.textAlignment = .center
        result.numberOfLines = 3
        return result
    }()
    
    private let messageRequestAcceptButton: UIButton = {
        let result: UIButton = UIButton()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.clipsToBounds = true
        result.titleLabel?.font = Fonts.boldOpenSans(ofSize: 16)
        result.setTitle(NSLocalizedString("ACCEPT", comment: ""), for: .normal)
        result.setTitleColor(Colors.bchatHeading, for: .normal)
        result.layer.cornerRadius = 26
        result.setTitleColor(Colors.bothWhiteColor, for: .normal)
        result.layer.backgroundColor = Colors.bothGreenColor.cgColor
        result.addTarget(self, action: #selector(acceptMessageRequest), for: .touchUpInside)
        return result
    }()
    
    private let messageRequestDeleteButton: UIButton = {
        let result: UIButton = UIButton()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.clipsToBounds = true
        result.titleLabel?.font = Fonts.boldOpenSans(ofSize: 16)
        result.setTitle(NSLocalizedString("DECLINE", comment: ""), for: .normal)
        result.setTitleColor(Colors.destructive, for: .normal)
        result.layer.cornerRadius = 26
        result.setTitleColor(Colors.bothRedColor, for: .normal)
        result.layer.backgroundColor = Colors.homeScreenFloatingbackgroundColor.cgColor
        result.backgroundColor = Colors.homeScreenFloatingbackgroundColor
        result.addTarget(self, action: #selector(deleteMessageRequest), for: .touchUpInside)
        return result
    }()
    
    // MARK: Settings
    static let unreadCountViewSize: CGFloat = 20
    /// The table view's bottom inset (content will have this distance to the bottom if the table view is fully scrolled down).
    static let bottomInset = Values.mediumSpacing
    /// The table view will start loading more content when the content offset becomes less than this.
    static let loadMoreThreshold: CGFloat = 120
    /// The button will be fully visible once the user has scrolled this amount from the bottom of the table view.
    static let scrollButtonFullVisibilityThreshold: CGFloat = 80
    /// The button will be invisible until the user has scrolled at least this amount from the bottom of the table view.
    static let scrollButtonNoVisibilityThreshold: CGFloat = 20
    /// Automatically scroll to the bottom of the conversation when sending a message if the scroll distance from the bottom is less than this number.
    static let scrollToBottomMargin: CGFloat = 60
    
    
    private var tableViewTopConstraint: NSLayoutConstraint!
    
    // MARK: Lifecycle
    init(thread: TSThread, focusedMessageID: String? = nil) {
        self.thread = thread
        self.threadStartedAsMessageRequest = thread.isMessageRequest()
        self.focusedMessageID = focusedMessageID
        super.init(nibName: nil, bundle: nil)
        Storage.read { transaction in
            self.initialUnreadCount = self.thread.unreadMessageCount(transaction: transaction)
        }
        let clampedUnreadCount = min(self.initialUnreadCount, UInt(kConversationInitialMaxRangeSize), UInt(viewItems.endIndex))
        unreadViewItems = clampedUnreadCount != 0 ? [ConversationViewItem](viewItems[viewItems.endIndex - Int(clampedUnreadCount) ..< viewItems.endIndex]) : []
    }
    
    required init?(coder: NSCoder) {
        preconditionFailure("Use init(thread:) instead.")
    }
        
    lazy var snInputView: InputView = InputView(delegate: self, thread: thread)
    private lazy var attachmentBackgroundView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = Colors.incomingMessageColor
        return stackView
    }()
    
    // MARK: Slide left and Right swipe
    private var SelectedDecimal = ""
    private var currentBlockChainHeight: UInt64 = 0
    private var daemonBlockChainHeight: UInt64 = 0
    lazy var conncetingState = { return Observable<Bool>(false) }()
    var isKeyboardPresented = false
    /// Last keyboard + input bar overlap seen in keyboardWillChangeFrame (0 when only the bar is showing).
    private var lastKeyboardOverlap: CGFloat = 0
    var backAPI = false
    var hashArray = [RecipientDomainSchema]()
    var recipientAddressON = false
    var isdaemonHeight : Int64 = 0
    var disappearingMessagesConfiguration: OWSDisappearingMessagesConfiguration?
    
    private lazy var clearChatButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("CONVERSATION_DELETE_CHAT_TITLE", comment: ""), for: .normal)
        button.setTitleColor(Colors.bothRedColor, for: .normal)
        button.layer.cornerRadius = 23.5
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.incomingMessageColor
        button.titleLabel!.font = Fonts.boldOpenSans(ofSize: 13)
        button.addTarget(self, action: #selector(clearChatButtonTapped), for: .touchUpInside)
        let image = UIImage(named: "ic_clear_chat")?.scaled(to: CGSize(width: 18, height: 18))
        button.setImage(image, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 5).mirrorForInAppLanguage
        return button
    }()
    
    private lazy var unblockButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("UNBLOCK", comment: ""), for: .normal)
        button.setTitleColor(Colors.bothWhiteColor, for: .normal)
        button.layer.cornerRadius = 23.5
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.bothGreenColor
        button.titleLabel!.font = Fonts.boldOpenSans(ofSize: 13)
        let image = UIImage(named: "ic_unblock_chat")?.scaled(to: CGSize(width: 18, height: 18))
        button.setImage(image, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 5).mirrorForInAppLanguage
        button.addTarget(self, action: #selector(unblockButtonTapped), for: .touchUpInside)
        return button
    }()
    
    lazy var clearChatAndUnblockButtonStackView: UIStackView = {
        let result: UIStackView = UIStackView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.axis = .horizontal
        result.alignment = .center
        result.distribution = .fillEqually
        result.spacing = 9
        return result
    }()
    
    lazy var blockedBannerView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = .clear
        return stackView
    }()
    
    lazy var blockedBannerLabel: UILabel = {
        let result = PaddingLabel()
        result.textColor = Colors.titleColor
        result.font = Fonts.regularOpenSans(ofSize: 10)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.backgroundColor = Colors.incomingMessageColor
        result.paddingTop = 6
        result.paddingBottom = 6
        result.paddingLeft = 16
        result.paddingRight = 16
        result.layer.cornerRadius = 13
        result.layer.masksToBounds = true
        return result
    }()
    
    lazy var backgroundViewForClearChatAndUnblockButtonStackView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = Colors.mainBackGroundColor2
        return stackView
    }()
    
    lazy var callView: CallView = {
        let result = CallView()
        result.backgroundColor = Colors.bothGreenColor
        result.set(.height, to: 32)
        return result
    }()
    
    lazy var openURLView: UIView = {
        let View = UIView()
        View.translatesAutoresizingMaskIntoConstraints = false
        View.backgroundColor = Colors.smallBackGroundColor
        View.layer.borderWidth = 1
        View.layer.borderColor = Colors.borderColorNew.cgColor
        View.layer.cornerRadius = 20
        View.tag = 5555
        return View
    }()
    
    lazy var openURLViewTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.titleColor3
        result.font = Fonts.extraBoldOpenSans(ofSize: 16)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.text = NSLocalizedString("OPEN_URL", comment: "")
        return result
    }()
    
    lazy var openURLViewSubTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.titleColor
        result.font = Fonts.regularOpenSans(ofSize: 14)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.text = String(format: NSLocalizedString("OPEN_URL_CONFIRMATION", comment: ""))
        result.numberOfLines = 0
        result.textAlignment = .center
        result.lineBreakMode = .byWordWrapping
        return result
    }()
    
    lazy var openURLViewOpenButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("OPEN", comment: ""), for: .normal)
        button.layer.cornerRadius = 26
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.bothGreenColor
        button.titleLabel!.font = Fonts.boldOpenSans(ofSize: 16)
        button.setTitleColor(Colors.bothWhiteColor, for: .normal)
        button.addTarget(self, action: #selector(openURLViewOpenButtonTapped), for: .touchUpInside)
        let image = UIImage(named: "ic_openUrl")
        button.setImage(image, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -8, bottom: 0, right: 0).mirrorForInAppLanguage
        return button
    }()
    
    lazy var openURLViewCopyButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("COPY", comment: ""), for: .normal)
        button.layer.cornerRadius = 26
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.homeScreenFloatingbackgroundColor
        button.titleLabel!.font = Fonts.boldOpenSans(ofSize: 16)
        button.setTitleColor(Colors.titleColor3, for: .normal)
        button.addTarget(self, action: #selector(openURLViewCopyButtonTapped), for: .touchUpInside)
        let image = UIImage(named: "ic_coprUrl")
        button.setImage(image, for: .normal)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -8, bottom: 0, right: 0).mirrorForInAppLanguage
        return button
    }()
    
    lazy var openURLViewStackView: UIStackView = {
        let result: UIStackView = UIStackView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.axis = .horizontal
        result.alignment = .center
        result.distribution = .fillEqually
        result.spacing = 7
        result.isLayoutMarginsRelativeArrangement = true
        return result
    }()
    
    lazy var openURLViewCloseButton: UIButton = {
        let button = UIButton()
        button.setTitle("", for: .normal)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = .clear
        button.setBackgroundImage(UIImage(named: "ic_closeNew"), for: .normal)
        button.addTarget(self, action: #selector(openURLViewCloseButtonTapped), for: .touchUpInside)
        return button
    }()
    
    var urlToOpen: URL?
    
    
    /// View didload
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Nav bar
        setUpNavBarStyle()
        navigationItem.titleView = titleView
        updateNavBarButtons()
        
        view.backgroundColor = Colors.cancelButtonBackgroundColor
        
        view.addSubview(messagesTableView)
        tableViewTopConstraint = messagesTableView.pin(.top, to: .top, of: view, withInset: 14)
        messagesTableView.pin(.bottom, to: .bottom, of: view, withInset: 0)
        messagesTableView.pin(.leading, to: .leading, of: view, withInset: 0)
        messagesTableView.pin(.trailing, to: .trailing, of: view, withInset: 0)
        messagesTableView.layer.cornerRadius = 20
        messagesTableView.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMinXMinYCorner]
        
        view.addSubview(callView)
        callView.pin(.top, to: .top, of: view, withInset: 14)
        callView.pin(.leading, to: .leading, of: view, withInset: 0)
        callView.pin(.trailing, to: .trailing, of: view, withInset: 0)
        callView.isHidden = true
        
        // Message requests view & scroll to bottom
        view.addSubview(scrollButton)
        view.addSubview(messageRequestView)
        
        CustomSlideView.isFromExpandAttachment = false
        //Save Receipent Address fun developed In Local
        self.saveReceipeinetAddressOnAndOff()
                
        messageRequestView.addSubview(messageRequestTitleLabel)
        messageRequestView.addSubview(messageRequestDescriptionLabel)
        messageRequestView.addSubview(messageRequestAcceptButton)
        messageRequestView.addSubview(messageRequestDeleteButton)
        scrollButton.pin(.trailing, to: .trailing, of: view, withInset: -20)
        messageRequestView.pin(.leading, to: .leading, of: view, withInset: 14)
        messageRequestView.pin(.trailing, to: .trailing, of: view, withInset: -14)
        self.messageRequestsViewBotomConstraint = messageRequestView.pin(.bottom, to: .bottom, of: view, withInset: -10)
        self.scrollButtonBottomConstraint = scrollButton.pin(.bottom, to: .bottom, of: view, withInset: -16)
        self.scrollButtonBottomConstraint?.isActive = false // Note: Need to disable this to avoid a conflict with the other bottom constraint
        self.scrollButtonMessageRequestsBottomConstraint = scrollButton.pin(.bottom, to: .top, of: messageRequestView, withInset: -16)
        self.scrollButtonMessageRequestsBottomConstraint?.isActive = thread.isMessageRequest()
        self.scrollButtonBottomConstraint?.isActive = !thread.isMessageRequest()
        
        messageRequestTitleLabel.pin(.top, to: .top, of: messageRequestView, withInset: 20)
        messageRequestTitleLabel.pin(.leading, to: .leading, of: messageRequestView, withInset: 25)
        messageRequestTitleLabel.pin(.trailing, to: .trailing, of: messageRequestView, withInset: -25)
        messageRequestDescriptionLabel.pin(.top, to: .bottom, of: messageRequestTitleLabel, withInset: 9)
        messageRequestDescriptionLabel.pin(.leading, to: .leading, of: messageRequestView, withInset: 25)
        messageRequestDescriptionLabel.pin(.trailing, to: .trailing, of: messageRequestView, withInset: -25)
        messageRequestDeleteButton.pin(.top, to: .bottom, of: messageRequestDescriptionLabel, withInset: 20)
        messageRequestDeleteButton.pin(.leading, to: .leading, of: messageRequestView, withInset: 17)
        messageRequestDeleteButton.pin(.bottom, to: .bottom, of: messageRequestView, withInset: -13)
        messageRequestDeleteButton.set(.height, to: 52)
        messageRequestAcceptButton.pin(.top, to: .bottom, of: messageRequestDescriptionLabel, withInset: 20)
        messageRequestAcceptButton.pin(.leading, to: .trailing, of: messageRequestDeleteButton, withInset: UIDevice.current.isIPad ? Values.iPadButtonSpacing : 7)
        messageRequestAcceptButton.pin(.trailing, to: .trailing, of: messageRequestView, withInset: -17)
        messageRequestAcceptButton.pin(.bottom, to: .bottom, of: messageRequestView, withInset: -13)
        messageRequestAcceptButton.set(.width, to: .width, of: messageRequestDeleteButton)
        messageRequestAcceptButton.set(.height, to: 52)
        // Unread count view
        view.addSubview(unreadCountView)
        unreadCountView.addSubview(unreadCountLabel)
        unreadCountLabel.pin(.top, to: .top, of: unreadCountView)
        unreadCountLabel.pin(.bottom, to: .bottom, of: unreadCountView)
        unreadCountView.pin(.leading, to: .leading, of: unreadCountLabel, withInset: -4)
        unreadCountView.pin(.trailing, to: .trailing, of: unreadCountLabel, withInset: 4)
        unreadCountView.centerYAnchor.constraint(equalTo: scrollButton.topAnchor).isActive = true
        unreadCountView.center(.horizontal, in: scrollButton)
        updateUnreadCountView()
                
        // Notifications
        let notificationCenter = NotificationCenter.default
        notificationCenter.addObserver(self, selector: #selector(handleKeyboardWillChangeFrameNotification(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handleKeyboardWillHideNotification(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(refreshBottomInsetFromInputBar), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(refreshBottomInsetFromInputBar), name: UIResponder.keyboardDidHideNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handleAudioDidFinishPlayingNotification(_:)), name: .SNAudioDidFinishPlaying, object: nil)
        notificationCenter.addObserver(self, selector: #selector(addOrRemoveBlockedBanner), name: .contactBlockedStateChanged, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handleGroupUpdatedNotification), name: .groupThreadUpdated, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handleMessageSentStatusChanged), name: .messageSentStatusDidChange, object: nil)
        notificationCenter.addObserver(self, selector: #selector(cancelVoiceMessageRecordingWhenDeviceLock), name: Notification.Name("cancelVoiceMessageRecordingWhenDeviceLock"), object: nil)
                
        notificationCenter.addObserver(self, selector: #selector(connectingCallHideViewTapped), name: .connectingCallHideViewNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(connectingCallTapToReturnToTheCall), name: .callConnectingTapNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(unblock), name: .unblockContactNotification, object: nil)
                
        // Mentions
        MentionsManager.populateUserPublicKeyCacheIfNeeded(for: thread.uniqueId!)
        // Draft
        var draft = ""
        Storage.read { transaction in
            draft = self.thread.currentDraft(with: transaction)
        }
        if !draft.isEmpty {
            snInputView.text = draft
        }
        
        // Update the input state if this is a contact thread
        if let contactThread: TSContactThread = thread as? TSContactThread {
            let contact: Contact? = Storage.shared.getContact(with: contactThread.contactBChatID())
            // BeldexAddress view in Conversation Page (Get from DB)
            if contact?.beldexAddress != nil {
                let belexAddress = contact?.beldexAddress
            }
            // If the contact doesn't exist yet then it's a message request without the first message sent
            // so only allow text-based messages
            self.snInputView.setEnabledMessageTypes(
                (thread.isNoteToSelf() || contact?.didApproveMe == true || thread.isMessageRequest() || contact?.bchatID == bchat_report_IssueID ?
                    .all : .textOnly
                ),
                message: nil
            )
        }
        
        // Update member count if this is a V2 open group
        if let v2OpenGroup = Storage.shared.getV2OpenGroup(for: thread.uniqueId!) {
            OpenGroupAPIV2.getMemberCount(for: v2OpenGroup.room, on: v2OpenGroup.server).retainUntilComplete()
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(hideOrShowInputViewAction(_:)), name: .showInputViewNotification, object: nil)
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(self.callViewTapped(_:)))
        tap.cancelsTouchesInView = false
        callView.addGestureRecognizer(tap)
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
            
        if !NetworkReachabilityStatus.isConnectedToNetworkSignal() {
            self.showToast(message: NSLocalizedString("CHECK_INTERNET_CONNECTION", comment: ""), seconds: 1.0)
        }

        updateNavBarButtons()
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.1) {
            CustomSlideView.isFromExpandAttachment = false
        }
        self.saveReceipeinetAddressOnAndOff()
        snInputView.isHidden = false
        recoverInputView()
        self.showInputAccessoryView()
        self.isInputViewShow = true
        hideInputViewForBlockedContact()
        refreshBottomInsetFromInputBar()
        
        if AppEnvironment.shared.callManager.currentCall == nil {
            callView.isHidden = true
        } else {
            callView.isHidden = false
        }
        
        NotificationCenter.default.removeObserver(self, name: UIApplication.userDidTakeScreenshotNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sendScreenshotNotificationIfNeeded), name: UIApplication.userDidTakeScreenshotNotification, object: nil)
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        highlightFocusedMessageIfNeeded()
        if wasAtBottomBeforeDisappear {
            wasAtBottomBeforeDisappear = false
            DispatchQueue.main.async { [weak self] in
                self?.scrollToBottom(isAnimated: false)
            }
        }
        didFinishInitialLayout = true
        markAllAsRead()
        recoverInputView()
        refreshBottomInsetFromInputBar()
        DispatchQueue.main.async { [weak self] in
            self?.refreshBottomInsetFromInputBar()
        }
        if backAPI == true {
            DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.1) {
                CustomSlideView.isFromExpandAttachment = false
            }
            navigationController?.navigationBar.isHidden = false
            snInputView.isUserInteractionEnabled = true
        }
        
        if #available(iOS 26.0, *) {
            navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = false
        } else {
            // Fallback on earlier versions
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        self.backAPI = false
        wasAtBottomBeforeDisappear = isCloseToBottom
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.1) {
            CustomSlideView.isFromExpandAttachment = false
        }
        hideAttachmentExpandedButtons()
        bottomConstraintOfAttachmentButton = 4
        resetAttachmentOptions()
        view.layoutIfNeeded()
        hideOpenURLView()
        NotificationCenter.default.removeObserver(self, name: UIApplication.userDidTakeScreenshotNotification, object: nil)
        
        // end voice recording
        if isAudioRecording {
            endVoiceMessageRecording()
        }
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        
        isAudioRecording = false
        let text = snInputView.text
        Storage.write { transaction in
            self.thread.setDraft(text, transaction: transaction)
        }
        mediaCache.removeAllObjects()
        self.resignFirstResponder()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        if !didFinishInitialLayout {
            // Scroll to the last unread message if possible; otherwise scroll to the bottom.
            // When the unread message count is more than the number of view items of a page,
            // the screen will scroll to the bottom instead of the first unread message.
            // unreadIndicatorIndex is calculated during loading of the viewItems, so it's
            // supposed to be accurate.
            DispatchQueue.main.async {
                if let focusedMessageID = self.focusedMessageID {
                    self.scrollToInteraction(with: focusedMessageID, isAnimated: false, highlighted: true)
                } else {
                    let firstUnreadMessageIndex = self.viewModel.viewState.unreadIndicatorIndex?.intValue
                    ?? (self.viewItems.count - self.unreadViewItems.count)
                    if self.initialUnreadCount > 0, let viewItem = self.viewItems[ifValid: firstUnreadMessageIndex], let interactionID = viewItem.interaction.uniqueId {
                        self.scrollToInteraction(with: interactionID, position: .top, isAnimated: false)
                        self.unreadCountView.alpha = self.scrollButton.alpha
                    } else {
                        self.scrollToBottom(isAnimated: false)
                    }
                }
                self.scrollButton.alpha = self.getScrollButtonOpacity()
            }
        }
        updateAttachmentButtonLayout()
    }
    
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        refreshBottomInsetFromInputBar()
    }
    
    override func appDidBecomeActive(_ notification: Notification) {
        
        if AppEnvironment.shared.callManager.currentCall == nil && isInputViewShow && !thread.isBlocked() {
            recoverInputView()
            snInputView.isHidden = false
            restoreBottomInsetAfterInputBarShown()
        } else {
            snInputView.isHidden = true
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc func callViewTapped(_ sender: UITapGestureRecognizer? = nil) {
        showCallScreen()
    }    
    
    @objc func handleCallDeclineTapped(_ sender: UITapGestureRecognizer? = nil) {
        if let call = AppEnvironment.shared.callManager.currentCall {
            AppEnvironment.shared.callManager.endCall(call) { error in
                if let _ = error {
                    call.endBChatCall()
                    AppEnvironment.shared.callManager.reportCurrentCallEnded(reason: nil)
                }
            }
        }
    }
    
    @objc func connectingCallHideViewTapped(notification: NSNotification) {
        hideCallView()
    }
    
    @objc func connectingCallTapToReturnToTheCall(notification: NSNotification) {
        showCallView()
    }
    
    func showCallView() {
        DispatchQueue.main.async {
            UIView.animate(withDuration: 1.0,
                           delay: 0.0,
                           usingSpringWithDamping: 0.9,
                           initialSpringVelocity: 1,
                           options: [],
                           animations: {
                
                self.tableViewTopConstraint.isActive = false
                self.tableViewTopConstraint = self.messagesTableView.pin(.top, to: .top, of: self.view, withInset: 14 + 43)
                self.callView.isHidden = false
            }, completion: nil)
        }
    }
    
    func hideCallView() {
        DispatchQueue.main.async {
            UIView.animate(withDuration: 1.0,
                           delay: 0.0,
                           usingSpringWithDamping: 0.9,
                           initialSpringVelocity: 1,
                           options: [],
                           animations: {
                
                self.tableViewTopConstraint.isActive = false
                self.tableViewTopConstraint = self.messagesTableView.pin(.top, to: .top, of: self.view, withInset: 14)
                self.callView.isHidden = true
                
            }, completion: nil)
        }
    }
    
    @objc func hideOrShowInputViewAction(_ notification: Notification) {
        snInputView.isHidden = false
        self.recoverInputView()
        self.showInputAccessoryView()
        restoreBottomInsetAfterInputBarShown()
    }
    
    /// After the input bar is shown again (e.g. after a call), redo the bottom space and keep the last message above the bar.
    func restoreBottomInsetAfterInputBarShown() {
        // The space for the bar is kept during the call, so this normally changes nothing on screen.
        // It runs straight away and without animation, only as a safety net.
        let wasNearBottom = isCloseToBottom
        keepsInputBarSpaceForCall = false
        view.layoutIfNeeded()
        refreshBottomInsetFromInputBar()
        if wasNearBottom {
            scrollToBottom(isAnimated: false)
        }
    }
    
    @objc private func cancelVoiceMessageRecordingWhenDeviceLock() {
        cancelVoiceMessageRecording()
    }
    
    func hideInputViewForBlockedContact() {
        guard let thread = thread as? TSContactThread else { return }
        if let clearChatButtonStackView = view.viewWithTag(111) {
            clearChatButtonStackView.removeFromSuperview()
        }
        if thread.isBlocked() {
            snInputView.isHidden = true
            view.addSubview(blockedBannerView)
            blockedBannerView.addSubview(backgroundViewForClearChatAndUnblockButtonStackView)
            blockedBannerView.addSubview(clearChatAndUnblockButtonStackView)
            clearChatAndUnblockButtonStackView.addArrangedSubview(clearChatButton)
            clearChatAndUnblockButtonStackView.addArrangedSubview(unblockButton)
            blockedBannerView.addSubview(blockedBannerLabel)
            blockedBannerView.tag = 111
            clearChatAndUnblockButtonStackView.tag = 111
            NSLayoutConstraint.activate([
                blockedBannerView.heightAnchor.constraint(equalToConstant: 126),
                blockedBannerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
                blockedBannerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
                blockedBannerView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0),
                backgroundViewForClearChatAndUnblockButtonStackView.heightAnchor.constraint(equalToConstant: 65),
                backgroundViewForClearChatAndUnblockButtonStackView.leadingAnchor.constraint(equalTo: blockedBannerView.leadingAnchor, constant: 0),
                backgroundViewForClearChatAndUnblockButtonStackView.trailingAnchor.constraint(equalTo: blockedBannerView.trailingAnchor, constant: 0),
                backgroundViewForClearChatAndUnblockButtonStackView.bottomAnchor.constraint(equalTo: blockedBannerView.bottomAnchor, constant: 0),
                clearChatButton.heightAnchor.constraint(equalToConstant: 47),
                unblockButton.heightAnchor.constraint(equalToConstant: 47),
                clearChatAndUnblockButtonStackView.leadingAnchor.constraint(equalTo: blockedBannerView.leadingAnchor, constant: 14),
                clearChatAndUnblockButtonStackView.trailingAnchor.constraint(equalTo: blockedBannerView.trailingAnchor, constant: -14),
                clearChatAndUnblockButtonStackView.bottomAnchor.constraint(equalTo: blockedBannerView.bottomAnchor, constant: -18),
                blockedBannerLabel.heightAnchor.constraint(equalToConstant: 26),
                blockedBannerLabel.topAnchor.constraint(equalTo: blockedBannerView.topAnchor),
                blockedBannerLabel.centerXAnchor.constraint(equalTo: blockedBannerView.centerXAnchor),
                blockedBannerLabel.leadingAnchor.constraint(greaterThanOrEqualTo: blockedBannerView.leadingAnchor, constant: 12),
                blockedBannerLabel.trailingAnchor.constraint(lessThanOrEqualTo: blockedBannerView.trailingAnchor, constant: -12),
            ])
            let userName = Storage.shared.getContact(with: thread.contactBChatID())?.displayName(for: Contact.Context.regular) ?? NSLocalizedString("COMMON_ANONYMOUS", comment: "")
            blockedBannerLabel.text = String(format: NSLocalizedString("CONVERSATION_YOU_BLOCKED_FORMAT", comment: ""), userName)
        }
    }
        
    func saveReceipeinetAddressOnAndOff(){
        if SaveUserDefaultsData.SaveReceipeinetSwitch == true {
            recipientAddressON = true
        } else {
            recipientAddressON = false
        }
    }
    
    /// Clear Chat function
    @objc func clearChat() {
        delete(thread)
    }
    
    @objc func clearChatButtonTapped() {
        // show confirmation modal
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: .clearChat,
                title: NSLocalizedString("CONVERSATION_DELETE_CHAT_TITLE", comment: ""),
                body: .text(NSLocalizedString("CONVERSATION_DELETE_CHAT_CONFIRM", comment: "")),
                showCondition: .disabled,
                confirmTitle: NSLocalizedString("DELETE", comment: ""),
                onConfirm: { _ in
                    self.clearChat()
                }, dismissHandler: {
                    debugPrint("clear chat popup closed")
                }
            )
        )
        present(confirmationModal, animated: true, completion: nil)
    }
    
    @objc func unblockButtonTapped() {
        showBlockedNUnblockedPopup(true)
    }
    
    /// Delete Chat
    private func delete(_ thread: TSThread) {
        guard let thread = thread as? TSContactThread else { return }
        Storage.write { transaction in
            Storage.shared.cancelPendingMessageSendJobs(for: thread.uniqueId!, using: transaction)
            thread.removeAllThreadInteractions(with: transaction)
            thread.remove(with: transaction)
        }
    }
    
    
    // Show open url view
    func showOpenURLView() {
        snInputView.resignFirstResponder()
        snInputView.isHidden = true
        removeOpenURLViewIfAvailable()
        view.addSubview(openURLView)
        openURLView.addSubViews(openURLViewTitleLabel, openURLViewSubTitleLabel, openURLViewCloseButton, openURLViewStackView)
        openURLViewStackView.addArrangedSubview(openURLViewCopyButton)
        openURLViewStackView.addArrangedSubview(openURLViewOpenButton)
        
        let string = String(format: NSLocalizedString("OPEN_URL_CONFIRMATION", comment: "")) + "\n" + urlToOpen!.absoluteString
        let attributedString = NSMutableAttributedString(string: string)
        let boldFontAttribute: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: Fonts.boldOpenSans(ofSize: 14)]
        attributedString.addAttributes(boldFontAttribute, range: (string as NSString).range(of: urlToOpen!.absoluteString))
        openURLViewSubTitleLabel.attributedText = attributedString
        
        NSLayoutConstraint.activate([
            openURLView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            openURLView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            openURLView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            openURLView.heightAnchor.constraint(equalToConstant: 219),
            
            openURLViewCloseButton.heightAnchor.constraint(equalToConstant: 22),
            openURLViewCloseButton.widthAnchor.constraint(equalToConstant: 22),
            openURLViewCloseButton.topAnchor.constraint(equalTo: openURLView.topAnchor, constant: 15),
            openURLViewCloseButton.trailingAnchor.constraint(equalTo: openURLView.trailingAnchor, constant: -15),
            
            openURLViewTitleLabel.topAnchor.constraint(equalTo: openURLView.topAnchor, constant: 19),
            openURLViewTitleLabel.centerXAnchor.constraint(equalTo: openURLView.centerXAnchor),
            
            openURLViewSubTitleLabel.topAnchor.constraint(equalTo: openURLViewTitleLabel.bottomAnchor, constant: 10),
            openURLViewSubTitleLabel.leadingAnchor.constraint(equalTo: openURLView.leadingAnchor, constant: 30),
            openURLViewSubTitleLabel.trailingAnchor.constraint(equalTo: openURLView.trailingAnchor, constant: -30),
            
            openURLViewStackView.heightAnchor.constraint(equalToConstant: 52),
            openURLViewOpenButton.heightAnchor.constraint(equalToConstant: 52),
            openURLViewCopyButton.heightAnchor.constraint(equalToConstant: 52),
            
            openURLViewStackView.topAnchor.constraint(equalTo: openURLViewSubTitleLabel.bottomAnchor, constant: 21),
            openURLViewStackView.leadingAnchor.constraint(equalTo: openURLView.leadingAnchor, constant: 16),
            openURLViewStackView.trailingAnchor.constraint(equalTo: openURLView.trailingAnchor, constant: -16),
            openURLViewStackView.bottomAnchor.constraint(equalTo: openURLView.bottomAnchor, constant: -15),
        ])
    }
    
    func hideOpenURLView() {
        snInputView.isHidden = false
        removeOpenURLViewIfAvailable()
    }
    
    func removeOpenURLViewIfAvailable() {
        if let openURLView = self.view.viewWithTag(5555) {
            openURLView.removeFromSuperview()
        }
    }
    
    @objc func openURLViewCloseButtonTapped() {
        hideOpenURLView()
    }
    
    @objc func openURLViewOpenButtonTapped() {
        hideOpenURLView()
        UIApplication.shared.open(urlToOpen!, options: [:], completionHandler: nil)
    }
    
    @objc func openURLViewCopyButtonTapped() {
        hideOpenURLView()
        UIPasteboard.general.string = urlToOpen!.absoluteString
        showToast(message: NSLocalizedString("COPIED_TO_CLIPBOARD", comment: ""), seconds: 1.0)
    }
    
    
    // MARK: - Table View Data Source
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return viewItems.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        
        let viewItem = viewItems[indexPath.row]
        if let message = viewItem.interaction as? TSInfoMessage, message.messageType == .call {
            if message.callState == .outgoing {
                let cell = tableView.dequeueReusableCell(withIdentifier: OutgoingCallTableViewCell.identifier) as! OutgoingCallTableViewCell
                cell.delegate = self
                cell.thread = thread
                cell.viewItem = viewItem
                return cell
            } else {
                let cell = tableView.dequeueReusableCell(withIdentifier: CallTableViewCell.identifier) as! CallTableViewCell
                cell.delegate = self
                cell.thread = thread
                cell.viewItem = viewItem
                return cell
            } 
        } else {
            let cell = tableView.dequeueReusableCell(withIdentifier: MessageCell.getCellType(for: viewItem).identifier) as! MessageCell
            cell.delegate = self
            cell.thread = thread
            cell.viewItem = viewItem
            return cell
        }
    }
    
    // MARK: - Table View Delegate
    
    func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }
    
    // MARK: Updating
    
    func updateNavBarButtons() {
        self.disappearingMessagesConfiguration = OWSDisappearingMessagesConfiguration.fetch(uniqueId: self.thread.uniqueId!)
        if self.disappearingMessagesConfiguration == nil {
            self.disappearingMessagesConfiguration = OWSDisappearingMessagesConfiguration(uniqueId: self.thread.uniqueId)
        }
        navigationItem.hidesBackButton = isShowingSearchUI
        // get profile image
        self.navigationItem.leftItemsSupplementBackButton = true
        if let contactThread: TSContactThread = (thread as? TSContactThread) {
            let publicKey = contactThread.contactBChatID()
            let button: UIButton = UIButton(type: .custom)
            button.widthAnchor.constraint(equalToConstant: 36).isActive = true
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
            button.setImage(getProfilePicture(of: 36, for: publicKey), for: .normal)
            button.frame = CGRectMake(0, 0, 36, 36)
            button.layer.cornerRadius = 18
            button.layer.masksToBounds = true
            button.layer.borderColor = Colors.bothGreenColor.cgColor

            lazy var verifiedImageView: UIImageView = {
                let result = UIImageView()
                result.set(.width, to: 18)
                result.set(.height, to: 18)
                result.contentMode = .center
                result.image = UIImage(named: "ic_verified_image")
                return result
            }()
            
            lazy var outerView: UIView = {
                let View = UIView()
                View.translatesAutoresizingMaskIntoConstraints = false
                View.backgroundColor = .clear
                View.widthAnchor.constraint(equalToConstant: 36).isActive = true
                View.heightAnchor.constraint(equalToConstant: 36).isActive = true
                return View
            }()
            outerView.addSubViews(button, verifiedImageView)
            // For BNS Verified User
            verifiedImageView.pin(.trailing, to: .trailing, of: outerView, withInset: 2)
            verifiedImageView.pin(.bottom, to: .bottom, of: outerView, withInset: 1)
            
            let contact: Contact? = Storage.shared.getContact(with: publicKey)
            if let _ = contact, let isBnsUser = contact?.isBnsHolder {
                button.layer.borderWidth = isBnsUser ? Values.borderThickness : 0
                verifiedImageView.isHidden = isBnsUser ? false : true
            } else {
                verifiedImageView.isHidden = true
            }

            let barButton = UIBarButtonItem(customView: outerView)
            self.navigationItem.leftBarButtonItem = barButton
            
            button.addTarget(self, action: #selector(handleProfileTap), for: .touchUpInside)
        } else {
            let iconImageView = ProfilePictureView()
            let profilePictureViewSize = CGFloat(36)
            iconImageView.set(.width, to: profilePictureViewSize)
            iconImageView.set(.height, to: profilePictureViewSize)
            iconImageView.size = profilePictureViewSize
            iconImageView.layer.masksToBounds = true
            iconImageView.layer.cornerRadius = 18
            iconImageView.update(for: self.thread)
            
            let button: UIButton = UIButton(type: UIButton.ButtonType.custom)
            button.widthAnchor.constraint(equalToConstant: 36).isActive = true
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
            button.frame = CGRectMake(0, 0, 36, 36)
            button.layer.cornerRadius = 18
            button.layer.masksToBounds = true
            if let thread = thread as? TSGroupThread {
                if thread.groupModel.groupType == .closedGroup {
                    button.addSubview(iconImageView)
                    iconImageView.pin(to: button)
                } else {
                    button.setImage(iconImageView.getProfilePicture(), for: .normal)
                }
            }
            
            lazy var outerView: UIView = {
                let View = UIView()
                View.translatesAutoresizingMaskIntoConstraints = false
                View.backgroundColor = .clear
                View.widthAnchor.constraint(equalToConstant: 36).isActive = true
                View.heightAnchor.constraint(equalToConstant: 36).isActive = true
                return View
            }()
            
            lazy var secretGroupImageView: UIImageView = {
                let result = UIImageView()
                result.set(.width, to: 16)
                result.set(.height, to: 16)
                result.contentMode = .scaleAspectFit
                result.image = UIImage(named: "ic_secretGroupSmall")
                return result
            }()
            secretGroupImageView.isHidden = true
            if let thread = thread as? TSGroupThread {
                if thread.groupModel.groupType == .closedGroup {
                    secretGroupImageView.isHidden = false
                }
            }
            outerView.addSubViews(button, secretGroupImageView)
            
            secretGroupImageView.pin(.trailing, to: .trailing, of: outerView, withInset: -1)
            secretGroupImageView.pin(.bottom, to: .bottom, of: outerView, withInset: 3)
            
            let barButton = UIBarButtonItem(customView: outerView)
            self.navigationItem.leftBarButtonItem = barButton
            
            let tap = UITapGestureRecognizer(target: self, action: #selector(self.handleProfileTap(_:)))
            iconImageView.addGestureRecognizer(tap)
            iconImageView.isUserInteractionEnabled = true
            
        }
        
        if isShowingSearchUI {
            navigationItem.leftBarButtonItem = nil
            navigationItem.rightBarButtonItems = []
        }
        else {
            var rightBarButtonItems: [UIBarButtonItem] = []
            let disappearMessageButton = UIButton(type: .custom)
            if let contactThread: TSContactThread = thread as? TSContactThread {
                // Don't show the settings button for message requests
                if let contact: Contact = Storage.shared.getContact(with: contactThread.contactBChatID()), contact.isApproved, contact.didApproveMe {
                    
                    let shouldShowCallButton = BChatCall.isEnabled && !thread.isNoteToSelf() && !thread.isMessageRequest()
                    if shouldShowCallButton {
                        let callBtn = UIButton(type: .custom)
                        callBtn.frame = CGRect(x: 0.0, y: 0.0, width: 28, height: 28)
                        callBtn.setImage(UIImage(named:"ic_call"), for: .normal)
                        callBtn.addTarget(self, action: #selector(startCall), for: .touchUpInside)
                        let callBarItem = UIBarButtonItem(customView: callBtn)
                        rightBarButtonItems.append(callBarItem)
                    }
                    if (disappearingMessagesConfiguration!.isEnabled) {
                        
                        disappearMessageButton.frame = CGRect(x: 0.0, y: 0.0, width: 28, height: 28)
                        disappearMessageButton.setImage(UIImage(named:"ic_disappearMessage"), for: .normal)
                        disappearMessageButton.addTarget(self, action: #selector(handleProfileTap), for: .touchUpInside)
                        let disappearMessageButtonBarItem = UIBarButtonItem(customView: disappearMessageButton)
                        rightBarButtonItems.append(disappearMessageButtonBarItem)
                    }
                }
            }
            else {
                
                if let thread = thread as? TSGroupThread, thread.groupModel.groupType == .closedGroup {
                    if (disappearingMessagesConfiguration!.isEnabled) {
                        disappearMessageButton.frame = CGRect(x: 0.0, y: 0.0, width: 28, height: 28)
                        disappearMessageButton.setImage(UIImage(named:"ic_disappearMessage"), for: .normal)
                        disappearMessageButton.addTarget(self, action: #selector(handleProfileTap), for: .touchUpInside)
                        let disappearMessageButtonBarItem = UIBarButtonItem(customView: disappearMessageButton)
                        rightBarButtonItems.append(disappearMessageButtonBarItem)
                    }
                }
            }
            navigationItem.rightBarButtonItems = rightBarButtonItems
        }
    }
    
    @objc func handleProfileTap(_ sender: UITapGestureRecognizer) {
        handleTitleViewTapped()
    }
    
    internal func highlightFocusedMessageIfNeeded() {
        if let indexPath = focusedMessageIndexPath, let cell = messagesTableView.cellForRow(at: indexPath) as? VisibleMessageCell {
            cell.highlight()
            focusedMessageIndexPath = nil
        }
    }
    
    @objc func handleKeyboardWillChangeFrameNotification(_ notification: Notification) {
        
        guard let userInfo = notification.userInfo,
              let keyboardFrame =
                userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        
        let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25
        let curveValue = userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int ?? 7
        let options = UIView.AnimationOptions(rawValue: UInt(curveValue << 16))
        let keyboardFrameInView = view.convert(keyboardFrame, from: nil)
        
        var keyboardHeight: CGFloat
        if keyboardFrameInView.intersects(view.bounds) {
            keyboardHeight = max(0, view.bounds.maxY - keyboardFrameInView.minY)
        } else {
            keyboardHeight = 0
        }
        
        self.isKeyboardPresented = keyboardHeight > 0
        self.lastKeyboardOverlap = keyboardHeight
        
        let safeBottom = view.safeAreaInsets.bottom
        let insetBottom = max(70, keyboardHeight - safeBottom)
        let offset = insetBottom > 0 ? insetBottom + Values.veryLargeSpacing : Values.mediumSpacing
        let newInset = offset + Values.mediumSpacing
        
        // If the last message was in view before the keyboard moved, keep it in view after.
        // Checked before the inset changes; skipped if the space doesn't change (e.g. repeated notifications).
        let shouldStickToBottom = isScrolledToBottom && abs(messagesTableView.contentInset.bottom - newInset) > 0.5
        
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.messageRequestsViewBotomConstraint?.constant = -offset
            self.scrollButtonBottomConstraint?.constant = -offset
            self.messagesTableView.contentInset.bottom = newInset
            
            self.view.layoutIfNeeded()
            
            // Scrolling inside the animation block makes the list move up together with the keyboard.
            if shouldStickToBottom {
                self.scrollToBottom(isAnimated: false)
            }
        }
    }
    
    @objc func handleKeyboardWillHideNotification(_ notification: Notification) {
        
        guard let userInfo = notification.userInfo else { return }
        let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25
        let curveValue = userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int ?? 7
        let options = UIView.AnimationOptions(rawValue: UInt(curveValue << 16))
        
        self.isKeyboardPresented = false
        self.lastKeyboardOverlap = 0
        // Don't measure here: the bar is still at the top of the keyboard. Use the bar-only value; keyboardDidHide re-measures.
        let restingOffset = (hasVisibleInputBar || isInputBarHiddenForCall) ? 70 + Values.veryLargeSpacing : Values.mediumSpacing
        
        UIView.animate(
            withDuration: duration,
            delay: 0,
            options: options,
            animations: { [weak self] in
                guard let self else { return }
                
                // Keyboard hidden, but the input bar is still on screen → keep room for it
                self.scrollButtonBottomConstraint?.constant = -restingOffset
                self.messageRequestsViewBotomConstraint?.constant = -restingOffset
                self.messagesTableView.contentInset.bottom = restingOffset + Values.mediumSpacing
                
                let scrollButtonOpacity = self.getScrollButtonOpacity()
                self.scrollButton.alpha = scrollButtonOpacity
                self.unreadCountView.alpha = scrollButtonOpacity
                
                self.view.layoutIfNeeded()
            },
            completion: nil
        )
    }
    
    /// How much of the screen bottom the input bar (and keyboard, if open) covers, measured on screen.
    /// nil if it can't be measured (e.g. bar not in a window yet).
    private func measuredBottomObstruction() -> CGFloat? {
        guard view.window != nil,
              let bar = inputAccessoryView, bar.window != nil, !bar.isHidden, bar.bounds.height > 0 else { return nil }
        let barFrame = view.convert(bar.convert(bar.bounds, to: nil), from: nil)
        guard barFrame.intersects(view.bounds) else { return nil }
        return max(0, view.bounds.maxY - barFrame.minY)
    }

    /// True when there is an input bar the list must stay above.
    private var hasVisibleInputBar: Bool {
        guard let bar = inputAccessoryView else { return false }
        return !bar.isHidden && bar.alpha > 0
    }

    /// True while the input bar is only hidden for a call. The list keeps the bar's space, so new call cards
    /// land above the bar and nothing moves when the bar comes back.
    private var isInputBarHiddenForCall: Bool {
        guard inputAccessoryView != nil, isInputViewShow, !thread.isBlocked() else { return false }
        return keepsInputBarSpaceForCall || AppEnvironment.shared.callManager.currentCall != nil || presentedViewController is CallVC
    }

    /// Bottom offset using the same rules as handleKeyboardWillChangeFrameNotification.
    /// If measuring fails, falls back to the last keyboard value (0 = bar only), so the list always gets the resting space.
    private func currentBottomOffset() -> CGFloat {
        guard hasVisibleInputBar || isInputBarHiddenForCall else { return Values.mediumSpacing }
        let obstruction = measuredBottomObstruction() ?? lastKeyboardOverlap
        let insetBottom = max(70, obstruction - view.safeAreaInsets.bottom)
        return insetBottom + Values.veryLargeSpacing
    }

    /// True when the last message is in view (within 40 pt), so we keep it in view after the space changes.
    private var isScrolledToBottom: Bool {
        let visibleBottom = messagesTableView.contentOffset.y + messagesTableView.bounds.height - messagesTableView.contentInset.bottom
        return visibleBottom >= messagesTableView.contentSize.height - 40
    }

    /// Sets the list's bottom space, and the scroll button / message-request bar positions, from the input bar.
    @objc func refreshBottomInsetFromInputBar() {
        let offset = currentBottomOffset()
        let newInset = offset + Values.mediumSpacing
        #if DEBUG
        print("[ChatInset] measured=\(String(describing: measuredBottomObstruction())) lastKb=\(lastKeyboardOverlap) safe=\(view.safeAreaInsets.bottom) -> inset=\(newInset)")
        #endif
        guard abs(messagesTableView.contentInset.bottom - newInset) > 0.5 else { return }
        let wasAtBottom = isScrolledToBottom
        messageRequestsViewBotomConstraint?.constant = -offset
        scrollButtonBottomConstraint?.constant = -offset
        messagesTableView.contentInset.bottom = newInset
        view.layoutIfNeeded()
        if wasAtBottom { scrollToBottom(isAnimated: false) }
    }
    
    
    func conversationViewModelWillUpdate() {
        // Not currently in use
    }
    
    func conversationViewModelDidUpdate(_ conversationUpdate: ConversationUpdate) {
        guard self.isViewLoaded else { return }
        let updateType = conversationUpdate.conversationUpdateType
        guard updateType != .minor else { return } // No view items were affected
        updateNavBarButtons()
        if updateType == .reload {
            if threadStartedAsMessageRequest {
                updateNavBarButtons()   // In case the message request was approved
            }
            
            return messagesTableView.reloadData()
        }
        var shouldScrollToBottom = false
        let wasNearBottom = self.isCloseToBottom
        let lastRowIndex = self.messagesTableView.numberOfRows(inSection: 0) - 1
        let batchUpdates: () -> Void = {
            for update in conversationUpdate.updateItems! {
                switch update.updateItemType {
                    case .delete:
                        self.messagesTableView.deleteRows(at: [ IndexPath(row: Int(update.oldIndex), section: 0) ], with: .none)
                        self.audioPlayer?.stop()
                    self.audioPlayer = nil
                case .insert:
                    // Perform inserts before updates
                    self.messagesTableView.insertRows(at: [ IndexPath(row: Int(update.newIndex), section: 0) ], with: .none)
                    if update.viewItem?.interaction is TSOutgoingMessage
                        || (update.viewItem?.interaction as? TSInfoMessage)?.messageType == .call {
                        shouldScrollToBottom = true
                    } else {
                        shouldScrollToBottom = self.isCloseToBottom
                    }
                case .update:
                    self.messagesTableView.reloadRows(at: [ IndexPath(row: Int(update.oldIndex), section: 0) ], with: .none)
                    if Int(update.oldIndex) == lastRowIndex && wasNearBottom {
                        shouldScrollToBottom = true
                    }
                    if update.viewItem?.interaction.uniqueId == self.showingReactionListForMessageId {
                        NotificationCenter.default.post(name: .emojiReactsUpdated, object: nil)
                    }
                default: preconditionFailure()
                }
                
                // Update the nav items if the message request was approved
                if (update.viewItem?.interaction as? TSInfoMessage)?.messageType == .messageRequestAccepted {
                    self.updateNavBarButtons()
                }
            }
        }
        UIView.performWithoutAnimation {
            messagesTableView.performBatchUpdates(batchUpdates) { _ in
                if shouldScrollToBottom {
                    self.scrollToBottom(isAnimated: false)
                }
                self.markAllAsRead()
            }
        }
        
        // Update the input state if this is a contact thread
        if let contactThread: TSContactThread = thread as? TSContactThread {
            let contact: Contact? = Storage.shared.getContact(with: contactThread.contactBChatID())
            
            // If the contact doesn't exist yet then it's a message request without the first message sent
            // so only allow text-based messages
            self.snInputView.setEnabledMessageTypes(
                (thread.isNoteToSelf() || contact?.didApproveMe == true || thread.isMessageRequest() ?
                    .all : .textOnly
                ),
                message: nil
            )
        }
    }
    
    func conversationViewModelWillLoadMoreItems() {
        view.layoutIfNeeded()
        // The scroll distance to bottom will be restored in conversationViewModelDidLoadMoreItems
        scrollDistanceToBottomBeforeUpdate = messagesTableView.contentSize.height - messagesTableView.contentOffset.y
    }
    
    func conversationViewModelDidLoadMoreItems() {
        guard let scrollDistanceToBottomBeforeUpdate = scrollDistanceToBottomBeforeUpdate else { return }
        view.layoutIfNeeded()
        messagesTableView.contentOffset.y = messagesTableView.contentSize.height - scrollDistanceToBottomBeforeUpdate
        isLoadingMore = false
    }
    
    func conversationViewModelDidLoadPrevPage() {
        // Not currently in use
    }
    
    func conversationViewModelRangeDidChange() {
        // Not currently in use
    }
    
    func conversationViewModelDidReset() {
        // Not currently in use
    }
    
    @objc private func handleGroupUpdatedNotification() {
        thread.reload() // Needed so that thread.isCurrentUserMemberInGroup() is up to date
        reloadInputViews()
        navigationItem.titleView = titleView
    }
    @objc private func handleMessageSentStatusChanged() {
        DispatchQueue.main.async {
            guard let indexPaths = self.messagesTableView.indexPathsForVisibleRows else { return }
            var indexPathsToReload: [IndexPath] = []
            for indexPath in indexPaths {
                guard let cell = self.messagesTableView.cellForRow(at: indexPath) as? VisibleMessageCell else { continue }
                let isLast = (indexPath.item == (self.messagesTableView.numberOfRows(inSection: 0) - 1))
                guard !isLast else { continue }
                if !cell.messageStatusImageView.isHidden {
                    indexPathsToReload.append(indexPath)
                }
            }
            UIView.performWithoutAnimation {
                self.messagesTableView.reloadRows(at: indexPathsToReload, with: .none)
            }
        }
    }
    
    // MARK: General
    @objc func addOrRemoveBlockedBanner() {
        hideInputViewForBlockedContact()
    }
    
    func recoverInputView() {
        // This is a workaround for an issue where the textview is not scrollable
        // after the app goes into background and goes back in foreground.
        if !isAudioRecording {
            DispatchQueue.main.async {
                self.snInputView.text = self.snInputView.text
            }
        }
    }
    
    func markAllAsRead() {
        guard let lastSortID = viewItems.last?.interaction.sortId else { return }
        OWSReadReceiptManager.shared().markAsReadLocally(
            beforeSortId: lastSortID,
            thread: thread,
            trySendReadReceipt: !thread.isMessageRequest()
        )
        SSKEnvironment.shared.disappearingMessagesJob.cleanupMessagesWhichFailedToStartExpiringFromNow()
    }
    
    func getMediaCache() -> NSCache<NSString, AnyObject> {
        return mediaCache
    }

    func updateUnreadCountView() {
        let visibleViewItems = (messagesTableView.indexPathsForVisibleRows ?? []).map { viewItems[ifValid: $0.row] }
        for visibleItem in visibleViewItems {
            guard let index = unreadViewItems.firstIndex(where: { $0 === visibleItem }) else { continue }
            unreadViewItems.remove(at: index)
        }
        let unreadCount = unreadViewItems.count
        unreadCountLabel.text = unreadCount < 10000 ? "\(unreadCount)" : "9999+"
        let fontSize = (unreadCount < 10000) ? Values.verySmallFontSize : 8
        unreadCountLabel.font = Fonts.boldOpenSans(ofSize: fontSize)
        unreadCountView.isHidden = (unreadCount == 0)
    }
    
    func autoLoadMoreIfNeeded() {
        let isMainAppAndActive = CurrentAppContext().isMainAppAndActive
        guard isMainAppAndActive && didFinishInitialLayout && viewModel.canLoadMoreItems() && !isLoadingMore
                && messagesTableView.contentOffset.y < ConversationVC.loadMoreThreshold else { return }
        isLoadingMore = true
        viewModel.loadAnotherPageOfMessages()
    }
    
    func getScrollButtonOpacity() -> CGFloat {
        let contentOffsetY = messagesTableView.contentOffset.y
        let x = (lastPageTop - ConversationVC.bottomInset - contentOffsetY).clamp(0, .greatestFiniteMagnitude)
        let a = 1 / (ConversationVC.scrollButtonFullVisibilityThreshold - ConversationVC.scrollButtonNoVisibilityThreshold)
        return a * x
    }
    
    func groupWasUpdated(_ groupModel: TSGroupModel) {
        // Not currently in use
    }
    
    // MARK: Search
    func conversationSettingsDidRequestConversationSearch(_ conversationSettingsViewController: OWSConversationSettingsViewController) {
        showSearchUI()
        popAllConversationSettingsViews {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { // Without this delay the search bar doesn't show
                self.searchController.uiSearchController.searchBar.becomeFirstResponder()
            }
        }
    }
    
    func popAllConversationSettingsViews(completion: (() -> Void)? = nil) {

        guard let nav = navigationController else {
            completion?()
            return
        }

        let performPop = {
            nav.popToViewController(self, animated: true)

            if let coordinator = nav.transitionCoordinator {
                coordinator.animate(alongsideTransition: nil) { _ in
                    completion?()
                }
            } else {
                DispatchQueue.main.async {
                    completion?()
                }
            }
        }

        if presentedViewController != nil {
            dismiss(animated: true) {
                performPop()
            }
        } else {
            performPop()
        }
    }
    
    func showSearchUI() {
        isShowingSearchUI = true
        // Search bar
        let searchBar = searchController.uiSearchController.searchBar
        searchBar.setUpBChatStyle()
        
        let searchBarContainer = UIView()
        searchBarContainer.layoutMargins = UIEdgeInsets.zero
        searchBar.sizeToFit()
        searchBar.layoutMargins = UIEdgeInsets.zero
        searchBarContainer.set(.height, to: 44)
        searchBarContainer.set(.width, to: UIScreen.main.bounds.width - 32)
        searchBarContainer.addSubview(searchBar)
        navigationItem.titleView = searchBarContainer
        searchBar.showsCancelButton = true
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            searchBar.becomeFirstResponder()
        }
        
        // On iPad, the cancel button won't show
        // See more https://developer.apple.com/documentation/uikit/uisearchbar/1624283-showscancelbutton?language=objc
        if UIDevice.current.isIPad {
            let ipadCancelButton = UIButton()
            ipadCancelButton.setTitle(NSLocalizedString("CANCEL", comment: ""), for: .normal)
            ipadCancelButton.addTarget(self, action: #selector(hideSearchUI(_ :)), for: .touchUpInside)
            ipadCancelButton.setTitleColor(Colors.text, for: .normal)
            searchBarContainer.addSubview(ipadCancelButton)
            ipadCancelButton.pin(.trailing, to: .trailing, of: searchBarContainer)
            ipadCancelButton.autoVCenterInSuperview()
            searchBar.autoPinEdgesToSuperviewEdges(with: UIEdgeInsets.zero, excludingEdge: .trailing)
            searchBar.pin(.trailing, to: .leading, of: ipadCancelButton, withInset: -Values.smallSpacing)
        } else {
            searchBar.autoPinEdgesToSuperviewMargins()
        }
        
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = nil
        navigationItem.rightBarButtonItems = []
        
        if navigationController!.navigationBar as? OWSNavigationBar != nil{
            let navBar = navigationController!.navigationBar as! OWSNavigationBar
            navBar.stubbedNextResponder = self
        }
    }
    
    @objc func hideSearchUI(_ sender: Any? = nil) {
        if searchController.uiSearchController.isActive {
            searchController.uiSearchController.isActive = false
        }
        isShowingSearchUI = false
        searchController.uiSearchController.searchBar.searchTextField.text = ""
        navigationItem.titleView = titleView
        updateNavBarButtons()
        if navigationController!.navigationBar as? OWSNavigationBar != nil {
            let navBar = navigationController!.navigationBar as! OWSNavigationBar
            navBar.stubbedNextResponder = nil
        }
        becomeFirstResponder()
        reloadInputViews()
    }
    
    func didDismissSearchController(_ searchController: UISearchController) {
        hideSearchUI()
    }
    
    func conversationSearchController(_ conversationSearchController: ConversationSearchController, didUpdateSearchResults resultSet: ConversationScreenSearchResultSet?) {
        lastSearchedText = resultSet?.searchText
        messagesTableView.reloadData()
    }
    
    func conversationSearchController(_ conversationSearchController: ConversationSearchController, didSelectMessageId interactionID: String) {
        scrollToInteraction(with: interactionID, highlighted: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.highlightFocusedMessageIfNeeded()
        }
    }
    
    func scrollToInteraction(with interactionID: String, position: UITableView.ScrollPosition = .middle, isAnimated: Bool = true, highlighted: Bool = false) {
        guard let indexPath = viewModel.ensureLoadWindowContainsInteractionId(interactionID) else { return }
        messagesTableView.scrollToRow(at: indexPath, at: position, animated: isAnimated)
        if highlighted {
            focusedMessageIndexPath = indexPath
        }
    }
}

extension ConversationVC {
    func scrollToBottom(isAnimated: Bool) {
        guard !isUserScrolling && !viewItems.isEmpty else { return }
        messagesTableView.scrollToRow(at: IndexPath(row: viewItems.count - 1, section: 0), at: .bottom, animated: isAnimated)
        scrollButton.alpha = 0
    }
    
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        isUserScrolling = true
    }
    
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        isUserScrolling = false
    }
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        scrollButton.alpha = getScrollButtonOpacity()
        unreadCountView.alpha = scrollButton.alpha
        autoLoadMoreIfNeeded()
        updateUnreadCountView()
    }
}
