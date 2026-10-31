import AppKit
import WeaWMCore

final class OverlayView: NSView {
    var diagnosticHandler: ((String) -> Void)?
    var mode: LayoutMode = .thirds; var selected: Set<Int> = []; var status: SelectionStatus = .valid; var canceled = false; var labels: [Int: String] = [:]; var focusLabel = "0  Focus / Restore"; var cancelLabel = "rightCommand"
    override func draw(_ dirtyRect: NSRect) {
        let started = ProcessInfo.processInfo.systemUptime
        diagnosticHandler?("stage-begin name=overlay.draw")
        defer { diagnosticHandler?("stage-end name=overlay.draw elapsed=\(ProcessInfo.processInfo.systemUptime - started)") }
        NSColor.black.withAlphaComponent(0.64).setFill(); bounds.fill()
        let layout = OverlayLayout.forMode(mode), footerHeight: CGFloat = layout.showsFocusLegend ? 54 : 0
        let gridBounds = NSRect(x: bounds.minX, y: bounds.minY + footerHeight, width: bounds.width, height: bounds.height - footerHeight)
        var selectedRects: [NSRect] = []
        for digit in layout.digits.sorted() {
            let cell = mode == .half ? GridCell.half(digit) : GridCell.keypad(digit)
            guard let cell else { continue }
            let width = gridBounds.width / CGFloat(layout.columns), height = gridBounds.height / CGFloat(layout.rows)
            let rect = NSRect(x: gridBounds.minX + CGFloat(cell.column) * width, y: gridBounds.minY + CGFloat(cell.row) * height, width: width, height: height)
            if selected.contains(digit) { selectedRects.append(rect) }
            (selected.contains(digit) ? (status == .invalid ? NSColor.systemRed : NSColor.systemBlue).withAlphaComponent(0.7) : NSColor.white.withAlphaComponent(0.08)).setFill(); rect.insetBy(dx: 2, dy: 2).fill()
            let text = labels[digit] ?? String(digit), attributes: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.white, .font: NSFont.boldSystemFont(ofSize: 22)]
            let size = text.size(withAttributes: attributes); text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attributes)
        }
        if mode == .half, selectedRects.count > 1 {
            let combined = selectedRects.dropFirst().reduce(selectedRects[0]) { $0.union($1) }.insetBy(dx: 3, dy: 3)
            (status == .invalid ? NSColor.systemRed : NSColor.systemBlue).setStroke(); let path = NSBezierPath(rect: combined); path.lineWidth = 5; path.stroke()
        }
        if layout.showsFocusLegend {
            let attributes: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 14, weight: .medium)]
            if status == .focusSize { NSColor.systemBlue.withAlphaComponent(0.75).setFill(); NSRect(x: 10, y: 8, width: 190, height: 34).fill() }
            focusLabel.draw(at: NSPoint(x: 16, y: 18), withAttributes: attributes)
        }
        let status = canceled ? "Canceled — release activation modifiers" : "Cancel: \(cancelLabel)"
        let statusX = layout.showsFocusLegend ? bounds.maxX - 220 : 16
        status.draw(at: NSPoint(x: statusX, y: 12), withAttributes: [.foregroundColor: canceled ? NSColor.systemRed : NSColor.white, .font: NSFont.systemFont(ofSize: 14)])
    }
}

@MainActor final class OverlayController {
    var diagnosticHandler: ((String) -> Void)?
    private var window: NSPanel?
    func show(on screen: NSScreen, mode: LayoutMode, keypad: KeyMapping, compact: KeyMapping, cancelLabel: String) {
        dismiss(); let panel = NSPanel(contentRect: screen.visibleFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating; panel.ignoresMouseEvents = true; panel.isOpaque = false; panel.backgroundColor = .clear; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = OverlayView(frame: panel.contentView!.bounds); view.autoresizingMask = [.width, .height]; view.mode = mode
        view.labels = Dictionary(uniqueKeysWithValues: (1...9).map { digit in (digit, "\(Self.label(keypad.cells[digit]!)) / \(Self.label(compact.cells[digit]!))") }); view.focusLabel = "\(Self.label(keypad.focusSize)) / \(Self.label(compact.focusSize))  Focus / Restore"; view.cancelLabel = cancelLabel; view.diagnosticHandler = diagnosticHandler; panel.contentView = view; panel.orderFrontRegardless(); window = panel
    }
    func update(_ cells: Set<Int>, status: SelectionStatus) { guard let view = window?.contentView as? OverlayView else { return }; view.selected = cells; view.status = status; view.needsDisplay = true }
    func cancel() { guard let view = window?.contentView as? OverlayView else { return }; view.canceled = true; view.needsDisplay = true }
    func dismiss() { window?.orderOut(nil); window = nil }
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
