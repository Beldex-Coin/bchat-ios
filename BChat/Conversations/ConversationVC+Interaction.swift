import UIKit
import CoreServices
import Photos
import PhotosUI
import PromiseKit
import BChatUtilitiesKit
import SignalUtilitiesKit

extension ConversationVC : InputViewDelegate, MessageCellDelegate, ContextMenuActionDelegate, ScrollToBottomButtonDelegate,
                           SendMediaNavDelegate, UIDocumentPickerDelegate, AttachmentApprovalViewControllerDelegate, GifPickerViewControllerDelegate, ConversationTitleViewDelegate, ShareContactDelegate {
    
    
    func needsLayout() {
        UIView.setAnimationsEnabled(false)
        messagesTableView.beginUpdates()
        messagesTableView.endUpdates()
        UIView.setAnimationsEnabled(true)
    }

    func handleTitleViewTapped() {
        
        if self.thread is TSGroupThread {
            openSettings()
        }
        
        // Don't take the user to settings for message requests
        guard
            let contactThread: TSContactThread = thread as? TSContactThread,
            let contact: Contact = Storage.shared.getContact(with: contactThread.contactBChatID()),
            contact.isApproved,
            contact.didApproveMe
        else {
            return
        }
        
        openSettings()
    }
    
    @objc func openSettings() {
        snInputView.resignFirstResponder()
        let settingsVC = ChatSettingsVC()
        settingsVC.configure(with: thread, viewItems: viewItems, uiDatabaseConnection: OWSPrimaryStorage.shared().uiDatabaseConnection)
        settingsVC.conversationSettingsViewDelegate = self
        navigationController!.pushViewController(settingsVC, animated: true) {
            self.cancelVoiceMessageRecording()
        }
    }

    func handleScrollToBottomButtonTapped() {
        // The table view's content size is calculated by the estimated height of cells,
        // so the result may be inaccurate before all the cells are loaded. Use this
        // to scroll to the last row instead.
        let indexPath = IndexPath(row: viewItems.count - 1, section: 0)
        unreadViewItems.removeAll()
        messagesTableView.scrollToRow(at: indexPath, at: .bottom, animated: true)
        
    }
    
    // MARK: Call
    @objc func startCall(_ sender: Any?) {
        // if audio recording is on need to restrict call
        if audioRecorder != nil {
            return
        }
        snInputView.resignFirstResponder()
        guard let thread = thread as? TSContactThread else { return }
        let publicKey = thread.contactBChatID()
        let contact: Contact = Storage.shared.getContact(with: publicKey)!
        if contact.isBlocked {
            guard !showBlockedModalIfNeeded() else { return }
        } else {
            guard BChatCall.isEnabled else { return }
            if SSKPreferences.areCallsEnabled {
                requestMicrophonePermissionIfNeeded { }
                guard AVAudioSession.sharedInstance().recordPermission == .granted else { return }
                guard let contactBChatID = (thread as? TSContactThread)?.contactBChatID() else { return }
                guard AppEnvironment.shared.callManager.currentCall == nil else { return }
                let call = BChatCall(for: contactBChatID, uuid: UUID().uuidString.lowercased(), mode: .offer, outgoing: true)
                let callVC = CallVC(for: call)
                callVC.conversationVC = self
                keepsInputBarSpaceForCall = true
                hideInputAccessoryView()
                present(callVC, animated: true, completion: nil)
            } else {
                showCallPermissionModal()
            }
        }
    }
    
    func showCallPermissionModal() {
        snInputView.isHidden = true
        showCallPermissionModal {
            self.isInputViewShow = true
            self.gotoSettingsScreen()
        } onAfterClosed: {
            self.isInputViewShow = true
            self.showInputAccessoryView()
        } onModalPresented: {
            self.isInputViewShow = false
        }
    }
    
    func gotoSettingsScreen() {
        if let navController = UIWindow.keyWindow?.rootViewController as? UINavigationController {
            let settingsViewController = BChatSettingsNewVC()
            navController.pushViewController(settingsViewController, animated: true)
        }
    }

    // MARK: Blocking
    @objc func unblock() {
        guard let thread = thread as? TSContactThread else { return }
        let publicKey = thread.contactBChatID()
        UIView.animate(withDuration: 0.25, animations: {
        }, completion: { _ in
            if let contact: Contact = Storage.shared.getContact(with: publicKey) {
                Storage.shared.write(
                    with: { transaction in
                        guard let transaction = transaction as? YapDatabaseReadWriteTransaction else { return }
                        
                        contact.isBlocked = false
                        Storage.shared.setContact(contact, using: transaction)
                    },
                    completion: {
                        self.snInputView.isHidden = false
                        self.showInputAccessoryView()
                        if let clearChatButtonStackView = self.view.viewWithTag(111) {
                            clearChatButtonStackView.removeFromSuperview()
                        }
                        MessageSender.syncConfiguration(forceSyncNow: true).retainUntilComplete()
                    }
                )
            }
        })
    }

    func showBlockedModalIfNeeded() -> Bool {
        guard let thread = thread as? TSContactThread, thread.isBlocked() else { return false }
        showBlockedNUnblockedPopup(true)
        return true
    }

    // MARK: - Attachments
    
    func didPasteImageFromPasteboard(_ image: UIImage) {
        guard let imageData = image.jpegData(compressionQuality: 1.0) else { return }
        let dataSource = DataSourceValue.dataSource(with: imageData, utiType: UTType.jpeg.identifier)
        let attachment = SignalAttachment.attachment(dataSource: dataSource, dataUTI: UTType.jpeg.identifier, imageQuality: .medium)
        
        let approvalVC = AttachmentApprovalViewController.wrappedInNavController(attachments: [ attachment ], approvalDelegate: self)
        approvalVC.modalPresentationStyle = .fullScreen
        self.present(approvalVC, animated: true, completion: nil)
    }
    
    func sendMediaNavDidCancel(_ sendMediaNavigationController: SendMediaNavigationController) {
        dismiss(animated: true, completion: nil)
    }

    func sendMediaNav(_ sendMediaNavigationController: SendMediaNavigationController, didApproveAttachments attachments: [SignalAttachment], messageText: String?) {
        sendAttachments(attachments, with: messageText ?? "")
        resetMentions()
        self.snInputView.text = ""
        dismiss(animated: true) { }
    }

    func sendMediaNavInitialMessageText(_ sendMediaNavigationController: SendMediaNavigationController) -> String? {
        return snInputView.text
    }

    func sendMediaNav(_ sendMediaNavigationController: SendMediaNavigationController, didChangeMessageText newMessageText: String?) {
        snInputView.text = newMessageText ?? ""
    }

    func attachmentApproval(_ attachmentApproval: AttachmentApprovalViewController, didApproveAttachments attachments: [SignalAttachment], messageText: String?) {
        sendAttachments(attachments, with: messageText ?? "") { [weak self] in
            self?.dismiss(animated: true, completion: nil)
        }
        scrollToBottom(isAnimated: false)
        resetMentions()
        self.snInputView.text = ""
    }

    func attachmentApprovalDidCancel(_ attachmentApproval: AttachmentApprovalViewController) {
        dismiss(animated: true, completion: nil)
    }

    func attachmentApproval(_ attachmentApproval: AttachmentApprovalViewController, didChangeMessageText newMessageText: String?) {
        snInputView.text = newMessageText ?? ""
    }
    
    // MARK: - Handle button taps

    func handleCameraButtonTapped() {
        guard requestCameraPermissionIfNeeded() else { return }
        requestMicrophonePermissionIfNeeded { }
        if AVAudioSession.sharedInstance().recordPermission != .granted {
            SNLog("Proceeding without microphone access. Any recorded video will be silent.")
        }
        let sendMediaNavController = SendMediaNavigationController.showingCameraFirst()
        sendMediaNavController.sendMediaNavDelegate = self
        sendMediaNavController.modalPresentationStyle = .fullScreen
        present(sendMediaNavController, animated: true, completion: nil)
    }
    
    func handleLibraryButtonTapped() {
        requestLibraryPermissionIfNeeded { [weak self] in
            DispatchQueue.main.async {
                let sendMediaNavController = SendMediaNavigationController.showingMediaLibraryFirst()
                sendMediaNavController.sendMediaNavDelegate = self
                sendMediaNavController.modalPresentationStyle = .fullScreen
                self?.present(sendMediaNavController, animated: true, completion: nil)
            }
        }
    }
    
    func handleShareContactButtonTapped() {
        self.hideInputAccessoryView()
        let shareContactViewController = ShareContactViewController(state: .fromAttachment)
        shareContactViewController.delegate = self
        let navController = OWSNavigationController(rootViewController: shareContactViewController)
        navController.modalPresentationStyle = .fullScreen
        present(navController, animated: true) {
            self.isInputViewShow = false
        }
        self.showInputAccessoryView()
    }
    
    func handleGIFButtonTapped() {
        self.hideInputAccessoryView()
        if SSKPreferences.isGifPermissionEnabled {
            if NetworkReachabilityStatus.isConnectedToNetworkSignal() {
                let gifVC = GifPickerViewController(thread: thread)
                gifVC.delegate = self
                let navController = OWSNavigationController(rootViewController: gifVC)
                navController.modalPresentationStyle = .fullScreen
                present(navController, animated: true) {
                    self.isInputViewShow = false
                }
                self.showInputAccessoryView()
            } else {
                self.showToast(message: NSLocalizedString("CHECK_INTERNET_CONNECTION", comment: ""), seconds: 1.0)
            }
        } else {
            // show confirmation modal
            let confirmationModal: ConfirmationModal = ConfirmationModal(
                info: ConfirmationModal.Info(
                    modalType: .gifEnable,
                    title: NSLocalizedString("CONVERSATION_SEARCH_GIF", comment: ""),
                    body: .text(NSLocalizedString("CONVERSATION_GIF_METADATA_WARNING", comment: "")),
                    showCondition: .disabled,
                    confirmTitle: NSLocalizedString("OK", comment: ""),
                    onConfirm: { _ in
                        self.isInputViewShow = true
                        SSKPreferences.isGifPermissionEnabled = true
                        self.handleGIFButtonTapped()
                    }, dismissHandler: {
                        self.isInputViewShow = true
                        self.showInputAccessoryView()
                    }
                )
            )
            present(confirmationModal, animated: true, completion:  {
                self.isInputViewShow = false
            })
            return
        }
    }
    
    func handleExpandingAttachmentButtonTapped() {
        if snInputView.attachmentsButton.isExpanded {
            snInputView.hideMentionsUI()
        } else {
            inputTextViewDidChangeContent(snInputView.inputTextView)
        }
    }
    
    func didCancelGifPicker() {
        isInputViewShow = true
    }

    func gifPickerDidSelect(attachment: SignalAttachment) {
        isInputViewShow = true
        showAttachmentApprovalDialog(for: [ attachment ])
    }
    
    func handleDocumentButtonTapped() {
        snInputView.resignFirstResponder()
        // UIDocumentPickerModeImport copies to a temp file within our container.
        // It uses more memory than "open" but lets us avoid working with security scoped URLs.
        let documentPickerVC = UIDocumentPickerViewController(forOpeningContentTypes: [.item],
                                                              asCopy: true)
        documentPickerVC.delegate = self
        documentPickerVC.modalPresentationStyle = .fullScreen
        SNAppearance.switchToDocumentPickerAppearance()
        present(documentPickerVC, animated: true, completion: nil)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        SNAppearance.switchToBChatAppearance() // Switch back to the correct appearance
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        SNAppearance.switchToBChatAppearance()
        guard let url = urls.first else { return } // TODO: Handle multiple?
        let urlResourceValues: URLResourceValues
        do {
            urlResourceValues = try url.resourceValues(forKeys: [ .typeIdentifierKey, .isDirectoryKey, .nameKey ])
        } catch {
            let alert = UIAlertController(title: "BChat", message: NSLocalizedString("COMMON_AN_ERROR_OCCURRED", comment: ""), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
            return presentAlert(alert)
        }
        let type = urlResourceValues.typeIdentifier ?? UTType.data.identifier
        guard urlResourceValues.isDirectory != true else {
            DispatchQueue.main.async {
                let title = NSLocalizedString("ATTACHMENT_PICKER_DOCUMENTS_PICKED_DIRECTORY_FAILED_ALERT_TITLE", comment: "")
                let message = NSLocalizedString("ATTACHMENT_PICKER_DOCUMENTS_PICKED_DIRECTORY_FAILED_ALERT_BODY", comment: "")
                OWSAlerts.showAlert(title: title, message: message)
            }
            return
        }
        let fileName = urlResourceValues.name ?? NSLocalizedString("ATTACHMENT_DEFAULT_FILENAME", comment: "")
        guard let dataSource = DataSourcePath.dataSource(with: url, shouldDeleteOnDeallocation: false) else {
            DispatchQueue.main.async {
                let title = NSLocalizedString("ATTACHMENT_PICKER_DOCUMENTS_FAILED_ALERT_TITLE", comment: "")
                OWSAlerts.showAlert(title: title)
            }
            return
        }
        dataSource.sourceFilename = fileName
        // Although we want to be able to send higher quality attachments through the document picker
        // it's more imporant that we ensure the sent format is one all clients can accept (e.g. *not* quicktime .mov)
        guard !SignalAttachment.isInvalidVideo(dataSource: dataSource, dataUTI: type) else {
            return showAttachmentApprovalDialogAfterProcessingVideo(at: url, with: fileName)
        }
        // "Document picker" attachments _SHOULD NOT_ be resized
        let attachment = SignalAttachment.attachment(dataSource: dataSource, dataUTI: type, imageQuality: .original)
        showAttachmentApprovalDialog(for: [ attachment ])
    }

    func showAttachmentApprovalDialog(for attachments: [SignalAttachment]) {
        let navController = AttachmentApprovalViewController.wrappedInNavController(attachments: attachments, approvalDelegate: self)
        present(navController, animated: true, completion: nil)
    }

    func showAttachmentApprovalDialogAfterProcessingVideo(at url: URL, with fileName: String) {
        ModalActivityIndicatorViewController.present(fromViewController: self, canCancel: true, message: nil) { [weak self] modalActivityIndicator in
            let dataSource = DataSourcePath.dataSource(with: url, shouldDeleteOnDeallocation: false)!
            dataSource.sourceFilename = fileName
            let compressionResult: SignalAttachment.VideoCompressionResult = SignalAttachment.compressVideoAsMp4(dataSource: dataSource, dataUTI: UTType.mpeg4Movie.identifier)
            compressionResult.attachmentPromise.done { attachment in
                guard !modalActivityIndicator.wasCancelled, let attachment = attachment as? SignalAttachment else { return }
                modalActivityIndicator.dismiss {
                    if !attachment.hasError {
                        self?.showAttachmentApprovalDialog(for: [ attachment ])
                    } else {
                        self?.showErrorAlert(for: attachment, onDismiss: nil)
                    }
                }
            }.retainUntilComplete()
        }
    }
    
    // MARK: - Contact Sending
    
    func sendSharedContact(with address: [String], name: [String]) {
        sendMessage(address: address, name: name)
    }

    // MARK: - Message Sending
    
    func handleSendButtonTapped() {
        sendMessage()
    }
    
    func sendMessage(hasPermissionToSendSeed: Bool = false, address: [String]? = nil, name: [String]? = nil) {
        guard !showBlockedModalIfNeeded() else { return }
        var text = replaceMentions(in: snInputView.text.trimmingCharacters(in: .whitespacesAndNewlines))
        let thread = self.thread
        guard !text.isEmpty || address != nil else { return }
        text = getSanitizedMessage(from: text)

        if text.contains(mnemonic) && !thread.isNoteToSelf() && !hasPermissionToSendSeed {
            // Warn the user if they're about to send their seed to someone
            hideInputAccessoryView()
            // show confirmation modal
            let confirmationModal: ConfirmationModal = ConfirmationModal(
                info: ConfirmationModal.Info(
                    modalType: .ownSeedWarning,
                    title: NSLocalizedString("WARNING", comment: ""),
                    body: .text(NSLocalizedString("RECOVERY_SEED_WARNING", comment: "")),
                    showCondition: .disabled,
                    confirmTitle: NSLocalizedString("SEND", comment: ""),
                    onConfirm: { _ in
                        self.isInputViewShow = true
                        self.showInputAccessoryView()
                        self.sendMessage(hasPermissionToSendSeed: true)
                    }, dismissHandler: {
                        self.isInputViewShow = true
                        self.showInputAccessoryView()
                        return
                    }
                )
            )
            return present(confirmationModal, animated: true, completion:  {
                self.isInputViewShow = false
            })
        }
        
        //john Developed.
        let spaceCount = text.reduce(0) { $1.isWhitespace && !$1.isNewline ? $0 + 1 : $0 }
        // I have develop word count 4096 perpose logic
        if spaceCount < 0 {
            
        } else {
            if text.count == 4096 || text.count > 4096 {
                self.showToast(message: NSLocalizedString("CONVERSATION_TEXT_LIMIT_EXCEEDED", comment: ""), seconds: 1.5)
            } else {
                let thread = self.thread
                
                let sentTimestamp: UInt64 = NSDate.millisecondTimestamp()
                let message: VisibleMessage = VisibleMessage()
                message.sentTimestamp = sentTimestamp
                message.text = text
                message.quote = VisibleMessage.Quote.from(snInputView.quoteDraftInfo?.model)
                if let contactAddress = address, let contactName = name {
                    let contactNameString = try? String(data: JSONEncoder().encode(contactName), encoding: .utf8)
                    let contactAddressString = try? String(data: JSONEncoder().encode(contactAddress), encoding: .utf8)
                    message.sharedContact = VisibleMessage.SharedContact(address: contactAddressString, name: contactNameString)
                }
                
                if snInputView.quoteDraftInfo?.isSharedContact == true {
                    
                    let jsonString = message.quote?.text ?? ""
                    if let jsonData = jsonString.data(using: .utf8) {
                        do {
                            let contact = try JSONDecoder().decode(ContactWrapper.self, from: jsonData)
                            if contact.kind.type == "SharedContact" {
                                if address != nil {
                                    message.quote?.text = getJSONStrigForSharedContact(address: snInputView.viewItem?.sharedContactMessage?.address ?? "", name: snInputView.viewItem?.sharedContactMessage?.name ?? "")
                                }
                            }
                        } catch {
                            if address == nil && message.sharedContact != nil {
                                message.quote?.text = getJSONStrigForSharedContact(address: snInputView.viewItem?.sharedContactMessage?.address ?? "", name: snInputView.viewItem?.sharedContactMessage?.name ?? "")
                            }
                            if snInputView.viewItem?.sharedContactMessage?.address != nil {
                                message.quote?.text = getJSONStrigForSharedContact(address: snInputView.viewItem?.sharedContactMessage?.address ?? "", name: snInputView.viewItem?.sharedContactMessage?.name ?? "")
                            }
                            print("Failed to decode JSON: \(error)")
                        }
                    }
                    if address != nil {
                        let contactNameString = try? String(data: JSONEncoder().encode(name), encoding: .utf8)
                        let contactAddressString = try? String(data: JSONEncoder().encode(address), encoding: .utf8)
                        message.sharedContact = VisibleMessage.SharedContact(address: contactAddressString, name: contactNameString)
                    }
                }
                
                if ((snInputView.viewItem?.interaction as? TSMessage)?.openGroupInvitationURL != nil) {
                    message.quote?.text = NSLocalizedString("view_open_group_invitation_description", comment: "")
                }
                
                if ((snInputView.viewItem?.interaction as? TSMessage)?.paymentAmount != nil) {
                    let isOutgoing = (snInputView.viewItem?.interaction.interactionType() == .outgoingMessage)
                    let amount = (snInputView.viewItem?.interaction as? TSMessage)?.paymentAmount ?? "0"
                    if isOutgoing {
                        message.quote?.text = "Payment Sent : \(amount) BDX"
                    } else {
                        message.quote?.text = "Payment Received : \(amount) BDX"
                    }
                }
                
                // Note: 'shouldBeVisible' is set to true the first time a thread is saved so we can
                // use it to determine if the user is creating a new thread and update the 'isApproved'
                // flags appropriately
                let oldThreadShouldBeVisible: Bool = thread.shouldBeVisible
                let linkPreviewDraft = snInputView.linkPreviewInfo?.draft
                let tsMessage = TSOutgoingMessage.from(message, quotedMessage: nil, associatedWith: thread)
                
                let promise: Promise<Void> = self.approveMessageRequestIfNeeded(
                    for: self.thread,
                    isNewThread: !oldThreadShouldBeVisible,
                    timestamp: (sentTimestamp - 1)  // Set 1ms earlier as this is used for sorting
                )
                    .map { [weak self] _ in
                        self?.viewModel.appendUnsavedOutgoingTextMessage(tsMessage)
                        
                        Storage.write(with: { transaction in
                            message.linkPreview = VisibleMessage.LinkPreview.from(linkPreviewDraft, using: transaction)
                        }, completion: { [weak self] in
                            tsMessage.linkPreview = OWSLinkPreview.from(message.linkPreview)
                            
                            Storage.shared.write(
                                with: { transaction in
                                    tsMessage.save(with: transaction as! YapDatabaseReadWriteTransaction)
                                },
                                completion: { [weak self] in
                                    // At this point the TSOutgoingMessage should have its link preview set, so we can scroll to the bottom knowing
                                    // the height of the new message cell
                                    self?.scrollToBottom(isAnimated: false)
                                }
                                
                            )
                            
                            Storage.shared.write { transaction in
                                MessageSender.send(message, with: [], in: thread, using: transaction as! YapDatabaseReadWriteTransaction)
                            }
                            if message.sharedContact == nil || message.quote != nil {
                                self?.handleMessageSent()
                            }
                        })
                    }
                
                // Show an error indicating that approving the thread failed
                promise.catch(on: DispatchQueue.main) { [weak self] _ in
                    let alert = UIAlertController(title: "BChat", message: NSLocalizedString("MESSAGE_REQUESTS_APPROVAL_ERROR_MESSAGE", comment: ""), preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
                    self?.present(alert, animated: true, completion: nil)
                }
                
                promise.retainUntilComplete()
            }
        }
    }
    
    func getJSONStrigForSharedContact(address: String, name: String) -> String {
        let jsonObject: [String: Any] = [
            "kind": [
                "@type": "SharedContact",
                "address": address,
                "name": name
            ]
        ]
        guard JSONSerialization.isValidJSONObject(jsonObject),
              let data = try? JSONSerialization.data(withJSONObject: jsonObject, options: []),
              let jsonString = String(data: data, encoding: .utf8) else { return "" }
        return jsonString
    }
    

    func sendAttachments(_ attachments: [SignalAttachment], with text: String, onComplete: (() -> ())? = nil) {
        guard !showBlockedModalIfNeeded() else { return }
        
        for attachment in attachments {
            if attachment.hasError {
                return showErrorAlert(for: attachment, onDismiss: onComplete)
            }
        }
        
        let thread = self.thread
        let sentTimestamp: UInt64 = NSDate.millisecondTimestamp()
        let message = VisibleMessage()
        message.sentTimestamp = sentTimestamp
        message.text = replaceMentions(in: text)
        message.quote = VisibleMessage.Quote.from(snInputView.quoteDraftInfo?.model)
        
        if snInputView.quoteDraftInfo?.isSharedContact == true {
            message.quote?.text = getJSONStrigForSharedContact(address: snInputView.viewItem?.sharedContactMessage?.address ?? "", name: snInputView.viewItem?.sharedContactMessage?.name ?? "")
        }
        
        if ((snInputView.viewItem?.interaction as? TSMessage)?.openGroupInvitationURL != nil) {
            message.quote?.text = NSLocalizedString("view_open_group_invitation_description", comment: "")
        }
        
        if ((snInputView.viewItem?.interaction as? TSMessage)?.paymentAmount != nil) {
            let isOutgoing = (snInputView.viewItem?.interaction.interactionType() == .outgoingMessage)
            let amount = (snInputView.viewItem?.interaction as? TSMessage)?.paymentAmount ?? "0"
            if isOutgoing {
                message.quote?.text = "Payment Sent : \(amount) BDX"
            } else {
                message.quote?.text = "Payment Received : \(amount) BDX"
            }
        }
        
        // Note: 'shouldBeVisible' is set to true the first time a thread is saved so we can
        // use it to determine if the user is creating a new thread and update the 'isApproved'
        // flags appropriately
        let oldThreadShouldBeVisible: Bool = thread.shouldBeVisible
        let tsMessage = TSOutgoingMessage.from(message, quotedMessage: nil, associatedWith: thread)
        
        let promise: Promise<Void> = self.approveMessageRequestIfNeeded(
            for: self.thread,
            isNewThread: !oldThreadShouldBeVisible,
            timestamp: (sentTimestamp - 1)  // Set 1ms earlier as this is used for sorting
        )
        .map { [weak self] _ in
            Storage.write(
                with: { transaction in
                    tsMessage.save(with: transaction)
                    // The new message cell is inserted at this point, but the TSOutgoingMessage doesn't have its attachment yet
                },
                completion: { [weak self] in
                    Storage.write(with: { transaction in
                        MessageSender.send(message, with: attachments, in: thread, using: transaction)
                    }, completion: { [weak self] in
                        // At this point the TSOutgoingMessage should have its attachments set, so we can scroll to the bottom knowing
                        // the height of the new message cell
                        self?.scrollToBottom(isAnimated: false)
                    })
                    self?.handleMessageSent()
            
                    // Attachment successfully sent - dismiss the screen
                    onComplete?()
                }
            )
        }
    
        // Show an error indicating that approving the thread failed
        promise.catch(on: DispatchQueue.main) { [weak self] _ in
            let alert = UIAlertController(title: "BChat", message: NSLocalizedString("MESSAGE_REQUESTS_APPROVAL_ERROR_MESSAGE", comment: ""), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
            self?.present(alert, animated: true, completion: nil)
        }
        
        promise.retainUntilComplete()
    }

    func handleMessageSent() {
        resetMentions()
        self.snInputView.text = ""
        self.snInputView.quoteDraftInfo = nil
        bottomConstraintOfAttachmentButton = 4
        hideAttachmentExpandedButtons()
        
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
            
            if !SSKPreferences.keepChatArchive {
                if thread.isArchived {
                    thread.isArchived = false
                    thread.save()
                }
            }
        }
        
        self.markAllAsRead()
        if Environment.shared.preferences.soundInForeground() {
            let soundID = OWSSounds.systemSoundID(for: .messageSent, quiet: true)
            AudioServicesPlaySystemSound(soundID)
        }
        SSKEnvironment.shared.typingIndicators.didSendOutgoingMessage(inThread: thread)
        Storage.write { transaction in
            self.thread.setDraft("", transaction: transaction)
        }
    }

    // MARK: Input View
    func inputTextViewDidChangeContent(_ inputTextView: InputTextView) {
        hideAttachmentExpandedButtons()
        let newText = inputTextView.text ?? ""
        if !newText.isEmpty {
            SSKEnvironment.shared.typingIndicators.didStartTypingOutgoingInput(inThread: thread)
        }
        updateAttachmentButtonLayout()
        if !thread.isGroupThread() { return }
        if let pastedText = inputTextView.pendingPasteText {
            inputTextView.pendingPasteText = nil
            currentMentionStartIndex = nil
            snInputView.hideMentionsUI()
            syncPastedMentions(in: pastedText)
            applyColorToMentionedUsers(text: newText)
            oldText = newText
            return
        }
        updateMentions(for: newText)
        applyColorToMentionedUsers(text: newText)
    }

    func showLinkPreviewSuggestionModal() {
        let linkPreviewModel = LinkPreviewModal() { [weak self] in
            self?.snInputView.autoGenerateLinkPreview()
        }
        linkPreviewModel.modalPresentationStyle = .overFullScreen
        linkPreviewModel.modalTransitionStyle = .crossDissolve
        dismiss(animated: true)
    }

    // MARK: Mentions
    func updateMentions(for newText: String) {
        if newText.count < oldText.count {
            if !newText.hasPrefix("@") && !newText.hasSuffix("@") {
                currentMentionStartIndex = nil
                
                snInputView.hideMentionsUI()
                mentions = mentions.filter { $0.isContained(in: newText) }
            }
        }
        if !newText.isEmpty {
            let lastCharacterIndex = newText.index(before: newText.endIndex)
            let lastCharacter = newText[lastCharacterIndex]
            // Check if there is whitespace before the '@' or the '@' is the first character
            var isCharacterBeforeLastWhiteSpaceOrStartOfLine: Bool
            if newText.count == 1 {
                isCharacterBeforeLastWhiteSpaceOrStartOfLine = true // Start of line
            } else {
                let characterBeforeLast = newText[newText.index(before: lastCharacterIndex)]
                isCharacterBeforeLastWhiteSpaceOrStartOfLine = characterBeforeLast.isWhitespace
                if lastCharacter == "@" {
                    isCharacterBeforeLastWhiteSpaceOrStartOfLine = true
                }
            }
            if lastCharacter == "@" && isCharacterBeforeLastWhiteSpaceOrStartOfLine {
                let candidates = MentionsManager.getMentionCandidates(for: "", in: thread.uniqueId!)
                currentMentionStartIndex = lastCharacterIndex
                snInputView.showMentionsUI(for: candidates, in: thread)
            } else if lastCharacter.isWhitespace || lastCharacter == "@" { // the lastCharacter == "@" is to check for @@
                currentMentionStartIndex = nil
                snInputView.hideMentionsUI()
            } else {
                if let currentMentionStartIndex = currentMentionStartIndex {
                    let query = String(newText[newText.index(after: currentMentionStartIndex)...]) // + 1 to get rid of the @
                    let candidates = MentionsManager.getMentionCandidates(for: query, in: thread.uniqueId!)
                    snInputView.showMentionsUI(for: candidates, in: thread)
                } else {
                    if newText.hasPrefix("@") && lastCharacter.isWhitespace {
                        let query = newText.replacingOccurrences(of: "@", with: "", options: NSString.CompareOptions.literal, range: nil)
                        let candidates = MentionsManager.getMentionCandidates(for: query, in: thread.uniqueId!)
                        snInputView.showMentionsUI(for: candidates, in: thread)
                    }
                    let currentText = newText
                    let formattedMentionPattern = #"[\*_~]@[\*_~]"#
                    if let _ = currentText.range(of: formattedMentionPattern, options: .regularExpression) {
                        let candidates = MentionsManager.getMentionCandidates(for: "", in: thread.uniqueId!)
                        currentMentionStartIndex = lastCharacterIndex
                        snInputView.showMentionsUI(for: candidates, in: thread)
                    }
                }
            }
        }
        oldText = newText
    }
    
    func applyColorToMentionedUsers(text : String) {
        guard !text.isEmpty else { return }
        guard text.contains("@") || !mentions.isEmpty else { return }
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: Fonts.regularOpenSans(ofSize: Values.mediumFontSize),
            .foregroundColor: Colors.text
        ]
        let attributedString = NSMutableAttributedString(string: text, attributes: attributes)
        attributedString.addAttributesPreservingColor(clearText: false)
        
        let mentionColor = Colors.bothGreenColor
        let fullRange = NSRange(location: 0, length: (text as NSString).length)
        
        for mention in mentions {
            let token = "@\(mention.displayName)"
            let escaped = NSRegularExpression.escapedPattern(for: token)
            let regex = try? NSRegularExpression(pattern: escaped, options: [])
            regex?.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
                guard let range = match?.range, range.location != NSNotFound else { return }
                attributedString.addAttribute(.foregroundColor, value: mentionColor, range: range)
            }
        }
      // Don't Remove this lines
        /*if let typingRegex = try? NSRegularExpression(pattern: "(?<!\\S)@[^\\s]+", options: []) {
            typingRegex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
                guard let range = match?.range, range.location != NSNotFound else { return }
                attributedString.addAttribute(.foregroundColor, value: mentionColor, range: range)
            }
        }*/
        
        UIView.performWithoutAnimation {
            let selectedRange = snInputView.inputTextView.selectedRange
            snInputView.inputTextView.attributedText = attributedString
            snInputView.inputTextView.selectedRange = selectedRange
        }
        snInputView.inputTextView.setNeedsDisplay()
    }

    func resetMentions() {
        oldText = ""
        currentMentionStartIndex = nil
        mentions = []
        snInputView.hideMentionsUI()
    }

    func replaceMentions(in text: String) -> String {
        var result = text
        for mention in mentions {
            guard let range = result.range(of: "@\(mention.displayName)") else { continue }
            result = result.replacingCharacters(in: range, with: "@\(mention.publicKey)")
        }
        return result
    }

    private func syncPastedMentions(in text: String) {
        guard let threadID = thread.uniqueId else { return }

        MentionsManager.populateUserPublicKeyCacheIfNeeded(for: threadID)

        let existingPublicKeys = Set(mentions.map { $0.publicKey })
        let candidates = MentionsManager.getMentionCandidates(for: "", in: threadID)
            .sorted { $0.displayName.count > $1.displayName.count }

        for candidate in candidates {
            guard !existingPublicKeys.contains(candidate.publicKey) else { continue }
            guard text.containsMentionToken(for: candidate.displayName) else { continue }
            mentions.append(candidate)
        }
    }

    func handleMentionSelected(_ mention: Mention, from view: MentionSelectionView) {
        if let start = currentMentionStartIndex,
           let cursor = snInputView.inputTextView.selectedTextRange {
            
            mentions.append(mention)
            let oldText = snInputView.text

            // Compute integer offsets in the UITextView's text from the UITextRange
            let textView = snInputView.inputTextView
            let location = textView.offset(from: textView.beginningOfDocument, to: cursor.start)

            // Derive integer offset for the current mention start from String.Index
            let startOffset = oldText.distance(from: oldText.startIndex, to: start)

            // Clamp indices to valid bounds
            let safeStart = max(0, min(startOffset, oldText.count))
            let safeEnd = max(safeStart, min(location, oldText.count))

            // Convert integer offsets to String.Index
            let startIndex = oldText.index(oldText.startIndex, offsetBy: safeStart)
            let endIndex = oldText.index(oldText.startIndex, offsetBy: safeEnd)
            
            let mentionName = "@\(mention.displayName) "
            let newText = oldText.replacingCharacters(in: startIndex..<endIndex, with: mentionName)

            snInputView.text = newText
            self.currentMentionStartIndex = nil
            snInputView.hideMentionsUI()
            self.oldText = newText
        }
    }

    // MARK: View Item Interaction
    func handleViewItemLongPressed(_ viewItem: ConversationViewItem) {
        // if message is not sent then no need long press
        guard let message = viewItem.interaction as? TSMessage else { return }
        if let messageOutgoing = message as? TSOutgoingMessage {
            let status = MessageRecipientStatusUtils.recipientStatus(outgoingMessage: messageOutgoing)
            if status == .sent || status == .delivered || status == .skipped || status == .uploading || status == .sending {} else { return }
        }
        
        // Show the context menu if applicable
        guard let index = viewItems.firstIndex(where: { $0 === viewItem }),
            let cell = messagesTableView.cellForRow(at: IndexPath(row: index, section: 0)) as? VisibleMessageCell,
            let snapshot = cell.bubbleView.snapshotView(afterScreenUpdates: true), contextMenuWindow == nil,
            !ContextMenuVC.actions(for: viewItem, delegate: self).isEmpty else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        let frame = cell.convert(cell.bubbleView.frame, to: UIWindow.keyWindow)
        let window = ContextMenuWindow()
        let contextMenuVC = ContextMenuVC(snapshot: snapshot, viewItem: viewItem, frame: frame, delegate: self) { [weak self] in
            window.isHidden = true
            guard let self = self else { return }
            self.contextMenuVC = nil
            self.contextMenuWindow = nil
            self.scrollButton.alpha = 0
            UIView.animate(withDuration: 0.25) {
                self.scrollButton.alpha = self.getScrollButtonOpacity()
                self.unreadCountView.alpha = self.scrollButton.alpha
            }
        }
        self.contextMenuVC = contextMenuVC
        contextMenuWindow = window
        window.rootViewController = contextMenuVC
        window.makeKeyAndVisible()
        window.backgroundColor = .clear
    }
    
    func handleTapToCallback() {
        if SSKPreferences.areCallsEnabled {
            requestMicrophonePermissionIfNeeded { }
            guard AVAudioSession.sharedInstance().recordPermission == .granted else { return }
            guard let contactBChatID = (thread as? TSContactThread)?.contactBChatID() else { return }
            guard AppEnvironment.shared.callManager.currentCall == nil else { return }
            let call = BChatCall(for: contactBChatID, uuid: UUID().uuidString.lowercased(), mode: .offer, outgoing: true)
            let callVC = CallVC(for: call)
            callVC.conversationVC = self
            keepsInputBarSpaceForCall = true
            snInputView.isHidden = true
            hideInputAccessoryView(self.inputAccessoryView)
            if let viewController = callVC.conversationVC {
                hideInputAccessoryView(viewController.inputAccessoryView)
            }
            present(callVC, animated: true, completion: nil)
            
        } else {
            showCallPermissionModal()
        }
    }
    
    func confirmDownload(_ viewItem: ConversationViewItem) {
        guard let publicKey = (viewItem.interaction as? TSIncomingMessage)?.authorId else { return }
        let name = Storage.shared.getContact(with: publicKey)?.displayName(for: .regular) ?? publicKey
        
        // show confirmation modal
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: .mediaDownload,
                title: NSLocalizedString("TRUST", comment: "") + " \(name)?",
                body: .attributedText(mediaDownloadDescription(name)),
                showCondition: .disabled,
                confirmTitle: NSLocalizedString("DOWNLOAD", comment: ""),
                onConfirm: { _ in
                    self.isInputViewShow = true
                    self.showInputAccessoryView()
                    
                    guard let message = viewItem.interaction as? TSIncomingMessage else { return }
                    let contact = Storage.shared.getContact(with: publicKey) ?? Contact(bchatID: publicKey)
                    contact.isTrusted = true
                    Storage.write(with: { transaction in
                        Storage.shared.setContact(contact, using: transaction)
                        MessageInvalidator.invalidate(message, with: transaction)
                    }, completion: {
                        Storage.shared.resumeAttachmentDownloadJobsIfNeeded(for: message.uniqueThreadId)
                    })
                }, dismissHandler: {
                    self.isInputViewShow = true
                    self.showInputAccessoryView()
                }
            )
        )
        present(confirmationModal, animated: true, completion:  {
            self.isInputViewShow = false
            self.hideInputAccessoryView()
        })
    }

    func handleViewItemTapped(_ viewItem: ConversationViewItem, gestureRecognizer: UITapGestureRecognizer, location: CGPoint) {
        
        if snInputView.attachmentsButton.isExpanded {
            snInputView.attachmentsButton.isExpanded = false
            return
        }
        
        if let message = viewItem.interaction as? TSInfoMessage, message.messageType == .call {
            let caller = (thread as! TSContactThread).name()
            let message = String(format: NSLocalizedString("CALL_MISSED_PERMISSION", comment: ""), caller)
            
            // show confirmation modal
            let confirmationModal: ConfirmationModal = ConfirmationModal(
                info: ConfirmationModal.Info(
                    modalType: .missedCall,
                    title: NSLocalizedString("CALL_MISSED", comment: ""),
                    body: .text(message),
                    showCondition: .disabled,
                    confirmEnabled: false,
                    cancelTitle: NSLocalizedString("OK", comment: ""),
                    cancelEnabled: true,
                    onConfirm: { _ in
                    }, dismissHandler: {
                        debugPrint("missed call popup closed")
                    }
                )
            )
            present(confirmationModal, animated: true, completion: nil)
        } else if let message = viewItem.interaction as? TSOutgoingMessage, message.messageState == .failed {
            // Show the failed message sheet
            showFailedMessageSheet(for: message)
        } else {
            var isTrusted = true
            if viewItem.interaction is TSIncomingMessage,
                let thread = self.thread as? TSContactThread,
                Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                isTrusted = false
            }
            if let reply = viewItem.quotedReply {
                if location.y < 65 || (viewItem.messageCellType == .mediaMessage && location.y < 80 && isTrusted) {
                    guard let indexPath = viewModel.ensureLoadWindowContainsQuotedReply(reply) else { return }
                    messagesTableView.scrollToRow(at: indexPath, at: UITableView.ScrollPosition.middle, animated: true)
                    focusedMessageIndexPath = indexPath
                    highlightFocusedMessageIfNeeded()
                    return
                }
            }
            switch viewItem.messageCellType {
                case .audio:
                    if viewItem.interaction is TSIncomingMessage,
                        let thread = self.thread as? TSContactThread,
                        Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                        confirmDownload(viewItem)
                    } else {
                        guard let index = viewItems.firstIndex(where: { $0 === viewItem }),
                            let cell = messagesTableView.cellForRow(at: IndexPath(row: index, section: 0)) as? VisibleMessageCell else { return }
                        let albumView = cell.subviews[6]
                        let albumCheck = gestureRecognizer.location(in: albumView)
                        if albumCheck.x < 0 || albumCheck.x > albumView.frame.maxX {
                            return
                        }
                        playOrPauseAudio(for: viewItem)
                    }
                case .mediaMessage:
                let message = viewItem.interaction as? TSMessage
                    if let reply = viewItem.quotedReply {
                        if (location.y < 125 && viewItem.mediaAlbumItems?.first?.attachment.contentType == "image/gif") || (location.y < 125 && message?.sharedContactMessage != nil) {
                            guard let indexPath = viewModel.ensureLoadWindowContainsQuotedReply(reply) else { return }
                            messagesTableView.scrollToRow(at: indexPath, at: UITableView.ScrollPosition.middle, animated: true)
                            focusedMessageIndexPath = indexPath
                            highlightFocusedMessageIfNeeded()
                            return
                        }
                    }
                    guard let index = viewItems.firstIndex(where: { $0 === viewItem }),
                        let cell = messagesTableView.cellForRow(at: IndexPath(row: index, section: 0)) as? VisibleMessageCell else { return }
                    if viewItem.interaction is TSIncomingMessage,
                        let thread = self.thread as? TSContactThread,
                        Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                        confirmDownload(viewItem)
                    } else {
                        guard let albumView = cell.albumView else { return }
                        let locationInCell = gestureRecognizer.location(in: cell)
                        // Figure out which of the media views was tapped
                        let albumCheck = gestureRecognizer.location(in: albumView)
                        if albumCheck.x < 0 || albumCheck.x > albumView.frame.maxX {
                            return
                        }
                        let locationInAlbumView = cell.convert(locationInCell, to: albumView)
                        guard let mediaView = albumView.mediaView(forLocation: locationInAlbumView) else { return }
                        if albumView.isMoreItemsView(mediaView: mediaView) && viewItem.mediaAlbumHasFailedAttachment() {
                            // TODO: Tapped a failed incoming attachment
                        }
                        let attachment = mediaView.attachment
                        if let pointer = attachment as? TSAttachmentPointer {
                            if pointer.state == .failed {
                                // TODO: Tapped a failed incoming attachment
                            }
                        }
                        guard let stream = attachment as? TSAttachmentStream else { return }
                        let gallery = MediaGallery(thread: thread, options: [ .sliderEnabled, .showAllMediaButton ])
                        gallery.presentDetailView(fromViewController: self, mediaAttachment: stream)
                    }
                case .genericAttachment:
                    if viewItem.interaction is TSIncomingMessage,
                        let thread = self.thread as? TSContactThread,
                        Storage.shared.getContact(with: thread.contactBChatID())?.isTrusted != true {
                        self.confirmDownload(viewItem)
                    }
                    else if (viewItem.attachmentStream?.isText == true ||
                        viewItem.attachmentStream?.isMicrosoftDoc == true ||
                        viewItem.attachmentStream?.contentType == OWSMimeTypeApplicationPdf), let filePathString: String = viewItem.attachmentStream?.originalFilePath {
                        let fileUrl: URL = URL(fileURLWithPath: filePathString)
                        let interactionController: UIDocumentInteractionController = UIDocumentInteractionController(url: fileUrl)
                        interactionController.delegate = self
                        interactionController.presentPreview(animated: true)
                    }
                    else {
                        // Open the document if possible
                        guard let url = viewItem.attachmentStream?.originalMediaURL else { return }
                        let shareVC = UIActivityViewController(activityItems: [ url ], applicationActivities: nil)
                        if UIDevice.current.isIPad {
                            shareVC.excludedActivityTypes = []
                            shareVC.popoverPresentationController?.permittedArrowDirections = []
                            shareVC.popoverPresentationController?.sourceView = self.view
                            shareVC.popoverPresentationController?.sourceRect = self.view.bounds
                        }
                        navigationController!.present(shareVC, animated: true, completion: nil)
                    }
                case .textOnlyMessage:
                    if let reply = viewItem.quotedReply {
                        // Scroll to the source of the reply
                        guard let indexPath = viewModel.ensureLoadWindowContainsQuotedReply(reply) else { return }
                        messagesTableView.scrollToRow(at: indexPath, at: UITableView.ScrollPosition.middle, animated: true)
                        focusedMessageIndexPath = indexPath
                        highlightFocusedMessageIfNeeded()
                    } else if let message = viewItem.interaction as? TSIncomingMessage, let name = message.openGroupInvitationName,
                        let url = message.openGroupInvitationURL {
                        hideInputAccessoryView()
                        joinOpenGroup(name: name, url: url)
                    } else if let message = viewItem.interaction as? TSOutgoingMessage, let name = message.openGroupInvitationName,
                              let url = message.openGroupInvitationURL {
                        hideInputAccessoryView()
                        joinOpenGroup(name: name, url: url)
                    } else if let payment = viewItem.interaction as? TSIncomingMessage, let id = payment.paymentTxnid, let amount = payment.paymentAmount {
                        joinBeldexExplorer(id: id, amount: amount)
                    } else if let payment = viewItem.interaction as? TSOutgoingMessage, let id = payment.paymentTxnid, let amount = payment.paymentAmount {
                        joinBeldexExplorer(id: id, amount: amount)
                    } else {
                        if isKeyboardPresented {
                            view.endEditing(true)
                        }
                    }
                case .sharedContact:
                var counOfNames = 0
                if let counOfNamesString = viewItem.sharedContactMessage?.name?.data(using: .utf8)  {
                    do {
                        if let arrayOfNames = try JSONSerialization.jsonObject(with: counOfNamesString, options: []) as? [String] {
                            counOfNames = arrayOfNames.count
                        }
                    } catch {
                        print("Failed to parse JSON: \(error)")
                    }
                }
                
                if counOfNames > 1 {
                    self.hideInputAccessoryView()
                    let shareContactViewController = ShareContactViewController(state: .fromChat)
                    shareContactViewController.delegate = self
                    let address = viewItem.sharedContactMessage?.address
                    let names = viewItem.sharedContactMessage?.name
                    if let dataOfAddress = address?.data(using: .utf8), let dataOfNames = names?.data(using: .utf8)  {
                        do {
                            if let arrayOfAddress = try JSONSerialization.jsonObject(with: dataOfAddress, options: []) as? [String], let arrayOfNames = try JSONSerialization.jsonObject(with: dataOfNames, options: []) as? [String] {
                                let sharedContacts = Dictionary(uniqueKeysWithValues: zip(arrayOfAddress, arrayOfNames))
                                shareContactViewController.filterDict = sharedContacts
                            }
                        } catch {
                            print("Failed to parse JSON: \(error)")
                        }
                    }
                    self.navigationController?.pushViewController(shareContactViewController, animated: true)
                } else {
                    guard let sharedContact = viewItem.sharedContactMessage,
                          let bchatId = viewItem.sharedContactMessage?.address?.toStringArrayFromJSON()?.first else { return }
                    let thread = TSContactThread.getOrCreateThread(contactBChatID: bchatId)
                    if thread.uniqueId != self.thread.uniqueId {
                        self.hideInputAccessoryView()
                        let title = (sharedContact.name?.toStringArrayFromJSON()?.first ?? sharedContact.address?.truncateMiddle()) ?? ""
                        // show confirmation modal
                        let confirmationModal: ConfirmationModal = ConfirmationModal(
                            info: ConfirmationModal.Info(
                                modalType: .shareContact,
                                title: title.capitalized,
                                body: .text(NSLocalizedString("CONVERSATION_CHAT_WITH_CONTACT_NOW", comment: "")),
                                showCondition: .disabled,
                                confirmTitle: NSLocalizedString("MESSAGE", comment: ""),
                                onConfirm: { _ in
                                    CATransaction.begin()
                                    CATransaction.setCompletionBlock {
                                        let conversationVC = ConversationVC(thread: thread)
                                        var viewControllers = self.navigationController?.viewControllers
                                        if let index = viewControllers?.firstIndex(of: self) { viewControllers?.remove(at: index) }
                                        viewControllers?.append(conversationVC)
                                        self.navigationController?.setViewControllers(viewControllers!, animated: true)
                                    }
                                    CATransaction.commit()
                                }, dismissHandler: {
                                    self.showInputAccessoryView()
                                }
                            )
                        )
                        present(confirmationModal, animated: true, completion: nil)
                    }
                }
                
                default: break
            }
        }
    }
    
    func handleViewItemSwiped(_ viewItem: ConversationViewItem, state: SwipeState) {
        switch state {
            case .began:
                messagesTableView.isScrollEnabled = false
            case .ended, .cancelled:
                messagesTableView.isScrollEnabled = true
        }
    }

    func showFailedMessageSheet(for tsMessage: TSOutgoingMessage) {
        let thread = self.thread
        let error = tsMessage.mostRecentFailureText
        let sheet = UIAlertController(title: error, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .cancel, handler: nil))
        sheet.addAction(UIAlertAction(title: NSLocalizedString("DELETE", comment: ""), style: .destructive, handler: { _ in
            Storage.write { transaction in
                tsMessage.remove(with: transaction)
                Storage.shared.cancelPendingMessageSendJobIfNeeded(for: tsMessage.timestamp, using: transaction)
            }
        }))
        sheet.addAction(UIAlertAction(title: NSLocalizedString("COMMON_RESEND", comment: ""), style: .default, handler: { _ in
            let message = VisibleMessage.from(tsMessage)
            Storage.write { transaction in
                var attachments: [TSAttachmentStream] = []
                tsMessage.attachmentIds.forEach { attachmentID in
                    guard let attachmentID = attachmentID as? String else { return }
                    let attachment = TSAttachment.fetch(uniqueId: attachmentID, transaction: transaction)
                    guard let stream = attachment as? TSAttachmentStream else { return }
                    attachments.append(stream)
                }
                MessageSender.prep(attachments, for: message, using: transaction)
                MessageSender.send(message, in: thread, using: transaction)
            }
        }))
        // HACK: Extracting this info from the error string is pretty dodgy
        let prefix = "HTTP request failed at destination (Master node "
        if error.hasPrefix(prefix) {
            let rest = error.substring(from: prefix.count)
            if let index = rest.firstIndex(of: ")") {
                let snodeAddress = String(rest[rest.startIndex..<index])
                sheet.addAction(UIAlertAction(title: NSLocalizedString("CONVERSATION_COPY_MASTER_NODE_INFO", comment: ""), style: .default, handler: { _ in
                    UIPasteboard.general.string = snodeAddress
                }))
            }
        }
        presentAlert(sheet)
    }

    func handleViewItemDoubleTapped(_ viewItem: ConversationViewItem) {
        switch viewItem.messageCellType {
        case .audio: speedUpAudio(for: viewItem) // The user can double tap a voice message when it's playing to speed it up
        default: break
        }
    }
    
    func showFullText(_ viewItem: ConversationViewItem) {
        let longMessageVC = LongTextViewController(viewItem: viewItem)
        navigationController!.pushViewController(longMessageVC, animated: true)
    }
    
    func reply(_ viewItem: ConversationViewItem) {
        
        if isShowingSearchUI {
            hideSearchUI()
        }
        CustomSlideView.isFromExpandAttachment = false
        var quoteDraftOrNil: OWSQuotedReplyModel?
        Storage.read { transaction in
            quoteDraftOrNil = OWSQuotedReplyModel.quotedReplyForSending(with: viewItem, threadId: viewItem.interaction.uniqueThreadId, transaction: transaction)
        }
        guard let quoteDraft = quoteDraftOrNil else { return }
        resetAttachmentOptions()
        let isOutgoing = (viewItem.interaction.interactionType() == .outgoingMessage)
        snInputView.quoteDraftInfo = (model: quoteDraft, isOutgoing: isOutgoing, isSharedContact: viewItem.sharedContactMessage != nil, viewItem: viewItem)
        snInputView.viewItem = viewItem
        snInputView.becomeFirstResponder()
        view.layoutIfNeeded()
    }
    
    func copy(_ viewItem: ConversationViewItem) {
        if viewItem.canCopyMedia() {
            viewItem.copyMediaAction()
        } else if let payment = viewItem.interaction as? TSIncomingMessage, let id = payment.paymentTxnid, let amount = payment.paymentAmount {
            let fullDetails = "Amount:\(amount), txnid:\(id)"
            UIPasteboard.general.string = fullDetails
        } else if let payment = viewItem.interaction as? TSOutgoingMessage, let id = payment.paymentTxnid, let amount = payment.paymentAmount {
            let fullDetails = "Amount:\(amount), txnid:\(id)"
            UIPasteboard.general.string = fullDetails
        } else if let message = viewItem.interaction as? TSMessage, let openGroupInvitationURL = message.openGroupInvitationURL {
            if let range = openGroupInvitationURL.range(of: "?public_key=") {
                UIPasteboard.general.string = String(openGroupInvitationURL[..<range.lowerBound])
            } else {
                UIPasteboard.general.string = openGroupInvitationURL
            }
        } else {
            viewItem.copyTextAction()
        }
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.3) {
            self.showToast(message: NSLocalizedString("COPIED_TO_CLIPBOARD", comment: ""), seconds: 1.0)
        }
    }
    
    func copyBChatID(_ viewItem: ConversationViewItem) {
        // FIXME: Copying media
        guard let message = viewItem.interaction as? TSIncomingMessage else { return }
        UIPasteboard.general.string = message.authorId
    }
    
    func delete(_ viewItem: ConversationViewItem) {
        guard let message = viewItem.interaction as? TSMessage else { return self.deleteLocally(viewItem) }
        
        // Handle open group messages the old way
        if message.isOpenGroupMessage { return self.deleteForEveryone(viewItem) }
        
        // Handle 1-1 and closed group messages with unsend request
        if viewItem.interaction.interactionType() == .outgoingMessage, message.serverHash != nil  {
            let alertVC = UIAlertController.init(title: nil, message: nil, preferredStyle: .actionSheet)
            let deleteLocallyAction = UIAlertAction.init(title: NSLocalizedString("DELETE_JUST_FOR_ME", comment: ""), style: .destructive) { _ in
                self.deleteLocally(viewItem)
                if !self.thread.isBlocked() {
                    self.showInputAccessoryView()
                }
            }
            alertVC.addAction(deleteLocallyAction)
            
            var title = NSLocalizedString("delete_message_for_everyone", comment: "")
            if !viewItem.isGroupThread {
                title = String(format: NSLocalizedString("DELETE_FOR_ME_AND_USER", comment: ""), viewItem.interaction.thread.name())
            }
            let deleteRemotelyAction = UIAlertAction.init(title: title, style: .destructive) { _ in
                self.deleteForEveryone(viewItem)
                if !self.thread.isBlocked() {
                    self.showInputAccessoryView()
                }
            }
            if !thread.isNoteToSelf() {
                alertVC.addAction(deleteRemotelyAction)
            }
            
            let cancelAction = UIAlertAction.init(title: NSLocalizedString("CANCEL", comment: ""), style: .cancel) {_ in
                if !self.thread.isBlocked() {
                    self.showInputAccessoryView()
                }
            }
            alertVC.addAction(cancelAction)
            
            hideInputAccessoryView()
            self.presentAlert(alertVC)
        } else {
            let alertVC = UIAlertController.init(title: nil, message: nil, preferredStyle: .actionSheet)
            let deleteLocallyAction = UIAlertAction.init(title: NSLocalizedString("DELETE", comment: ""), style: .destructive) { _ in
                self.deleteLocally(viewItem)
                if !self.thread.isBlocked() {
                    self.showInputAccessoryView()
                }
            }
            alertVC.addAction(deleteLocallyAction)
            var title = NSLocalizedString("CONVERSATION_REPORT_DELETE_TITLE", comment: "")
            if !viewItem.isGroupThread {
                title = String(format: NSLocalizedString("CONVERSATION_REPORT_DELETE_TITLE", comment: ""), viewItem.interaction.thread.name())
            }
            let deleteRemotelyAction = UIAlertAction.init(title: title, style: .destructive) { _ in
                let uiAlert = UIAlertController(title: NSLocalizedString("CONVERSATION_REPORT_DELETE_TITLE", comment: ""), message: NSLocalizedString("CONVERSATION_REPORT_DELETE_MESSAGE", comment: ""), preferredStyle: UIAlertController.Style.alert)
                self.present(uiAlert, animated: true, completion: nil)
                uiAlert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: { action in
                }))
                uiAlert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .cancel, handler: { action in
                    self.deleteLocally(viewItem)
                    if !self.thread.isBlocked() {
                        self.showInputAccessoryView()
                    }
                }))
            }
            alertVC.addAction(deleteRemotelyAction)
            let cancelAction = UIAlertAction.init(title: NSLocalizedString("CANCEL", comment: ""), style: .cancel) {_ in
                if !self.thread.isBlocked() {
                    self.showInputAccessoryView()
                }
            }
            alertVC.addAction(cancelAction)
            hideInputAccessoryView()
            self.presentAlert(alertVC)
        }
    }
    
    func report(_ viewItem: ConversationViewItem) {
        let alert = UIAlertController(title: NSLocalizedString("REPORT", comment: ""), message: NSLocalizedString("CONVERSATION_REPORT_MESSAGE", comment: ""), preferredStyle: UIAlertController.Style.alert)
        self.present(alert, animated: true, completion: nil)
        alert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: { action in
        }))
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .cancel, handler: { action in
        }))
    }
    
    private func buildUnsendRequest(_ viewItem: ConversationViewItem) -> UnsendRequest? {
        if let message = viewItem.interaction as? TSMessage,
           message.isOpenGroupMessage || message.serverHash == nil { return nil }
        let unsendRequest = UnsendRequest()
        switch viewItem.interaction.interactionType() {
        case .incomingMessage:
            if let incomingMessage = viewItem.interaction as? TSIncomingMessage {
                unsendRequest.author = incomingMessage.authorId
            }
        case .outgoingMessage: unsendRequest.author = getUserHexEncodedPublicKey()
        default: return nil // Should never occur
        }
        unsendRequest.timestamp = viewItem.interaction.timestamp
        return unsendRequest
    }
    
    func deleteLocally(_ viewItem: ConversationViewItem) {
        audioPlayer?.stop()
        audioPlayer = nil
        viewItem.deleteLocallyAction()
        if let unsendRequest = buildUnsendRequest(viewItem) {
            SNMessagingKitConfiguration.shared.storage.write { transaction in
                MessageSender.send(unsendRequest, to: .contact(publicKey: getUserHexEncodedPublicKey()), using: transaction).retainUntilComplete()
            }
        }
    }
    
    func deleteForEveryone(_ viewItem: ConversationViewItem) {
        audioPlayer?.stop()
        audioPlayer = nil
        viewItem.deleteLocallyAction()
        viewItem.deleteRemotelyAction()
        if let unsendRequest = buildUnsendRequest(viewItem) {
            SNMessagingKitConfiguration.shared.storage.write { transaction in
                MessageSender.send(unsendRequest, in: self.thread, using: transaction as! YapDatabaseReadWriteTransaction)
            }
        }
    }
    
    func save(_ viewItem: ConversationViewItem) {
        guard viewItem.canSaveMedia() else { return }
        
        // show confirmation modal
        let confirmationModal: ConfirmationModal = ConfirmationModal(
            info: ConfirmationModal.Info(
                modalType: .mediaDownload,
                title: NSLocalizedString("CONVERSATION_SAVE_TO_GALLERY_TITLE", comment: ""),
                body: .text(NSLocalizedString("CONVERSATION_SAVE_TO_GALLERY_MESSAGE", comment: "")),
                showCondition: .disabled,
                confirmTitle: NSLocalizedString("YES", comment: ""),
                cancelTitle: NSLocalizedString("NO", comment: ""),
                onConfirm: { _ in
                    self.isInputViewShow = true
                    self.showInputAccessoryView()
                    
                    viewItem.saveMediaAction()
                    self.sendMediaSavedNotificationIfNeeded(for: viewItem)
                }, dismissHandler: {
                    self.isInputViewShow = true
                    self.showInputAccessoryView()
                }
            )
        )
        present(confirmationModal, animated: true, completion:  {
            self.isInputViewShow = false
            self.hideInputAccessoryView()
        })
    }
    
    func messageDetail(_ viewItem: ConversationViewItem) {
        let vc = MessageDetailsVC(with: viewItem, thread: self.thread)
        navigationController!.pushViewController(vc, animated: true)
    }
    
    func ban(_ viewItem: ConversationViewItem) {
        guard let message = viewItem.interaction as? TSIncomingMessage, message.isOpenGroupMessage else { return }
        let explanation = NSLocalizedString("CONVERSATION_BAN_USER_MESSAGE", comment: "")
        let alert = UIAlertController(title: "BChat", message: explanation, preferredStyle: .alert)
        let threadID = thread.uniqueId!
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: { _ in
            let publicKey = message.authorId
            guard let openGroupV2 = Storage.shared.getV2OpenGroup(for: threadID) else { return }
            OpenGroupAPIV2.ban(publicKey, from: openGroupV2.room, on: openGroupV2.server).retainUntilComplete()
        }))
        alert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: nil))
        presentAlert(alert)
    }
    
    func banAndDeleteAllMessages(_ viewItem: ConversationViewItem) {
        guard let message = viewItem.interaction as? TSIncomingMessage, message.isOpenGroupMessage else { return }
        let explanation = NSLocalizedString("CONVERSATION_BAN_AND_DELETE_MESSAGE", comment: "")
        let alert = UIAlertController(title: "BChat", message: explanation, preferredStyle: .alert)
        let threadID = thread.uniqueId!
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: { _ in
            let publicKey = message.authorId
            guard let openGroupV2 = Storage.shared.getV2OpenGroup(for: threadID) else { return }
            OpenGroupAPIV2.banAndDeleteAllMessages(publicKey, from: openGroupV2.room, on: openGroupV2.server).retainUntilComplete()
        }))
        alert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: nil))
        presentAlert(alert)
    }
    
    func messageBanAction(_ viewItem: ConversationViewItem, isOnlyBan: Bool) {
        guard let conversationMessage = viewItem.interaction as? TSIncomingMessage, conversationMessage.isOpenGroupMessage else { return }
        let message = isOnlyBan ? NSLocalizedString("CONVERSATION_BAN_USER_MESSAGE", comment: "") :
        NSLocalizedString("CONVERSATION_BAN_AND_DELETE_MESSAGE", comment: "")
        showBanAlertController(message: message) { _ in
            let publicKey = conversationMessage.authorId
            guard let threadID = self.thread.uniqueId else { return }
            guard let openGroupV2 = Storage.shared.getV2OpenGroup(for: threadID) else { return }
            if isOnlyBan {
                OpenGroupAPIV2.ban(publicKey, from: openGroupV2.room, on: openGroupV2.server).retainUntilComplete()
            } else {
                OpenGroupAPIV2.banAndDeleteAllMessages(publicKey, from: openGroupV2.room, on: openGroupV2.server).retainUntilComplete()
            }
        }
    }
    
    func showBanAlertController(message: String, completion: @escaping (Bool) -> ()) {
        let alert = UIAlertController(title: "BChat", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: { _ in
            completion(true)
        }))
        alert.addAction(UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: nil))
        presentAlert(alert)
    }
    
    func contextMenuDismissed() {
        recoverInputView()
    }

    func handleQuoteViewCancelButtonTapped() {
        bottomConstraintOfAttachmentButton = 4
        resetAttachmentOptions()
        snInputView.quoteDraftInfo = nil
        updateFrame(false)
        view.layoutIfNeeded()
    }
    
    func hideAttachmentExpandedButtons() {
        if snInputView.attachmentsButton.isExpanded {
            snInputView.attachmentsButton.isExpanded = false
        }
    }
    
    // For open url
    func showOpenURLView(_ url: URL) {
        urlToOpen = url
        showOpenURLView()
    }
    
    func joinOpenGroup(name: String, url: String) {
        // Open groups can be unsafe, so always ask the user whether they want to join one
        let joinOpenGroupModal = JoinOpenGroupModal(name: name, url: url)
        joinOpenGroupModal.modalPresentationStyle = .overFullScreen
        joinOpenGroupModal.modalTransitionStyle = .crossDissolve
        joinOpenGroupModal.onDismiss = {
            self.showInputAccessoryView()
        }
        present(joinOpenGroupModal, animated: true, completion: nil)
    }
    
    func joinBeldexExplorer(id: String, amount: String) {
        if let url = URL(string: "https://explorer.beldex.io/tx/\(id)") {
            UIApplication.shared.open(url)
        }
    }
    func handleReplyButtonTapped(for viewItem: ConversationViewItem) {
        reply(viewItem)
        updateFrame(true)
    }
    
    func resetAttachmentOptions() {
        DispatchQueue.main.async {
            self.snInputView.attachmentsButton.layoutIfNeeded()
            self.snInputView.attachmentsButton.isExpanded = self.snInputView.attachmentsButton.isExpanded
            self.hideAttachmentExpandedButtons()
        }
    }
    
    func showUserDetails(for bchatID: String) {
        hideInputAccessoryView()
        let userDetailsSheet = UserDetailsSheet(for: bchatID)
        userDetailsSheet.modalPresentationStyle = .overFullScreen
        userDetailsSheet.modalTransitionStyle = .crossDissolve
        present(userDetailsSheet, animated: true, completion: nil)
    }

    // MARK: Voice Message Playback
    @objc func handleAudioDidFinishPlayingNotification(_ notification: Notification) {
        // Play the next voice message if there is one
        guard let audioPlayer = audioPlayer, let viewItem = audioPlayer.owner as? ConversationViewItem,
            let index = viewItems.firstIndex(where: { $0 === viewItem }), index < (viewItems.endIndex - 1) else { return }
        let nextViewItem = viewItems[index + 1]
        guard nextViewItem.messageCellType == .audio else { return }
        playOrPauseAudio(for: nextViewItem)
    }
    
    func playOrPauseAudio(for viewItem: ConversationViewItem) {
        
        if isAudioRecording {
            return
        }
        
        guard let attachment = viewItem.attachmentStream else { return }
        let fileManager = FileManager.default
        guard let path = attachment.originalFilePath, fileManager.fileExists(atPath: path),
            let url = attachment.originalMediaURL else { return }
        if let audioPlayer = audioPlayer {
            if let owner = audioPlayer.owner as? ConversationViewItem, owner === viewItem {
                audioPlayer.playbackRate = 1
                audioPlayer.togglePlayState()
                return
            } else {
                audioPlayer.stop()
                self.audioPlayer = nil
            }
        }
        let audioPlayer = OWSAudioPlayer(mediaUrl: url, audioBehavior: .audioMessagePlayback, delegate: viewItem)
        self.audioPlayer = audioPlayer
        audioPlayer.owner = viewItem
        audioPlayer.play()
        audioPlayer.setCurrentTime(Double(viewItem.audioProgressSeconds))
    }

    func speedUpAudio(for viewItem: ConversationViewItem) {
        guard let audioPlayer = audioPlayer, let owner = audioPlayer.owner as? ConversationViewItem, owner === viewItem, audioPlayer.isPlaying else { return }
        audioPlayer.playbackRate = 1.5
        viewItem.lastAudioMessageView?.showSpeedUpLabel()
    }
    
    func updateInputView() {
        if snInputView.inputTextView.isFirstResponder {
            snInputView.inputTextView.resignFirstResponder()
        }
        
        hideAttachmentExpandedButtons()
    }

    // MARK: Voice Message Recording
    func startVoiceMessageRecording() {
        // if call is connected need to restrict audio recording
        if AppEnvironment.shared.callManager.currentCall != nil {
            return
        }
        
        // update input view
        updateInputView()
        
        // Request permission if needed
        CustomSlideView.isFromExpandAttachment = false
        requestMicrophonePermissionIfNeeded() { [weak self] in
            self?.cancelVoiceMessageRecording()
        }
        // Keep screen on
        UIApplication.shared.isIdleTimerDisabled = true
        guard AVAudioSession.sharedInstance().recordPermission == .granted else { return }
        // Cancel any current audio playback
        audioPlayer?.stop()
        audioPlayer = nil
        // Create URL
        let directory = OWSTemporaryDirectory()
        let fileName = "\(NSDate.millisecondTimestamp()).m4a"
        let path = (directory as NSString).appendingPathComponent(fileName)
        let url = URL(fileURLWithPath: path)
        // Set up audio bchat
        let isConfigured = audioSession.startAudioActivity(recordVoiceMessageActivity)
        guard isConfigured else {
            return cancelVoiceMessageRecording()
        }
        // Set up audio recorder
        let settings: [String:NSNumber] = [
            AVFormatIDKey : NSNumber(value: kAudioFormatMPEG4AAC),
            AVSampleRateKey : NSNumber(value: 44100),
            AVNumberOfChannelsKey : NSNumber(value: 2),
            AVEncoderBitRateKey : NSNumber(value: 128 * 1024)
        ]
        let audioRecorder: AVAudioRecorder
        do {
            audioRecorder = try AVAudioRecorder(url: url, settings: settings)
            audioRecorder.isMeteringEnabled = true
            self.audioRecorder = audioRecorder
        } catch {
            SNLog("Couldn't start audio recording due to error: \(error).")
            return cancelVoiceMessageRecording()
        }
        // Limit voice messages to a minute
        audioTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: false, block: { [weak self] _ in
            self?.snInputView.hideVoiceMessageUI()
            self?.endVoiceMessageRecording()
        })
        // Prepare audio recorder
        guard audioRecorder.prepareToRecord() else {
            SNLog("Couldn't prepare audio recorder.")
            return cancelVoiceMessageRecording()
        }
        // Start recording
        guard audioRecorder.record() else {
            SNLog("Couldn't record audio.")
            return cancelVoiceMessageRecording()
        }
        audioRecorder.pause()
        audioRecorder.record()
    }

    func endVoiceMessageRecording() {
        UIApplication.shared.isIdleTimerDisabled = false
        // Hide the UI
        snInputView.hideVoiceMessageUI()
        // Cancel the timer
        audioTimer?.invalidate()
        // Check preconditions
        guard let audioRecorder = audioRecorder else { return }
        // For LongPress stop audio
        let player = try? AVAudioPlayer(contentsOf: audioRecorder.url)
        // Get duration
        var duration = audioRecorder.currentTime
        // For LongPress stop audio
        if player?.duration ?? 0.0 > 1 {
            duration = player?.duration ?? 0.0
        }
        // Stop the recording
        stopVoiceMessageRecording()
        // Check for user misunderstanding
        guard duration > 1 else {
            isAudioRecording = false
            self.audioRecorder = nil
            let title = NSLocalizedString("VOICE_MESSAGE_TOO_SHORT_ALERT_TITLE", comment: "")
            let message = NSLocalizedString("VOICE_MESSAGE_TOO_SHORT_ALERT_MESSAGE", comment: "")
            return OWSAlerts.showAlert(title: title, message: message)
        }
        // Get data
        let dataSourceOrNil = DataSourcePath.dataSource(with: audioRecorder.url, shouldDeleteOnDeallocation: true)
        self.audioRecorder = nil
        guard let dataSource = dataSourceOrNil else { return SNLog("Couldn't load recorded data.") }
        // Create attachment
        let fileName = (NSLocalizedString("VOICE_MESSAGE_FILE_NAME", comment: "") as NSString).appendingPathExtension("m4a")
        dataSource.sourceFilename = fileName
        let attachment = SignalAttachment.voiceMessageAttachment(dataSource: dataSource, dataUTI: UTType.mpeg4Audio.identifier)
        guard !attachment.hasError else {
            return showErrorAlert(for: attachment, onDismiss: nil)
        }
        // Send attachment
        sendAttachments([ attachment ], with: "")
        audioPlayer = nil
        isAudioRecording = false
    }

    func cancelVoiceMessageRecording() {
        snInputView.hideVoiceMessageUI()
        audioTimer?.invalidate()
        stopVoiceMessageRecording()
        audioRecorder = nil
        audioPlayer = nil
        hideAttachmentExpandedButtons()
        isAudioRecording = false
    }
    
    func pauseRecording() {
        audioRecorder?.stop()
    }
    
    func resumeAudioRecording() {
        // For Resume Audio Don't Delete
//        audioRecorder?.record()
    }
    
    func deleteRecording() {
        isAudioRecording = false
        cancelVoiceMessageRecording()
    }
    
    func showAlertForAudioRecordingIsOn() {
        let alert = UIAlertController(title: NSLocalizedString(Alert.Alert_BChat_title, comment: ""), message: NSLocalizedString(Alert.Alert_Recording_On, comment: ""), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString(Alert.Alert_BChat_Ok, comment: ""), style: .default, handler: nil))
        present(alert, animated: true, completion: nil)
    }
    
    func playRecording() {
        let url = (audioRecorder?.url)!
        let owsAudioPlayer = OWSAudioPlayer(mediaUrl: url, audioBehavior: .audioMessagePlayback)
        owsAudioPlayer.isLooping = false
        if audioPlayer == nil {
            audioPlayer = owsAudioPlayer
        }
        if isAudioPlaying {
            audioPlayer!.pause()
        } else {
            audioPlayer!.play()
        }
        isAudioPlaying = !isAudioPlaying
    }

    func stopVoiceMessageRecording() {
        audioRecorder?.stop()
        audioSession.endAudioActivity(recordVoiceMessageActivity)
    }
    
    // MARK: - Data Extraction Notifications
    @objc func sendScreenshotNotificationIfNeeded() {
        guard viewIfLoaded?.window != nil else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastScreenshotNotificationTime > 1 else { return }
        lastScreenshotNotificationTime = now
        guard let thread = thread as? TSContactThread else { return }
            if thread.isNoteToSelf() { return }
            let publicKey = thread.contactBChatID()
            let contact: Contact = Storage.shared.getContact(with: publicKey)!
            if contact.isBlocked { return }
            Storage.write { transaction in
              let messageToSend = DataExtractionNotificationInfoMessage(type: .ownScreenshotNotification, sentTimestamp: NSDate.millisecondTimestamp(), thread: self.thread, referencedAttachmentTimestamp: nil)
              messageToSend.save(with: transaction)
              let message = DataExtractionNotification()
              message.kind = .screenshot
              MessageSender.send(message, in: self.thread, using: transaction)
            }
    }
    
    func sendMediaSavedNotificationIfNeeded(for viewItem: ConversationViewItem) {
        guard thread is TSContactThread, viewItem.interaction.interactionType() == .incomingMessage else { return }
        let message = DataExtractionNotification()
        message.kind = .mediaSaved(timestamp: viewItem.interaction.timestamp)
        Storage.write { transaction in
            MessageSender.send(message, in: self.thread, using: transaction)
        }
    }

    // MARK: - Convenience
    func showErrorAlert(for attachment: SignalAttachment, onDismiss: (() -> ())?) {
        let title = NSLocalizedString("ATTACHMENT_ERROR_ALERT_TITLE", comment: "")
        let message = attachment.localizedErrorDescription ?? SignalAttachment.missingDataErrorMessage
        
        OWSAlerts.showAlert(title: title, message: message, buttonTitle: nil) { _ in
            onDismiss?()
        }
    }
}

