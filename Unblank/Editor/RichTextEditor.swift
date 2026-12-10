import SwiftUI
import UIKit

/// Lets SwiftUI chrome (the always-visible Undo and Redo) talk to the editor.
@MainActor
@Observable
final class EditorController {
    @ObservationIgnored fileprivate weak var coordinator: RichTextEditor.Coordinator?
    var canUndo = false
    var canRedo = false

    func undo() { coordinator?.undo() }
    func redo() { coordinator?.redo() }
    /// Writes any pending edit to the binding now (before leaving, backgrounding or exporting).
    func flush() { coordinator?.flush() }
}

/// The rich-text editor (ED-1): a TextKit 2 `UITextView` that shows formatting
/// without visible markup and reads and writes Markdown.
struct RichTextEditor: UIViewRepresentable {
    @Binding var markdown: String
    let title: String
    let controller: EditorController

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> EditorTextView {
        let textView = EditorTextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.allowsEditingTextAttributes = false
        textView.dataDetectorTypes = []
        textView.titleText = title
        textView.tintColor = UIColor(named: "AccentColor")
        textView.linkTextAttributes = [
            .foregroundColor: UIColor(named: "AccentColor") ?? .tintColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        textView.accessibilityLabel = "Body"
        textView.inputAccessoryView = context.coordinator.makeToolbar()
        textView.onUndoManagerAvailable = { [weak coordinator = context.coordinator] undoManager in
            coordinator?.observeUndo(of: undoManager)
        }
        textView.onContentSizeCategoryChange = { [weak coordinator = context.coordinator] in
            coordinator?.refreshStyle()
        }

        context.coordinator.textView = textView
        controller.coordinator = context.coordinator
        context.coordinator.load(markdown)
        return textView
    }

    func updateUIView(_ textView: EditorTextView, context: Context) {
        context.coordinator.parent = self
        controller.coordinator = context.coordinator
        if textView.titleText != title { textView.titleText = title }
        if markdown != context.coordinator.lastMarkdown {
            context.coordinator.load(markdown)
        }
    }

    static func dismantleUIView(_ textView: EditorTextView, coordinator: Coordinator) {
        coordinator.flush()
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextEditor
        weak var textView: EditorTextView?
        /// The Markdown the editor last loaded or wrote, to tell our own edits from outside changes.
        var lastMarkdown = ""
        /// What the editor's current text serialises to when unedited. Opening a piece
        /// must never rewrite it, even if its Markdown was written in a different style.
        private var renderedMarkdown = ""
        private var style = RichTextStyle.editor(tint: UIColor(named: "AccentColor") ?? .tintColor)
        private var pendingRange: NSRange?
        /// Bold/italic chosen with the cursor and no selection; applies to what is typed next at `location`.
        private var caretStyle: (bold: Bool, italic: Bool, location: Int)?
        private var didHandleChange = false
        private var saveTask: Task<Void, Never>?

        init(parent: RichTextEditor) {
            self.parent = parent
        }

        // MARK: Loading and saving

        func load(_ markdown: String) {
            guard let textView else { return }
            saveTask?.cancel()
            lastMarkdown = markdown
            let document = MarkdownDocument(markdown: markdown)
            textView.attributedText = RichText.attributedString(for: document, style: style)
            renderedMarkdown = RichText.document(from: textView.textStorage).markdown
            textView.typingAttributes = style.typingAttributes(block: nil)
            textView.undoManager?.removeAllActions()
            textView.updatePlaceholder()
            updateUndoState()
        }

        func refreshStyle() {
            guard let textView else { return }
            style = .editor(tint: UIColor(named: "AccentColor") ?? .tintColor)
            let storage = textView.textStorage
            storage.beginEditing()
            RichText.restyle(storage, range: NSRange(location: 0, length: storage.length), style: style)
            storage.endEditing()
        }

        /// Debounced write of the editor's text back to Markdown (ED-2).
        private func scheduleSave() {
            saveTask?.cancel()
            saveTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                self?.flush()
            }
        }

        func flush() {
            saveTask?.cancel()
            guard let textView else { return }
            let markdown = RichText.document(from: textView.textStorage).markdown
            guard markdown != renderedMarkdown else { return }
            renderedMarkdown = markdown
            lastMarkdown = markdown
            parent.markdown = markdown
        }

        private func textChanged() {
            textView?.updatePlaceholder()
            scheduleSave()
            Task { [weak self] in self?.updateUndoState() }
        }

        // MARK: Undo

        func undo() {
            textView?.undoManager?.undo()
            textChanged()
        }

        func redo() {
            textView?.undoManager?.redo()
            textChanged()
        }

        /// UIKit registers typing undo on its own schedule, so follow the undo manager
        /// itself rather than guessing when to look.
        private weak var observedUndoManager: UndoManager?

        func observeUndo(of undoManager: UndoManager?) {
            guard let undoManager, undoManager !== observedUndoManager else { return }
            if let old = observedUndoManager {
                NotificationCenter.default.removeObserver(self, name: nil, object: old)
            } else {
                // First time on screen: start this piece with a clean history.
                undoManager.removeAllActions()
            }
            observedUndoManager = undoManager
            let names: [Notification.Name] = [
                .NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange,
                .NSUndoManagerDidRedoChange, .NSUndoManagerCheckpoint,
            ]
            for name in names {
                NotificationCenter.default.addObserver(self, selector: #selector(undoManagerChanged), name: name, object: undoManager)
            }
            updateUndoState()
        }

        @objc private func undoManagerChanged(_ notification: Notification) {
            updateUndoState()
        }

        private func updateUndoState() {
            let canUndo = textView?.undoManager?.canUndo ?? false
            let canRedo = textView?.undoManager?.canRedo ?? false
            parent.controller.canUndo = canUndo
            parent.controller.canRedo = canRedo
        }

        // MARK: UITextViewDelegate

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if textView.markedTextRange == nil {
                if text == "\n", handleReturn(at: range) { return false }
                if text == " ", handleShortcut(at: range) { return false }
            }
            pendingRange = NSRange(location: range.location, length: (text as NSString).length)
            if let caret = caretStyle, caret.location == range.location, range.length == 0 {
                caretStyle?.location = range.location + (text as NSString).length
            } else if caretStyle != nil {
                caretStyle = nil
            }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            didHandleChange = true
            if textView.markedTextRange == nil {
                let range = pendingRange ?? textView.selectedRange
                let storage = textView.textStorage
                storage.beginEditing()
                if range.length > 0, NSMaxRange(range) <= storage.length {
                    applyInlineStyle(toInserted: range, in: storage)
                }
                RichText.restyle(storage, range: range, style: style)
                storage.endEditing()
            }
            pendingRange = nil
            textChanged()
        }

        /// New text takes bold and italic from the cursor choice, or else from the
        /// character before it in the same paragraph. Links never extend.
        private func applyInlineStyle(toInserted range: NSRange, in storage: NSTextStorage) {
            var bold = false
            var italic = false
            if let caret = caretStyle, caret.location == NSMaxRange(range) {
                bold = caret.bold
                italic = caret.italic
            } else if range.location > 0 {
                let previous = range.location - 1
                let character = (storage.string as NSString).character(at: previous)
                if character != 10, character != 0x2029 {
                    bold = storage.attribute(.unblankBold, at: previous, effectiveRange: nil) as? Bool == true
                    italic = storage.attribute(.unblankItalic, at: previous, effectiveRange: nil) as? Bool == true
                }
            }
            if bold { storage.addAttribute(.unblankBold, value: true, range: range) } else { storage.removeAttribute(.unblankBold, range: range) }
            if italic { storage.addAttribute(.unblankItalic, value: true, range: range) } else { storage.removeAttribute(.unblankItalic, range: range) }
            if range.location > 0, storage.attribute(.link, at: range.location - 1, effectiveRange: nil) == nil
                || NSMaxRange(range) >= storage.length
                || storage.attribute(.link, at: NSMaxRange(range), effectiveRange: nil) == nil {
                storage.removeAttribute(.link, range: range)
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard textView.markedTextRange == nil else { return }
            let selection = textView.selectedRange
            if let caret = caretStyle, selection.length != 0 || selection.location != caret.location {
                caretStyle = nil
            }
            guard selection.length == 0 else { return }
            let string = textView.textStorage.string as NSString
            let paragraph = string.paragraphRange(for: selection)
            guard selection.location == paragraph.location else { return }
            // At the start of a paragraph, type in that paragraph's style, not the one before it.
            if paragraph.length > 0, selection.location < string.length {
                let block = textView.textStorage.attribute(.unblankBlock, at: selection.location, effectiveRange: nil) as? String
                let content = string.substring(with: paragraph).trimmingCharacters(in: .newlines)
                if content.isEmpty || RichText.listPrefix(of: content) != nil {
                    textView.typingAttributes = style.typingAttributes(block: block)
                } else {
                    var attributes = textView.textStorage.attributes(at: selection.location, effectiveRange: nil)
                    attributes[.link] = nil
                    textView.typingAttributes = attributes
                }
            } else {
                textView.typingAttributes = style.typingAttributes(block: nil)
            }
        }

        // MARK: Editing helpers

        /// Replaces text through UITextInput so the change joins the undo history.
        private func replaceText(in range: NSRange, with string: String) {
            guard let textView,
                  let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else { return }
            pendingRange = NSRange(location: range.location, length: (string as NSString).length)
            didHandleChange = false
            textView.replace(textRange, withText: string)
            if !didHandleChange { textViewDidChange(textView) }
        }

        /// Changes attributes only (text unchanged), with undo and redo.
        private func modifyAttributes(in range: NSRange, actionName: String, _ change: (NSTextStorage) -> Void) {
            guard let textView, range.length > 0, NSMaxRange(range) <= textView.textStorage.length else { return }
            let storage = textView.textStorage
            let before = UndoPayload(text: storage.attributedSubstring(from: range), range: range, selection: textView.selectedRange)
            storage.beginEditing()
            change(storage)
            RichText.restyle(storage, range: range, style: style)
            storage.endEditing()
            registerAttributeUndo(before, actionName: actionName)
            textChanged()
        }

        private func registerAttributeUndo(_ payload: UndoPayload, actionName: String) {
            guard let undoManager = textView?.undoManager else { return }
            undoManager.registerUndo(withTarget: self) { coordinator in
                MainActor.assumeIsolated {
                    coordinator.restore(payload, actionName: actionName)
                }
            }
            undoManager.setActionName(actionName)
        }

        private func restore(_ payload: UndoPayload, actionName: String) {
            guard let textView, NSMaxRange(payload.range) <= textView.textStorage.length else { return }
            let storage = textView.textStorage
            let current = UndoPayload(text: storage.attributedSubstring(from: payload.range), range: payload.range, selection: textView.selectedRange)
            storage.beginEditing()
            storage.replaceCharacters(in: payload.range, with: payload.text)
            storage.endEditing()
            textView.selectedRange = payload.selection
            registerAttributeUndo(current, actionName: actionName)
            textChanged()
        }

        private func grouped(_ body: () -> Void) {
            let undoManager = textView?.undoManager
            undoManager?.beginUndoGrouping()
            body()
            undoManager?.endUndoGrouping()
        }

        private var string: NSString { (textView?.textStorage.string ?? "") as NSString }

        /// Paragraph ranges (without the newline) touching `range`, last first.
        private func paragraphRanges(for range: NSRange) -> [NSRange] {
            var result: [NSRange] = []
            let string = self.string
            let covered = string.paragraphRange(for: range)
            string.enumerateSubstrings(in: covered, options: [.byParagraphs, .substringNotRequired]) { _, range, _, _ in
                result.append(range)
            }
            if result.isEmpty { result = [NSRange(location: covered.location, length: 0)] }
            return result.reversed()
        }

        // MARK: Return and Markdown shortcuts (ED-6)

        private func handleReturn(at range: NSRange) -> Bool {
            guard let textView, range.length == 0 else { return false }
            let string = self.string
            let paragraph = string.paragraphRange(for: range)
            let content = string.substring(with: paragraph).trimmingCharacters(in: .newlines)
            let contentEnd = paragraph.location + (content as NSString).length

            if let (kind, prefixLength) = RichText.listPrefix(of: content) {
                if (content as NSString).length == prefixLength {
                    // Return on an empty list item ends the list.
                    replaceText(in: NSRange(location: paragraph.location, length: prefixLength), with: "")
                    return true
                }
                let next = switch kind {
                case .numbered(let n): "\(n + 1). "
                default: RichText.bullet
                }
                replaceText(in: range, with: "\n" + next)
                return true
            }

            let block = paragraph.length > 0
                ? textView.textStorage.attribute(.unblankBlock, at: paragraph.location, effectiveRange: nil) as? String
                : nil
            if block != nil, range.location == contentEnd {
                // After a heading or quote, the next paragraph is body text.
                replaceText(in: range, with: "\n")
                textView.typingAttributes = style.typingAttributes(block: nil)
                return true
            }
            return false
        }

        private func handleShortcut(at range: NSRange) -> Bool {
            guard range.length == 0 else { return false }
            let string = self.string
            let paragraph = string.paragraphRange(for: range)
            let typed = string.substring(with: NSRange(location: paragraph.location, length: range.location - paragraph.location))
            let markerRange = NSRange(location: paragraph.location, length: (typed as NSString).length)

            switch typed {
            case "#", "##", "###":
                grouped {
                    replaceText(in: markerRange, with: "")
                    applyBlock("h\(typed.count)", toParagraphAt: paragraph.location)
                }
                return true
            case ">":
                grouped {
                    replaceText(in: markerRange, with: "")
                    applyBlock("quote", toParagraphAt: paragraph.location)
                }
                return true
            case "-", "*", "+":
                replaceText(in: markerRange, with: RichText.bullet)
                return true
            default:
                return false
            }
        }

        private func applyBlock(_ block: String?, toParagraphAt location: Int) {
            guard let textView else { return }
            let paragraph = string.paragraphRange(for: NSRange(location: location, length: 0))
            if paragraph.length == 0 {
                textView.typingAttributes = style.typingAttributes(block: block)
                return
            }
            modifyAttributes(in: paragraph, actionName: "Text Style") { storage in
                if let block {
                    storage.addAttribute(.unblankBlock, value: block, range: paragraph)
                } else {
                    storage.removeAttribute(.unblankBlock, range: paragraph)
                }
            }
            let content = string.substring(with: paragraph).trimmingCharacters(in: .newlines)
            if content.isEmpty { textView.typingAttributes = style.typingAttributes(block: block) }
        }

        // MARK: Formatting actions

        func setBlock(_ block: String?) {
            guard let textView else { return }
            let selection = textView.selectedRange
            let paragraphs = paragraphRanges(for: selection)
            let alreadyAll = block != nil && paragraphs.allSatisfy { range in
                range.length > 0 && textView.textStorage.attribute(.unblankBlock, at: range.location, effectiveRange: nil) as? String == block
            }
            let target = alreadyAll ? nil : block
            grouped {
                for range in paragraphs {
                    let content = string.substring(with: range)
                    if let (_, prefixLength) = RichText.listPrefix(of: content) {
                        replaceText(in: NSRange(location: range.location, length: prefixLength), with: "")
                    }
                    applyBlock(target, toParagraphAt: range.location)
                }
            }
            textView.selectedRange = NSRange(location: min(selection.location, string.length), length: 0)
        }

        func toggleList(numbered: Bool) {
            guard let textView else { return }
            let paragraphs = paragraphRanges(for: textView.selectedRange)
            let allSame = paragraphs.allSatisfy { range in
                guard let (kind, _) = RichText.listPrefix(of: string.substring(with: range)) else { return false }
                if case .numbered = kind { return numbered } else { return !numbered }
            }
            var number = paragraphs.count
            if let first = paragraphs.last, first.location > 0 {
                let previous = string.paragraphRange(for: NSRange(location: first.location - 1, length: 0))
                if case .numbered(let n)? = RichText.listPrefix(of: string.substring(with: previous))?.0 { number += n }
            }
            grouped {
                for range in paragraphs {
                    let content = string.substring(with: range)
                    let existing = RichText.listPrefix(of: content)?.1 ?? 0
                    let prefix = allSame ? "" : (numbered ? "\(number). " : RichText.bullet)
                    replaceText(in: NSRange(location: range.location, length: existing), with: prefix)
                    number -= 1
                }
            }
        }

        func toggleInline(_ key: NSAttributedString.Key, actionName: String) {
            guard let textView else { return }
            let selection = textView.selectedRange
            if selection.length == 0 {
                let storage = textView.textStorage
                let location = selection.location
                var current = caretStyle.flatMap { $0.location == location ? ($0.bold, $0.italic) : nil }
                if current == nil {
                    let before = location > 0 && (storage.string as NSString).character(at: location - 1) != 10 ? location - 1 : nil
                    current = (
                        before.map { storage.attribute(.unblankBold, at: $0, effectiveRange: nil) as? Bool == true } ?? false,
                        before.map { storage.attribute(.unblankItalic, at: $0, effectiveRange: nil) as? Bool == true } ?? false
                    )
                }
                var (bold, italic) = current ?? (false, false)
                if key == .unblankBold { bold.toggle() } else { italic.toggle() }
                caretStyle = (bold, italic, location)
                var attributes = textView.typingAttributes
                let block = location < storage.length ? storage.attribute(.unblankBlock, at: location, effectiveRange: nil) as? String : nil
                attributes[.font] = style.font(block: block, bold: bold, italic: italic)
                textView.typingAttributes = attributes
                return
            }
            var allOn = true
            textView.textStorage.enumerateAttribute(key, in: selection) { value, _, stop in
                if value as? Bool != true { allOn = false; stop.pointee = true }
            }
            modifyAttributes(in: selection, actionName: actionName) { storage in
                if allOn {
                    storage.removeAttribute(key, range: selection)
                } else {
                    storage.addAttribute(key, value: true, range: selection)
                }
            }
        }

        func promptForLink() {
            guard let textView else { return }
            let selection = textView.selectedRange
            let existing = selection.length > 0
                ? textView.textStorage.attribute(.link, at: selection.location, effectiveRange: nil) as? URL
                : nil
            let alert = UIAlertController(
                title: existing == nil ? "Add link" : "Edit link",
                message: selection.length == 0 ? "The link address will be added as text." : nil,
                preferredStyle: .alert
            )
            alert.addTextField { field in
                field.placeholder = "https://"
                field.keyboardType = .URL
                field.autocapitalizationType = .none
                field.autocorrectionType = .no
                field.text = existing?.absoluteString
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            if existing != nil {
                alert.addAction(UIAlertAction(title: "Remove link", style: .destructive) { [weak self] _ in
                    self?.modifyAttributes(in: selection, actionName: "Remove Link") { $0.removeAttribute(.link, range: selection) }
                })
            }
            alert.addAction(UIAlertAction(title: "Done", style: .default) { [weak self, weak alert] _ in
                self?.applyLink(alert?.textFields?.first?.text ?? "", to: selection)
            })
            textView.nearestViewController?.present(alert, animated: true)
        }

        private func applyLink(_ address: String, to selection: NSRange) {
            var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            if !text.contains("://") && !text.hasPrefix("mailto:") { text = "https://" + text }
            guard let url = URL(string: text), url.host != nil || url.scheme == "mailto" else { return }
            if selection.length > 0 {
                modifyAttributes(in: selection, actionName: "Add Link") { $0.addAttribute(.link, value: url, range: selection) }
            } else {
                grouped {
                    replaceText(in: selection, with: text)
                    let inserted = NSRange(location: selection.location, length: (text as NSString).length)
                    modifyAttributes(in: inserted, actionName: "Add Link") { $0.addAttribute(.link, value: url, range: inserted) }
                }
            }
        }

        // MARK: Keyboard toolbar

        func makeToolbar() -> UIToolbar {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            func item(_ symbol: String, _ label: String, _ action: @escaping (Coordinator) -> Void) -> UIBarButtonItem {
                let button = UIBarButtonItem(image: UIImage(systemName: symbol), primaryAction: UIAction { [weak self] _ in
                    if let self { action(self) }
                })
                button.accessibilityLabel = label
                return button
            }
            let styleMenu = UIMenu(title: "Text style", children: [
                UIAction(title: "Title") { [weak self] _ in self?.setBlock("h1") },
                UIAction(title: "Heading") { [weak self] _ in self?.setBlock("h2") },
                UIAction(title: "Subheading") { [weak self] _ in self?.setBlock("h3") },
                UIAction(title: "Quote", image: UIImage(systemName: "text.quote")) { [weak self] _ in self?.setBlock("quote") },
                UIAction(title: "Body text") { [weak self] _ in self?.setBlock(nil) },
            ])
            let textStyle = UIBarButtonItem(image: UIImage(systemName: "textformat.size"), menu: styleMenu)
            textStyle.accessibilityLabel = "Text style"

            // Undo and Redo stay visible in the navigation bar, so the keyboard bar keeps to formatting.
            toolbar.items = [
                textStyle,
                item("bold", "Bold") { $0.toggleInline(.unblankBold, actionName: "Bold") },
                item("italic", "Italic") { $0.toggleInline(.unblankItalic, actionName: "Italic") },
                item("list.bullet", "Bulleted list") { $0.toggleList(numbered: false) },
                item("list.number", "Numbered list") { $0.toggleList(numbered: true) },
                item("link", "Link") { $0.promptForLink() },
                .flexibleSpace(),
                item("keyboard.chevron.compact.down", "Hide keyboard") { $0.textView?.resignFirstResponder() },
            ]
            updateUndoState()
            return toolbar
        }
    }
}

/// An attributed range saved for attribute-only undo. Only touched on the main actor.
private final class UndoPayload: @unchecked Sendable {
    let text: NSAttributedString
    let range: NSRange
    let selection: NSRange

    init(text: NSAttributedString, range: NSRange, selection: NSRange) {
        self.text = text
        self.range = range
        self.selection = selection
    }
}

/// The editor's text view: its own undo history, the title above the text,
/// a readable column width, and a placeholder when empty.
final class EditorTextView: UITextView {
    private let titleLabel = UILabel()
    private let placeholderLabel = UILabel()
    var onContentSizeCategoryChange: (() -> Void)?
    /// Called once the view is in a window, when UIKit's undo manager for it exists.
    var onUndoManagerAvailable: ((UndoManager?) -> Void)?

    var titleText: String = "" {
        didSet {
            titleLabel.text = titleText.isEmpty ? "Untitled" : titleText
            setNeedsLayout()
        }
    }

    // Keep UIKit's own undo manager: typing registers there whatever `undoManager`
    // returns, so the formatting actions and the Undo buttons must use it too.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onUndoManagerAvailable?(undoManager) }
    }

    init() {
        // TextKit 2 is the default on iOS 16+; never touch `layoutManager`, which would switch to TextKit 1.
        super.init(frame: .zero, textContainer: nil)

        titleLabel.numberOfLines = 0
        titleLabel.font = UIFontMetrics(forTextStyle: .largeTitle)
            .scaledFont(for: RichTextStyle.serif(size: 34, weight: .semibold), maximumPointSize: 72)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits = .header
        addSubview(titleLabel)

        placeholderLabel.text = "Start writing…"
        placeholderLabel.font = RichTextStyle.serif(.title3, weight: .regular)
        placeholderLabel.textColor = .placeholderText
        placeholderLabel.isAccessibilityElement = false
        addSubview(placeholderLabel)

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: EditorTextView, _) in
            view.placeholderLabel.font = RichTextStyle.serif(.title3, weight: .regular)
            view.onContentSizeCategoryChange?()
            view.setNeedsLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func updatePlaceholder() {
        placeholderLabel.isHidden = !textStorage.string.isEmpty
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = max(20, (bounds.width - 680) / 2)
        let padding = textContainer.lineFragmentPadding
        let width = max(0, bounds.width - side * 2 - padding * 2)
        let titleHeight = titleLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        titleLabel.frame = CGRect(x: side + padding, y: 12, width: width, height: titleHeight)
        let inset = UIEdgeInsets(top: 12 + titleHeight + 18, left: side, bottom: 48, right: side)
        if textContainerInset != inset { textContainerInset = inset }
        let placeholderHeight = placeholderLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        placeholderLabel.frame = CGRect(x: side + padding, y: inset.top, width: width, height: placeholderHeight)
    }
}

extension UIView {
    var nearestViewController: UIViewController? {
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let controller = next as? UIViewController { return controller }
            responder = next
        }
        return nil
    }
}
