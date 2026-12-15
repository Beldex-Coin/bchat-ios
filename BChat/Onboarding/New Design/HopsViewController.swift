// Copyright © 2024 Beldex International Limited OU. All rights reserved.

import UIKit
import BChatUIKit
import BChatSnodeKit
import NVActivityIndicatorView

/// Displays the onion routing path currently used to deliver the user's messages.
///
/// Mirrors the Android `HopsScreen` (bug-fixes branch):
/// - A per-hop explanation at the top, the title reflecting the selected hop count.
/// - A vertical path: `You`, then each masternode (dashed connector → ring → node
///   title → country), then a final dashed connector and `Destination`.
/// - The number of intermediate rows matches the user's hop selection (0, 1 or 3).
class HopsViewController: BaseVC {

    // MARK: - Layout constants

    private enum Layout {
        static let filledDotSize: CGFloat = 16
        static let outlineDotSize: CGFloat = 12
        static let outlineDotBorderWidth: CGFloat = 2
        static let dotColumnWidth: CGFloat = 16
        static let nodeConnectorHeight: CGFloat = 48
        static let finalConnectorHeight: CGFloat = 64
        static let horizontalInset: CGFloat = 24
        static let rowsInset: CGFloat = 40
        static let topInset: CGFloat = 40
    }

    /// Dash pattern used by the vertical connectors between nodes.
    private static let connectorDashPattern: [CGFloat] = [4, 3]
    private static let connectorLineWidth: CGFloat = 1.5

    // MARK: - Properties

    private lazy var scrollView: UIScrollView = {
        let result = UIScrollView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.showsVerticalScrollIndicator = false
        return result
    }()

    private lazy var infoLabel: UILabel = {
        let result = UILabel()
        result.textColor = Colors.titleNewColor
        result.font = Fonts.regularOpenSans(ofSize: 12)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        result.lineBreakMode = .byWordWrapping
        return result
    }()

    /// Vertically stacked path rows (`You`, the masternodes and `Destination`).
    private lazy var rowsStackView: UIStackView = {
        let result = UIStackView()
        result.translatesAutoresizingMaskIntoConstraints = false
        result.axis = .vertical
        result.alignment = .leading
        result.spacing = 0
        return result
    }()

    private lazy var spinner: NVActivityIndicatorView = {
        let result = NVActivityIndicatorView(frame: CGRect.zero, type: .circleStrokeSpin, color: Colors.text, padding: nil)
        result.set(.width, to: 64)
        result.set(.height, to: 64)
        return result
    }()

    // MARK: - Life cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = Colors.mainBackGroundColor2
        navigationController?.navigationBar.topItem?.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
        setUpTopCornerRadius()

