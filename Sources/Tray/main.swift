// Tray : les outils de la barre des menus (Vitals, Backpack, Mirror, Casque, Posture, Palette, Frappe) sous une
// seule icône. Chaque outil vit dans son dépôt et y garde son app autonome ; Tray les assemble.
// L'icône reste celle de Vitals, un affichage permanent, avec à côté la tasse quand la veille est
// empêchée, le soleil quand la luminosité est poussée, le sac à dos quand le mode sac à dos est
// actif et une personne assise quand la posture est à corriger.
import AppKit
import BackpackKit
import CasqueKit
import FrappeKit
import MirrorKit
import PaletteKit
import PostureKit
import ServiceManagement
import VitalsKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let vitals = VitalsTool()
    private let backpack = BackpackTool()
    private let mirror = MirrorTool()
    private let casque = CasqueTool()
    private let posture = PostureTool()
    private let palette = PaletteTool()
    private let frappe = FrappeTool()
    private let keepAwake = KeepAwake()
    private let extraBrightness = ExtraBrightness()

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        statusItem.menu = menu
        mirror.anchor = statusItem.button
        // Un seul réglage de caméra pour les deux outils. À brancher avant `posture.start`.
        posture.hostCameraID = { [mirror] in mirror.cameraID }
        mirror.onCameraChange = { [posture] in posture.cameraChanged() }
        // Le micro du Mac entendrait les touches. À brancher avant `casque.start`, un appel peut être en cours.
        casque.onChange = { [casque, frappe] in frappe.muted = casque.inCall }
        for tool in [vitals.start, backpack.start, casque.start, posture.start, palette.start, frappe.start] { tool() }
        vitals.onChange = { [weak self] in self?.refreshIcon() }
        backpack.onChange = { [weak self] in self?.refreshIcon() }
        posture.onChange = { [weak self] in self?.refreshIcon() }
        keepAwake.onChange = { [weak self] in self?.refreshIcon() }
        extraBrightness.onChange = { [weak self] in self?.refreshIcon() }
        refreshIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        backpack.stop()
    }

    /// Relancer Tray (depuis ⌘ Espace, le Finder) ouvre son menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let button = statusItem.button else { return false }
        NSApp.activate(ignoringOtherApps: true)
        // performClick n'ouvre pas le menu d'une app qui n'est pas au premier plan.
        DispatchQueue.main.async {
            self.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
        }
        return false
    }

    /// Les mesures, les tuiles de ce qu'on déclenche sur le moment, les outils qui tournent seuls,
    /// chacun avec ses réglages, puis ce qui concerne toute l'app.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let gauges = NSMenuItem()
        gauges.view = vitals.gauges(width: rowWidth)
        menu.addItem(gauges)

        let backpack = backpack, mirror = mirror, casque = casque, posture = posture, palette = palette, frappe = frappe, keepAwake = keepAwake
        let extraBrightness = extraBrightness
        let tiles = [
            TileRow(
                Tile(icon: symbol("cup.and.saucer.fill"), title: "Rester éveillé",
                     state: { .init(on: keepAwake.active, subtitle: "Capot ouvert") },
                     action: keepAwake.toggle),
                Tile(icon: symbol("backpack"), title: "Sac à dos",
                     state: { .init(on: backpack.active, subtitle: backpack.savesPower ? "Énergie réduite" : "Capot fermé") },
                     action: backpack.toggle)),
            TileRow(
                Tile(icon: symbol("sun.max.fill"), title: "Luminosité",
                     state: { .init(on: extraBrightness.enabled, subtitle: extraBrightness.subtitle,
                                    alert: extraBrightness.status == .hot) },
                     action: extraBrightness.toggle),
                Tile(icon: MirrorTool.icon(size: 16), title: "Se voir", closesMenu: true,
                     // « Caméra du moniteur Studio Display » ne tient pas dans une tuile.
                     state: { .init(subtitle: mirror.cameraName?.replacingOccurrences(of: "Caméra du moniteur ", with: "")) },
                     action: mirror.openAfterMenu)),
        ]
        let tools = [
            ToolRow(icon: symbol("figure.seated.side.right"), title: "Posture", first: true,
                    state: { .init(on: posture.enabled, subtitle: posture.subtitle, alert: posture.needsAttention) },
                    action: posture.toggle,
                    settings: { posture.enabled ? submenu(posture.settingsItems() + [mirror.cameraItem()].compactMap { $0 }) : nil }),
            ToolRow(icon: symbol(casque.inCall ? "waveform.and.mic" : "airpodsmax"), title: "Micro du Mac hors appel",
                    state: { .init(on: casque.enabled, subtitle: casque.subtitle) },
                    action: casque.toggle),
            ToolRow(icon: symbol("doc.on.clipboard"), title: "Presse-papiers",
                    state: { .init(on: palette.enabled, subtitle: palette.subtitle, alert: palette.needsAccess) },
                    action: palette.toggle,
                    settings: {
                        let history = palette.historyMenu()
                        for item in palette.accessItems().reversed() { history.insertItem(item, at: 0) }
                        return history
                    }),
            ToolRow(icon: symbol("keyboard"), title: "Sons du clavier", last: true,
                    state: { .init(on: frappe.enabled, subtitle: frappe.subtitle, alert: frappe.needsAccess) },
                    action: frappe.toggle,
                    settings: { frappe.enabled ? frappe.soundsMenu() : nil }),
        ]
        for row in tiles + tools { menu.addItem(row.item()) }

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Réglages de Tray", action: nil, keyEquivalent: "")
        settings.submenu = appSettings()
        menu.addItem(settings)
        menu.addItem(item("Quitter Tray", #selector(quitClicked)))
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) { highlightRows(of: menu, item) }

    /// Ce qui n'appartient à aucune rangée : le miroir, qui n'est qu'une tuile, et l'app elle-même.
    private func appSettings() -> NSMenu {
        let monitor = NSMenuItem(title: "Moniteur d'activité", action: #selector(VitalsTool.openActivityMonitor), keyEquivalent: "")
        monitor.target = vitals
        monitor.image = NSImage(systemSymbolName: "chart.bar.xaxis", accessibilityDescription: nil)
        let login = item("Ouvrir à la connexion", #selector(toggleLoginItem))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        return submenu(mirror.settingsItems() + [.separator(), palette.cleaningItem(), monitor, .separator(), login])
    }

    private func symbol(_ name: String) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        return image ?? NSImage()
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

    /// Les trois lignes de Vitals, puis à leur droite la tasse, le soleil, le sac plein et la personne assise selon
    /// ce qui est actif. Toutes sont des images modèles, pour que macOS les teinte ensemble selon la barre.
    private func refreshIcon() {
        let stats = vitals.image
        var badges: [(image: NSImage, label: String)] = []
        if keepAwake.active { badges.append((symbol("cup.and.saucer.fill"), "veille empêchée")) }
        if extraBrightness.status == .on { badges.append((symbol("sun.max.fill"), "luminosité poussée")) }
        if backpack.active { badges.append((MenuBarIcon.indicator(), "mode sac à dos")) }
        if posture.slouching { badges.append((symbol("figure.seated.side.right"), "posture à corriger")) }
        guard !badges.isEmpty else {
            statusItem.button?.image = stats
            return
        }
        let gap: CGFloat = 4
        let width = badges.reduce(stats.size.width) { $0 + gap + $1.image.size.width }
        let size = NSSize(width: width, height: stats.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            stats.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            var x = stats.size.width
            for (badge, _) in badges {
                x += gap
                badge.draw(at: NSPoint(x: x, y: (size.height - badge.size.height) / 2),
                           from: .zero, operation: .sourceOver, fraction: 1)
                x += badge.size.width
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = ([stats.accessibilityDescription ?? ""] + badges.map(\.label))
            .joined(separator: ", ")
        statusItem.button?.image = image
    }
}

private func submenu(_ items: [NSMenuItem]) -> NSMenu {
    let menu = NSMenu()
    items.forEach(menu.addItem)
    return menu
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
