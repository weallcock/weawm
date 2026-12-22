import AppKit
import Carbon
import ApplicationServices
import Darwin
import IOKit
import WeaWMCore

private struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
    mutating func index(upperBound: Int) -> Int { Int(next() % UInt64(upperBound)) }
    mutating func shuffle<T>(_ values: inout [T]) {
        guard values.count > 1 else { return }
        for index in stride(from: values.count - 1, through: 1, by: -1) {
            values.swapAt(index, self.index(upperBound: index + 1))
        }
    }
}

@MainActor
private final class CompletionReceipt {
    var received = false
}

private struct Options {
    var seed = UInt64(Date().timeIntervalSince1970 * 1_000)
    var iterations = 25
    var windowCount = 4
    var displayIndex: Int?
    var reportURL: URL?
    var continuous = false
    var stopOnClick = false
    var listDisplays = false
    var pacing: PlacementTestPacing = .paced
    var appTracing = "unknown"
    var coverage = "all"
    var keyDelay: UInt64?
    var keySettling: UInt64?
    var idleRange: ClosedRange<UInt64>?
    var timing: PlacementTestTiming { .init(mode: pacing, keyDelay: keyDelay, settling: keySettling, idle: idleRange) }
    var pacingLabel: String { keyDelay != nil || keySettling != nil || idleRange != nil ? "custom" : pacing.rawValue }

    static func parse(_ arguments: [String]) throws -> Self {
        var result = Self(), index = 0
        func integer(_ name: String) throws -> Int {
            index += 1
            guard index < arguments.count, let value = Int(arguments[index]) else { throw HarnessError.usage("Missing integer after \(name).") }
            return value
        }
        while index < arguments.count {
            switch arguments[index] {
            case "--seed":
                index += 1
                guard index < arguments.count, let value = UInt64(arguments[index]) else { throw HarnessError.usage("Missing unsigned integer after --seed.") }
                result.seed = value
            case "--iterations": result.iterations = try integer("--iterations")
            case "--windows": result.windowCount = try integer("--windows")
            case "--display": result.displayIndex = try integer("--display")
            case "--key-delay", "--key-settling":
                let name = arguments[index]
                let value = try integer(name)
                guard (0...3_600_000).contains(value) else { throw HarnessError.usage("\(name) requires milliseconds from 0 to 3600000.") }
                if name == "--key-delay" { result.keyDelay = UInt64(value) }
                else { result.keySettling = UInt64(value) }
            case "--idle":
                index += 1
                guard index < arguments.count, let range = PlacementTestTiming.parseIdle(arguments[index]) else { throw HarnessError.usage("--idle requires milliseconds or MIN-MAX, from 0 to 3600000.") }
                result.idleRange = range
            case "--mode":
                index += 1
                guard index < arguments.count, let mode = PlacementTestPacing(rawValue: arguments[index]) else { throw HarnessError.usage("--mode requires paced or stress.") }
                result.pacing = mode
            case "--coverage":
                index += 1
                guard index < arguments.count, ["all", "grid", "focus", "cancel"].contains(arguments[index]) else { throw HarnessError.usage("--coverage requires all, grid, focus, or cancel.") }
                result.coverage = arguments[index]
            case "--app-tracing":
                index += 1
                guard index < arguments.count, ["on", "off", "unknown"].contains(arguments[index]) else { throw HarnessError.usage("Invalid app tracing metadata.") }
                result.appTracing = arguments[index]
            case "--continuous": result.continuous = true
            case "--stop-on-click": result.stopOnClick = true
            case "--list-displays": result.listDisplays = true
            case "--report":
                index += 1
                guard index < arguments.count else { throw HarnessError.usage("Missing path after --report.") }
                result.reportURL = URL(fileURLWithPath: arguments[index])
            case "--help", "-h": throw HarnessError.help
            default: throw HarnessError.usage("Unknown argument: \(arguments[index])")
            }
            index += 1
        }
        guard result.iterations > 0, result.windowCount > 0 else { throw HarnessError.usage("Iterations and windows must be positive.") }
        return result
    }
}

private enum HarnessError: Error, CustomStringConvertible {
    case stopped
    case help, usage(String), accessibility, weaWMNotRunning, display(Int), event(String), placement(String), sessionInterrupted, focusInterrupted
    var description: String {
        switch self {
        case .help: return ""
        case .usage(let message), .event(let message), .placement(let message): return message
        case .stopped: return "Stopped by user input."
        case .accessibility: return "Grant Accessibility permission to WeaWM Placement Test, then run the command again."
        case .weaWMNotRunning: return "The installed WeaWM application is not running. Start it before this test."
        case .display(let index): return "Display index \(index) does not exist."
        case .focusInterrupted: return "Test app lost focus or its Space is inactive."
        case .sessionInterrupted: return "The login session became inactive during placement."
        }
    }
}

private struct PlacementCase {
    let mode: LayoutMode
    let digits: [Int]
    let cells: Set<GridCell>
    let divisions: Int
    var focus: FocusExercise? = nil
    var cancellationMapping: TestKeyboardMapping? = nil
    var name: String {
        if let mapping = cancellationMapping { return "cancel:\(mode.rawValue):\(mapping.rawValue):\(digits[0] == 0 ? "focus" : "grid")" }
        return focus?.name ?? "\(mode.rawValue):\(digits.map(String.init).joined(separator: ","))" }
    static func cases(coverage: String, windowCount: Int) -> [Self] {
        var result = coverage == "all" || coverage == "grid" ? all : []
        if coverage == "all" || coverage == "focus" {
            result += FocusExercise.all(windowCount: windowCount).map {
                Self(mode: $0.mode, digits: [0], cells: [], divisions: $0.mode == .quarters ? 2 : 3, focus: $0)
            }
        }
        if coverage == "all" || coverage == "cancel" {
            for mode in [LayoutMode.quarters, .thirds] {
                for mapping in TestKeyboardMapping.allCases {
                    for digit in [1, 0] {
                        result.append(Self(mode: mode, digits: [digit], cells: [], divisions: mode == .quarters ? 2 : 3,
                                           cancellationMapping: mapping))
                    }
                }
            }
        }
        return result
    }

