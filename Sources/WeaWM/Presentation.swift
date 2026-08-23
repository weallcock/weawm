import AppKit
import WeaWMCore

final class OverlayView: NSView {
    var mode: LayoutMode = .thirds; var selected: Set<Int> = []; var valid = true; var canceled = false; var labels: [Int: String] = [:]; var cancelLabel = "rightCommand"
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.64).setFill(); bounds.fill()
        let columns = 3, rows = 3
        for digit in 1...9 {
            guard let cell = GridCell.keypad(digit) else { continue }
            let rect = NSRect(x: CGFloat(cell.column) * bounds.width / CGFloat(columns), y: CGFloat(cell.row) * bounds.height / CGFloat(rows), width: bounds.width / 3, height: bounds.height / 3)
            (selected.contains(digit) ? (valid ? NSColor.systemBlue : NSColor.systemRed).withAlphaComponent(0.7) : NSColor.white.withAlphaComponent(0.08)).setFill(); rect.insetBy(dx: 2, dy: 2).fill()
            let text = labels[digit] ?? String(digit), attributes: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.white, .font: NSFont.boldSystemFont(ofSize: 22)]
            let size = text.size(withAttributes: attributes); text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attributes)
        }
        let status = canceled ? "Canceled — release activation modifiers" : "Cancel: \(cancelLabel)"
        status.draw(at: NSPoint(x: 16, y: 12), withAttributes: [.foregroundColor: canceled ? NSColor.systemRed : NSColor.white, .font: NSFont.systemFont(ofSize: 14)])
    }
}

@MainActor final class OverlayController {
    private var window: NSPanel?
    func show(on screen: NSScreen, mode: LayoutMode, keypad: KeyMapping, compact: KeyMapping, cancelLabel: String) {
        dismiss(); let panel = NSPanel(contentRect: screen.visibleFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating; panel.ignoresMouseEvents = true; panel.isOpaque = false; panel.backgroundColor = .clear; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = OverlayView(frame: panel.contentView!.bounds); view.autoresizingMask = [.width, .height]; view.mode = mode
        view.labels = Dictionary(uniqueKeysWithValues: (1...9).map { digit in (digit, "\(Self.label(keypad.cells[digit]!)) / \(Self.label(compact.cells[digit]!))") }); view.cancelLabel = cancelLabel; panel.contentView = view; panel.orderFrontRegardless(); window = panel
    }
    func update(_ cells: Set<Int>, valid: Bool) { guard let view = window?.contentView as? OverlayView else { return }; view.selected = cells; view.valid = valid; view.needsDisplay = true }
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
