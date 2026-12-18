
// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit
import BChatUIKit

class ChangeLogNewVC: BaseVC, UITableViewDataSource, UITableViewDelegate{
    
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
    
    var versionArray = ["1.0.0", "1.1.0", "1.2.0", "1.2.1", "1.3.0", "1.3.1", "1.3.2", "1.3.3", "1.4.0", "1.4.1", "1.4.2", "1.4.4", "1.4.5", "1.5.0", "1.6.0", "1.6.1", "1.6.2", "1.7.0", "1.7.1", "1.7.2", "1.7.3", "1.7.4", "1.7.5", "1.7.6", "1.7.7", "1.7.9"]
    /// Localization keys for each version's bullet points (same order as versionArray)
    var descKeys: [[String]] = [
        ["CHANGELOG_ITEM_INITIAL_RELEASE", "CHANGELOG_ITEM_ADDED_CHANGELOG"],
        ["CHANGELOG_ITEM_MESSAGE_REQUEST", "CHANGELOG_ITEM_LINK_PREVIEW_DEFAULT", "CHANGELOG_ITEM_SWIPE_IMAGES"],
        ["CHANGELOG_ITEM_CALL_FEATURE", "CHANGELOG_ITEM_BLOCKED_CONTACTS_LIST", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_REPORT_ISSUE", "CHANGELOG_ITEM_INCHAT_PAYMENT_CARD", "CHANGELOG_ITEM_FONT_SIZE", "CHANGELOG_ITEM_FONT_OPEN_SANS", "CHANGELOG_ITEM_NO_CALL_BLOCKED", "CHANGELOG_ITEM_FIX_BLOCK_POPUP", "CHANGELOG_ITEM_SEED_VALIDATION", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_WALLET_BETA", "CHANGELOG_ITEM_WALLET_ADDRESS_BOOK", "CHANGELOG_ITEM_IMPROVED_UI_CONTENT", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_PAY_AS_YOU_CHAT", "CHANGELOG_ITEM_FIX_WALLET_CRASH", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_HARDFORK_18", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_FIX_MESSAGE_DELAY", "CHANGELOG_ITEM_BNS_NEW_CHAT_FUNDS", "CHANGELOG_ITEM_FIX_PAYMENT_ID", "CHANGELOG_ITEM_UPDATED_NODE_LIST", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_NEW_DESIGN", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_REVAMPED_UX", "CHANGELOG_ITEM_LINK_BNS_BADGE", "CHANGELOG_ITEM_NODE_CONNECTIVITY", "CHANGELOG_ITEM_OVERALL_PERFORMANCE", "CHANGELOG_ITEM_FIX_SOCIAL_GROUP", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_BNS_START_CHAT", "CHANGELOG_ITEM_UPDATED_APP_CONTENT", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_NEW_DESIGN_REVAMP", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_REVAMPED_UX", "CHANGELOG_ITEM_LINK_BNS_BADGE", "CHANGELOG_ITEM_NODE_CONNECTIVITY", "CHANGELOG_ITEM_OVERALL_PERFORMANCE", "CHANGELOG_ITEM_IMPROVED_SEARCH", "CHANGELOG_ITEM_BLOCK_ON_REQUEST", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_EMOJI_REACTION", "CHANGELOG_ITEM_ARCHIVE", "CHANGELOG_ITEM_SECRET_GROUP_INFO", "CHANGELOG_ITEM_SWAP_VIDEOS", "CHANGELOG_ITEM_FIX_CALL_CRASH", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_SHARE_MEDIA", "CHANGELOG_ITEM_GIF", "CHANGELOG_ITEM_FIX_REQUEST_FLOW", "CHANGELOG_ITEM_FIX_CHAT_SCREEN", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_SHARE_CONTACT", "CHANGELOG_ITEM_SCREENSHOT_NOTIFY", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_HARDFORK_20", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_REMOVED_WALLET", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_TEXT_FORMATTING", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_CRASH_ANR_FIXES", "CHANGELOG_ITEM_TEXT_FORMATTING_FIXES", "CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_MINOR_BUG_FIXES"],
        ["CHANGELOG_ITEM_IMPROVED_PUSH_NOTIFICATIONS", "CHANGELOG_ITEM_SIX_DIGIT_PIN", "CHANGELOG_ITEM_MINOR_BUG_FIXES"]
    ]
    
    /// Builds the localized bullet text for a version row
    private func localizedDescription(at index: Int) -> String {
        // Changelog content stays in English in every language (product decision)
        let english = AppLanguage.manager.bundle(for: .english) ?? Bundle.main
        return descKeys[index]
            .map { "\u{2022} " + english.localizedString(forKey: $0, value: nil, table: nil) }
            .joined(separator: "\n")
    }
    var expandedRowArray = [false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false]
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Do any additional setup after loading the view.
        view.backgroundColor = Colors.viewBackgroundColorNew
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        self.title = NSLocalizedString("CHANGELOG", comment: "")
        setUpTopCornerRadius()
        
        view.addSubview(tableView)
        view.semanticContentAttribute = .forceLeftToRight
        tableView.semanticContentAttribute = .forceLeftToRight
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -0),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -0),
        ])
        
    }
    
    
    // MARK: - Navigation
    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return versionArray.count
    }
   
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // Configure cell for expanded state
        if expandedRowArray[indexPath.row] == true {
            let cell = ChangeLogTableCell2(style: .default, reuseIdentifier: "ChangeLogTableCell2")
            cell.backgroundColor = .clear
            cell.selectionStyle = .none
            let logoImage = isLightMode ? "ic_dropdown_changelog_black" : "ic_dropdown_arrowNew"
            cell.expandArrowImage.image = UIImage(named: logoImage)
            cell.titleLabel.text = versionArray[indexPath.row]
            // Always English and left-to-right, even in Arabic: set the direction on the text itself,
            // because the label's paragraph style would otherwise follow the app language.
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .left
            paragraph.baseWritingDirection = .leftToRight
            paragraph.paragraphSpacingBefore = 10
            cell.subTitleLabel.attributedText = NSAttributedString(
                string: localizedDescription(at: indexPath.row),
                attributes: [
                    .paragraphStyle: paragraph,
                    .font: cell.subTitleLabel.font as Any,
                    .foregroundColor: cell.subTitleLabel.textColor as Any
                ]
            )
            cell.expandArrowImage.tag = indexPath.row
            let tapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(expandArrowTapped(_:)))
            cell.expandArrowImage.addGestureRecognizer(tapGestureRecognizer)
            cell.expandArrowImage.isUserInteractionEnabled = true
            return cell
        } else {
            // Configure cell for normal state
            let cell = ChangeLogTableCell(style: .default, reuseIdentifier: "ChangeLogTableCell")
            cell.backgroundColor = .clear
            cell.selectionStyle = .none
            let logoImage = isLightMode ? "ic_down_black_changelog" : "ic_downArrow_Changelog"
            cell.arrowImage.image = UIImage(named: logoImage)
            cell.titleLabel.text = versionArray[indexPath.row]
            cell.arrowImage.tag = indexPath.row
            let tapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(arrowTapped(_:)))
            cell.arrowImage.addGestureRecognizer(tapGestureRecognizer)
            cell.arrowImage.isUserInteractionEnabled = true
            return cell
        }
    }
    
    func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        expandedRowArray[indexPath.row].toggle()
        tableView.reloadRows(at: [indexPath], with: .automatic)
    }
    
    @objc func expandArrowTapped(_ sender: UITapGestureRecognizer) {
        if let index = sender.view?.tag {
            expandedRowArray[index].toggle()
            tableView.reloadRows(at: [IndexPath(row: index, section: 0)], with: .automatic)
        }
    }
    
    @objc func arrowTapped(_ sender: UITapGestureRecognizer) {
        if let index = sender.view?.tag {
            expandedRowArray[index].toggle()
            tableView.reloadRows(at: [IndexPath(row: index, section: 0)], with: .automatic)
        }
    }
    
}

