import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = PowerModel.shared
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var window: NSWindow?
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()

        let popoverContent = NSHostingController(rootView: DashboardView(model: model, style: .compact, openWindow: { [weak self] in
            self?.popover.performClose(nil)
            self?.showMainWindow()
        }))
        popoverContent.sizingOptions = [.preferredContentSize]
        popover.contentViewController = popoverContent
        popover.behavior = .transient

        model.$showInMenuBar
            .sink { [weak self] visible in self?.setStatusItemVisible(visible) }
            .store(in: &subscriptions)
        model.$state
            .sink { [weak self] state in self?.updateStatusItem(with: state) }
            .store(in: &subscriptions)

        showMainWindow()
    }

    // Fenster schließen beendet die App nicht – Klick aufs Dock-Symbol öffnet es wieder.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if window?.isVisible != true { showMainWindow() }
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Hauptfenster

    @objc func showMainWindow() {
        if window == nil {
            let host = NSHostingController(rootView: DashboardView(model: model, style: .full))
            let w = NSWindow(contentViewController: host)
            w.title = "WattMeter"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            if !w.setFrameUsingName("WattMeterHauptfenster") { w.center() }
            w.setFrameAutosaveName("WattMeterHauptfenster")
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    // MARK: Menüleiste

    private func setStatusItemVisible(_ visible: Bool) {
        if visible, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "WattMeterStatus"
            item.button?.target = self
            item.button?.action = #selector(togglePopover(_:))
            statusItem = item
            updateStatusItem(with: model.state)
        } else if !visible, let item = statusItem {
            popover.performClose(nil)
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateStatusItem(with s: PowerState) {
        guard let button = statusItem?.button else { return }
        // Immer der aktuelle Gesamtverbrauch des MacBooks – egal ob mit oder ohne Netzteil
        button.attributedTitle = NSAttributedString(string: model.hasBattery ? num(s.systemW, 1) + " W" : "– W", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        ])
        button.toolTip = L("WattMeter – current MacBook consumption")
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate()
        }
    }

    // MARK: Menü

    @objc private func showAbout() {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(
                string: L("Shows how many watts your MacBook is charging with and how much it is using right now."),
                attributes: [.font: NSFont.systemFont(ofSize: 11),
                             .foregroundColor: NSColor.secondaryLabelColor,
                             .paragraphStyle: centered])
        ])
        NSApp.activate()
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("About WattMeter"), action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Hide WattMeter"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: L("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: L("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Quit WattMeter"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        main.addItem(appItem)

        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: L("Show WattMeter Window"), action: #selector(showMainWindow), keyEquivalent: "0").target = self
        let windowItem = NSMenuItem()
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu

        return main
    }
}

@main
struct WattMeterMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