        view.addSubViews(scrollView, spinner)
        scrollView.addSubViews(infoLabel, rowsStackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Content is as wide as the screen (vertical scrolling only). Without this the content width
            // is undefined, and in right-to-left languages the content was pushed off the left edge.
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            infoLabel.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Layout.topInset),
            infoLabel.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Layout.horizontalInset),
            infoLabel.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Layout.horizontalInset),

            rowsStackView.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 16),
            rowsStackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Layout.rowsInset),
            rowsStackView.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Layout.horizontalInset),
            rowsStackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -(Layout.horizontalInset + 16)),

            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        if !NetworkReachabilityStatus.isConnectedToNetworkSignal() {
            showToast(message: NSLocalizedString("CHECK_INTERNET_CONNECTION", comment: ""), seconds: 1.0)
        }
        update()
        registerObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func registerObservers() {
        let notificationCenter = NotificationCenter.default
        notificationCenter.addObserver(self, selector: #selector(handlePathsUpdatedNotification), name: .buildingPaths, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handlePathsUpdatedNotification), name: .pathsBuilt, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handlePathsUpdatedNotification), name: .onionRequestPathCountriesLoaded, object: nil)
    }

    // MARK: - Updating

    @objc private func handlePathsUpdatedNotification() { update() }

    private func update() {
        let hopCount = OnionRequestAPI.onionRoutingPathCount
        setTitle(for: hopCount)
        infoLabel.attributedText = NSMutableAttributedString(
            string: explanationText(for: hopCount),
            attributes: [NSAttributedString.Key.paragraphStyle: paragraphStyle]
        )

        rowsStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let isDirect = (hopCount == 0) || !OnionRequestAPI.isOnionRoutingEnabled()
        let path: [Snode]? = isDirect ? nil : OnionRequestAPI.selectedHopPaths.first

        // Still building paths: keep the existing "building paths" state.
        if !isDirect, path == nil {
            spinner.alpha = 1
            rowsStackView.isHidden = true
            return
        }

        spinner.alpha = 0
        rowsStackView.isHidden = false

        let youLabel = makeTextLabel(NSLocalizedString("ONION_ROUTING_YOU", comment: "Label for the local user in the onion routing path"))
        rowsStackView.addArrangedSubview(youLabel)
        rowsStackView.setCustomSpacing(4, after: youLabel)

        rowsStackView.addArrangedSubview(makeFilledDot())

        if let path = path {
            for snode in path {
                let nodeBlock = makeNodeBlock(snode: snode, isGuard: OnionRequestAPI.guardSnodes.contains(snode))
                rowsStackView.addArrangedSubview(nodeBlock)
                rowsStackView.setCustomSpacing(4, after: nodeBlock)
            }
        }

        rowsStackView.addArrangedSubview(makeConnector(height: Layout.finalConnectorHeight))

        let endDot = makeFilledDot()
        rowsStackView.addArrangedSubview(endDot)
        rowsStackView.setCustomSpacing(4, after: endDot)

        rowsStackView.addArrangedSubview(makeTextLabel(NSLocalizedString("ONION_ROUTING_DESTINATION", comment: "Label for the destination in the onion routing path")))
    }

    private var paragraphStyle: NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineHeightMultiple = 1.22
        return paragraphStyle
    }

    private func setTitle(for hopCount: Int) {
        let key: String
        switch hopCount {
        case 0: key = "ONION_ROUTING_HOPS_TITLE_DIRECT"
        case 1: key = "ONION_ROUTING_HOPS_TITLE_ONE"
        default: key = "ONION_ROUTING_HOPS_TITLE_THREE"
        }
        self.title = NSLocalizedString(key, comment: "Title of the hops/path screen")
    }

    private func explanationText(for hopCount: Int) -> String {
        switch hopCount {
        case 0:
            return NSLocalizedString("ONION_ROUTING_HOPS_INFO_NONE", comment: "Explanation shown when no hops (direct) is selected")
        case 1:
            return NSLocalizedString("ONION_ROUTING_HOPS_INFO_ONE", comment: "Explanation shown when messages are routed through one masternode")
        default:
            return NSLocalizedString("ONION_ROUTING_HOPS_INFO_THREE", comment: "Explanation shown when messages are routed through three masternodes")
        }
    }

    /// Returns the country name for `snode`, or a localized placeholder while it is still unknown.
    private func resolvedCountry(for snode: Snode) -> String {
        let placeholder = NSLocalizedString("ONION_ROUTING_RESOLVING", comment: "Shown while the country of a masternode is being resolved")
        guard IP2Country.isInitialized, let country = IP2Country.shared.countryNamesCache[snode.ip], !country.isEmpty else {
            return placeholder
        }
        return country
    }

    // MARK: - Row building

    /// A single masternode row: dashed connector, outline ring, node title and country.
    private func makeNodeBlock(snode: Snode, isGuard: Bool) -> UIView {
        let title = isGuard
            ? NSLocalizedString("ONION_ROUTING_ENTRY_NODE", comment: "Label for the entry (first) node in the onion routing path")
            : NSLocalizedString("ONION_ROUTING_MASTER_NODE", comment: "Label for a masternode in the onion routing path")

        let block = UIStackView()
        block.translatesAutoresizingMaskIntoConstraints = false
        block.axis = .vertical
        block.alignment = .leading
        block.spacing = 0

        let connector = makeConnector(height: Layout.nodeConnectorHeight)
        let dot = makeOutlineDot()
        let titleLabel = makeTextLabel(title)
        let subtitleLabel = makeTextLabel(resolvedCountry(for: snode), size: 10)

        block.addArrangedSubview(connector)
        block.addArrangedSubview(dot)
        block.addArrangedSubview(titleLabel)
        block.addArrangedSubview(subtitleLabel)
        block.setCustomSpacing(4, after: dot)
        return block
    }

    private func makeTextLabel(_ text: String, size: CGFloat = 12) -> UILabel {
        let result = UILabel()
        result.textColor = Colors.titleColor
        result.font = Fonts.regularOpenSans(ofSize: size)
        result.translatesAutoresizingMaskIntoConstraints = false
        result.numberOfLines = 0
        result.text = text
        return result
    }

    private func makeFilledDot() -> UIView {
        let dot = UIView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = Colors.bothGreenColor
        dot.layer.cornerRadius = Layout.filledDotSize / 2
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: Layout.filledDotSize),
            dot.heightAnchor.constraint(equalToConstant: Layout.filledDotSize)
        ])
        return dot
    }

    /// An outline ring, centred within a fixed column so it lines up with the connectors.
    private func makeOutlineDot() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let dot = UIView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = .clear
        dot.layer.cornerRadius = Layout.outlineDotSize / 2
        dot.layer.borderWidth = Layout.outlineDotBorderWidth
        dot.layer.borderColor = Colors.bothGreenColor.cgColor

        container.addSubview(dot)
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Layout.dotColumnWidth),
            container.heightAnchor.constraint(equalToConstant: Layout.dotColumnWidth),
            dot.widthAnchor.constraint(equalToConstant: Layout.outlineDotSize),
            dot.heightAnchor.constraint(equalToConstant: Layout.outlineDotSize),
            dot.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }

    /// A dashed vertical connector, drawn at the centre of the dot column.
    private func makeConnector(height: CGFloat) -> UIView {
        let line = DashedLineView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.lineColor = Colors.bothGreenColor
        NSLayoutConstraint.activate([
            line.widthAnchor.constraint(equalToConstant: Layout.dotColumnWidth),
            line.heightAnchor.constraint(equalToConstant: height)
        ])
        return line
    }

    // MARK: - Dashed line view

    private final class DashedLineView: UIView {
        var lineColor: UIColor = .white {
            didSet { setNeedsDisplay() }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            setUp()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setUp()
        }

        private func setUp() {
            backgroundColor = .clear
            isOpaque = false
            contentMode = .redraw
        }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            context.setStrokeColor(lineColor.cgColor)
            context.setLineWidth(HopsViewController.connectorLineWidth)
            context.setLineDash(phase: 0, lengths: HopsViewController.connectorDashPattern)
            context.move(to: CGPoint(x: rect.midX, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            context.strokePath()
        }
    }
}