class ChangeLogTableCell: UITableViewCell {
    // MARK: - Properties
    lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.cellBackgroundColorForChangeLog
        view.layer.borderColor = Colors.borderColor.cgColor
        view.layer.borderWidth = 1
        view.layer.cornerRadius = 10
        return view
    }()
    lazy var arrowImage: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        let logoImage = isLightMode ? "ic_down_black_changelog" : "ic_downArrow_Changelog"
        imageView.image = UIImage(named: logoImage, in: Bundle.main, compatibleWith: nil)?.withRenderingMode(.alwaysOriginal)
        return imageView
    }()
    lazy var circularView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.image = UIImage(named: "ic_fullCircle", in: Bundle.main, compatibleWith: nil)?.withRenderingMode(.alwaysOriginal)
        return imageView
    }()
    lazy var titleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.aboutContentLabelColor
        result.font = Fonts.boldOpenSans(ofSize: 18)
        result.textAlignment = .left
        result.semanticContentAttribute = .forceLeftToRight
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    
    // MARK: - Initialization
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        // Add subviews to the cell
        semanticContentAttribute = .forceLeftToRight
        contentView.semanticContentAttribute = .forceLeftToRight
        contentView.addSubview(backGroundView)
        backGroundView.addSubview(circularView)
        backGroundView.addSubview(titleLabel)
        backGroundView.addSubview(arrowImage)
        
        // Changelog stays left-to-right in every language: physical left/right anchors, not leading/trailing
        NSLayoutConstraint.activate([
            backGroundView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            backGroundView.leftAnchor.constraint(equalTo: contentView.leftAnchor, constant: 10),
            backGroundView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),
            backGroundView.rightAnchor.constraint(equalTo: contentView.rightAnchor, constant: -10),
            circularView.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 25),
            circularView.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -25),
            circularView.leftAnchor.constraint(equalTo: backGroundView.leftAnchor, constant: 15),
            circularView.widthAnchor.constraint(equalToConstant: 8),
            circularView.heightAnchor.constraint(equalToConstant: 8),
            circularView.centerYAnchor.constraint(equalTo: backGroundView.centerYAnchor),
            titleLabel.leftAnchor.constraint(equalTo: circularView.rightAnchor, constant: 20),
            titleLabel.centerYAnchor.constraint(equalTo: backGroundView.centerYAnchor),
            arrowImage.widthAnchor.constraint(equalToConstant: 22),
            arrowImage.heightAnchor.constraint(equalToConstant: 22),
            arrowImage.rightAnchor.constraint(equalTo: backGroundView.rightAnchor, constant: -14),
            arrowImage.centerYAnchor.constraint(equalTo: backGroundView.centerYAnchor),
        ])
    }
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
}