    static let all: [Self] = {
        var result: [Self] = []
        for minColumn in 0..<3 {
            for maxColumn in minColumn..<3 {
                for minRow in 0..<3 {
                    for maxRow in minRow..<3 {
                        let cells = Set((minRow...maxRow).flatMap { row in (minColumn...maxColumn).map { GridCell(column: $0, row: row) } })
                        let digits = cells.map { $0.row * 3 + $0.column + 1 }.sorted()
                        result.append(.init(mode: .thirds, digits: digits, cells: cells, divisions: 3))
                    }
                }
            }
        }
        let quartersDigits = [[1], [3], [7], [9], [1, 3], [1, 7], [3, 9], [7, 9], [1, 3, 7, 9]]
        result += quartersDigits.map { digits in
            .init(mode: .quarters, digits: digits, cells: Set(digits.compactMap(GridCell.quarters)), divisions: 2)
        }
        return result
    }()
}

private struct ModifierDescriptor {
    let keyCode: CGKeyCode
    let flag: CGEventFlags
    let sideMask: UInt64
}

@MainActor
private final class HarnessController: NSObject, NSApplicationDelegate {
    private let options: Options
    private var windows: [NSWindow] = []
    private var random: SplitMix64
    private var pacingRandom: SplitMix64
    private var report: BoundedReport?
    private var stopMonitor: Any?
    private var globalStopMonitor: Any?
    private var windowObservers: [NSObjectProtocol] = []
    private var completedCount = 0
    private var stopReason = "mouse click on test display"
    private var stopDisplay: NSScreen?
    private var stopRequested = false
    private var sessionPaused = false
    private var reportedSecureInputOwner: pid_t?
    private var sessionObservers: [NSObjectProtocol] = []
    private var gestureSequence: UInt32 = 0

