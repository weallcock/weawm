import AppKit
import QuartzCore
import WeaWMCore

/// Geometry and small text layers are cached; selection changes only mutate
/// layer colors/paths. No full-screen bitmap is redrawn for each selected key.
final class OverlayView: NSView {
    #if DEBUG || WEAWM_DIAGNOSTICS
    var diagnosticHandler: ((String) -> Void)?
    #endif
    private struct Configuration: Equatable {
        let size: NSSize
        let mode: LayoutMode
        let labels: [Int: String]
        let focusLabel: String
        let cancelLabel: String
        let scale: CGFloat
    }
    private var configuration: Configuration?
    private var cells: [Int: CALayer] = [:]
    private var cellRects: [Int: CGRect] = [:]
    private let outline = CAShapeLayer()
    private let focusHighlight = CALayer()
    private let cancelText = CATextLayer()
    private(set) var selected: Set<Int> = []
    private(set) var status: SelectionStatus = .valid
    private(set) var canceled = false

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {} // Child layers own all content; no view bitmap.

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.64).cgColor
    }
    required init?(coder: NSCoder) { fatalError("OverlayView does not support archives") }

    @discardableResult
    func configure(mode: LayoutMode, labels: [Int: String], focusLabel: String, cancelLabel: String, scale: CGFloat) -> Bool {
        let next = Configuration(size: bounds.size, mode: mode, labels: labels, focusLabel: focusLabel, cancelLabel: cancelLabel, scale: scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let rebuilt = configuration != next
        configuration = next
        if rebuilt { buildLayers(next) }
        // A retained overlay starts every gesture neutral, even after cancel or
        // an invalid/focus selection from the previous gesture.
        applySelection([], status: .valid, canceled: false)
        #if DEBUG || WEAWM_DIAGNOSTICS
        diagnosticHandler?("overlay-cache rebuilt=\(rebuilt)")
        #endif
        return rebuilt
    }

    private func buildLayers(_ config: Configuration) {
        guard let layer else { return }
        layer.sublayers = nil
        layer.contentsScale = config.scale
        cells.removeAll(); cellRects.removeAll()
        let layout = OverlayLayout.forMode(config.mode)
        let footer: CGFloat = layout.showsFocusLegend ? 54 : 0
        let grid = CGRect(x: 0, y: footer, width: bounds.width, height: bounds.height - footer)
        for digit in layout.digits.sorted() {
            let cell = config.mode == .quarters ? GridCell.quarters(digit) : GridCell.keypad(digit)
            guard let cell else { continue }
            let width = grid.width / CGFloat(layout.columns), height = grid.height / CGFloat(layout.rows)
            let rect = CGRect(x: CGFloat(cell.column) * width, y: grid.minY + CGFloat(cell.row) * height, width: width, height: height)
            cellRects[digit] = rect
            let fill = CALayer()
            fill.frame = rect.insetBy(dx: 2, dy: 2)
            layer.addSublayer(fill); cells[digit] = fill
            let text = textLayer(config.labels[digit] ?? String(digit), font: .boldSystemFont(ofSize: 22), scale: config.scale)
            text.frame.origin = CGPoint(x: rect.midX - text.frame.width / 2, y: rect.midY - text.frame.height / 2)
            layer.addSublayer(text)
        }
        outline.fillColor = nil; outline.lineWidth = 5
        layer.addSublayer(outline)
        focusHighlight.frame = CGRect(x: 10, y: 8, width: 190, height: 34)
        focusHighlight.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.75).cgColor
        layer.addSublayer(focusHighlight)
        if layout.showsFocusLegend {
            let focus = textLayer(config.focusLabel, font: .systemFont(ofSize: 14, weight: .medium), scale: config.scale)
            focus.frame.origin = CGPoint(x: 16, y: 18)
            layer.addSublayer(focus)
        }
        cancelText.string = nil
        cancelText.contentsScale = config.scale
        layer.addSublayer(cancelText)
    }

    private func textLayer(_ text: String, font: NSFont, scale: CGFloat) -> CATextLayer {
        let result = CATextLayer()
        result.contentsScale = scale
        setText(text, font: font, color: .white, on: result)
        return result
    }
    private func setText(_ text: String, font: NSFont, color: NSColor, on layer: CATextLayer) {
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = attributed.size()
        layer.string = attributed
        layer.frame.size = CGSize(width: ceil(size.width) + 2, height: ceil(size.height) + 2)
    }

    @discardableResult
    func update(_ cells: Set<Int>, status: SelectionStatus) -> Bool {
        guard selected != cells || self.status != status else { return false }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        applySelection(cells, status: status, canceled: canceled)
        return true
    }
    func cancel() {
        guard !canceled else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        applySelection(selected, status: status, canceled: true)
    }
    private func applySelection(_ selection: Set<Int>, status: SelectionStatus, canceled: Bool) {
        let previousSelection = selected, previousStatus = self.status, previousCanceled = self.canceled
        selected = selection; self.status = status; self.canceled = canceled
        guard let configuration else { return }
        for (digit, fill) in cells {
            let wasSelected = previousSelection.contains(digit), isSelected = selection.contains(digit)
            // Configure/reset also paints newly created layers whose color is nil.
            if fill.backgroundColor == nil || wasSelected != isSelected || (isSelected && previousStatus != status) {
                fill.backgroundColor = (isSelected
                    ? (status == .invalid ? NSColor.systemRed : NSColor.systemBlue).withAlphaComponent(0.7)
                    : NSColor.white.withAlphaComponent(0.08)).cgColor
            }
        }
        let rectangles = selection.compactMap { cellRects[$0] }
        outline.isHidden = configuration.mode != .quarters || rectangles.count < 2
        if !outline.isHidden, let first = rectangles.first {
            let rect = rectangles.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: 3, dy: 3)
            outline.path = CGPath(rect: rect, transform: nil)
            outline.strokeColor = (status == .invalid ? NSColor.systemRed : NSColor.systemBlue).cgColor
        }
        focusHighlight.isHidden = !OverlayLayout.forMode(configuration.mode).showsFocusLegend || status != .focusSize
        if cancelText.string == nil || previousCanceled != canceled {
            setText(canceled ? "Canceled — release activation modifiers" : "Cancel: \(configuration.cancelLabel)",
                    font: .systemFont(ofSize: 14), color: canceled ? .systemRed : .white, on: cancelText)
        }
        cancelText.frame.origin = CGPoint(x: OverlayLayout.forMode(configuration.mode).showsFocusLegend ? bounds.maxX - 220 : 16, y: 12)
    }
}