class ChangeLogTableCell2: UITableViewCell {
    // MARK: - Properties
    lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.cellBackgroundColorForChangeLog
        view.layer.borderColor = Colors.borderColor.cgColor
        view.layer.borderWidth = 1
        view.layer.cornerRadius = 10
        return view
    }()
    lazy var expandArrowImage: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        let logoImage = isLightMode ? "ic_down_black_changelog" : "ic_downArrow_Changelog"
        imageView.image = UIImage(named: logoImage, in: Bundle.main, compatibleWith: nil)?.withRenderingMode(.alwaysOriginal)
        return imageView
    }()
    lazy var circularView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.image = UIImage(named: "ic_fullCircle", in: Bundle.main, compatibleWith: nil)?.withRenderingMode(.alwaysOriginal)
        return imageView
    }()
    lazy var titleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.aboutContentLabelColor
        result.font = Fonts.boldOpenSans(ofSize: 18)
        result.textAlignment = .left
        result.semanticContentAttribute = .forceLeftToRight
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }()
    let subTitleLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.aboutContentLabelColor
        result.font = Fonts.regularOpenSans(ofSize: 16)
        result.textAlignment = .left
        result.semanticContentAttribute = .forceLeftToRight
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        // Set up attributed text with space before the text
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.paragraphSpacingBefore = 10  // Adjust the value for the desired top space
        let attributedText = NSAttributedString(
            string: " ",
            attributes: [
                .paragraphStyle: paragraphStyle
            ]
        )
        result.attributedText = attributedText
        return result
    }()
    
    // MARK: - Initialization
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        // Add subviews to the cell
        semanticContentAttribute = .forceLeftToRight
        contentView.semanticContentAttribute = .forceLeftToRight
        contentView.addSubview(backGroundView)
        backGroundView.addSubview(circularView)
        backGroundView.addSubview(titleLabel)
        backGroundView.addSubview(expandArrowImage)
        backGroundView.addSubview(subTitleLabel)
        
        // Changelog stays left-to-right in every language: physical left/right anchors, not leading/trailing
        NSLayoutConstraint.activate([
            backGroundView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            backGroundView.leftAnchor.constraint(equalTo: contentView.leftAnchor, constant: 10),
            backGroundView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),
            backGroundView.rightAnchor.constraint(equalTo: contentView.rightAnchor, constant: -10),
            circularView.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 25),
            circularView.leftAnchor.constraint(equalTo: backGroundView.leftAnchor, constant: 15),
            circularView.widthAnchor.constraint(equalToConstant: 8),
            circularView.heightAnchor.constraint(equalToConstant: 8),
            titleLabel.leftAnchor.constraint(equalTo: circularView.rightAnchor, constant: 20),
            titleLabel.centerYAnchor.constraint(equalTo: circularView.centerYAnchor),
            expandArrowImage.widthAnchor.constraint(equalToConstant: 22),
            expandArrowImage.heightAnchor.constraint(equalToConstant: 22),
            expandArrowImage.rightAnchor.constraint(equalTo: backGroundView.rightAnchor, constant: -14),
            expandArrowImage.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 18),
            subTitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            subTitleLabel.leftAnchor.constraint(equalTo: titleLabel.leftAnchor),
            subTitleLabel.rightAnchor.constraint(equalTo: backGroundView.rightAnchor, constant: -18),
            subTitleLabel.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -25),
            
        ])
    }
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
}

