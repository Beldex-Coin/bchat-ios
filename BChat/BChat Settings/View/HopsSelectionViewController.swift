// Copyright © 2025 Beldex International Limited OU. All rights reserved.

import UIKit
import BChatMessagingKit

/// Lets the user pick the onion routing hop count.
/// The selection is held locally until the user taps OK, at which point it is handed back to the
/// caller so it can be persisted. Tapping Cancel discards the selection.
///
/// The layout mirrors the Android `OnionRoutingHopSelectionDialogFragment`:
/// - Rounded, bordered option rows (green border on the selected option).
/// - An info icon followed by the description of the selected option.
class HopsSelectionViewController: BaseVC {
    
    // MARK: - Properties
    
    private let initiallySelectedHops: OnionRoutingHops
    private var selectedHops: OnionRoutingHops
    
    /// Invoked with the chosen option when the user confirms. Not invoked on cancel.
    var onConfirm: ((OnionRoutingHops) -> Void)?
    
    /// The interactive rows, keyed by the option they represent, so their appearance can be refreshed.
    private var optionRows: [OnionRoutingHops: OptionRow] = [:]
    
    private lazy var backGroundView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = Colors.smallBackGroundColor
        view.layer.cornerRadius = 20
        view.layer.borderWidth = 1
        view.layer.borderColor = Colors.borderColorNew.cgColor
        return view
    }()
    
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = Colors.titleColor3
        label.font = Fonts.boldOpenSans(ofSize: 16)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = NSLocalizedString("ONION_ROUTING_HOPS_TITLE", comment: "Title of the dialog used to pick the onion routing hops")
        return label
    }()
    
    private lazy var descriptionLabel: UILabel = {
        let label = UILabel()
        label.textColor = Colors.titleColor
        label.font = Fonts.regularOpenSans(ofSize: 12)
        label.numberOfLines = 0
        label.textAlignment = .natural // follows the in-app language (right in Arabic)
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private lazy var infoIconView: UIImageView = {
        let imageView = UIImageView(image: UIImage(named: "ic_info")?.withRenderingMode(.alwaysTemplate))
        imageView.tintColor = Colors.titleColor
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()
    
    private lazy var descriptionStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [infoIconView, descriptionLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        return stack
    }()
    
    private lazy var optionsStackView: UIStackView = {
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        return stack
    }()
    
    private lazy var okButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("OK", comment: ""), for: .normal)
        button.layer.cornerRadius = Values.buttonRadius
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = Colors.bothGreenColor
        button.titleLabel?.font = Fonts.regularOpenSans(ofSize: 14)
        button.setTitleColor(Colors.bothWhiteColor, for: .normal)
        button.addTarget(self, action: #selector(okButtonTapped), for: .touchUpInside)
        return button
    }()
    
    private lazy var cancelButton: UIButton = {
        let button = UIButton()
        button.setTitle(NSLocalizedString("CANCEL", comment: ""), for: .normal)
        button.layer.cornerRadius = Values.buttonRadius
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.borderWidth = 0.5
        button.layer.borderColor = Colors.bothGreenColor.cgColor
        button.backgroundColor = Colors.bothGreenWithAlpha10
        button.titleLabel?.font = Fonts.regularOpenSans(ofSize: 14)
        button.setTitleColor(Colors.cancelButtonTitleColor, for: .normal)
        button.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        return button
    }()
    
    private lazy var buttonStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [cancelButton, okButton])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fillEqually
        stack.spacing = 8
        stack.isLayoutMarginsRelativeArrangement = true
        return stack
    }()
    
    // MARK: - Initialize
    
    init(selectedHops: OnionRoutingHops) {
        self.initiallySelectedHops = selectedHops
        self.selectedHops = selectedHops
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .overFullScreen
        self.modalTransitionStyle = .crossDissolve
    }
    
    required init?(coder: NSCoder) {
        preconditionFailure("Use init(selectedHops:) instead.")
    }
    
    override init(nibName: String?, bundle: Bundle?) {
        preconditionFailure("Use init(selectedHops:) instead.")
    }
    
    // MARK: - Life cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = Colors.backGroundColorWithAlpha
        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
        blurView.frame = view.bounds
        view.addSubview(blurView)
        view.addSubview(backGroundView)
        
        buildOptions()
        backGroundView.addSubViews(titleLabel, optionsStackView, descriptionStackView, buttonStackView)
        
        updateSelection()
        
        NSLayoutConstraint.activate([
            backGroundView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            backGroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            backGroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            titleLabel.topAnchor.constraint(equalTo: backGroundView.topAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            
            optionsStackView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
            optionsStackView.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 20),
            optionsStackView.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            
            descriptionStackView.topAnchor.constraint(equalTo: optionsStackView.bottomAnchor, constant: 16),
            descriptionStackView.leadingAnchor.constraint(equalTo: optionsStackView.leadingAnchor, constant: 4),
            descriptionStackView.trailingAnchor.constraint(equalTo: optionsStackView.trailingAnchor, constant: -4),
            
            infoIconView.widthAnchor.constraint(equalToConstant: 15),
            infoIconView.heightAnchor.constraint(equalToConstant: 15),
            
            buttonStackView.topAnchor.constraint(equalTo: descriptionStackView.bottomAnchor, constant: 22),
            buttonStackView.leadingAnchor.constraint(equalTo: backGroundView.leadingAnchor, constant: 20),
            buttonStackView.trailingAnchor.constraint(equalTo: backGroundView.trailingAnchor, constant: -20),
            buttonStackView.bottomAnchor.constraint(equalTo: backGroundView.bottomAnchor, constant: -20),
            buttonStackView.heightAnchor.constraint(equalToConstant: 52),
            okButton.heightAnchor.constraint(equalToConstant: 52),
            cancelButton.heightAnchor.constraint(equalToConstant: 52)
        ])
    }
    
    // MARK: - Building
    
    private func buildOptions() {
        for hops in OnionRoutingHops.allCases {
            let row = OptionRow(hops: hops)
            row.addTarget(self, action: #selector(optionRowTapped(_:)), for: .touchUpInside)
            optionRows[hops] = row
            optionsStackView.addArrangedSubview(row)
        }
    }
    
    private func updateSelection() {
        for (hops, row) in optionRows {
            row.setSelected(hops == selectedHops)
        }
        descriptionLabel.text = selectedHops.optionDescription
    }
    
    // MARK: - Actions
    
    @objc private func optionRowTapped(_ sender: OptionRow) {
        selectedHops = sender.hops
        updateSelection()
    }
    
    @objc private func okButtonTapped(_ sender: UIButton) {
        let hops = selectedHops
        let callback = onConfirm
        // Dismiss first so that the caller can safely present a follow-up dialog (e.g. the
        // "turn off onion routing" confirmation) once this popup is no longer on screen.
        dismiss(animated: true) { callback?(hops) }
    }
    
    @objc private func cancelButtonTapped(_ sender: UIButton) {
        selectedHops = initiallySelectedHops
        dismiss(animated: true)
    }
}