    init(options: Options) {
        self.options = options
        random = SplitMix64(seed: options.seed)
        pacingRandom = SplitMix64(seed: options.seed ^ 0x504143494E47)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await run()
                finish(status: 0)
            } catch HarnessError.stopped {
                emit("STOP seed=\(options.seed) completed=\(completedCount) reason=\(stopReason)")
                finish(status: 0)
            } catch {
                emit("FAIL seed=\(options.seed): \(error)")
                finish(status: 1)
            }
        }
    }

    private func run() async throws {
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else { throw HarnessError.accessibility }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.allcock.WeaWM").isEmpty else { throw HarnessError.weaWMNotRunning }
        let screens = NSScreen.screens
        let display: NSScreen
        if let index = options.displayIndex {
            guard screens.indices.contains(index) else { throw HarnessError.display(index) }
            display = screens[index]
        } else {
            display = screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? screens[0]
        }
        stopDisplay = display
        // Fail clearly against older app builds before posting any gestures.
        try await waitForCompletion(window: nil)
        let displayIndex = screens.firstIndex(of: display) ?? 0
        let runLength = options.continuous ? "continuous" : String(options.iterations)
        emit("START seed=\(options.seed) iterations=\(runLength) coverage=\(options.coverage) mode=\(options.pacingLabel) app_tracing=\(options.appTracing) key_ms=\(options.timing.keyIntervalMilliseconds) settle_ms=\(options.timing.settlingMilliseconds) idle_ms=\(options.timing.idleRange.lowerBound)-\(options.timing.idleRange.upperBound) windows=\(options.windowCount) display=\(displayIndex) visibleFrame=\(NSStringFromRect(display.visibleFrame))")

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        createWindows(count: options.windowCount, on: display)
        installSessionObservers()
        installWindowObservers(display: display)
        try await pause(milliseconds: 300)
        guard windows.allSatisfy({ $0.screen == display }) else { throw HarnessError.placement("macOS placed a test window on a different display; aborting before input injection.") }

        let configuration = try loadConfiguration()
        var placements = PlacementCase.cases(coverage: options.coverage, windowCount: windows.count)
        random.shuffle(&placements)
        installStopMonitor()
        var iteration = 1
        while options.continuous || iteration <= options.iterations {
            if stopRequested { break }
            if placements.isEmpty {
                placements = PlacementCase.cases(coverage: options.coverage, windowCount: windows.count)
                random.shuffle(&placements)
            }
            let windowIndex = random.index(upperBound: windows.count)
            let placement = placements.removeLast()
            let window = windows[windowIndex]
            var completed = false
            while !completed {
                try await waitForActiveSession(display: display)
                if stopRequested { break }
                let attemptStartFrame = window.frame
                do {
                    if let mapping = placement.cancellationMapping {
                        try await runCancellationExercise(placement, mapping: mapping, iteration: iteration,
                                                          windowIndex: windowIndex, display: display, configuration: configuration)
                        completedCount += 1
                        completed = true
                        emit("PASS iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) case=\(placement.name)")
                        continue
                    }
                    if let exercise = placement.focus {
                        try await runFocusExercise(exercise, iteration: iteration, windowIndex: windowIndex, display: display, configuration: configuration)
                        completedCount += 1
                        completed = true
                        emit("PASS iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) case=\(exercise.name)")
                        continue
                    }
                    try await waitForHarnessFocus(display: display)
                    if stopRequested { break }
                    guard window.isOnActiveSpace else { continue }
                    window.makeKeyAndOrderFront(nil)
                    try await pause(milliseconds: 120)
                    if !NSApp.isActive || !window.isOnActiveSpace { continue }
                    if stopRequested { break }
                    guard window.screen == display else { throw HarnessError.placement("Display mismatch before iteration=\(iteration) window=\(windowIndex) frame=\(NSStringFromRect(window.frame))") }
                    guard NSApp.keyWindow === window else { throw HarnessError.placement("Focus loss before iteration=\(iteration) window=\(windowIndex); display still correct") }
                    let before = window.frame

                    var digits = placement.digits
                    random.shuffle(&digits)
                    if random.index(upperBound: 4) == 0 { digits.append(digits[random.index(upperBound: digits.count)]) }
                    let expected = try expectedFrame(for: placement, on: display, padding: configuration.padding)
                    gestureSequence &+= 1
                    let chordCount = placement.mode == .quarters ? configuration.quartersModifiers.count : configuration.thirdsModifiers.count
                    emit("SEND iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) targetPid=\(ProcessInfo.processInfo.processIdentifier) targetWindowNumber=\(window.windowNumber) case=\(placement.name) modifiers=\(chordCount * 2) downs=\(digits.count) ups=\(digits.count) before=\(NSStringFromRect(before)) expected=\(NSStringFromRect(expected)) secure=\(IsSecureEventInputEnabled())")
                    let postStart = ProcessInfo.processInfo.systemUptime
                    try await postGesture(mode: placement.mode, digits: digits, configuration: configuration, window: window)
                    emit("SENT iteration=\(iteration) gesture=\(gestureSequence) elapsed=\(ProcessInfo.processInfo.systemUptime - postStart)")
                    let actual = try await waitForFrame(expected, window: window)
                    emit("PASS iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) case=\(placement.name) actual=\(NSStringFromRect(actual))")
                    completedCount += 1
                    completed = true
                } catch HarnessError.stopped {
                    throw HarnessError.stopped
                } catch HarnessError.focusInterrupted {
                    emit("PAUSE iteration=\(iteration) gesture=\(gestureSequence) focus-or-space changed; retrying after return")
                    try await waitForHarnessFocus(display: display)
                    if stopRequested { throw HarnessError.stopped }
                    try cancelGesture(configuration: configuration)
                    try await pause(milliseconds: 150)
                } catch HarnessError.sessionInterrupted {
                    emit("PAUSE iteration=\(iteration) session inactive; placement will be retried after unlock")
                    try await waitForActiveSession(display: display)
                    try await waitForHarnessFocus(display: display)
                    try cancelGesture(configuration: configuration)
                    try await pause(milliseconds: 150)
                } catch {
                    throw HarnessError.placement("iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) case=\(placement.name) before=\(NSStringFromRect(attemptStartFrame)); \(error)")
                }
            }
            if stopRequested { break }
            if options.timing.hasPacing, options.continuous || iteration < options.iterations {
                let idle = options.timing.idleMilliseconds(randomValue: pacingRandom.next())
                emit("PACE completed=\(completedCount) settle_ms=\(options.timing.settlingMilliseconds) idle_ms=\(idle)")
                try await pauseBetweenGestures(milliseconds: options.timing.settlingMilliseconds)
                try await pauseBetweenGestures(milliseconds: idle)
            }
            iteration += 1
        }
        let completed = iteration - 1
        if stopRequested { throw HarnessError.stopped }
        emit("PASS seed=\(options.seed) completed=\(completed)")
    }

    private func focusWindow(_ index: Int, display: NSScreen) async throws {
        try await waitForActiveSession(display: display)
        try await waitForHarnessFocus(display: display)
        let window = windows[index]
        guard window.isOnActiveSpace else { throw HarnessError.focusInterrupted }
        window.makeKeyAndOrderFront(nil)
        try await pause(milliseconds: 120)
        if stopRequested { throw HarnessError.stopped }
        guard NSApp.isActive, window.isKeyWindow, window.isOnActiveSpace else { throw HarnessError.focusInterrupted }
        guard window.screen == display else { throw HarnessError.placement("Focus exercise window \(index) left the selected display.") }
    }

    private func paceFocusStep() async throws {
        guard options.timing.hasPacing else { return }
        let idle = options.timing.idleMilliseconds(randomValue: pacingRandom.next())
        emit("PACE_STEP settle_ms=\(options.timing.settlingMilliseconds) idle_ms=\(idle)")
        try await pauseBetweenGestures(milliseconds: options.timing.settlingMilliseconds)
        try await pauseBetweenGestures(milliseconds: idle)
    }

    private func focusStep(_ name: String, iteration: Int, index: Int, mode: LayoutMode, digits: [Int],
                           mapping: TestKeyboardMapping, expected: NSRect, display: NSScreen,
                           configuration: AppConfiguration) async throws {
        try await focusWindow(index, display: display)
        let window = windows[index], before = window.frame
        gestureSequence &+= 1
        let chordCount = mode == .quarters ? configuration.quartersModifiers.count : configuration.thirdsModifiers.count
        emit("SEND iteration=\(iteration) gesture=\(gestureSequence) window=\(index) targetPid=\(ProcessInfo.processInfo.processIdentifier) targetWindowNumber=\(window.windowNumber) step=\(name) mapping=\(mapping.rawValue) modifiers=\(chordCount * 2) downs=\(digits.count) ups=\(digits.count) before=\(NSStringFromRect(before)) expected=\(NSStringFromRect(expected)) secure=\(IsSecureEventInputEnabled())")
        let started = ProcessInfo.processInfo.systemUptime
        try await postGesture(mode: mode, digits: digits, configuration: configuration, window: window, mapping: mapping)
        emit("SENT iteration=\(iteration) gesture=\(gestureSequence) elapsed=\(ProcessInfo.processInfo.systemUptime - started)")
        let actual = try await waitForFrame(expected, window: window)
        emit("STEP_PASS iteration=\(iteration) gesture=\(gestureSequence) window=\(index) step=\(name) actual=\(NSStringFromRect(actual))")
    }

    private func focusFixture(iteration: Int, index: Int, mapping: TestKeyboardMapping, display: NSScreen,
                              configuration: AppConfiguration) async throws -> NSRect {
        // Clear any prior Focus state through a real placement. Choose a different
        // frame so a missed reset cannot pass merely because geometry already matches.
        var reset = PlacementCase(mode: .thirds, digits: [7], cells: [GridCell.keypad(7)!], divisions: 3)
        var expected = try expectedFrame(for: reset, on: display, padding: configuration.padding)
        if close(windows[index].frame, expected, tolerance: 2) {
            reset = PlacementCase(mode: .thirds, digits: [9], cells: [GridCell.keypad(9)!], divisions: 3)
            expected = try expectedFrame(for: reset, on: display, padding: configuration.padding)
        }
        try await focusStep("reset", iteration: iteration, index: index, mode: .thirds, digits: reset.digits,
                            mapping: mapping, expected: expected, display: display, configuration: configuration)
        try await paceFocusStep()
        let area = display.visibleFrame
        let width = min(area.width * 0.4, 600) + CGFloat(index % 3) * 7
        let height = min(area.height * 0.4, 400) + CGFloat(index % 3) * 5
        let original = NSRect(x: area.minX + 30 + CGFloat(index % 3) * 35,
                              y: area.minY + 30 + CGFloat(index % 3) * 25, width: width, height: height)
        windows[index].setFrame(original, display: true) // Only this harness's own window.
        let actual = try await waitForFrame(original, window: windows[index])
        emit("FIXTURE iteration=\(iteration) window=\(index) actual=\(NSStringFromRect(actual))")
        return actual
    }

    private func runCancellationExercise(_ exercise: PlacementCase, mapping: TestKeyboardMapping,
                                         iteration: Int, windowIndex: Int, display: NSScreen,
                                         configuration: AppConfiguration) async throws {
        guard configuration.cancelKey == .rightCommand else {
            throw HarnessError.usage("Right Command cancellation coverage requires cancel_key = rightCommand; use --coverage grid or focus with another configured cancel key.")
        }
        let original = try await focusFixture(iteration: iteration, index: windowIndex, mapping: mapping,
                                              display: display, configuration: configuration)
        try await focusWindow(windowIndex, display: display)
        let window = windows[windowIndex]
        gestureSequence &+= 1
        let chordCount = exercise.mode == .quarters ? configuration.quartersModifiers.count : configuration.thirdsModifiers.count
        emit("SEND iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) targetPid=\(ProcessInfo.processInfo.processIdentifier) targetWindowNumber=\(window.windowNumber) step=right-command-cancel mapping=\(mapping.rawValue) modifiers=\(chordCount * 2 + 2) downs=1 ups=1 before=\(NSStringFromRect(original)) expected=\(NSStringFromRect(original))")
        try await postGesture(mode: exercise.mode, digits: exercise.digits, configuration: configuration,
                              window: window, mapping: mapping, cancelWithRightCommand: true)
        emit("SENT iteration=\(iteration) gesture=\(gestureSequence)")
        // An unchanged-frame assertion must observe for a full interval: waitForFrame
        // would succeed immediately, before an erroneous deferred commit arrived.
        for _ in 0..<20 {
            try await pause(milliseconds: 50)
            if stopRequested { throw HarnessError.stopped }
            if sessionPaused || IsSecureEventInputEnabled() { throw HarnessError.sessionInterrupted }
            guard NSApp.isActive, window.isKeyWindow, window.isOnActiveSpace else { throw HarnessError.focusInterrupted }
            guard window.screen == display, close(window.frame, original, tolerance: 2) else {
                throw HarnessError.placement("Right Command failed to cancel: expected=\(NSStringFromRect(original)) actual=\(NSStringFromRect(window.frame))")
            }
        }
        emit("STEP_PASS iteration=\(iteration) gesture=\(gestureSequence) window=\(windowIndex) step=right-command-cancel")
        try await paceFocusStep()
        let grid = PlacementCase(mode: exercise.mode, digits: [9],
                                 cells: [exercise.mode == .quarters ? GridCell.quarters(9)! : GridCell.keypad(9)!],
                                 divisions: exercise.mode == .quarters ? 2 : 3)
        let expected = try expectedFrame(for: grid, on: display, padding: configuration.padding)
        try await focusStep("after-cancellation", iteration: iteration, index: windowIndex, mode: exercise.mode,
                            digits: [9], mapping: mapping, expected: expected, display: display, configuration: configuration)
    }

    private func runFocusExercise(_ exercise: FocusExercise, iteration: Int, windowIndex: Int,
                                  display: NSScreen, configuration: AppConfiguration) async throws {
        let a = windowIndex, b = (a + 1) % windows.count
        let originalA = try await focusFixture(iteration: iteration, index: a, mapping: exercise.mapping, display: display, configuration: configuration)
        var originalB: NSRect?
        if exercise.scenario.requiresSecondWindow {
            originalB = try await focusFixture(iteration: iteration, index: b, mapping: exercise.mapping, display: display, configuration: configuration)
        }
        let full = display.visibleFrame.insetBy(dx: configuration.padding, dy: configuration.padding)
        @MainActor func verify(_ index: Int, _ frame: NSRect, _ description: String) throws {
            guard close(windows[index].frame, frame, tolerance: 2) else {
                throw HarnessError.placement("\(exercise.name): \(description) window=\(index) expected=\(NSStringFromRect(frame)) actual=\(NSStringFromRect(windows[index].frame))")
            }
        }
        try await focusStep("expand-A", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: full, display: display, configuration: configuration)
        try await paceFocusStep()
        switch exercise.scenario {
        case .roundTrip:
            try await focusStep("restore-A", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: originalA, display: display, configuration: configuration)
        case .interleaved:
            let grid = PlacementCase(mode: exercise.mode, digits: [9], cells: [exercise.mode == .quarters ? GridCell.quarters(9)! : GridCell.keypad(9)!], divisions: exercise.mode == .quarters ? 2 : 3)
            let placedB = try expectedFrame(for: grid, on: display, padding: configuration.padding)
            try await focusStep("place-B", iteration: iteration, index: b, mode: exercise.mode, digits: [9], mapping: exercise.mapping, expected: placedB, display: display, configuration: configuration)
            try verify(a, full, "A must remain expanded after placing B")
            try await paceFocusStep()
            try await focusStep("restore-A", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: originalA, display: display, configuration: configuration)
            try verify(b, placedB, "B must remain placed after restoring A")
        case .coincident:
            try await focusStep("expand-B", iteration: iteration, index: b, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: full, display: display, configuration: configuration)
            try verify(a, full, "A and B must now have identical expanded frames")
            try await paceFocusStep()
            try await focusStep("restore-A", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: originalA, display: display, configuration: configuration)
            try verify(b, full, "Restoring A must not restore B")
            try await paceFocusStep()
            try await focusStep("restore-B", iteration: iteration, index: b, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: originalB!, display: display, configuration: configuration)
            try verify(a, originalA, "Restoring B must not change A")
        case .manualResize:
            var changed = originalA.offsetBy(dx: 17, dy: 13)
            changed.size.width += 23
            changed.size.height += 19
            windows[a].setFrame(changed, display: true)
            _ = try await waitForFrame(changed, window: windows[a])
            emit("FIXTURE iteration=\(iteration) window=\(a) manually-adjusted-expanded-window")
            try await paceFocusStep()
            try await focusStep("restore-after-manual-change", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: originalA, display: display, configuration: configuration)
        case .placementClearsFocus:
            let digits = exercise.mode == .quarters ? [1, 7, 9, 3] : [1]
            let cells = Set(digits.compactMap { exercise.mode == .quarters ? GridCell.quarters($0) : GridCell.keypad($0) })
            let grid = PlacementCase(mode: exercise.mode, digits: digits, cells: cells, divisions: exercise.mode == .quarters ? 2 : 3)
            let placedFrame = try expectedFrame(for: grid, on: display, padding: configuration.padding)
            try await focusStep("place-A", iteration: iteration, index: a, mode: exercise.mode, digits: digits, mapping: exercise.mapping, expected: placedFrame, display: display, configuration: configuration)
            try await paceFocusStep()
            try await focusStep("expand-A-again", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: full, display: display, configuration: configuration)
            try await paceFocusStep()
            try await focusStep("restore-to-placement", iteration: iteration, index: a, mode: exercise.mode, digits: [0], mapping: exercise.mapping, expected: placedFrame, display: display, configuration: configuration)
        }
    }

    private func createWindows(count: Int, on screen: NSScreen) {
        NSWindow.allowsAutomaticWindowTabbing = false
        let visible = screen.visibleFrame
        for index in 0..<count {
            let offset = CGFloat(index * 28)
            let width = min(CGFloat(480), visible.width), height = min(CGFloat(320), visible.height)
            let frame = NSRect(
                x: min(max(visible.midX - width / 2 + offset, visible.minX), visible.maxX - width),
                y: min(max(visible.midY - height / 2 - offset, visible.minY), visible.maxY - height),
                width: width, height: height)
            let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "WeaWM Placement Test \(index + 1)"
            window.minSize = NSSize(width: 100, height: 80)
            window.maxSize = NSSize(width: 100_000, height: 100_000)
            window.tabbingMode = .disallowed
            window.collectionBehavior = [] // Stay in the Space where the test started.
            let label = NSTextField(labelWithString: "Seed \(options.seed) · Window \(index + 1)")
            label.alignment = .center
            label.frame = NSRect(x: 20, y: 20, width: 400, height: 24)
            window.contentView?.addSubview(label)
            window.setFrame(frame, display: true)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
    }

    private func loadConfiguration() throws -> AppConfiguration {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/WeaWM/config.toml")
        guard FileManager.default.fileExists(atPath: url.path) else { return .default }
        return try ConfigurationParser.parse(String(contentsOf: url, encoding: .utf8))
    }

    private func expectedFrame(for placement: PlacementCase, on screen: NSScreen, padding: Double) throws -> NSRect {
        let primaryTop = Double(NSScreen.screens.first?.frame.maxY ?? 0)
        let visible = screen.visibleFrame
        let usable = WMRect(x: visible.minX, y: visible.minY, width: visible.width, height: visible.height)
        let usableAX = GridGeometry.appKitToAccessibility(usable, primaryScreenTop: primaryTop)
        let axCells = GridGeometry.flippedRows(placement.cells, rows: placement.divisions)
        let expectedAX = try GridGeometry.region(in: usableAX, columns: placement.divisions, rows: placement.divisions, cells: axCells, padding: padding)
        let expectedAppKit = GridGeometry.accessibilityToAppKit(expectedAX, primaryScreenTop: primaryTop)
        return NSRect(x: expectedAppKit.minX, y: expectedAppKit.minY, width: expectedAppKit.size.width, height: expectedAppKit.size.height)
    }

    private func waitForFrame(_ expected: NSRect, window: NSWindow) async throws -> NSRect {
        for _ in 0..<40 {
            if stopRequested { throw HarnessError.stopped }
            if sessionPaused || IsSecureEventInputEnabled() { throw HarnessError.sessionInterrupted }
            if !NSApp.isActive || !window.isOnActiveSpace { throw HarnessError.focusInterrupted }
            let actual = window.frame
            if close(actual, expected, tolerance: 2.0) { return actual }
            try await pause(milliseconds: 50)
        }
        throw HarnessError.placement("frame mismatch expected=\(NSStringFromRect(expected)) actual=\(NSStringFromRect(window.frame))")
    }

    private func close(_ lhs: NSRect, _ rhs: NSRect, tolerance: CGFloat) -> Bool {
        abs(lhs.minX - rhs.minX) <= tolerance && abs(lhs.minY - rhs.minY) <= tolerance &&
            abs(lhs.width - rhs.width) <= tolerance && abs(lhs.height - rhs.height) <= tolerance
    }

    private func postGesture(mode: LayoutMode, digits: [Int], configuration: AppConfiguration, window: NSWindow, mapping: TestKeyboardMapping = .compact, cancelWithRightCommand: Bool = false) async throws {
        let modifiers = mode == .quarters ? configuration.quartersModifiers : configuration.thirdsModifiers
        let chord = try modifiers.map(modifierDescriptor).sorted { $0.keyCode < $1.keyCode }
        var held: [ModifierDescriptor] = []
        var pressedKey: CGKeyCode?
        var sent = false
        // Release only synthetic keys still held if focus changes mid-gesture.
        defer {
            if let pressedKey { try? postKey(pressedKey, down: false, flags: flags(for: held)) }
            for modifier in held.reversed() {
                held.removeAll { $0.keyCode == modifier.keyCode }
                try? postModifier(modifier, down: false, flags: flags(for: held))
            }
        }
        func beforeEvent() async throws {
            if sent, options.timing.keyIntervalMilliseconds > 0 {
                try await pause(milliseconds: options.timing.keyIntervalMilliseconds)
            }
            if stopRequested { throw HarnessError.stopped }
            if sessionPaused || IsSecureEventInputEnabled() { throw HarnessError.sessionInterrupted }
            guard NSApp.isActive, window.isKeyWindow, window.isOnActiveSpace else { throw HarnessError.focusInterrupted }
            sent = true
        }
        for modifier in chord {
            try await beforeEvent()
            held.append(modifier)
            try postModifier(modifier, down: true, flags: flags(for: held))
        }
        for digit in digits {
            let keys = mapping == .compact ? configuration.compact : configuration.keypad
            guard let key = digit == 0 ? keys.focusSize : keys.cells[digit] else { throw HarnessError.event("No \(mapping.rawValue) mapping for cell \(digit).") }
            let code = try keyCode(for: key)
            try await beforeEvent()
            pressedKey = code
            try postKey(code, down: true, flags: flags(for: held))
            try await beforeEvent()
            try postKey(code, down: false, flags: flags(for: held))
            pressedKey = nil
        }
        if cancelWithRightCommand {
            let cancel = try modifierDescriptor(.rightCommand)
            try await beforeEvent()
            held.append(cancel)
            try postModifier(cancel, down: true, flags: flags(for: held))
            try await beforeEvent()
            held.removeAll { $0.keyCode == cancel.keyCode }
            try postModifier(cancel, down: false, flags: flags(for: held))
        }
        for modifier in chord.reversed() {
            try await beforeEvent()
            held.removeAll { $0.keyCode == modifier.keyCode }
            try postModifier(modifier, down: false, flags: flags(for: held))
        }
        try await waitForCompletion(window: window)
    }

    private func waitForCompletion(window: NSWindow?) async throws {
        let token = UInt32.random(in: 1...UInt32.max)
        let receipt = CompletionReceipt()
        let center = DistributedNotificationCenter.default()
        #if DEBUG || WEAWM_DIAGNOSTICS
        let completionName = HarnessCompletion.notification
        #else
        // Standalone optimized harness can drive a diagnostics-enabled app.
        let completionName = "com.allcock.WeaWM.harness-completed"
        #endif
        let observer = center.addObserver(forName: Notification.Name(completionName),
                                          object: String(token), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                receipt.received = true
                self?.emit("SYNC_ACK_RECEIVED token=\(token)")
            }
        }
        defer { center.removeObserver(observer) }
        guard let marker = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else {
            throw HarnessError.event("Could not create completion marker.")
        }
        marker.type = .flagsChanged
        marker.flags = []
        marker.setIntegerValueField(.eventSourceUserData, value: HarnessCompletion.encode(token))
        let started = ProcessInfo.processInfo.systemUptime
        emit("SYNC_SEND gesture=\(gestureSequence) token=\(token) timeout_ms=5000")
        marker.post(tap: .cghidEventTap)
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while !receipt.received {
            if stopRequested { throw HarnessError.stopped }
            if sessionPaused || IsSecureEventInputEnabled() { throw HarnessError.sessionInterrupted }
            if let window {
                guard NSApp.isActive, window.isKeyWindow, window.isOnActiveSpace else { throw HarnessError.focusInterrupted }
            }
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                emit("SYNC_TIMEOUT gesture=\(gestureSequence) token=\(token) elapsed=\(ProcessInfo.processInfo.systemUptime - started)")
                throw HarnessError.event("WeaWM completion acknowledgement timed out (gesture=\(gestureSequence), token=\(token)). Check marker receipt, acknowledgement posting, and tap health in the app trace; the gesture was not retried.")
            }
            try await pause(milliseconds: 5)
        }
        emit("SYNC gesture=\(gestureSequence) completed token=\(token) elapsed=\(ProcessInfo.processInfo.systemUptime - started)")
    }

    private func flags(for modifiers: [ModifierDescriptor]) -> CGEventFlags {
        modifiers.reduce(into: CGEventFlags()) { result, modifier in
            result.insert(modifier.flag)
            result = CGEventFlags(rawValue: result.rawValue | modifier.sideMask)
        }
    }

    private func postModifier(_ modifier: ModifierDescriptor, down: Bool, flags: CGEventFlags) throws {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: modifier.keyCode, keyDown: down) else { throw HarnessError.event("Could not create modifier event.") }
        event.type = .flagsChanged
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: DiagnosticEventTag.encode(gestureSequence))
        event.post(tap: .cghidEventTap)
    }

    private func postKey(_ code: CGKeyCode, down: Bool, flags: CGEventFlags) throws {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { throw HarnessError.event("Could not create key event.") }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: DiagnosticEventTag.encode(gestureSequence))
        event.post(tap: .cghidEventTap)
    }

    private func modifierDescriptor(_ modifier: PhysicalModifier) throws -> ModifierDescriptor {
        switch modifier {
        case .leftCommand, .command: return .init(keyCode: 55, flag: .maskCommand, sideMask: 1 << 3)
        case .rightCommand: return .init(keyCode: 54, flag: .maskCommand, sideMask: 1 << 4)
        case .leftOption, .option: return .init(keyCode: 58, flag: .maskAlternate, sideMask: 1 << 5)
        case .rightOption: return .init(keyCode: 61, flag: .maskAlternate, sideMask: 1 << 6)
        case .leftControl, .control: return .init(keyCode: 59, flag: .maskControl, sideMask: 1 << 0)
        case .rightControl: return .init(keyCode: 62, flag: .maskControl, sideMask: 1 << 13)
        case .leftShift, .shift: return .init(keyCode: 56, flag: .maskShift, sideMask: 1 << 1)
        case .rightShift: return .init(keyCode: 60, flag: .maskShift, sideMask: 1 << 2)
        }
    }

    private func keyCode(for key: PhysicalKey) throws -> CGKeyCode {
        switch key {
        case .keypad0: return 82
        case .keypad1: return 83
        case .keypad2: return 84
        case .keypad3: return 85
        case .keypad4: return 86
        case .keypad5: return 87
        case .keypad6: return 88
        case .keypad7: return 89
        case .keypad8: return 91
        case .keypad9: return 92
        case .keypadEnter: return 76
        case .digit0: return 29
        case .digit1: return 18
        case .digit2: return 19
        case .digit3: return 20
        case .digit4: return 21
        case .digit5: return 23
        case .digit6: return 22
        case .digit7: return 26
        case .digit8: return 28
        case .digit9: return 25
        case .return: return 36
        case .rightCommand: return 54
        case .escape: return 53
        }
    }

    private func pauseBetweenGestures(milliseconds: UInt64) async throws {
        var remaining = milliseconds
        while remaining > 0 {
            if stopRequested { throw HarnessError.stopped }
            let step = min(remaining, 100)
            try await pause(milliseconds: step)
            remaining -= step
        }
    }

    private func pause(milliseconds: UInt64) async throws {
        try await Task.sleep(nanoseconds: milliseconds * 1_000_000)
    }

    private func finish(status: Int32) {
        if let stopMonitor { NSEvent.removeMonitor(stopMonitor) }
        stopMonitor = nil
        if let globalStopMonitor { NSEvent.removeMonitor(globalStopMonitor) }
        globalStopMonitor = nil
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        windowObservers.removeAll()
        for observer in sessionObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        sessionObservers.removeAll()
        for window in windows { window.close() }
        windows.removeAll()
        report?.close()
        report = nil
        fflush(stdout)
        fflush(stderr)
        exit(status)
    }

    private func emit(_ line: String) {
        let stamp = String(format: "time=%.6f uptime=%.6f", Date().timeIntervalSince1970, ProcessInfo.processInfo.systemUptime)
        let line = line + " " + stamp
        guard let reportURL = options.reportURL else { print(line); return }
        do {
            if report == nil { report = BoundedReport(url: reportURL) }
            try report?.append(line, continuation: "CONTINUE seed=\(options.seed) completed=\(completedCount) \(stamp) log rotated")
        } catch {
            FileHandle.standardError.write(Data("Could not update report: \(error)\n".utf8))
            finish(status: 2)
        }
    }

    private func requestStop(_ event: NSEvent) {
        guard !stopRequested, let stopDisplay,
              windows.contains(where: { $0.isOnActiveSpace }),
              [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type),
              DiagnosticEventTag.decode(event.cgEvent?.getIntegerValueField(.eventSourceUserData) ?? 0) == nil else { return }
        let point: NSPoint
        if let location = event.cgEvent?.location {
            point = NSPoint(x: location.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - location.y)
        } else { point = NSEvent.mouseLocation }
        guard stopDisplay.frame.contains(point) else { return }
        stopReason = "mouse click on test display"
        stopRequested = true
    }

    private func installStopMonitor() {
        guard options.continuous || options.stopOnClick else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        stopMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return event }
            self.requestStop(event)
            return self.stopRequested ? nil : event
        }
        globalStopMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.requestStop(event) }
        }
    }

    private func installWindowObservers(display: NSScreen) {
        let expectedIndex = NSScreen.screens.firstIndex(of: display)
        for (index, window) in windows.enumerated() {
            windowObservers.append(NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeScreenNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.windows.indices.contains(index) else { return }
                    let window = self.windows[index]
                    let screenIndex = NSScreen.screens.firstIndex(where: { $0 == window.screen }).map(String.init) ?? "none"
                    self.emit("SCREEN_CHANGE window=\(index) display=\(screenIndex) expected=\(NSScreen.screens.firstIndex(where: { $0 == window.screen }) == expectedIndex) frame=\(NSStringFromRect(window.frame))")
                }
            })
        }
    }

    private func installSessionObservers() {
        let center = NSWorkspace.shared.notificationCenter
        sessionObservers.append(center.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sessionPaused = true; self?.emit("SESSION inactive") }
        })
        sessionObservers.append(center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sessionPaused = false; self?.emit("SESSION active") }
        })
    }

    private func waitForHarnessFocus(display: NSScreen) async throws {
        var announced = false
        while !stopRequested {
            try await waitForActiveSession(display: display)
            if NSApp.isActive, windows.contains(where: { $0.isKeyWindow && $0.isOnActiveSpace }) {
                if announced { emit("RESUME test app focused in its Space") }
                return
            }
            if !announced {
                emit("PAUSE test app unfocused or test Space inactive; no input injection")
                announced = true
            }
            try await pause(milliseconds: 250)
        }
        throw HarnessError.stopped
    }

    private func waitForActiveSession(display: NSScreen) async throws {
        while !stopRequested {
            if sessionPaused {
                try await pause(milliseconds: 250)
                continue
            }
            if IsSecureEventInputEnabled() {
                let owner = secureInputOwnerPID() ?? -1
                if reportedSecureInputOwner != owner {
                    emit("PAUSE Secure Event Input active; advisory owner PID=\(owner); waiting for release")
                    reportedSecureInputOwner = owner
                }
                try await pause(milliseconds: 250)
                continue
            }
            if let previous = reportedSecureInputOwner {
                emit("RESUME Secure Event Input off; previous advisory PID=\(previous)")
                reportedSecureInputOwner = nil
            }
            break
        }
        if stopRequested { throw HarnessError.stopped }
        guard windows.allSatisfy({ $0.screen == display }) else {
            throw HarnessError.placement("A test window moved to a different display while the login session was inactive.")
        }
    }

    private func secureInputOwnerPID() -> pid_t? {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        guard let property = IORegistryEntryCreateCFProperty(root, "IOConsoleUsers" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
              let sessions = property as? [[String: Any]] else { return nil }
        for session in sessions where (session["kCGSSessionOnConsoleKey"] as? Bool) == true {
            if let number = session["kCGSSessionSecureInputPID"] as? NSNumber { return number.int32Value }
        }
        return nil
    }

    private func cancelGesture(configuration: AppConfiguration) throws {
        if configuration.cancelKey == .rightCommand {
            let modifier = try modifierDescriptor(.rightCommand)
            try postModifier(modifier, down: true, flags: flags(for: [modifier]))
            try postModifier(modifier, down: false, flags: [])
        } else {
            let code = try keyCode(for: configuration.cancelKey)
            try postKey(code, down: true, flags: [])
            try postKey(code, down: false, flags: [])
        }
    }
}

