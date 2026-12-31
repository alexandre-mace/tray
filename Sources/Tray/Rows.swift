// Les vues du menu, rangées comme le Centre de contrôle d'iOS : des tuiles pour ce qu'on déclenche
// sur le moment, puis un bloc de rangées pour les outils qui tournent seuls, chacun avec son
// interrupteur et ses réglages dans son sous-menu.
import AppKit

/// La largeur commune des vues du menu : le menu prend celle de la plus large.
let rowWidth: CGFloat = 320
/// Le retrait des tuiles et du bloc de rangées.
private let inset: CGFloat = 10
private let gap: CGFloat = 8
private let cornerRadius: CGFloat = 12

/// Ce qu'un outil montre de lui dans le menu.
struct ToolState {
    var on = false
    var subtitle: String?
    /// Quelque chose est à faire : le sous-titre passe en orange.
    var alert = false
}

/// Une vue du menu. Le menu surligne son élément, au survol comme aux flèches du clavier, et lui
/// donne les touches ; `MenuHighlighter` transmet ce surlignage.
class MenuRow: NSView {
    var highlighted = false { didSet { if highlighted != oldValue { highlightChanged() } } }

    /// L'élément de menu qui porte la vue.
    func item() -> NSMenuItem {
        // Sans action, le menu croit l'élément inactif et les flèches du clavier le sautent.
        let item = NSMenuItem(title: "", action: #selector(chosen), keyEquivalent: "")
        item.target = self
        item.view = self
        return item
    }

    @objc private func chosen() { perform() }

    func highlightChanged() { needsDisplay = true }

    /// L'action de la touche Espace ou Entrée.
    func perform() {}

    override var acceptsFirstResponder: Bool { true }
    // Le surlignage dit déjà où est le clavier.
    override var focusRingType: NSFocusRingType { get { .none } set {} }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case " ", "\r", "\u{3}": perform()
        default: super.keyDown(with: event)
        }
    }

    fileprivate func fill(_ rect: NSRect, _ color: NSColor, top: CGFloat = cornerRadius, bottom: CGFloat = cornerRadius) {
        color.setFill()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.midX, y: rect.minY))
        for (corner, next, radius) in [
            (NSPoint(x: rect.maxX, y: rect.minY), NSPoint(x: rect.maxX, y: rect.midY), bottom),
            (NSPoint(x: rect.maxX, y: rect.maxY), NSPoint(x: rect.midX, y: rect.maxY), top),
            (NSPoint(x: rect.minX, y: rect.maxY), NSPoint(x: rect.minX, y: rect.midY), top),
            (NSPoint(x: rect.minX, y: rect.minY), NSPoint(x: rect.midX, y: rect.minY), bottom),
        ] { path.appendArc(from: corner, to: next, radius: radius) }
        path.close()
        path.fill()
    }
}

/// Transmet aux vues le surlignage du menu.
func highlightRows(of menu: NSMenu, _ highlighted: NSMenuItem?) {
    for item in menu.items { (item.view as? MenuRow)?.highlighted = item === highlighted }
}

private extension NSColor {
    static let block = NSColor.labelColor.withAlphaComponent(0.06)
    static let hover = NSColor.labelColor.withAlphaComponent(0.10)
    /// L'orange du système est illisible en petit texte sur un menu clair.
    static let alertText = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemOrange : NSColor(srgbRed: 0.66, green: 0.30, blue: 0, alpha: 1)
    }
}

/// La pastille, le titre et le sous-titre, communs aux tuiles et aux rangées.
private final class ToolLabel {
    let circle: IconCircle
    let text: NSStackView
    private let subtitleField = NSTextField(labelWithString: "")

