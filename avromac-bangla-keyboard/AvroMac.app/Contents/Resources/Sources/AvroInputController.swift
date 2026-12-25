import Cocoa
import InputMethodKit

/// Native macOS InputMethodKit controller for AvroMac.
@objc(AvroInputController)
final class AvroInputController: IMKInputController {
    private let composition = AvroComposition()
    private weak var activeClient: AnyObject?

    private var controllerID: ObjectIdentifier {
        ObjectIdentifier(self)
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        return Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        activeClient = resolveClientObject(from: sender)
    }

    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
        activeClient = nil
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        guard !composition.rawInput.isEmpty else {
            AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
            return
        }
        let text = composition.selectedText
        if let targetClient = resolveClientObject(from: sender) {
            commitText(text, client: targetClient)
        } else {
            resetComposition()
        }
    }

    // MARK: - Key Event Handling

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event, event.type == .keyDown else {
            return false
        }
        let resolvedClient = resolveClientObject(from: sender)
        activeClient = resolvedClient

        let mods = event.modifierFlags
        // Let system shortcuts (Cmd, Ctrl) pass through untouched after committing any active word
        if mods.contains(.command) || mods.contains(.control) {
            if !composition.rawInput.isEmpty {
                commitComposition(resolvedClient)
            }
            return false
        }

        let mode = AvroSettings.shared.mode
        if mode.isFixedLayout {
            return handleFixedLayout(event: event, mode: mode, client: resolvedClient)
        } else {
            return handlePhonetic(event: event, client: resolvedClient)
        }
    }

    private func handleFixedLayout(event: NSEvent, mode: AvroKeyboardMode, client: Any!) -> Bool {
        if !composition.rawInput.isEmpty {
            commitComposition(client)
        }
        guard let text = AvroFixedLayoutEngine.shared.translate(
            keyCode: event.keyCode,
            shift: event.modifierFlags.contains(.shift),
            option: event.modifierFlags.contains(.option),
            mode: mode
        ), !text.isEmpty else {
            return false
        }
        guard let clientObj = resolveClientObject(from: client),
              insertCommittedText(text, client: clientObj) else {
            return false
        }
        return true
    }

    private func handlePhonetic(event: NSEvent, client: Any!) -> Bool {
        let keyCode = event.keyCode
        let mods = event.modifierFlags

        // Preserve macOS Option shortcuts, including word deletion and navigation.
        if mods.contains(.option) {
            if !composition.rawInput.isEmpty {
                commitComposition(client)
            }
            return false
        }

        if mods.contains(.shift), keyCode != 48, !composition.rawInput.isEmpty,
           [123, 124, 125, 126, 115, 116, 119, 121].contains(keyCode) {
            commitComposition(client)
            return false
        }

        // Special navigation & commit keys while composing
        if !composition.rawInput.isEmpty {
            switch keyCode {
            case 51: // Backspace
                composition.backspace()
                if composition.rawInput.isEmpty {
                    clearMarkedText(client: client)
                    resetComposition()
                } else {
                    updateMarkedAndPanel(client: client)
                }
                return true

            case 53: // Escape -> cancel composition
                clearMarkedText(client: client)
                resetComposition()
                return true

            case 125, 126, 48: // Down, Up, Tab / Shift+Tab
                let backward = keyCode == 126 || (keyCode == 48 && mods.contains(.shift))
                composition.moveSelection(backward: backward)
                updateMarkedAndPanel(client: client)
                return true

            case 36, 76: // Return / Enter -> accept selected suggestion
                let text = composition.selectedText
                commitText(text, client: client)
                return true

            case 49: // Space -> accept selected suggestion + space
                let text = composition.selectedText + " "
                commitText(text, client: client)
                return true

            case 123, 124, 115, 116, 117, 119, 121: // Left, Right, Home, PageUp, FwdDel, End, PageDown
                commitComposition(client)
                return false

            default:
                break
            }
        }

        guard let chars = event.characters, chars.count == 1, let ch = chars.first else {
            if !composition.rawInput.isEmpty {
                commitComposition(client)
            }
            return false
        }

        // Never treat control chars, DEL, or Apple function/arrow PUA keys (0xF700-0xF8FF) as text
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1,
              scalar.value >= 0x20 && scalar.value < 0x7F else {
            if !composition.rawInput.isEmpty {
                commitComposition(client)
            }
            return false
        }

        if composition.shouldCommit(before: ch) {
            commitComposition(client)
        }
        if composition.accepts(ch) {
            guard canHandleTextInput(resolveClientObject(from: client)) else {
                return false
            }
            composition.append(ch)
            updateMarkedAndPanel(client: client)
            return true
        }

        // Boundary printable ASCII punctuation while composing (e.g. '!', '?', ')', ';', '-')
        if !composition.rawInput.isEmpty {
            let text = composition.selectedText + String(ch)
            commitText(text, client: client)
            return true
        }

        return false
    }

    private func updateMarkedAndPanel(client: Any!) {
        let previewText = composition.selectedText
        if let clientObj = resolveClientObject(from: client), canHandleTextInput(clientObj) {
            let attrs: [NSAttributedString.Key: Any] = [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markedClauseSegment: 0
            ]
            let attrStr = NSAttributedString(string: previewText, attributes: attrs)
            let markedOK = performSetMarkedText(
                attrStr,
                selectionRange: NSRange(location: previewText.utf16.count, length: 0),
                on: clientObj
            )
            guard markedOK else {
                AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
                return
            }

            if AvroSettings.shared.previewWindowEnabled && !composition.candidates.isEmpty {
                let lineRect = (clientObj as? IMKTextInput).map { resolveCaretRect(for: $0) } ?? .zero
                let owner = controllerID
                AvroCandidatePanel.shared.update(
                    owner: owner,
                    rawInput: composition.rawInput,
                    candidates: composition.candidates,
                    selectedIndex: composition.selectedIndex,
                    near: lineRect
                ) { [weak self] chosen in
                    guard let self = self, let targetClient = self.resolveClientObject(from: nil) else { return }
                    self.commitText(chosen, client: targetClient)
                }
            } else {
                AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
            }
        } else {
            AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
        }
    }

    private func isUsableCaretRect(_ rect: NSRect) -> Bool {
        guard rect.origin.x.isFinite && rect.origin.y.isFinite &&
              rect.size.width.isFinite && rect.size.height.isFinite else { return false }
        // Displays to the left or below the primary display have negative coordinates.
        if rect.origin == .zero { return false }
        if rect.size.height < 4 { return false }
        return NSScreen.screens.contains { $0.frame.insetBy(dx: -20, dy: -20).contains(rect.origin) }
    }

    private func resolveCaretRect(for textInput: IMKTextInput) -> NSRect {
        // 1. Primary IMKit API: attributes(forCharacterIndex: 0, lineHeightRectangle:) returns the
        //    screen rectangle of the active marked composition word.
        var attrRect = NSRect.zero
        _ = textInput.attributes(forCharacterIndex: 0, lineHeightRectangle: &attrRect)
        if isUsableCaretRect(attrRect) {
            return attrRect
        }

        // 2. Fallback: firstRect(forCharacterRange:actualRange:) using the real markedRange() with non-nil actualRange
        var actual = NSRange(location: 0, length: 0)
        let marked = textInput.markedRange()
        if marked.location != NSNotFound {
            let r = textInput.firstRect(
                forCharacterRange: NSRange(location: marked.location, length: max(1, marked.length)),
                actualRange: &actual
            )
            if isUsableCaretRect(r) {
                return r
            }
        }

        // 3. Fallback: selectedRange() with non-nil actualRange
        let sel = textInput.selectedRange()
        if sel.location != NSNotFound {
            let r = textInput.firstRect(
                forCharacterRange: NSRange(location: sel.location, length: 0),
                actualRange: &actual
            )
            if isUsableCaretRect(r) {
                return r
            }
        }

        return .zero
    }

    private func commitText(_ text: String, client: Any!) {
        // Learn only explicit alternatives. Automatic commits must not
        // reinforce a mistaken guess, or store arbitrary typed text.
        if let choice = composition.candidates.dropFirst().first(where: {
            text == $0 || text == $0 + " "
        }), composition.rawInput.allSatisfy({ $0.isLetter }) {
            AvroDictionaryEngine.shared.recordSelection(choice)
        }
        _ = insertCommittedText(text, client: client)
        resetComposition()
    }

    private func resolveClientObject(from sender: Any?) -> AnyObject? {
        if let sender = sender {
            return sender as AnyObject
        }
        if let active = activeClient {
            return active
        }
        return self.client()
    }

    private func canHandleTextInput(_ obj: AnyObject?) -> Bool {
        guard let obj = obj else { return false }
        if obj is IMKTextInput { return true }
        return obj.responds(to: #selector(IMKTextInput.insertText(_:replacementRange:)))
            && obj.responds(to: #selector(IMKTextInput.setMarkedText(_:selectionRange:replacementRange:)))
    }

    @discardableResult
    private func insertCommittedText(_ text: String, client: Any!) -> Bool {
        guard let clientObj = resolveClientObject(from: client) else { return false }
        let range = NSRange(location: NSNotFound, length: NSNotFound)
        if let textInput = clientObj as? IMKTextInput {
            textInput.insertText(text, replacementRange: range)
            return true
        }
        let sel = #selector(IMKTextInput.insertText(_:replacementRange:))
        guard clientObj.responds(to: sel),
              let cls = object_getClass(clientObj) else { return false }
        let imp = class_getMethodImplementation(cls, sel)
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject, NSRange) -> Void
        unsafeBitCast(imp, to: Fn.self)(clientObj, sel, text as NSString, range)
        return true
    }

    @discardableResult
    private func performSetMarkedText(_ attrStr: NSAttributedString, selectionRange: NSRange, on clientObj: AnyObject) -> Bool {
        let range = NSRange(location: NSNotFound, length: NSNotFound)
        if let textInput = clientObj as? IMKTextInput {
            textInput.setMarkedText(attrStr, selectionRange: selectionRange, replacementRange: range)
            return true
        }
        let sel = #selector(IMKTextInput.setMarkedText(_:selectionRange:replacementRange:))
        guard clientObj.responds(to: sel),
              let cls = object_getClass(clientObj) else { return false }
        let imp = class_getMethodImplementation(cls, sel)
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject, NSRange, NSRange) -> Void
        unsafeBitCast(imp, to: Fn.self)(clientObj, sel, attrStr, selectionRange, range)
        return true
    }

    private func clearMarkedText(client: Any!) {
        guard let clientObj = resolveClientObject(from: client) else { return }
        _ = performSetMarkedText(
            NSAttributedString(string: ""),
            selectionRange: NSRange(location: 0, length: 0),
            on: clientObj
        )
    }

    private func resetComposition() {
        composition.reset()
        AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
    }

    // MARK: - Native macOS Input Menu (Menu Bar)

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "Avro Keyboard")
        let currentMode = AvroSettings.shared.mode

        for mode in AvroKeyboardMode.allCases {
            let item = NSMenuItem(title: mode.rawValue, action: #selector(selectLayoutMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == currentMode) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())

        let previewItem = NSMenuItem(title: "Preview Window (Suggestions)", action: #selector(togglePreviewWindow(_:)), keyEquivalent: "")
        previewItem.target = self
        previewItem.state = AvroSettings.shared.previewWindowEnabled ? .on : .off
        menu.addItem(previewItem)

        let dictItem = NSMenuItem(title: "Dictionary Suggestions (159k Words)", action: #selector(toggleDictionary(_:)), keyEquivalent: "")
        dictItem.target = self
        dictItem.state = AvroSettings.shared.dictionarySuggestionsEnabled ? .on : .off
        menu.addItem(dictItem)

        let strictItem = NSMenuItem(title: "Valid Dictionary Words Only", action: #selector(toggleStrictDictionary(_:)), keyEquivalent: "")
        strictItem.target = self
        strictItem.state = AvroSettings.shared.strictDictionaryOnly ? .on : .off
        menu.addItem(strictItem)

        let autoCorrectItem = NSMenuItem(title: "AutoCorrect (autodict.dct)", action: #selector(toggleAutoCorrect(_:)), keyEquivalent: "")
        autoCorrectItem.target = self
        autoCorrectItem.state = AvroSettings.shared.autoCorrectEnabled ? .on : .off
        menu.addItem(autoCorrectItem)

        let joNuktaItem = NSMenuItem(title: "Enable Jo-Nukta (J -> জ়)", action: #selector(toggleJoNukta(_:)), keyEquivalent: "")
        joNuktaItem.target = self
        joNuktaItem.state = AvroSettings.shared.enableJoNukta ? .on : .off
        menu.addItem(joNuktaItem)

        menu.addItem(NSMenuItem.separator())

        let fontSize = Int(AvroSettings.shared.previewFontSize)
        let largerItem = NSMenuItem(title: "Suggestion Font Larger (\(fontSize)pt)", action: #selector(increaseFontSize(_:)), keyEquivalent: "")
        largerItem.target = self
        menu.addItem(largerItem)

        let smallerItem = NSMenuItem(title: "Suggestion Font Smaller (\(fontSize)pt)", action: #selector(decreaseFontSize(_:)), keyEquivalent: "")
        smallerItem.target = self
        menu.addItem(smallerItem)

        menu.addItem(NSMenuItem.separator())

        let versionItem = NSMenuItem(title: "AvroMac 1.1.0 (Universal)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        return menu
    }

    private func refreshActiveIfComposing() {
        guard !composition.rawInput.isEmpty, let targetClient = activeClient ?? self.client() else { return }
        composition.refresh()
        updateMarkedAndPanel(client: targetClient)
    }

    @objc private func selectLayoutMode(_ sender: Any) {
        // InputMethodKit sends a command dictionary. Direct AppKit actions
        // instead supply the menu item itself.
        let command = sender as? NSDictionary
        guard let item = (sender as? NSMenuItem) ?? (command?[kIMKCommandMenuItemName] as? NSMenuItem),
              let mode = AvroKeyboardMode(rawValue: item.representedObject as? String ?? item.title) else { return }
        if !composition.rawInput.isEmpty {
            commitComposition(command?[kIMKCommandClientName] ?? activeClient ?? self.client())
        }
        AvroSettings.shared.mode = mode
    }

    @objc private func togglePreviewWindow(_ sender: Any) {
        AvroSettings.shared.previewWindowEnabled.toggle()
        if !AvroSettings.shared.previewWindowEnabled {
            AvroCandidatePanel.shared.hidePanel(ifOwnedBy: controllerID)
        } else {
            refreshActiveIfComposing()
        }
    }

    @objc private func toggleDictionary(_ sender: Any) {
        AvroSettings.shared.dictionarySuggestionsEnabled.toggle()
        refreshActiveIfComposing()
    }

    @objc private func toggleStrictDictionary(_ sender: Any) {
        AvroSettings.shared.strictDictionaryOnly.toggle()
        refreshActiveIfComposing()
    }

    @objc private func toggleAutoCorrect(_ sender: Any) {
        AvroSettings.shared.autoCorrectEnabled.toggle()
        refreshActiveIfComposing()
    }

    @objc private func toggleJoNukta(_ sender: Any) {
        AvroSettings.shared.enableJoNukta.toggle()
        refreshActiveIfComposing()
    }

    @objc private func increaseFontSize(_ sender: Any) {
        AvroSettings.shared.previewFontSize += 1.0
        refreshActiveIfComposing()
    }

    @objc private func decreaseFontSize(_ sender: Any) {
        AvroSettings.shared.previewFontSize -= 1.0
        refreshActiveIfComposing()
    }
}