private let usage = """
Usage: ./scripts/run-placement-test.sh [options]
  --seed N          Reproducible random seed (default: current time)
  --iterations N    Number of placements (default: 25)
  --windows N       Number of owned test windows (default: 4)
  --display N       NSScreen index (default: screen containing the pointer)
  --key-delay MS    Delay between key transitions (default: 35)
  --key-settling MS  Settling after placement (default: 250)
  --idle MS|MIN-MAX Idle between placements (default: 1500-2500, seeded)
  --mode MODE       paced (default) or stress preset; explicit delays override either preset
                    --key-delay 0 --key-settling 0 --idle 0 is unpaced stress
                    Durations must be 0..3600000 milliseconds
  --coverage SCOPE  all (default), grid (previous cases/seed order), focus, or cancel
  --continuous      Repeat until a mouse click on the visible test display (keys do not stop)
  --stop-on-click   Enable the same mouse stop for a finite run
  --list-displays   Print connected NSScreen indices and geometry as JSON, then exit
"""

do {
    let options = try Options.parse(Array(CommandLine.arguments.dropFirst()))
    if options.listDisplays {
        let displays: [[String: Any]] = NSScreen.screens.enumerated().map { index, screen in
            ["index": index, "name": screen.localizedName,
             "width": screen.visibleFrame.width, "height": screen.visibleFrame.height]
        }
        let data = try JSONSerialization.data(withJSONObject: displays, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    } else {
        let application = NSApplication.shared
        let controller = HarnessController(options: options)
        application.delegate = controller
        application.run()
    }
} catch HarnessError.help {
    print(usage)
} catch {
    FileHandle.standardError.write(Data("\(error)\n\n\(usage)\n".utf8))
    exit(2)
}