// MARK: - UIDocumentInteractionControllerDelegate

extension ConversationVC: UIDocumentInteractionControllerDelegate {
    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
        return self
    }
}

private extension String {
    func containsMentionToken(for displayName: String) -> Bool {
        let token = "@\(displayName)"
        guard let range = range(of: token) else { return false }

        if range.lowerBound > startIndex {
            let before = self[index(before: range.lowerBound)]
            if before.isMentionBoundary == false {
                return false
            }
        }

        if range.upperBound < endIndex {
            let after = self[range.upperBound]
            if after.isMentionBoundary == false {
                return false
            }
        }

        return true
    }
}

private extension Character {
    var isMentionBoundary: Bool {
        unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) == false
        }
    }
}

// MARK: - Message Request Actions

extension ConversationVC {
    
    func approveMessageRequestIfNeeded(for thread: TSThread?, isNewThread: Bool, timestamp: UInt64) -> Promise<Void> {
        guard let contactThread: TSContactThread = thread as? TSContactThread else { return Promise.value(()) }
        
        // If the contact doesn't exist then we should create it so we can store the 'isApproved' state
        // (it'll be updated with correct profile info if they accept the message request so this
        // shouldn't cause weird behaviours)
        let bchatId: String = contactThread.contactBChatID()
        let contact: Contact = (Storage.shared.getContact(with: bchatId) ?? Contact(bchatID: bchatId))
        
        guard !contact.isApproved else { return Promise.value(()) }
        
        return Promise.value(())
            .then { [weak self] _ -> Promise<Void> in
                guard !isNewThread else { return Promise.value(()) }
                guard let strongSelf = self else {
                    return Promise(error: MessageSender.Error.noThread)
                }
                
                // If we aren't creating a new thread (ie. sending a message request) then send a
                // messageRequestResponse back to the sender (this allows the sender to know that
                // they have been approved and can now use this contact in closed groups)
                let (promise, seal) = Promise<Void>.pending()
                let messageRequestResponse: MessageRequestResponse = MessageRequestResponse(
                    isApproved: true
                )
                messageRequestResponse.sentTimestamp = timestamp
                if strongSelf.presentedViewController is OWSNavigationController {
                    strongSelf.dismiss(animated: true, completion: nil)
                }
                // Show a loading indicator
                ModalActivityIndicatorViewController.present(fromViewController: strongSelf, canCancel: false) { _ in
                    seal.fulfill(())
                }
                
                return promise
                    .then { _ -> Promise<Void> in
                        let (promise, seal) = Promise<Void>.pending()
                        Storage.writeSync { transaction in
                            MessageSender.sendNonDurably(messageRequestResponse, in: contactThread, using: transaction)
                                .done { seal.fulfill(()) }
                                .catch { _ in seal.fulfill(()) } // Fulfill even if this failed; the configuration in the swarm should be at most 2 days old
                                .retainUntilComplete()
                        }
                        
                        return promise
                    }
                    .map { _ in
                        DispatchQueue.main.async {
                            if self?.presentedViewController is ModalActivityIndicatorViewController {
                                self?.dismiss(animated: true, completion: nil) // Dismiss the loader
                            }
                            Storage.writeSync { transaction in
                                let infoMessage = TSInfoMessage(timestamp: timestamp - 1, in: thread!, messageType: .messageRequestAcceptedByYou, customMessage: "You have accepted the message request")
                                infoMessage.save(with: transaction)
                            }
                        }
                    }
            }
            .map { _ in
                // Default 'didApproveMe' to true for the person approving the message request
                Storage.write { transaction in
                    contact.isApproved = true
                    contact.didApproveMe = (contact.didApproveMe || !isNewThread)
                    Storage.shared.setContact(contact, using: transaction)
                }
                
                // Send a sync message with the details of the contact
                MessageSender.syncConfiguration(forceSyncNow: true).retainUntilComplete()
                
                // Hide the 'messageRequestView' since the request has been approved and force a config
                // sync to propagate the contact approval state (both must run on the main thread)
                DispatchQueue.main.async { [weak self] in
                    let messageRequestViewWasVisible: Bool = (self?.messageRequestView.isHidden == false)
                    
                    UIView.animate(withDuration: 0.3) {
                        self?.messageRequestView.isHidden = true
                        self?.scrollButtonMessageRequestsBottomConstraint?.isActive = false
                        self?.scrollButtonBottomConstraint?.isActive = true
                        
                        // Update the table content inset and offset to account for the dissapearance of
                        // the messageRequestsView
                        if messageRequestViewWasVisible {
                            let messageRequestsOffset: CGFloat = ((self?.messageRequestView.bounds.height ?? 0) + 16)
                            let oldContentInset: UIEdgeInsets = (self?.messagesTableView.contentInset ?? UIEdgeInsets.zero)
                            self?.messagesTableView.contentInset = UIEdgeInsets(
                                top: 0,
                                leading: 0,
                                bottom: max(oldContentInset.bottom - messageRequestsOffset, 0),
                                trailing: 0
                            )
                        }
                    }
                    
                    // Update UI
                    self?.updateNavBarButtons()
                    if let viewControllers: [UIViewController] = self?.navigationController?.viewControllers,
                       let messageRequestsIndex = viewControllers.firstIndex(where: { $0 is MessageRequestsViewController }),
                       messageRequestsIndex > 0 {
                        var newViewControllers = viewControllers
                        newViewControllers.remove(at: messageRequestsIndex)
                        self?.navigationController?.setViewControllers(newViewControllers, animated: false)
                    }
                }
            }
    }

