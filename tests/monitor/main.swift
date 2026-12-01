// Tests for the pure rules of lib/monitor: the config, which displays count as
// external, where the virtual display goes, and the Moonlight command.
// tests/monitor.test.sh compiles this file with the core sources. Nothing here
// lists, creates or changes a display: the displays are fakes.

import ApplicationServices
import CoreGraphics
import Foundation

var failures = 0
func check<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
    if actual == expected {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name)\n     expected: \(expected)\n     actual:   \(actual)")
    }
}

/// The message of the error that `body` throws, or "no error".
func failure(_ body: () throws -> Any) -> String {
    do { _ = try body(); return "no error" } catch { return "\(error)" }
}

// MARK: config

let config = MonitorConfig.parse("""
    # a comment
    hdmi_input=5
      virtual_size = 1280X720
    virtual_side=LEFT
    virtual_y=-360
    moonlight_host=box.example
    moonlight_app=Steam Big Picture
    no equals sign here
    unknown_key=1
    """)
check("hdmi_input", config.hdmiInput, 5)
check("virtual_size, spaces trimmed, any case of x", [config.virtualWidth, config.virtualHeight], [1280, 720])
check("virtual_side in any case", config.virtualSide, .left)
check("virtual_y can be negative", config.virtualY, -360)
check("moonlight_host", config.moonlightHost, "box.example")
check("moonlight_app keeps its spaces", config.moonlightApp, "Steam Big Picture")

let defaults = MonitorConfig.parse("")
check("default hdmi_input is the MCCS value", defaults.hdmiInput, 17)
check("default size is 1920x1080", [defaults.virtualWidth, defaults.virtualHeight], [1920, 1080])
check("default side is right", defaults.virtualSide, .right)
check("default y is 0", defaults.virtualY, 0)
check("no default Moonlight host", defaults.moonlightHost, "")
check("default Moonlight app", defaults.moonlightApp, "Desktop")
check("bad values keep the defaults",
      MonitorConfig.parse("hdmi_input=x\nvirtual_size=1920\nvirtual_size=0x0\nvirtual_size=99999x1080\nvirtual_side=up\nvirtual_y=top\nmoonlight_app="),
      defaults)
check("a virtual_y out of range keeps the default, also the smallest integer",
      [MonitorConfig.parse("virtual_y=10001").virtualY, MonitorConfig.parse("virtual_y=\(Int.min)").virtualY], [0, 0])
check("the last valid line of a repeated key wins",
      MonitorConfig.parse("hdmi_input=5\nhdmi_input=17\nhdmi_input=x").hdmiInput, 17)
check("a host may hold =", MonitorConfig.parse("moonlight_host=a=b").moonlightHost, "a=b")

// MARK: which displays are external

let builtin = DisplayInfo(id: 1, builtin: true, vendor: 0x0610, product: 0xA001)
let monitor = DisplayInfo(id: 2, builtin: false, vendor: 0x1234, product: 0x5678)
let virtual = DisplayInfo(id: 3, builtin: false, vendor: VirtualDisplay.vendorID, product: VirtualDisplay.productID)

check("a monitor is external", monitor.isExternal, true)
check("the built-in panel is not external", builtin.isExternal, false)
check("the virtual display is not external", virtual.isExternal, false)
check("the vendor alone does not make a display virtual",
      DisplayInfo(id: 4, builtin: false, vendor: VirtualDisplay.vendorID, product: 1).isExternal, true)

check("state: a monitor is active",
      DisplayToggle.state(active: [monitor, builtin, virtual], online: [monitor, builtin, virtual], remembered: []), .on)
check("state: the virtual display alone is not an external display",
      DisplayToggle.state(active: [builtin, virtual], online: [builtin, virtual], remembered: []), .absent)
check("state: the monitor is off while the virtual display is on",
      DisplayToggle.state(active: [builtin, virtual], online: [builtin, monitor, virtual], remembered: [2]), .off)
check("state: a remembered id counts, also when it left the online list",
      DisplayToggle.state(active: [builtin, virtual], online: [builtin, virtual], remembered: [2]), .off)
check("state: a remembered id that is active again is on",
      DisplayToggle.state(active: [monitor, builtin], online: [monitor, builtin], remembered: [2]), .on)

check("restore: an inactive monitor is a candidate",
      DisplayToggle.disabledCandidates(active: [builtin], online: [builtin, monitor], remembered: []), [2])
check("restore: an inactive virtual display is not",
      DisplayToggle.disabledCandidates(active: [builtin], online: [builtin, virtual], remembered: []), [])

check("off: only the monitor is disabled",
      try? DisplayToggle.externalsSafeToDisable(active: [monitor, builtin, virtual]), [2])
check("off: the virtual display alone is nothing to disable",
      failure { try DisplayToggle.externalsSafeToDisable(active: [builtin, virtual]) }, "no active external display")
check("off: refused with the lid closed, also when the virtual display is active",
      failure { try DisplayToggle.externalsSafeToDisable(active: [monitor, virtual]) }
          .hasPrefix("built-in display is inactive"), true)

// MARK: where the virtual display goes

check("anchor: the monitor, when there is one", VirtualDisplay.anchor([builtin, monitor, virtual]), 2)
check("anchor: the built-in panel, when there is no monitor", VirtualDisplay.anchor([virtual, builtin]), 1)
check("anchor: never the virtual display itself", VirtualDisplay.anchor([virtual]), nil)

