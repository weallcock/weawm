import AppKit
import QuartzCore
import XCTest
import WeaWMCore
@testable import WeaWM

final class OverlayTests: XCTestCase {
    func testReuseResetsSelectionAndCancelWithoutRebuildingStaticLayers() async {
        await MainActor.run {
            let view = OverlayView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800))
            XCTAssertTrue(view.configure(mode: .thirds, labels: [7: "7 / A"], focusLabel: "Focus", cancelLabel: "Esc", scale: 2))
            let layers = view.layer!.sublayers!.map(ObjectIdentifier.init)
            XCTAssertTrue(view.update([7], status: .invalid))
            XCTAssertFalse(view.update([7], status: .invalid))
            view.cancel()
            XCTAssertTrue(view.canceled)
            XCTAssertFalse(view.configure(mode: .thirds, labels: [7: "7 / A"], focusLabel: "Focus", cancelLabel: "Esc", scale: 2))
            XCTAssertEqual(view.selected, [])
            XCTAssertEqual(view.status, .valid)
            XCTAssertFalse(view.canceled)
            XCTAssertEqual(view.layer!.sublayers!.map(ObjectIdentifier.init), layers)
        }
    }
    func testModeLabelsSizeAndScaleInvalidateStaticCache() async {
        await MainActor.run {
            let view = OverlayView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800))
            @MainActor func configure(_ mode: LayoutMode = .quarters, label: String = "A", scale: CGFloat = 1) -> Bool {
                view.configure(mode: mode, labels: [7: label], focusLabel: "Focus", cancelLabel: "Esc", scale: scale)
            }
            XCTAssertTrue(configure())
            XCTAssertTrue(configure(.thirds))
            XCTAssertTrue(configure(.thirds, label: "B"))
            XCTAssertTrue(configure(.thirds, label: "B", scale: 2))
            view.setFrameSize(NSSize(width: 900, height: 600))
            XCTAssertTrue(configure(.thirds, label: "B", scale: 2))
            XCTAssertFalse(configure(.thirds, label: "B", scale: 2))
        }
    }
}
