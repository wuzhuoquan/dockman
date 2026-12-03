import AppKit
import Combine
import SwiftUI

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
    }
}

final class GlassPanelView: NSVisualEffectView {
    static let radius: CGFloat = 18

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        isEmphasized = true
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        maskImage = Self.roundedMask
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = Self.radius
    }

    private static let roundedMask: NSImage = {
        let radius = GlassPanelView.radius
        let side = radius * 2 + 2
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()
}

final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: DockMetrics.width, height: 320),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .utilityWindow
        appearance = NSAppearance(named: .darkAqua)
    }
}

final class StatusController: NSObject {
    let model = PingMonitor()
    let loginItems = LoginItemController()
    let wifi = WiFiMonitor()
    let publicIP = PublicIPMonitor()
    let load = SystemLoadMonitor()
    let chrome = PanelChrome()
    let reminders = ReminderCenter()
    private var statusItem: NSStatusItem?
    private var pageObserver: AnyCancellable?
    private var panel: HUDPanel?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var iconState: IconState?
    private var laidOutCount = -1
    private var laidOutPage: DockPage?

    private enum IconState: Equatable {
        case idle
        case ok
        case bad
    }

    func start(demo: Bool) {
        installMenu()
        let panel = HUDPanel()
        let hosting = FirstMouseHostingView(rootView: PanelView(
            model: model,
            loginItems: loginItems,
            wifi: wifi,
            publicIP: publicIP,
            load: load,
            chrome: chrome,
            reminders: reminders,
            onClose: { [weak self] in self?.closePanel() }
        ))
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.sizingOptions = .standardBounds
        hosting.autoresizingMask = [.width, .height]
        let glass = GlassPanelView(frame: panel.contentLayoutRect)
        hosting.frame = glass.bounds
        glass.addSubview(hosting)
        panel.contentView = glass
        self.panel = panel

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        if let button = statusItem.button {
            button.image = icon(for: .idle)
            button.imageScaling = .scaleProportionallyDown
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Dockman")
        }

        model.onStatus = { [weak self] in
            self?.refreshChrome()
        }
        model.startMaintaining()
        wifi.start()
        publicIP.start()
        load.start()
        reminders.start()
        pageObserver = chrome.$page.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshChrome() }
        }
        if demo {
            model.installDemo()
            DispatchQueue.main.async { [weak self] in
                self?.openPanel()
            }
        } else {
            model.load()
            loginItems.refresh()
        }
        refreshChrome()
    }

    func openPanelIfInteractive() {
        guard !launchedAtLogin() else { return }
        DispatchQueue.main.async { [weak self] in
            self?.openPanel()
        }
    }

    func shutdown() {
        closePanel()
        wifi.stop()
        publicIP.stop()
        load.stop()
        reminders.stop()
        model.shutdown()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    @objc private func togglePanel(_ sender: Any?) {
        guard let panel else { return }
        if panel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    func openPanel() {
        guard let panel, let button = statusItem?.button else { return }
        position(relativeTo: button, animated: false)
        activateApp()
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        loginItems.refresh()
        model.panelOpenCount += 1
        installMonitors()
    }

    func closePanel() {
        removeMonitors()
        panel?.orderOut(nil)
    }

    private func position(relativeTo button: NSStatusBarButton, animated: Bool) {
        let width = DockMetrics.width
        let height = DockMetrics.height(for: model.targets.count, page: chrome.page)
        let buttonRect: NSRect
        if let window = button.window {
            buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        } else {
            let fallback = NSScreen.main?.frame ?? .zero
            buttonRect = NSRect(x: fallback.midX, y: fallback.maxY - 24, width: 22, height: 22)
        }
        let visible = button.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var x = buttonRect.midX - width / 2
        if visible.width > 0 {
            x = min(max(x, visible.minX + 8), visible.maxX - width - 8)
        }
        var y = buttonRect.minY - height - 4
        if visible.height > 0 {
            y = max(y, visible.minY + 8)
        }
        laidOutCount = model.targets.count
        laidOutPage = chrome.page
        let frame = NSRect(x: x, y: y, width: width, height: height)
        panel?.setFrame(frame, display: true, animate: animated)
        panel?.contentView?.frame = NSRect(origin: .zero, size: frame.size)
        panel?.contentView?.needsLayout = true
        panel?.contentView?.layoutSubtreeIfNeeded()
        panel?.invalidateShadow()
    }

    private func refreshChrome() {
        let next: IconState
        switch model.aggregate() {
        case .bad:
            next = .bad
        case .ok:
            next = .ok
        case .empty, .pending:
            next = .idle
        }
        if next != iconState {
            iconState = next
            statusItem?.button?.image = icon(for: next)
        }
        let summary = model.aggregate().title
        statusItem?.button?.toolTip = "Dockman · \(summary)"
        let count = model.targets.count
        if panel?.isVisible == true, (count != laidOutCount || chrome.page != laidOutPage), let button = statusItem?.button {
            position(relativeTo: button, animated: false)
        }
    }

    private func installMonitors() {
        removeMonitors()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, event.keyCode == 53, event.window === self.panel {
                self.closePanel()
                return nil
            }
            if event.type == .leftMouseDown || event.type == .rightMouseDown {
                if self.clickIsOnStatusItem() { return event }
                if event.window !== (self.panel as NSWindow?) {
                    self.closePanel()
                }
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            if self.clickIsOnStatusItem() { return }
            self.closePanel()
        }
    }

    private func removeMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    private func clickIsOnStatusItem() -> Bool {
        guard let button = statusItem?.button, let window = button.window else { return false }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        return rect.contains(NSEvent.mouseLocation)
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func installMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出 Dockman", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        NSApp.mainMenu = menu
    }

    private func icon(for state: IconState) -> NSImage {
        let color: NSColor?
        switch state {
        case .idle:
            color = nil
        case .ok:
            color = NSColor(calibratedRed: 0.30, green: 0.90, blue: 0.52, alpha: 1)
        case .bad:
            color = NSColor(calibratedRed: 1, green: 0.34, blue: 0.31, alpha: 1)
        }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let path = NSBezierPath()
            path.move(to: CGPoint(x: 1, y: 9))
            path.line(to: CGPoint(x: 4.4, y: 9))
            path.line(to: CGPoint(x: 6.2, y: 11.4))
            path.line(to: CGPoint(x: 8.1, y: 3.1))
            path.line(to: CGPoint(x: 10.1, y: 15.2))
            path.line(to: CGPoint(x: 12, y: 9))
            path.line(to: CGPoint(x: 17, y: 9))
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            if let color {
                NSColor(calibratedWhite: 0, alpha: 0.4).setStroke()
                path.lineWidth = 3.3
                path.stroke()
                color.setStroke()
                path.lineWidth = 1.7
                path.stroke()
            } else {
                NSColor.black.setStroke()
                path.lineWidth = 1.7
                path.stroke()
            }
            return true
        }
        image.isTemplate = color == nil
        return image
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = StatusController()
    var demo = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.start(demo: demo)
        if !demo {
            controller.openPanelIfInteractive()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }

}

private func launchedAtLogin() -> Bool {
    guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
    let openApplication = AEEventID(0x6F617070)
    let propertyData = AEKeyword(0x70726474)
    let loginLaunch = OSType(0x6C676974)
    guard event.eventID == openApplication else { return false }
    return event.paramDescriptor(forKeyword: propertyData)?.enumCodeValue == loginLaunch
}

private let appDelegate = AppDelegate()

@main
struct DockmanMain {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            if let error = PingLineParser.selfTest() ?? PublicIPMonitor.selfTest() ?? SystemLoadMonitor.selfTest() ?? ReminderCenter.selfTest() ?? PingLineParser.probeLocalhost() {
                fputs(error + "\n", stderr)
                exit(1)
            }
            print("self-test ok")
            return
        }
        let app = NSApplication.shared
        appDelegate.demo = CommandLine.arguments.contains("--demo")
        app.delegate = appDelegate
        app.run()
    }
}