let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
let panelOnTheLeft = CGRect(x: -1710, y: 628, width: 1710, height: 1107)
check("right of the anchor, top edges aligned",
      VirtualDisplay.origin(anchor: main, real: [main, panelOnTheLeft], width: 1920, side: .right, y: 0),
      CGPoint(x: 2560, y: 0))
check("y moves it down",
      VirtualDisplay.origin(anchor: main, real: [main, panelOnTheLeft], width: 1920, side: .right, y: 360),
      CGPoint(x: 2560, y: 360))
check("left of the anchor, with no display there",
      VirtualDisplay.origin(anchor: main, real: [main], width: 1920, side: .left, y: 0), CGPoint(x: -1920, y: 0))
check("left: past a display that is already on that side",
      VirtualDisplay.origin(anchor: main, real: [main, panelOnTheLeft], width: 1920, side: .left, y: 0),
      CGPoint(x: -3630, y: 0))
check("right: past a display that is already on that side, y still from the anchor",
      VirtualDisplay.origin(anchor: CGRect(x: -2560, y: -200, width: 2560, height: 1440),
                            real: [CGRect(x: 0, y: 0, width: 1710, height: 1107), CGRect(x: -2560, y: -200, width: 2560, height: 1440)],
                            width: 1920, side: .right, y: 10),
      CGPoint(x: 1710, y: -190))
/// `mirrors` has the display that each display mirrors. Like
/// `CGDisplayMirrorsDisplay`, a listed display that mirrors none gives 0, and
/// an id that is not in the online list gives -1.
func step(id: CGDirectDisplayID = virtual.id, mirrors: [CGDirectDisplayID: CGDirectDisplayID] = [:],
          online: [DisplayInfo], active: [DisplayInfo]) -> VirtualDisplay.PlacementStep {
    VirtualDisplay.placementStep(id: id, online: online, active: active) { display in
        mirrors[display] ?? (online.contains { $0.id == display } ? kCGNullDirectDisplay : .max)
    }
}
check("step: an active display with no mirror goes beside the anchor",
      step(online: [builtin, monitor, virtual], active: [builtin, monitor, virtual]), .move(anchor: 2))
check("step: the only real display mirrors the virtual one and is not active, the display is not removed",
      step(mirrors: [2: 3], online: [monitor, virtual], active: [virtual]), .leave)
check("step: the virtual display mirrors a real one and is not active, the display is not lost",
      step(mirrors: [3: 2], online: [monitor, virtual], active: [monitor]), .leave)
check("step: both displays of the mirror are active, the display is not moved, in both directions",
      [step(mirrors: [2: 3], online: [monitor, virtual], active: [monitor, virtual]),
       step(mirrors: [3: 2], online: [monitor, virtual], active: [monitor, virtual])], [.leave, .leave])
check("step: the virtual display and the panel mirror the monitor, the display is not moved",
      step(mirrors: [1: 2, 3: 2], online: [builtin, monitor, virtual], active: [monitor]), .leave)
check("step: the display moves again after the mirror ends",
      step(online: [monitor, virtual], active: [monitor, virtual]), .move(anchor: 2))
check("step: the other display of the mirror is gone, an inactive real display in no mirror does not keep the virtual one",
      step(mirrors: [3: 2], online: [builtin, virtual], active: [virtual]), .remove)
check("step: the other display of the mirror is gone, the display goes beside a real one that is active",
      step(mirrors: [3: 2], online: [builtin, virtual], active: [builtin, virtual]), .move(anchor: 1))
check("step: real displays that mirror each other are another set",
      step(mirrors: [1: 2, 3: 9], online: [builtin, monitor, virtual], active: [monitor, virtual]), .move(anchor: 2))
check("step: a display that macOS dropped is not in a mirror, also when the mirror call answers -1",
      [step(online: [monitor], active: [monitor]), step(mirrors: [2: 3], online: [monitor], active: [monitor])],
      [.wait, .wait])
check("step: the answer -1 for a listed display is no mirror",
      step(mirrors: [2: .max, 3: .max], online: [monitor, virtual], active: [monitor, virtual]), .move(anchor: 2))
check("step: the null id is in no mirror, also when a real display mirrors none",
      step(id: kCGNullDirectDisplay, online: [monitor], active: [monitor]), .wait)
check("step: with no real display online, a mirror does not keep the virtual display",
      step(mirrors: [3: 2], online: [virtual], active: [virtual]), .remove)
check("step: with no real display active and no mirror, the display is removed, also when it is not active",
      [step(online: [virtual], active: [virtual]), step(online: [], active: [])], [.remove, .remove])
check("step: a display that is not active yet waits", step(online: [monitor, virtual], active: [monitor]), .wait)

/// The numbers of the reads while the answer stays `mirrored`. It ends at 100.
func mirrorReads(limit: Int) -> [Int] {
    var reads = [1]
    while reads.count < 100, let next = VirtualDisplay.nextMirrorRead(after: reads[reads.count - 1], limit: limit) {
        reads.append(next)
    }
    return reads
}
check("mirror reads: 8 reads of a mirror that stays, then no more", mirrorReads(limit: 8), [1, 2, 3, 4, 5, 6, 7, 8])
check("mirror reads: no number after the limit starts them again",
      [VirtualDisplay.nextMirrorRead(after: 8, limit: 8), VirtualDisplay.nextMirrorRead(after: 9, limit: 8)], [nil, nil])

