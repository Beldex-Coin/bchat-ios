// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit



class AboutBNSViewController: BaseVC {

    private lazy var backgroundView: UIView = {
        let stackView = UIView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.backgroundColor = Colors.viewBackgroundColorNew
        stackView.layer.cornerRadius = 28
        stackView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        return stackView
    }()
    
    private lazy var aboutDetailsLabel: UITextView = {
        let result = UITextView()
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.tabStops = [NSTextTab(textAlignment: .left, location: 20, options: [:])]
        result.textColor = Colors.titleColor3
        result.font = Fonts.regularOpenSans(ofSize: 16)
        result.textAlignment = .natural
        result.translatesAutoresizingMaskIntoConstraints = false
        result.backgroundColor = .clear
        result.isEditable = false
        result.isSelectable = false
        return result
    }()
    
    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = Colors.setUpScreenBackgroundColor
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        self.title = NSLocalizedString("MY_ACCOUNT_ABOUT_BNS", comment: "")
        setUpTopCornerRadius()
        
        view.addSubview(backgroundView)
        backgroundView.addSubview(aboutDetailsLabel)
        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: view.topAnchor, constant: 0),
            backgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            backgroundView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -0),
            backgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -0),
            aboutDetailsLabel.topAnchor.constraint(equalTo: backgroundView.topAnchor, constant: 20),
            aboutDetailsLabel.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 20),
            aboutDetailsLabel.bottomAnchor.constraint(equalTo: backgroundView.bottomAnchor, constant: -10),
            aboutDetailsLabel.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -20),
        ])
        
        aboutDetailsLabel.attributedText = createAttributedString()
    }
    
    
    
    func createAttributedString() -> NSAttributedString {
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: Fonts.boldOpenSans(ofSize: 16),
            .foregroundColor: Colors.titleColor3
        ]
        
        let normalAttributes: [NSAttributedString.Key: Any] = [
            .font: Fonts.regularOpenSans(ofSize: 16),
            .foregroundColor: Colors.titleColor3
        ]
        
        let attributedString = NSMutableAttributedString()
        
        let title_Lang = NSLocalizedString("MY_ACCOUNT_BNS_HEADLINE", comment: "")
        let title = NSAttributedString(string: "\(title_Lang)\n", attributes: titleAttributes)
        
        let subtitle_Lang = NSLocalizedString("MY_ACCOUNT_BNS_HEADLINE_CONTENT", comment: "")
        let subtitle = NSAttributedString(string: "\(subtitle_Lang)\n\n", attributes: normalAttributes)
        let keyBenefits_Lang = NSLocalizedString("MY_ACCOUNT_KEY_BENEFITS", comment: "")
        let benefitsTitle = NSAttributedString(string: "\(keyBenefits_Lang):\n\n", attributes: titleAttributes)
        let unifiedTitle = NSLocalizedString("MY_ACCOUNT_UNIFIED_IDENTITY", comment: "")
        let unified_content = NSLocalizedString("MY_ACCOUNT_UNIFIED_IDENTITY_CONTENT", comment: "")
        let easeTitle = NSLocalizedString("MY_ACCOUNT_EASE_OF_USE", comment: "")
        let easeContent = NSLocalizedString("MY_ACCOUNT_EASE_OF_USE_CONTENT", comment: "")
        let badgeTitle = NSLocalizedString("MY_ACCOUNT_BADGE", comment: "")
        let badgeContent = NSLocalizedString("MY_ACCOUNT_BADGE_CONTENT", comment: "")
        let benefits = NSAttributedString(string: """
            \u{2022}  \(unifiedTitle): \(unified_content).\n
            \u{2022}  \(easeTitle): \(easeTitle).\n
            \u{2022}  \(badgeTitle): \(badgeContent).\n\n
            """, attributes: normalAttributes)
        let pricingTitle_Lang = NSLocalizedString("MY_ACCOUNT_PRICING", comment: "")
        let pricing1_Lang = NSLocalizedString("MY_ACCOUNT_PRICING_1", comment: "")
        let pricing2_Lang = NSLocalizedString("MY_ACCOUNT_PRICING_2", comment: "")
        let pricing3_Lang = NSLocalizedString("MY_ACCOUNT_PRICING_3", comment: "")
        let pricingTitle = NSAttributedString(string: "\(pricingTitle_Lang): ", attributes: titleAttributes)
        let pricing1 = NSAttributedString(string: "\(pricing1_Lang)", attributes: normalAttributes)
        let pricing2 = NSAttributedString(string: "\(pricing2_Lang)", attributes: titleAttributes)
        let pricing3 = NSAttributedString(string: "\(pricing3_Lang).\n\n", attributes: normalAttributes)
        let privacyTitle_Content = NSLocalizedString("MY_ACCOUNT_USING_BNS_CONTENT", comment: "")
        let privacyTitle = NSAttributedString(string: "\(privacyTitle_Content).\n\n", attributes: normalAttributes)
        let getStarted_Lang = NSLocalizedString("MY_ACCOUNT_USING_BNS_CONTENT", comment: "")
        let getStarted = NSAttributedString(string: "\(getStarted_Lang)", attributes: normalAttributes)
        
        attributedString.append(title)
        attributedString.append(subtitle)
        attributedString.append(benefitsTitle)
        attributedString.append(benefits)
        attributedString.append(pricingTitle)
        attributedString.append(pricing1)
        attributedString.append(pricing2)
        attributedString.append(pricing3)
        attributedString.append(privacyTitle)
        attributedString.append(getStarted)
        
        return attributedString
    }
    
    
}
