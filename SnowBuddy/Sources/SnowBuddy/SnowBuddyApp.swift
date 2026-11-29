import AppKit
import ServiceManagement

@main
struct SnowBuddyMain {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--export-iconset"), i + 1 < args.count {
            IconExporter.exportIconset(to: URL(fileURLWithPath: args[i + 1]))
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)   // menu bar only (LSUIElement)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let world = SnowWorld()
    private let wardrobe = WardrobeController()
    private var snowman: SnowmanController!

    private var snowItem: NSMenuItem!
    private var snowmanItem: NSMenuItem!
    private var plowItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var intensityItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        world.start()
        let wardrobe = self.wardrobe
        snowman = SnowmanController(world: world, onDoubleClick: { wardrobe.show() })
        world.snowman = snowman
        snowman.start()
    }

    // MARK: Menu

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "SnowBuddy")
            button.image?.isTemplate = true
            button.toolTip = "SnowBuddy"
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(item("Wardrobe…", #selector(openWardrobe), key: ","))
        menu.addItem(item("Call the Snowman", #selector(callSnowman)))
        menu.addItem(.separator())

        snowItem = item("Let It Snow", #selector(toggleSnow))
        menu.addItem(snowItem)
        let intensityMenu = NSMenu()
        for level in SnowIntensity.allCases {
            let i = item(level.title, #selector(setIntensity(_:)))
            i.tag = level.rawValue
            intensityMenu.addItem(i)
            intensityItems.append(i)
        }
        let intensity = NSMenuItem(title: "Snowfall", action: nil, keyEquivalent: "")
        intensity.submenu = intensityMenu
        menu.addItem(intensity)
        snowmanItem = item("Show Snowman", #selector(toggleSnowman))
        menu.addItem(snowmanItem)
        plowItem = item("Show Snow Plow", #selector(togglePlow))
        menu.addItem(plowItem)
        menu.addItem(item("Shake Off All Snow", #selector(shakeOff)))
        menu.addItem(.separator())
        loginItem = item("Open at Login", #selector(toggleLogin))
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(item("Quit SnowBuddy", #selector(quit), key: "q"))
        statusItem.menu = menu
        updateMenuState()
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateMenuState() }

    private func updateMenuState() {
        snowItem.state = Prefs.snowing ? .on : .off
        snowmanItem.state = Prefs.showSnowman ? .on : .off
        plowItem.state = Prefs.showPlow ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for i in intensityItems { i.state = i.tag == Prefs.intensity.rawValue ? .on : .off }
    }

    @objc private func openWardrobe() { wardrobe.show() }

    @objc private func callSnowman() {
        if !Prefs.showSnowman {
            Prefs.showSnowman = true
            snowman.setVisible(true)
        }
        snowman.dropIn()
    }

    @objc private func toggleSnow() {
        Prefs.snowing.toggle()
        world.applyPrefs()
        updateMenuState()
    }

    @objc private func setIntensity(_ sender: NSMenuItem) {
        Prefs.intensity = SnowIntensity(rawValue: sender.tag) ?? .medium
        if !Prefs.snowing { Prefs.snowing = true }
        world.applyPrefs()
        updateMenuState()
    }

    @objc private func toggleSnowman() {
        Prefs.showSnowman.toggle()
        snowman.setVisible(Prefs.showSnowman)
        updateMenuState()
    }

    @objc private func togglePlow() {
        Prefs.showPlow.toggle()
        world.applyPrefs()
        updateMenuState()
    }

    @objc private func shakeOff() { world.shakeOffEverything() }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change the login item"
            alert.informativeText = error.localizedDescription
            NSApp.activate()
            alert.runModal()
        }
        updateMenuState()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