check("retry: no result or an error before the last attempt tries again",
      VirtualDisplay.afterFailedPlacement(attempt: 3, attempts: 8, exists: true, real: true, recreated: false, creations: 0), .again)
check("retry: a failure on the last attempt makes the display again",
      VirtualDisplay.afterFailedPlacement(attempt: 8, attempts: 8, exists: true, real: true, recreated: false, creations: 0), .recreate)
check("retry: only once until a placement succeeds",
      VirtualDisplay.afterFailedPlacement(attempt: 8, attempts: 8, exists: true, real: true, recreated: true, creations: 0), .stop)
check("retry: no object and no real display stops, also before the last attempt",
      VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: false, real: false, recreated: false, creations: 0), .stop)
check("retry: a display that macOS did not make gets the same attempts",
      VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: false, real: true, recreated: true, creations: 0), .again)
check("retry: with no object there is nothing to make again after the last attempt",
      VirtualDisplay.afterFailedPlacement(attempt: 8, attempts: 8, exists: false, real: true, recreated: false, creations: 0), .stop)
check("retry: an object with no real display is tried again, so place can release it",
      VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: true, real: false, recreated: false, creations: 0), .again)
check("create: 8 automatic creations, also when a display event starts the attempts again",
      [VirtualDisplay.mayCreate(creations: 7, limit: 8), VirtualDisplay.mayCreate(creations: 8, limit: 8)], [true, false])
check("retry: no object and no creation left stops, also on attempt 1",
      VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: false, real: true, recreated: false, creations: 8), .stop)
check("retry: an object that cannot be made again is kept",
      VirtualDisplay.afterFailedPlacement(attempt: 8, attempts: 8, exists: true, real: true, recreated: false, creations: 8), .stop)
check("retry: an object with no creation left is still placed again",
      VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: true, real: true, recreated: false, creations: 8), .again)

/// The automatic creations when macOS refuses each one and sends a display
/// event each time, so every attempt is attempt 1. It ends at 100.
func creationsWithEvents() -> Int {
    var creations = 0
    while creations < 100, VirtualDisplay.mayCreate(creations: creations, limit: 8) {
        creations += 1
        guard VirtualDisplay.afterFailedPlacement(attempt: 1, attempts: 8, exists: false, real: true, recreated: false,
                                                  creations: creations) == .again else { break }
    }
    return creations
}
check("create: a refused display that sends events is not made without end", creationsWithEvents(), 8)
func header(wanted: Bool = true, exists: Bool, creations: Int, limit: Int = 8) -> String {
    VirtualDisplay.missingHeader(wanted: wanted, exists: exists, creations: creations, limit: limit)
}
check("header: no object and no creation left, the app does not wait for macOS",
      header(exists: false, creations: 8), "Virtual display: stopped after 8 tries")
check("header: the number is the limit", header(exists: false, creations: 5, limit: 5), "Virtual display: stopped after 5 tries")
check("header: a creation that is left, or an object, can still come back",
      [header(exists: false, creations: 7), header(exists: true, creations: 8)],
      ["Virtual display: waiting for macOS", "Virtual display: waiting for macOS"])
check("header: a display that is not wanted is off, also after the limit",
      [header(wanted: false, exists: false, creations: 0), header(wanted: false, exists: false, creations: 8)],
      ["Virtual display: off", "Virtual display: off"])
check("physical size of 1920x1080 is a 24-inch panel",
      VirtualDisplay.millimeters(width: 1920, height: 1080), CGSize(width: 530, height: 298))

// MARK: what a display event does

let comesOrGoes: [CGDisplayChangeSummaryFlags] = [.addFlag, .removeFlag, .enabledFlag, .disabledFlag]
let otherChanges: [CGDisplayChangeSummaryFlags] =
    [.movedFlag, .setMainFlag, .setModeFlag, .mirrorFlag, .unMirrorFlag, .desktopShapeChangedFlag]
check("event: a display that comes or goes cancels the pass, places the display and resets the attempts",
      comesOrGoes.map { DisplayEventActions.after($0) },
      comesOrGoes.map { _ in [.cancelRescue, .place, .resetRescue] })
check("event: the same with other flags",
      DisplayEventActions.after([.addFlag, .movedFlag, .desktopShapeChangedFlag]), [.cancelRescue, .place, .resetRescue])
check("event: every other change cancels the pass",
      otherChanges.map { DisplayEventActions.after($0).contains(.cancelRescue) }, otherChanges.map { _ in true })
check("event: only a display that comes or goes resets the attempts",
      otherChanges.map { DisplayEventActions.after($0).contains(.resetRescue) }, otherChanges.map { _ in false })
check("event: the end of a mirror places the display and keeps the attempts",
      DisplayEventActions.after([.unMirrorFlag, .movedFlag, .desktopShapeChangedFlag]), [.cancelRescue, .place])
check("event: the start of a mirror does not place the display",
      DisplayEventActions.after([.mirrorFlag, .movedFlag, .desktopShapeChangedFlag]), .cancelRescue)