    init(icon: NSImage, title: String) {
        circle = IconCircle(icon: icon)
        let titleField = NSTextField(labelWithString: title)
        titleField.font = .menuFont(ofSize: 0)
        titleField.lineBreakMode = .byTruncatingTail
        subtitleField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        subtitleField.lineBreakMode = .byTruncatingTail
        text = NSStackView(views: [titleField, subtitleField])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        for field in [titleField, subtitleField] {
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
    }

    func add(to view: NSView, leading: CGFloat) {
        for part in [circle, text] as [NSView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            circle.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: leading),
            circle.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            text.leadingAnchor.constraint(equalTo: circle.trailingAnchor, constant: 8),
            text.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    func show(_ state: ToolState) {
        circle.on = state.on
        subtitleField.stringValue = state.subtitle ?? ""
        subtitleField.isHidden = state.subtitle == nil
        subtitleField.textColor = state.alert ? .alertText : .secondaryLabelColor
    }
}

/// Une tuile : un clic déclenche, un autre arrête. `closesMenu` pour celle qui ouvre une fenêtre.
final class Tile: NSView {
    fileprivate var hovering = false { didSet { needsDisplay = true } }
    fileprivate var onHover: (() -> Void)?
    private let title: String
    private let closesMenu: Bool
    private let state: () -> ToolState
    private let action: () -> Void
    private let label: ToolLabel

    init(icon: NSImage, title: String, closesMenu: Bool = false,
         state: @escaping () -> ToolState, action: @escaping () -> Void) {
        self.title = title
        self.closesMenu = closesMenu
        self.state = state
        self.action = action
        label = ToolLabel(icon: icon, title: title)
        super.init(frame: NSRect(x: 0, y: 0, width: (rowWidth - 2 * inset - gap) / 2, height: 48))
        label.add(to: self, leading: 9)
        label.text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6).isActive = true
        setAccessibilityElement(true)
        setAccessibilityLabel(title)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    fileprivate func refresh() {
        let state = state()
        label.show(state)
        setAccessibilityRole(closesMenu ? .button : .checkBox)
        if !closesMenu { setAccessibilityValue(state.on ? 1 : 0) }
        setAccessibilityHelp(state.subtitle)
    }

    fileprivate func perform() {
        if closesMenu { enclosingMenuItem?.menu?.cancelTracking() }
        action()
        // Deux tuiles peuvent dépendre l'une de l'autre.
        (superview as? TileRow)?.tiles.forEach { $0.refresh() }
    }

    override func accessibilityChildren() -> [Any]? { [] }
    override func accessibilityPerformPress() -> Bool { perform(); return true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { perform() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover?() }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func draw(_ dirtyRect: NSRect) {
        (hovering ? NSColor.hover : .block).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}

/// Deux tuiles côte à côte, un seul élément de menu : les flèches gauche et droite vont de l'une à
/// l'autre.
final class TileRow: MenuRow {
    fileprivate let tiles: [Tile]

    init(_ tiles: Tile...) {
        self.tiles = tiles
        super.init(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 48 + gap))
        for (index, tile) in tiles.enumerated() {
            tile.setFrameOrigin(NSPoint(x: inset + CGFloat(index) * (tile.frame.width + gap), y: gap))
            tile.onHover = { [weak self] in self?.select(index) }
            addSubview(tile)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var selected: Int? { tiles.firstIndex { $0.hovering } }

    private func select(_ index: Int?) {
        for (position, tile) in tiles.enumerated() { tile.hovering = position == index }
    }

    override func highlightChanged() {
        // Au survol, c'est la tuile sous la souris qui se surligne.
        guard highlighted else { return select(nil) }
        let mouse = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? .zero
        select(tiles.firstIndex { $0.frame.contains(mouse) } ?? (bounds.contains(mouse) ? nil : 0))
    }

    override func perform() { if let selected { tiles[selected].perform() } }

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .rightArrow: select(min((selected ?? -1) + 1, tiles.count - 1))
        case .leftArrow: select(max((selected ?? 1) - 1, 0))
        default: super.keyDown(with: event)
        }
    }
}

/// La rangée d'un outil qui tourne seul. Un clic n'importe où fait la bascule et le menu reste
/// ouvert ; le survol ouvre les réglages de l'outil, quand il en a.
final class ToolRow: MenuRow {
    private let first: Bool, last: Bool
    private let state: () -> ToolState
    private let action: () -> Void
    private let settings: () -> NSMenu?
    private let label: ToolLabel
    private let toggle = NSSwitch()
    private let chevron = NSImageView(image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold)) ?? NSImage())

    /// `first` et `last` : la place dans le bloc, dont ils arrondissent les coins.
    init(icon: NSImage, title: String, first: Bool = false, last: Bool = false,
         state: @escaping () -> ToolState, action: @escaping () -> Void,
         settings: @escaping () -> NSMenu? = { nil }) {
        self.first = first
        self.last = last
        self.state = state
        self.action = action
        self.settings = settings
        label = ToolLabel(icon: icon, title: title)
        super.init(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 44))
        label.add(to: self, leading: inset + 9)
        toggle.controlSize = .small
        toggle.refusesFirstResponder = true
        toggle.target = self
        toggle.action = #selector(switchFlipped)
        chevron.contentTintColor = .secondaryLabelColor
        for view in [toggle, chevron] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            // La place de la flèche est gardée partout, pour aligner les interrupteurs.
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset - 8),
            chevron.widthAnchor.constraint(equalToConstant: 8),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -8),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.text.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -8),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func item() -> NSMenuItem {
        let item = super.item()
        refresh(item)
        return item
    }

    private func refresh(_ item: NSMenuItem?) {
        let state = state()
        label.show(state)
        toggle.state = state.on ? .on : .off
        item?.submenu = settings()
        chevron.isHidden = item?.submenu == nil
        setAccessibilityValue(state.on ? 1 : 0)
        setAccessibilityHelp(state.subtitle)
    }

    override func perform() {
        action()
        refresh(enclosingMenuItem)
    }

    @objc private func switchFlipped() { perform() }

    override func accessibilityChildren() -> [Any]? { [] }
    override func accessibilityPerformPress() -> Bool { perform(); return true }
    override func mouseUp(with event: NSEvent) { perform() }

    override func draw(_ dirtyRect: NSRect) {
        let block = bounds.insetBy(dx: inset, dy: 0)
        fill(block, .block, top: first ? cornerRadius : 0, bottom: last ? cornerRadius : 0)
        if highlighted { fill(block.insetBy(dx: 3, dy: 3), .hover, top: cornerRadius - 3, bottom: cornerRadius - 3) }
    }
}

/// La pastille ronde : bleue avec le symbole en blanc quand l'outil est actif, grise sinon.
final class IconCircle: NSView {
    private let icon: NSImage
    var on = false { didSet { needsDisplay = true } }

    init(icon: NSImage) {
        self.icon = icon
        super.init(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: 28, height: 28) }

    override func draw(_ dirtyRect: NSRect) {
        (on ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.12)).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        // Le symbole tient dans 16 pt sans être déformé, teint en blanc ou dans la couleur du texte.
        let glyph = on ? NSColor.white : NSColor.labelColor
        let side: CGFloat = 16
        let scale = min(side / max(icon.size.width, 1), side / max(icon.size.height, 1))
        let size = NSSize(width: icon.size.width * scale, height: icon.size.height * scale)
        let tinted = NSImage(size: size, flipped: false) { rect in
            self.icon.draw(in: rect)
            glyph.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: NSRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                               width: size.width, height: size.height))
    }
}