// MARK: - Option row

/// A single, tappable, rounded option with a selection ring, matching the Android dialog.
private final class OptionRow: UIControl {
    
    let hops: OnionRoutingHops
    
    private static let cornerRadius: CGFloat = 12
    private static let ringSize: CGFloat = 13
    private static let dotSize: CGFloat = 7
    
    private let ring = UIView()
    private let dot = UIView()
    
    init(hops: OnionRoutingHops) {
        self.hops = hops
        super.init(frame: .zero)
        
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = Colors.cellGroundColor2
        layer.cornerRadius = OptionRow.cornerRadius
        layer.borderWidth = 1
        layer.masksToBounds = true
        
        ring.translatesAutoresizingMaskIntoConstraints = false
        ring.layer.cornerRadius = OptionRow.ringSize / 2
        ring.layer.borderWidth = 1
        
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = Colors.bothGreenColor
        dot.layer.cornerRadius = OptionRow.dotSize / 2
        ring.addSubview(dot)
        
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textColor = Colors.titleColor3
        label.font = Fonts.regularOpenSans(ofSize: 16)
        label.text = hops.displayName
        
        let content = UIStackView(arrangedSubviews: [ring, label])
        content.translatesAutoresizingMaskIntoConstraints = false
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = 12
        content.isUserInteractionEnabled = false
        addSubview(content)
        
        NSLayoutConstraint.activate([
            ring.widthAnchor.constraint(equalToConstant: OptionRow.ringSize),
            ring.heightAnchor.constraint(equalToConstant: OptionRow.ringSize),
            dot.widthAnchor.constraint(equalToConstant: OptionRow.dotSize),
            dot.heightAnchor.constraint(equalToConstant: OptionRow.dotSize),
            dot.centerXAnchor.constraint(equalTo: ring.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: ring.centerYAnchor),
            
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            content.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }
    
    required init?(coder: NSCoder) {
        preconditionFailure("Use init(hops:) instead.")
    }
    
    func setSelected(_ isSelected: Bool) {
        let borderColor = isSelected ? Colors.bothGreenColor : Colors.borderColorNew
        layer.borderColor = borderColor.cgColor
        ring.layer.borderColor = borderColor.cgColor
        dot.isHidden = !isSelected
    }
}