check("event: the flags that a placement raises do not place the display again",
      DisplayEventActions.after([.movedFlag, .desktopShapeChangedFlag]), .cancelRescue)
check("event: an arrangement, a mode or a new main display does not place it",
      DisplayEventActions.after([.movedFlag, .setMainFlag, .setModeFlag, .desktopShapeChangedFlag]), .cancelRescue)
check("event: no flag does nothing", DisplayEventActions.after([]), [])

// MARK: the Moonlight command

let onTheRight = CGRect(x: 2560, y: 0, width: 1920, height: 1080)
check("the stream command",
      try? Moonlight.arguments(config, display: onTheRight),
      ["stream", "box.example", "Steam Big Picture", "--display-mode", "borderless",
       "--resolution", "1920x1080", "--absolute-mouse", "-qwindowgeometry", "+2660+100"])
check("no host is an error that names the key",
      failure { try Moonlight.arguments(defaults, display: onTheRight) }.contains("moonlight_host="), true)
check("a negative x has no Qt geometry",
      Moonlight.windowGeometry(on: CGRect(x: -1920, y: 0, width: 1920, height: 1080)), nil)
check("a negative y has no Qt geometry",
      Moonlight.windowGeometry(on: CGRect(x: 2560, y: -500, width: 1920, height: 1080)), nil)
check("without a geometry the command has no Qt option",
      (try? Moonlight.arguments(config, display: CGRect(x: -1920, y: 0, width: 1920, height: 1080)))?.last,
      "--absolute-mouse")

// MARK: a Moonlight window that is already open

let virtualBounds = CGRect(x: 2560, y: 0, width: 1920, height: 1080)
let virtualVisible = CGRect(x: 2560, y: 25, width: 1920, height: 1055)
let home = CGRect(x: 300, y: 200, width: 1280, height: 748)
check("a window of the virtual display's size covers the display",
      Moonlight.frame(onVirtual: virtualBounds, visible: virtualVisible,
                      window: CGRect(x: 320, y: 180, width: 1920, height: 1080), current: main), virtualBounds)
check("a borderless stream that covers a real display of another size covers the virtual one",
      Moonlight.frame(onVirtual: virtualBounds, visible: virtualVisible, window: main, current: main), virtualBounds)
check("any other window fills the area below the menu bar",
      Moonlight.frame(onVirtual: virtualBounds, visible: virtualVisible, window: home, current: main), virtualVisible)
check("a window on no display fills the area below the menu bar",
      Moonlight.frame(onVirtual: virtualBounds, visible: virtualVisible, window: home, current: nil), virtualVisible)

let mainVisible = CGRect(x: 0, y: 25, width: 2560, height: 1415)
let onVirtual = CGRect(x: 2600, y: 100, width: 1280, height: 748)
check("back: the frame from before the move",
      Moonlight.frame(onReal: [main, panelOnTheLeft], visible: mainVisible, remembered: home, window: virtualVisible),
      home)
check("back: no remembered frame is the middle of the real display, same size",
      Moonlight.frame(onReal: [main], visible: mainVisible, remembered: nil, window: onVirtual),
      CGRect(x: 640, y: 358.5, width: 1280, height: 748))
check("back: a remembered frame on a display that is gone is not used, and the window shrinks to fit",
      Moonlight.frame(onReal: [panelOnTheLeft], visible: CGRect(x: -1710, y: 653, width: 1710, height: 1082),
                      remembered: home, window: virtualBounds),
      CGRect(x: -1710, y: 654, width: 1710, height: 1080))
check("back: a remembered frame on the virtual display is not used",
      Moonlight.frame(onReal: [main], visible: mainVisible, remembered: virtualBounds,
                      window: CGRect(x: 2700, y: 100, width: 800, height: 600)),
      CGRect(x: 880, y: 432.5, width: 800, height: 600))
check("back: a remembered frame with its title bar above every display is not used",
      Moonlight.frame(onReal: [main], visible: mainVisible,
                      remembered: CGRect(x: 300, y: -800, width: 1280, height: 1800), window: onVirtual),
      CGRect(x: 640, y: 358.5, width: 1280, height: 748))
check("back: a window that is on a real display stays where it is",
      Moonlight.frame(onReal: [main], visible: mainVisible, remembered: CGRect(x: 10, y: 40, width: 800, height: 600),
                      window: home), home)

check("left: a full screen stream on the virtual display is there",
      Moonlight.leftVirtual(window: virtualBounds, virtual: virtualBounds), false)
check("left: a window that macOS moved to the built-in panel is not there",
      Moonlight.leftVirtual(window: CGRect(x: 0, y: 38, width: 1710, height: 1074), virtual: virtualBounds), true)
check("left: the virtual display moved beside the built-in panel and took the window with it",
      Moonlight.leftVirtual(window: CGRect(x: 1710, y: 0, width: 1920, height: 1080),
                            virtual: CGRect(x: 1710, y: 0, width: 1920, height: 1080)), false)
check("left: a lost window counts as not there",
      Moonlight.leftVirtual(window: nil, virtual: virtualBounds), true)

check("AppKit to global: the primary screen below its menu bar",
      Moonlight.global(cocoa: CGRect(x: 0, y: 0, width: 2560, height: 1415), primaryHeight: 1440), mainVisible)
