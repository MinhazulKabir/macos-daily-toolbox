import Cocoa

/// Single shared floating live preview & suggestion window modeled after Windows Avro Keyboard.
/// Using a singleton avoids leaking orphan NSPanels across multiple IMKInputController instances.
final class AvroCandidatePanel: NSPanel {
    static let shared = AvroCandidatePanel()

    private let stackView = NSStackView()
    private let headerLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "↑↓ / Tab · Enter · Esc")
    private var candidates: [String] = []
    private var selectedIndex: Int = 0
    private var lastValidRect: NSRect = .zero
    private(set) var ownerID: ObjectIdentifier?
    var onSelectCandidate: ((String) -> Void)?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 140),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 2)
        self.isFloatingPanel = true
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = true
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.setAccessibilityLabel("Avro Suggestions")

        setupUI()
    }

    private func setupUI() {
        let container = NSVisualEffectView()
        container.material = .popover
        container.blendingMode = .behindWindow
        container.state = .active
        container.wantsLayer = true
        container.layer?.cornerRadius = 10
        container.layer?.borderWidth = 0.75
        container.layer?.borderColor = NSColor.separatorColor.cgColor

        headerLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = .secondaryLabelColor
        headerLabel.lineBreakMode = .byTruncatingMiddle

        hintLabel.font = NSFont.systemFont(ofSize: 10, weight: .regular)
        hintLabel.textColor = .tertiaryLabelColor

        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 2
        stackView.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator

        let outer = NSStackView(views: [headerLabel, stackView, divider, hintLabel])
        outer.orientation = .vertical
        outer.alignment = .leading
        outer.spacing = 5
        outer.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 7, right: 10)
        outer.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(outer)
        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: container.topAnchor),
            outer.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            outer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stackView.widthAnchor.constraint(greaterThanOrEqualToConstant: 196),
            divider.widthAnchor.constraint(equalTo: stackView.widthAnchor),
        ])

        self.contentView = container
    }

    func update(
        owner: ObjectIdentifier,
        rawInput: String,
        candidates: [String],
        selectedIndex: Int,
        near rect: NSRect,
        onSelect: @escaping (String) -> Void
    ) {
        self.ownerID = owner
        self.onSelectCandidate = onSelect
        self.candidates = candidates
        self.selectedIndex = max(0, min(selectedIndex, max(0, candidates.count - 1)))

        let displayRaw = rawInput.count > 26 ? String(rawInput.prefix(12)) + "…" + String(rawInput.suffix(12)) : rawInput
        headerLabel.stringValue = "Avro: \(displayRaw)"

        for view in stackView.arrangedSubviews {
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let fontSize = AvroSettings.shared.previewFontSize
        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        let selectedFont = NSFont.systemFont(ofSize: fontSize, weight: .medium)

        for (idx, word) in candidates.enumerated() {
            let btn = CandidateRowButton(target: self, action: #selector(candidateClicked(_:)))
            btn.tag = idx
            btn.isBordered = false
            btn.alignment = .left
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 6
            btn.translatesAutoresizingMaskIntoConstraints = false

            let isSelected = (idx == self.selectedIndex)
            let rowFont = isSelected ? selectedFont : font
            let titleColor: NSColor = isSelected ? .white : .labelColor
            btn.attributedTitle = NSAttributedString(
                string: " \(idx + 1).  \(word) ",
                attributes: [.font: rowFont, .foregroundColor: titleColor]
            )
            btn.layer?.backgroundColor = isSelected ? NSColor.controlAccentColor.cgColor : NSColor.clear.cgColor

            stackView.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }

        self.contentView?.layoutSubtreeIfNeeded()
        let fittingSize = self.contentView?.fittingSize ?? NSSize(width: 220, height: 140)
        let width = max(218, min(420, fittingSize.width + 6))
        let height = fittingSize.height

        let anchorRect = resolvedAnchorRect(for: rect)
        let lineH = max(18, anchorRect.size.height)
        var originX = anchorRect.origin.x
        // Default: directly below the word being typed
        var originY = anchorRect.origin.y - height - 6

        let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -40, dy: -40).contains(anchorRect.origin) }) ?? NSScreen.main
        if let screen = screen {
            let vis = screen.visibleFrame
            // Flip cleanly above the word if not enough space below
            if originY < vis.minY + 8 {
                let aboveY = anchorRect.origin.y + lineH + 6
                if aboveY + height <= vis.maxY - 8 {
                    originY = aboveY
                } else {
                    originY = max(vis.minY + 8, vis.maxY - height - 8)
                }
            }
            if originY + height > vis.maxY - 8 {
                originY = vis.maxY - height - 8
            }
            if originX + width > vis.maxX - 8 {
                originX = vis.maxX - width - 8
            }
            if originX < vis.minX + 8 {
                originX = vis.minX + 8
            }
        }

        self.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        self.orderFrontRegardless()
    }

    private func resolvedAnchorRect(for rect: NSRect) -> NSRect {
        if rect.origin.x.isFinite && rect.origin.y.isFinite && rect.origin != .zero && rect.size.height >= 4 {
            // Sanity check that the reported rect actually lives on a connected screen
            if NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -20, dy: -20).contains(rect.origin) }) {
                lastValidRect = rect
                return rect
            }
        }
        if lastValidRect != .zero {
            return lastValidRect
        }
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x, y: mouse.y - 20, width: 2, height: 18)
    }

    @objc private func candidateClicked(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < candidates.count else { return }
        onSelectCandidate?(candidates[idx])
    }

    func hidePanel(ifOwnedBy owner: ObjectIdentifier? = nil) {
        if let owner = owner, ownerID != owner {
            return
        }
        onSelectCandidate = nil
        ownerID = nil
        lastValidRect = .zero
        self.orderOut(nil)
    }
}

private final class CandidateRowButton: NSButton {
    init(target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