    @objc func acceptMessageRequest() {
        let alert = UIAlertController(title: "", message: NSLocalizedString("ACCEPT_REQUEST_CONFIRMATION", comment: ""), preferredStyle: .alert)
        let Cancel = UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: { action in
        })
        alert.addAction(Cancel)
        let Accept = UIAlertAction(title: NSLocalizedString("ACCEPT", comment: ""), style: .default, handler: { action in
            
            let promise: Promise<Void> = self.approveMessageRequestIfNeeded (
                for: self.thread,
                isNewThread: false,
                timestamp: NSDate.millisecondTimestamp()
            )
            
            // Show an error indicating that approving the thread failed
            promise.catch(on: DispatchQueue.main) { [weak self] _ in
                let alert = UIAlertController(title: "BChat", message: NSLocalizedString("MESSAGE_REQUESTS_APPROVAL_ERROR_MESSAGE", comment: ""), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil))
                self?.present(alert, animated: true, completion: nil)
            }
            promise.retainUntilComplete()
            
        })
        Cancel.setValue(UIColor.lightGray, forKey: "titleTextColor")
        Accept.setValue(Colors.bothGreenColor, forKey: "titleTextColor")
        alert.addAction(Accept)
        DispatchQueue.main.async(execute: {
            self.present(alert, animated: true)
        })
    }
    
    @objc func deleteMessageRequest() {
        guard let uniqueId: String = thread.uniqueId else { return }
        let alert = UIAlertController(title: "", message: NSLocalizedString("CONVERSATION_DECLINE_REQUEST_CONFIRM", comment: ""), preferredStyle: .alert)
        let ok = UIAlertAction(title: NSLocalizedString("CANCEL", comment: ""), style: .default, handler: { action in
        })
        alert.addAction(ok)
        let cancel = UIAlertAction(title: NSLocalizedString("DECLINE", comment: ""), style: .default, handler: { action in
            // Delete the request
            Storage.write(
                with: { [weak self] transaction in
                    Storage.shared.cancelPendingMessageSendJobs(for: uniqueId, using: transaction)
                    
                    // Update the contact
                    if let contactThread: TSContactThread = self?.thread as? TSContactThread {
                        let bchatId: String = contactThread.contactBChatID()
                        
                        if let contact: Contact = Storage.shared.getContact(with: bchatId) {
                            // Stop observing the `BlockListDidChange` notification (we are about to pop the screen
                            // so showing the banner just looks buggy)
                            if let strongSelf = self {
                                NotificationCenter.default.removeObserver(strongSelf, name: .contactBlockedStateChanged, object: nil)
                            }
                            
                            contact.isApproved = false
                            contact.isBlocked = true
                            
                            // Note: We set this to true so the current user will be able to send a
                            // message to the person who originally sent them the message request in
                            // the future if they unblock them
                            contact.didApproveMe = true
                            
                            Storage.shared.setContact(contact, using: transaction)
                        }
                    }
                    
                    // Delete all thread content
                    self?.thread.removeAllThreadInteractions(with: transaction)
                },
                completion: { [weak self] in
                    // Force a config sync and pop to the previous screen
                    MessageSender.syncConfiguration(forceSyncNow: true).retainUntilComplete()
                    
                    // Remove the thread after the config message is sent.
                    // Otherwise the blocked user won't be included in the
                    // config message.
                    self?.thread.remove()
                    
                    DispatchQueue.main.async {
                        self?.navigationController?.popViewController(animated: true)
                    }
                }
            )
        })
        ok.setValue(UIColor.lightGray, forKey: "titleTextColor")
        cancel.setValue(UIColor.red, forKey: "titleTextColor")
        alert.addAction(cancel)
        DispatchQueue.main.async(execute: {
            self.present(alert, animated: true)
        })
    }
    
    func showReactionList(_ viewItem: ConversationViewItem, selectedReaction: EmojiWithSkinTones?) {
        guard let thread = thread as? TSGroupThread else { return }
        guard let message = viewItem.interaction as? TSMessage, message.reactions.count > 0 else { return }
        let reactionListSheet = ReactionListSheet(for: viewItem, thread: thread) {
            self.isInputViewShow = true
            self.snInputView.isHidden = false
        }
        showingReactionListForMessageId = viewItem.interaction.uniqueId
        reactionListSheet.delegate = self
        reactionListSheet.selectedReaction = selectedReaction
        reactionListSheet.modalPresentationStyle = .overFullScreen
        present(reactionListSheet, animated: true) {
            self.isInputViewShow = false
        }
    }
    
    func react(_ viewItem: ConversationViewItem, with emoji: EmojiWithSkinTones) {
        Storage.write { transaction in
            Storage.shared.recordRecentEmoji(emoji, transaction: transaction)
        }
        guard let message = viewItem.interaction as? TSMessage else { return }
        if message.reactions.count == 0 {
            addReaction(viewItem, with: emoji.rawValue)
        } else {
            let oldRecord = message.reactions.first { reaction in
                (reaction as! ReactMessage).authorId == getUserHexEncodedPublicKey()
            }
            let isAlreadyReacted = message.reactions.contains(oldRecord as? ReactMessage ?? false)
            if (isAlreadyReacted && (oldRecord as! ReactMessage).emoji == emoji.rawValue) {
                removeReaction(viewItem, with: emoji.rawValue)
            } else {
                if isAlreadyReacted {
                    removeReaction(viewItem, with: (oldRecord as! ReactMessage).emoji!)
                }
                DispatchQueue.main.async {
                    self.addReaction(viewItem, with: emoji.rawValue)
                }
            }
        }
    }
    
    func quickReact(_ viewItem: ConversationViewItem, with emoji: EmojiWithSkinTones) {
        react(viewItem, with: emoji)
    }
    
    func cancelReact(_ viewItem: ConversationViewItem, for emoji: String) {
        removeReaction(viewItem, with: emoji)
    }
    
    func cancelAllReact(reactMessages: [ReactMessage]) {
        guard let groupThread = thread as? TSGroupThread, groupThread.isOpenGroup else { return }
        guard let threadId = groupThread.uniqueId, let openGroupV2 = Storage.shared.getV2OpenGroup(for: threadId) else { return }
        OpenGroupAPIV2.batchDeleteMessages(for: openGroupV2.room, on: openGroupV2.server, messageIds: reactMessages.compactMap{ $0.messageId })
    }
    
    func addReaction(_ viewItem: ConversationViewItem, with emoji: String) {
        guard let message = viewItem.interaction as? TSMessage else { return }
        
        let visibleMessage = VisibleMessage()
        let sentTimestamp: UInt64 = NSDate.millisecondTimestamp()
        visibleMessage.sentTimestamp = sentTimestamp
        var authorId = getUserHexEncodedPublicKey()
        let reactMessage = ReactMessage(timestamp: sentTimestamp, authorId: authorId, emoji: emoji)
        
        Storage.write(
            with: { transaction in
                message.addReaction(reactMessage, transaction: transaction)
            },
            completion: {
                if let incomingMessage = message as? TSIncomingMessage { authorId = incomingMessage.authorId }
                let reactMessage = ReactMessage(timestamp: message.timestamp, authorId: authorId, emoji: emoji)
                visibleMessage.reaction = .from(reactMessage)
                visibleMessage.reaction?.kind = .react
                Storage.write { transaction in
                    MessageSender.send(visibleMessage, in: self.thread, using: transaction)
                }
            }
        )
    }
    
    func removeReaction(_ viewItem: ConversationViewItem, with emoji: String) {
        guard let message = viewItem.interaction as? TSMessage else { return }
        
        let authorId = getUserHexEncodedPublicKey()
        let sentTimestamp: UInt64 = NSDate.millisecondTimestamp()
        let reactMessage = ReactMessage(timestamp: sentTimestamp, authorId: authorId, emoji: emoji)
            
        Storage.write(
            with: { transaction in
                message.removeReaction(reactMessage, transaction: transaction)
            },
            completion: {
                let visibleMessage = VisibleMessage()
                visibleMessage.sentTimestamp = sentTimestamp
                let reactMessage = ReactMessage(timestamp: message.timestamp, authorId: authorId, emoji: emoji)
                visibleMessage.reaction = .from(reactMessage)
                visibleMessage.reaction?.kind = .remove
                Storage.write { transaction in
                    MessageSender.send(visibleMessage, in: self.thread, using: transaction)
                }
            }
        )
    }
    
    func showFullEmojiKeyboard(_ viewItem: ConversationViewItem) {
        hideInputAccessoryView()
        isEmojiSheetPresented = true
        let window = ContextMenuWindow()
        let emojiPicker = EmojiPickerSheet(
            completionHandler: { [weak self] emoji in
                guard let strongSelf = self else { return }
                guard let emoji: EmojiWithSkinTones = emoji else { return }
                strongSelf.react(viewItem, with: emoji)
                isEmojiSheetPresented = false
            }, dismiss: {
                [weak self] in
                window.isHidden = true
                guard let self = self else { return }
                self.emojiPickersheet = nil
                self.contextMenuWindow = nil
                self.scrollButton.alpha = 0
                UIView.animate(withDuration: 0.25) {
                    self.scrollButton.alpha = self.getScrollButtonOpacity()
                    self.unreadCountView.alpha = self.scrollButton.alpha
                }
                isEmojiSheetPresented = false
            }
        )
        self.emojiPickersheet = emojiPicker
        contextMenuWindow = window
        window.rootViewController = emojiPickersheet
        window.makeKeyAndVisible()
        window.backgroundColor = .clear
    }
    
    func showInputAccessoryView() {
        UIView.animate(withDuration: 0.25, animations: {
            self.inputAccessoryView?.isHidden = false
            self.inputAccessoryView?.alpha = 1
        }, completion: { _ in
            self.restoreBottomInsetAfterInputBarShown()
        })
    }

    func hideInputAccessoryView() {
        UIView.animate(withDuration: 0.25, animations: {
            self.inputAccessoryView?.isHidden = true
            self.inputAccessoryView?.alpha = 0
        })
    }
    
    func mediaDownloadDescription(_ name: String) -> NSAttributedString {
        let string = LocalizedString(key: "DOWNLOAD_MEDIA_CONFIRMATION", comment: "") + " \(name)?"
        let attributedString = NSMutableAttributedString(string: string)
        // Apply bold font to "Name" for Media download
        let boldFontAttribute: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: Fonts.boldOpenSans(ofSize: 14)]
        attributedString.addAttributes(boldFontAttribute, range: (string as NSString).range(of: "\(name)"))
        // The attributed string
        return attributedString
    }
    
    func updateAttachmentButtonLayout() {
        var constraintValue: CGFloat = 4
        let inputTextViewLines = snInputView.inputTextView.numberOfVisibleLines
        if inputTextViewLines >= 2 {
            constraintValue = inputTextViewLines == 3 ? 16 :
            inputTextViewLines >= 4 ? 28 : constraintValue
        }
        
        if snInputView.quoteDraftInfo != nil {
            let msg: VisibleMessage = VisibleMessage()
            msg.quote = VisibleMessage.Quote.from(snInputView.quoteDraftInfo?.model)
            if let quoteText = msg.quote?.text {
                constraintValue += quoteText.count >= 100 ? 78 : 68
            } else {
                constraintValue += 68
            }
        }
        
        DispatchQueue.main.async {
            UIView.animate(withDuration: 0.25) {
                bottomConstraintOfAttachmentButton = constraintValue
            }
        }
    }
    
    func updateFrame(_ isUpdate: Bool) {
        if !isKeyboardPresented {
            UIView.animate(withDuration: 0.25) {
                self.messageRequestsViewBotomConstraint?.constant = isUpdate ? -170 : -105
                self.scrollButtonBottomConstraint?.constant = isUpdate ? -170 : -105
                self.messagesTableView.contentInset.bottom = isUpdate ? 170 : 121
            }
        }
    }
    
    // MARK: - Sanitized Message
    
    func getSanitizedMessage(from text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        
        let cleanedLines = lines.compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Case 1: Bullet (•)
            if trimmed == "•" {
                // Convert back to original trigger ("-" or "*")
                return snInputView.inputTextView.lastBulletSymbol
            }
            
            if trimmed.hasPrefix("•") {
                let content = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                
                // Empty bullet → convert to "-" or "*"
                if content.isEmpty {
                    return snInputView.inputTextView.lastBulletSymbol
                }
                
                return "• \(content)"
            }
            
            // Case 2: Raw symbols (* or -) without formatting
            if trimmed == "*" || trimmed == "-" {
                return trimmed
            }
            
            return line
        }
        
        return cleanedLines.joined(separator: "\n")
    }
}

struct CustomSlideView {
    static var isFromExpandAttachment = false
    static var isFromNormalAttachment = false
}