check("AppKit to global: a screen on the right, top edges aligned",
      Moonlight.global(cocoa: CGRect(x: 2560, y: 360, width: 1920, height: 1055), primaryHeight: 1440), virtualVisible)

// MARK: windows of other apps on the virtual display

let moonlightPID: pid_t = 500, ownPID: pid_t = 600
func listedWindow(_ number: CGWindowID, pid: pid_t = 100, layer: Int = 0, alpha: Double = 1, _ bounds: CGRect) -> ListedWindow {
    ListedWindow(number: number, pid: pid, layer: layer, alpha: alpha, bounds: bounds)
}
let editor = listedWindow(1, CGRect(x: 2700, y: 100, width: 800, height: 600))
let windows = [
    editor,
    listedWindow(2, CGRect(x: 300, y: 200, width: 800, height: 600)),                    // on the main display
    listedWindow(3, layer: 25, CGRect(x: 2600, y: 0, width: 300, height: 400)),          // a menu
    listedWindow(4, alpha: 0, CGRect(x: 2600, y: 0, width: 300, height: 400)),           // invisible
    listedWindow(5, pid: moonlightPID, virtualBounds),                                   // the stream
    listedWindow(6, pid: ownPID, CGRect(x: 2600, y: 0, width: 300, height: 400)),        // MonitorBar
    listedWindow(7, CGRect(x: 2400, y: 100, width: 600, height: 400)),                   // middle at x 2700
    listedWindow(8, CGRect(x: 2200, y: 100, width: 600, height: 400)),                   // middle at x 2500
    listedWindow(9, CGRect(x: 2600, y: 100, width: 0, height: 0)),                       // no size
]
check("stranded: layer 0, visible, middle on the virtual display, not Moonlight or MonitorBar",
      WindowRescue.stranded(windows, virtual: virtualBounds, moonlight: [moonlightPID], own: ownPID).map(\.number), [1, 7])
check("stranded: a Moonlight window is never a candidate, also when it is not the stream",
      WindowRescue.stranded([listedWindow(1, pid: moonlightPID, CGRect(x: 2700, y: 100, width: 800, height: 600))],
                            virtual: virtualBounds, moonlight: [moonlightPID], own: ownPID), [])

check("apart: the virtual display beside the real ones",
      WindowRescue.isApart(virtual: virtualBounds, mirrored: false, real: [main, panelOnTheLeft]), true)
check("apart: not while it mirrors a real display, which has the same bounds",
      WindowRescue.isApart(virtual: main, mirrored: true, real: [main]), false)
check("apart: not while a real display mirrors it and is not active",
      WindowRescue.isApart(virtual: virtualBounds, mirrored: true, real: [main]), false)
check("apart: not while the bounds overlap during a display change",
      WindowRescue.isApart(virtual: CGRect(x: 0, y: 0, width: 1920, height: 1080), mirrored: false, real: [main]), false)

check("due: a window with attempts left", WindowRescue.due([editor], tried: [1: 2]).map(\.number), [1])
check("due: a window that used its attempts waits for a reset", WindowRescue.due([editor], tried: [1: 3]), [])
check("due: a new window", WindowRescue.due([editor], tried: [:]).map(\.number), [1])
check("pruned: the count of a window that left the virtual display or the screen stays",
      WindowRescue.pruned([1: 1, 2: 3], existing: [1, 2, 5]), [1: 1, 2: 3])
check("pruned: the count of a window that is gone goes", WindowRescue.pruned([1: 1, 42: 3], existing: [1, 2]), [1: 1])

/// Runs passes until no window has an attempt left or no window is lost, at
/// most 20. A window in `cancelling` cancels the pass that reaches it and comes
/// back. Any other window that a pass reaches leaves the virtual display. The
/// result is the windows that each pass reached, then the counts.
func rescuePasses(_ order: [CGWindowID], cancelling: Set<CGWindowID>,
                  tried start: [CGWindowID: Int]) -> (reached: [[CGWindowID]], tried: [CGWindowID: Int]) {
    var lost = order.map { listedWindow($0, editor.bounds) }
    var tried = start
    var passes: [[CGWindowID]] = []
    while passes.count < 20 {
        let due = WindowRescue.due(lost, tried: tried)
        if due.isEmpty { break }
        tried = WindowRescue.counted(tried, due: due)
        let last = due.firstIndex { cancelling.contains($0.number) } ?? due.count - 1
        let reached = due[...last].map(\.number)
        tried = WindowRescue.givenBack(tried, notReached: due[(last + 1)...].map(\.number))
        lost.removeAll { reached.contains($0.number) && !cancelling.contains($0.number) }
        passes.append(reached)
    }
    return (passes, tried)
}
let automatic = rescuePasses([1, 2, 3], cancelling: [1], tried: [:])
check("attempts: a window that cancels each pass and comes back does not use up the attempts of the others",
      automatic.reached, [[1], [1], [1], [2, 3]])
check("attempts: that window uses its own 3 attempts and no more", automatic.tried, [1: 3, 2: 1, 3: 1])
check("attempts: no automatic pass after every window used its attempts",
      rescuePasses([1, 2, 3], cancelling: [1], tried: [1: 3, 2: 3, 3: 3]).reached, [])