@MainActor final class OverlayController {
    #if DEBUG || WEAWM_DIAGNOSTICS
    var diagnosticHandler: ((String) -> Void)?
    #endif
    private var window: NSPanel?
    private var view: OverlayView?
    func show(on screen: NSScreen, mode: LayoutMode, keypad: KeyMapping, compact: KeyMapping, cancelLabel: String) {
        if window == nil {
            let panel = NSPanel(contentRect: screen.visibleFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .floating; panel.ignoresMouseEvents = true; panel.isOpaque = false
            panel.backgroundColor = .clear; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let content = OverlayView(frame: CGRect(origin: .zero, size: screen.visibleFrame.size))
            content.autoresizingMask = [.width, .height]
            panel.contentView = content
            window = panel; view = content
            #if DEBUG || WEAWM_DIAGNOSTICS
            diagnosticHandler?("overlay-panel created")
            #endif
        }
        guard let window, let view else { return }
        if window.frame != screen.visibleFrame { window.setFrame(screen.visibleFrame, display: false) }
        #if DEBUG || WEAWM_DIAGNOSTICS
        view.diagnosticHandler = diagnosticHandler
        #endif
        let labels = Dictionary(uniqueKeysWithValues: (1...9).map { ($0, "\(Self.label(keypad.cells[$0]!)) / \(Self.label(compact.cells[$0]!))") })
        view.configure(mode: mode, labels: labels, focusLabel: "\(Self.label(keypad.focusSize)) / \(Self.label(compact.focusSize))  Focus / Restore", cancelLabel: cancelLabel, scale: screen.backingScaleFactor)
        window.orderFrontRegardless()
    }
    func update(_ cells: Set<Int>, status: SelectionStatus) { _ = view?.update(cells, status: status) }
    func cancel() { view?.cancel() }
    func dismiss() { window?.orderOut(nil) } // Retain panel, text and geometry for reuse.
    private static func label(_ key: PhysicalKey) -> String { key.rawValue.replacingOccurrences(of: "keypad", with: "KP ").replacingOccurrences(of: "digit", with: "") }
}

@MainActor final class HUDController {
    var enabled = true
    private var window: NSPanel?; private var timer: Timer?
    func show(_ message: String) {
        guard enabled else { return }
        timer?.invalidate(); window?.orderOut(nil)
        let label = NSTextField(labelWithString: message); label.textColor = .white; label.font = .systemFont(ofSize: 14, weight: .medium); label.alignment = .center
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: max(360, label.intrinsicContentSize.width + 40), height: 54), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar; panel.isOpaque = false; panel.backgroundColor = NSColor.black.withAlphaComponent(0.82); panel.ignoresMouseEvents = true; panel.contentView = label
        if let screen = NSScreen.main { panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - panel.frame.width / 2, y: screen.visibleFrame.maxY - 90)) }
        panel.orderFrontRegardless(); window = panel
        timer = Timer.scheduledTimer(withTimeInterval: 2.8, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.window?.orderOut(nil); self?.window = nil }
        }
    }
}
