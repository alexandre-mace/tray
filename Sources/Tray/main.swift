// Tray : les outils de la barre des menus (Vitals, Backpack, Mirror, Casque) sous une seule
// icône. Chaque outil vit dans son dépôt et y garde son app autonome ; Tray les assemble.
// L'icône reste celle de Vitals, un affichage permanent, avec le sac à dos à côté quand le mode
// sac à dos est actif.
import AppKit
import BackpackKit
import CasqueKit
import MirrorKit
import ServiceManagement
import VitalsKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let vitals = VitalsTool()
    private let backpack = BackpackTool()
    private let mirror = MirrorTool()
    private let casque = CasqueTool()

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.toolTip = "Tray"
        mirror.anchor = statusItem.button
        for tool in [vitals.start, backpack.start, casque.start] { tool() }
        vitals.onChange = { [weak self] in self?.refreshIcon() }
        backpack.onChange = { [weak self] in self?.refreshIcon() }
        refreshIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        backpack.stop()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        section("Vitals", vitals.menuItems())
        section("Backpack", backpack.menuItems())
        section("Mirror", [mirror.openItem()] + mirror.settingsItems())
        section("Casque", casque.menuItems())

        menu.addItem(.separator())
        let login = item("Ouvrir à la connexion", #selector(toggleLoginItem))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        login.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(login)
        menu.addItem(item("Quitter Tray", #selector(quitClicked)))
    }

    private func section(_ title: String, _ items: [NSMenuItem]) {
        if menu.numberOfItems > 0 { menu.addItem(.separator()) }
        menu.addItem(.sectionHeader(title: title))
        items.forEach(menu.addItem)
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func quitClicked() { NSApp.terminate(nil) }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Impossible de changer l'ouverture à la connexion"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    /// Les trois lignes de Vitals, et le sac plein à leur droite en mode sac à dos. Les deux sont
    /// des images modèles, pour que macOS les teinte ensemble selon la barre.
    private func refreshIcon() {
        let stats = vitals.image
        guard backpack.active else {
            statusItem.button?.image = stats
            return
        }
        let badge = MenuBarIcon.indicator()
        let gap: CGFloat = 4
        let size = NSSize(width: stats.size.width + gap + badge.size.width, height: stats.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            stats.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            badge.draw(at: NSPoint(x: stats.size.width + gap, y: (size.height - badge.size.height) / 2),
                       from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = (stats.accessibilityDescription ?? "") + ", mode sac à dos"
        statusItem.button?.image = image
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