// The menu item clears the counts. Its pass is the first one here, and the
// timer starts the others.
var usedUp: [CGWindowID: Int] = [1: 3, 2: 3, 3: 3]
usedUp.removeAll()
check("attempts: the menu item reaches the other windows after the first window used its attempts",
      rescuePasses([1, 2, 3], cancelling: [1], tried: usedUp).reached, [[1], [1], [1], [2, 3]])
let menuItem = rescuePasses([2, 1, 3], cancelling: [1], tried: [:])
check("attempts: after the menu item, the passes reach the windows before and after the one that cancels",
      menuItem.reached, [[2, 1], [1], [1], [3]])
check("attempts: after the menu item, the window that cancels stops after 3 attempts", menuItem.tried, [1: 3, 2: 1, 3: 1])
check("attempts: two windows that cancel stop after 3 attempts each, then the next window is reached",
      rescuePasses([1, 2, 3], cancelling: [1, 2], tried: [:]).reached, [[1], [1], [1], [2], [2], [2], [3]])
check("attempts: a pass counts each window at its start",
      WindowRescue.counted([1: 2], due: [editor, listedWindow(2, editor.bounds)]), [1: 3, 2: 1])
check("attempts: only a window that the pass did not reach gets its attempt back",
      WindowRescue.givenBack([1: 3, 2: 3, 3: 1], notReached: [2, 3]), [1: 3, 2: 2])
check("attempts: a reset during the pass wins, with no count below 0",
      WindowRescue.givenBack([:], notReached: [1, 2]), [:])

check("target: the main display", WindowRescue.target(main: 1, active: [builtin, monitor, virtual]), 1)
check("target: the anchor when the menu bar is on the virtual display",
      WindowRescue.target(main: 3, active: [builtin, monitor, virtual]), 2)
check("target: the anchor when the main display is not active",
      WindowRescue.target(main: 2, active: [builtin, virtual]), 1)
check("target: none with no real display", WindowRescue.target(main: 3, active: [virtual]), nil)

