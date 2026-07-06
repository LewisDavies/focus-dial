import AppKit

@MainActor
final class MenuBuilder: NSObject, NSMenuDelegate {
    private weak var controller: AppController?

    init(controller: AppController) {
        self.controller = controller
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        rebuild(menu)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let c = controller else { return }
        let s = c.settings

        add(menu, "Show / Hide Timer", #selector(toggleVisibility))
        menu.addItem(.separator())

        add(menu, "Always on Top", #selector(toggleAlwaysOnTop), on: s.alwaysOnTop)
        add(menu, "Float over Fullscreen Apps", #selector(toggleFloat), on: s.floatOverFullscreen)
        menu.addItem(.separator())

        add(menu, "Beep When Done", #selector(toggleBeep), on: s.beepEnabled)
        let countItem = NSMenuItem(title: "Beep Count", action: nil, keyEquivalent: "")
        let countMenu = NSMenu()
        for n in [1, 3, 5, 7, 10] {
            let it = NSMenuItem(title: "\(n)", action: #selector(setBeepCount(_:)), keyEquivalent: "")
            it.target = self
            it.tag = n
            it.state = (s.beepCount == n) ? .on : .off
            countMenu.addItem(it)
        }
        countItem.submenu = countMenu
        menu.addItem(countItem)

        let soundItem = NSMenuItem(title: "Sound", action: nil, keyEquivalent: "")
        let soundMenu = NSMenu()
        for name in SystemSoundPlayer.available {
            let it = NSMenuItem(title: name, action: #selector(setSound(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = name
            it.state = (s.alertSound == name) ? .on : .off
            soundMenu.addItem(it)
        }
        soundItem.submenu = soundMenu
        menu.addItem(soundItem)
        menu.addItem(.separator())

        let sizeItem = NSMenuItem(title: "Window Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (label, side) in [("Small", 140.0), ("Medium", 180.0), ("Large", 260.0)] {
            let it = NSMenuItem(title: label, action: #selector(resize(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = side
            sizeMenu.addItem(it)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        menu.addItem(.separator())

        add(menu, "Launch at Login", #selector(toggleLogin), on: s.launchAtLogin)
        add(menu, "Reset Timer", #selector(resetTimer))
        menu.addItem(.separator())
        add(menu, "Quit Focus Dial", #selector(quit), key: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector,
                     on: Bool? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let on { item.state = on ? .on : .off }
        menu.addItem(item)
        return item
    }

    @objc private func toggleVisibility() { controller?.toggleVisibility() }
    @objc private func toggleAlwaysOnTop() { controller?.toggleAlwaysOnTop() }
    @objc private func toggleFloat() { controller?.toggleFloatOverFullscreen() }
    @objc private func toggleBeep() { controller?.toggleBeep() }
    @objc private func setBeepCount(_ sender: NSMenuItem) { controller?.setBeepCount(sender.tag) }
    @objc private func setSound(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String { controller?.setAlertSound(name) }
    }
    @objc private func resize(_ sender: NSMenuItem) {
        if let side = sender.representedObject as? Double { controller?.resizePanel(to: side) }
    }
    @objc private func toggleLogin() { controller?.toggleLaunchAtLogin() }
    @objc private func resetTimer() { controller?.resetTimer() }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
}