check("frame: the top left corner stays the top left corner, same size",
      WindowRescue.frame(window: CGRect(x: 2560, y: 0, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      CGRect(x: 0, y: 25, width: 800, height: 600))
check("frame: the bottom right corner stays the bottom right corner",
      WindowRescue.frame(window: CGRect(x: 3680, y: 480, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      CGRect(x: 1760, y: 840, width: 800, height: 600))
check("frame: the middle stays the middle",
      WindowRescue.frame(window: CGRect(x: 3120, y: 240, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      CGRect(x: 880, y: 433, width: 800, height: 600))
check("frame: a window of the virtual display's size shrinks to the usable area",
      WindowRescue.frame(window: virtualBounds, virtual: virtualBounds,
                         visible: CGRect(x: -1710, y: 653, width: 1710, height: 1082)),
      CGRect(x: -1710, y: 654, width: 1710, height: 1080))
check("frame: a window past the edge of the virtual display stays inside the usable area",
      WindowRescue.frame(window: CGRect(x: 4000, y: -100, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      CGRect(x: 1760, y: 25, width: 800, height: 600))

check("goal: a window on the virtual display gets its place on the target display",
      WindowRescue.goal(window: CGRect(x: 2560, y: 0, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      CGRect(x: 0, y: 25, width: 800, height: 600))
check("goal: a window that is back on a real display is not moved",
      WindowRescue.goal(window: CGRect(x: 300, y: 200, width: 800, height: 600), virtual: virtualBounds, visible: mainVisible),
      nil)
check("goal: a full screen window that is back on a real display is not moved",
      WindowRescue.goal(window: main, virtual: virtualBounds, visible: mainVisible), nil)
check("goal: the middle decides for a window across the edge of the virtual display",
      [WindowRescue.goal(window: CGRect(x: 2200, y: 100, width: 600, height: 400), virtual: virtualBounds, visible: mainVisible) == nil,
       WindowRescue.goal(window: CGRect(x: 2400, y: 100, width: 600, height: 400), virtual: virtualBounds, visible: mainVisible) == nil],
      [true, false])

let backOnMain = CGRect(x: 300, y: 200, width: 800, height: 600)
check("still lost: not a window that is back on a real display",
      WindowRescue.isStillLost(1, in: [listedWindow(1, backOnMain)], virtual: virtualBounds), false)
check("still lost: not a window that is not in the list any more",
      [WindowRescue.isStillLost(1, in: [listedWindow(2, backOnMain)], virtual: virtualBounds),
       WindowRescue.isStillLost(1, in: [], virtual: virtualBounds)], [false, false])
check("still lost: the number finds the window, not a frame on the virtual display",
      WindowRescue.isStillLost(1, in: [listedWindow(1, backOnMain), listedWindow(2, editor.bounds)], virtual: virtualBounds), false)
check("still lost: a window on the virtual display, also with another frame there",
      [editor.bounds, CGRect(x: 3200, y: 300, width: 400, height: 300)].map {
          WindowRescue.isStillLost(1, in: [listedWindow(2, backOnMain), listedWindow(1, $0)], virtual: virtualBounds)
      }, [true, true])
check("still lost: the middle decides for a window across the edge of the virtual display",
      [2200, 2400].map { (x: CGFloat) in
          WindowRescue.isStillLost(1, in: [listedWindow(1, CGRect(x: x, y: 100, width: 600, height: 400))], virtual: virtualBounds)
      }, [false, true])
check("still lost: a list that cannot be read keeps the error",
      WindowRescue.isStillLost(1, in: nil, virtual: virtualBounds), true)

check("matches: the same frame",WindowRescue.matches(editor.bounds, editor.bounds), true)
check("matches: a fraction of a point apart",
      WindowRescue.matches(CGRect(x: 2700.5, y: 99.5, width: 800, height: 600.5), editor.bounds), true)
check("matches: another window of the same size",
      WindowRescue.matches(CGRect(x: 2720, y: 100, width: 800, height: 600), editor.bounds), false)

// Plain values, as an Accessibility read gives them; no window is read.
var axOrigin = CGPoint(x: 2700, y: 100), axSize = CGSize(width: 800, height: 600)
let axPosition = AXValueCreate(.cgPoint, &axOrigin), axExtent = AXValueCreate(.cgSize, &axSize)
check("AX frame: a position and a size", try? AppWindow.frame(position: axPosition, size: axExtent), editor.bounds)
check("AX frame: a failed position read is an error, not the origin 0, 0",
      failure { try AppWindow.frame(position: nil, size: axExtent) }, "cannot read the window frame")
check("AX frame: a failed size read is an error, not a window of 0x0",
      failure { try AppWindow.frame(position: axPosition, size: nil) }, "cannot read the window frame")
check("AX frame: a value of the other type is an error",
      failure { try AppWindow.frame(position: axExtent, size: axPosition) }, "cannot read the window frame")
check("size: a window frame has a size", AppWindow.hasSize(editor.bounds), true)
check("size: no width or no height is never asked for",
      [AppWindow.hasSize(CGRect(x: 0, y: 25, width: 0, height: 600)), AppWindow.hasSize(CGRect(x: 0, y: 25, width: 800, height: 0))],
      [false, false])
check("size: the rescue frame of a window with no size has none",
      AppWindow.hasSize(WindowRescue.frame(window: CGRect(x: 0, y: 0, width: 0, height: 0), virtual: virtualBounds,
                                           visible: mainVisible)), false)

// MARK: a frame at rest

let frameA = CGRect(x: 2700, y: 100, width: 800, height: 600)
let frameB = CGRect(x: 0, y: 25, width: 800, height: 600)
let frameC = CGRect(x: 100, y: 125, width: 1024, height: 768)
var fakeClock: TimeInterval = 0
var fakeReads = 0

/// Settles fake reads in order; nil is a read that fails, and so is a read
/// past the end of the list. Each read takes `readTime` and each pause 0.15 s
/// on a fake clock, so nothing sleeps and no window is read.
func settle(_ reads: [CGRect?], tries: Int = 21, readTime: TimeInterval = 0,
            cancelled: () -> Bool = { false }) throws -> CGRect {
    fakeClock = 0
    fakeReads = 0
    return try AppWindow.settled(tries: tries, cancelled: cancelled, now: { fakeClock }, pause: { fakeClock += 0.15 }) {
        let index = fakeReads
        fakeReads += 1
        fakeClock += readTime
        guard index < reads.count, let frame = reads[index] else {
            throw DisplayToggleError(description: "cannot read the window frame")
        }
        return frame
    }
}

check("settle: failed reads are read again until two reads agree", try? settle([nil, nil, frameA, frameA]), frameA)
check("settle: a failed read between two equal reads", try? settle([frameA, nil, frameA]), frameA)
check("settle: a failed read keeps the last valid read", try? settle([frameA, nil, frameB, frameB]), frameB)
check("settle: the window moves, then rests", try? settle([frameA, frameB, frameB]), frameB)
check("settle: no two equal reads gives the last valid read", try? settle([frameA, frameB, frameC], tries: 3), frameC)
check("settle: the last valid read, also when the last reads fail",
      try? settle([frameA, frameB, nil, nil], tries: 4), frameB)
check("settle: no valid read is an error, not a frame of zeros", failure { try settle([]) }, "cannot read the window frame")
check("settle: the reads stop after the tries", fakeReads, 21)
check("settle: reads that wait for the AX timeout stop after about 3 s",
      failure { try settle([], readTime: 2) }, "cannot read the window frame")
check("settle: two timed out reads, not 21", fakeReads, 2)
check("settle: a cancel stops the wait", failure { try settle([], cancelled: { fakeReads >= 2 }) }, "the move was cancelled")
check("settle: no read after the cancel", fakeReads, 2)
check("settle: two equal reads end the wait before a cancel is read",
      try? settle([frameA, frameA], cancelled: { fakeReads >= 2 }), frameA)

// MARK: the wait for the exit from full screen

/// Waits with fake checks; each check takes `checkTime` and each pause 0.1 s
/// on the fake clock. `doneAt` is the number of the check that is true.
func waitFor(doneAt: Int?, checkTime: TimeInterval = 0, cancelled: () -> Bool = { false }) throws -> Bool {
    fakeClock = 0
    fakeReads = 0
    return try AppWindow.wait(cancelled: cancelled, now: { fakeClock }, pause: { fakeClock += 0.1 }) {
        fakeReads += 1
        fakeClock += checkTime
        return fakeReads == doneAt
    }
}

check("wait: ends at the check that is true", try? waitFor(doneAt: 10), true)
check("wait: no check after it", fakeReads, 10)
check("wait: a window that answers gets all the checks", try? waitFor(doneAt: 50), true)
check("wait: a window that stays in full screen", try? waitFor(doneAt: nil), false)
check("wait: the checks stop after the tries", fakeReads, 50)
check("wait: checks that wait for the 1 s timeout twice stop after about 15 s", try? waitFor(doneAt: nil, checkTime: 2), false)
check("wait: 8 timed out checks, not 50", fakeReads, 8)
check("wait: checks that wait for the default timeout twice stop after the second", try? waitFor(doneAt: nil, checkTime: 12), false)
check("wait: 2 checks with the default timeout", fakeReads, 2)
check("wait: a late answer still counts", try? waitFor(doneAt: 2, checkTime: 12), true)
check("wait: a cancel stops it", failure { try waitFor(doneAt: nil, cancelled: { fakeReads >= 2 }) }, "the move was cancelled")
check("wait: no check after the cancel", fakeReads, 2)

let entry: [String: Any] = [
    kCGWindowNumber as String: NSNumber(value: 77),
    kCGWindowOwnerPID as String: NSNumber(value: 123),
    kCGWindowLayer as String: NSNumber(value: 0),
    kCGWindowAlpha as String: NSNumber(value: 1.0),
    kCGWindowBounds as String: CGRect(x: 2700, y: 100, width: 800, height: 600).dictionaryRepresentation,
]
check("listed: an entry of the window list",
      WindowRescue.listed([entry]), [listedWindow(77, pid: 123, CGRect(x: 2700, y: 100, width: 800, height: 600))])
check("listed: an entry with no bounds is dropped",
      WindowRescue.listed([entry.filter { $0.key != kCGWindowBounds as String }]), [])
check("listed: an entry with bounds that are not a rectangle is dropped",
      WindowRescue.listed([entry.merging([kCGWindowBounds as String: "2700,100"]) { $1 }]), [])
check("listed: no layer is layer 0, no alpha is opaque",
      WindowRescue.listed([entry.filter { $0.key != kCGWindowLayer as String && $0.key != kCGWindowAlpha as String }]),
      [listedWindow(77, pid: 123, CGRect(x: 2700, y: 100, width: 800, height: 600))])

// MARK: cancel a rescue pass

let pass = CancelFlag()
check("cancel: a new pass is not cancelled", pass.isCancelled, false)
// The main thread cancels, and the rescue queue reads the flag.
let cancelling = DispatchGroup()
DispatchQueue.global().async(group: cancelling) { pass.cancel() }
cancelling.wait()
check("cancel: the queue sees a cancel from another thread",
      DispatchQueue(label: "rescue").sync { pass.isCancelled }, true)
check("cancel: the flag of the next pass is not cancelled", CancelFlag().isCancelled, false)

// MARK: the id of a display object

// Plain objects with and without the property; no display is made.
final class ObjectWithID: NSObject { @objc let displayID: UInt32 = 42 }
final class ObjectWithAnotherID: NSObject { @objc let displayID = "42" }
check("id: the displayID of the object", VirtualDisplay.id(of: ObjectWithID()), 42)
check("id: none when displayID is not a number", VirtualDisplay.id(of: ObjectWithAnotherID()), nil)
check("id: a new object with an id is accepted",
      failure { try VirtualDisplay.requireID(of: ObjectWithID()) }, "no error")
check("id: a new object with no id is an error",
      failure { try VirtualDisplay.requireID(of: NSObject()) },
      "virtual displays are not available on this macOS version (NSObject has no displayID)")

// MARK: the private classes

// Builds the request only; no CGVirtualDisplay is made, so no display appears.
if VirtualDisplay.isAvailable {
    do {
        let (descriptor, settings) = try VirtualDisplay.request(defaults)
        check("descriptor: width", (descriptor.value(forKey: "maxPixelsWide") as? NSNumber)?.intValue, 1920)
        check("descriptor: height", (descriptor.value(forKey: "maxPixelsHigh") as? NSNumber)?.intValue, 1080)
        check("descriptor: vendor", (descriptor.value(forKey: "vendorID") as? NSNumber)?.uint32Value, VirtualDisplay.vendorID)
        check("descriptor: product", (descriptor.value(forKey: "productID") as? NSNumber)?.uint32Value, VirtualDisplay.productID)
        let modes = settings.value(forKey: "modes") as? [NSObject] ?? []
        check("display: the class has displayID",
              NSClassFromString("CGVirtualDisplay")?.instancesRespond(to: NSSelectorFromString("displayID")), true)
        check("settings: one mode", modes.count, 1)
        check("mode: width", (modes.first?.value(forKey: "width") as? NSNumber)?.intValue, 1920)
        check("mode: height", (modes.first?.value(forKey: "height") as? NSNumber)?.intValue, 1080)
        check("mode: refresh rate", (modes.first?.value(forKey: "refreshRate") as? NSNumber)?.doubleValue, 60)
    } catch {
        failures += 1
        print("FAIL the private classes changed: \(error)")
    }
} else {
    print("skip the private classes: this macOS has no CGVirtualDisplay")
}

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
