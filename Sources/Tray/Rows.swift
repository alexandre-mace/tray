// Les éléments du menu dans le style des menus Son et Bluetooth de macOS : un titre en gras, et
// une rangée par outil avec sa pastille ronde (bleue quand l'outil est actif), son titre, son
// sous-titre et, pour un interrupteur, un bouton à bascule.
import AppKit

/// La largeur commune des vues du menu : le menu prend celle de la plus large.
let rowWidth: CGFloat = 320
/// Le retrait des menus de macOS, celui de « Son » et de ses pastilles.
let rowInset: CGFloat = 14

/// Le titre en gras en tête du menu.
final class TitleView: NSView {
    init(_ title: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 28))
        let field = NSTextField(labelWithString: title)
        field.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: rowInset),
            field.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 1),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// Un en-tête de section gris, aligné sur le titre, comme « Sortie » dans le menu Son.
final class SectionHeaderView: NSView {
    init(_ title: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 24))
        let field = NSTextField(labelWithString: title)
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        field.textColor = .secondaryLabelColor
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: rowInset),
            field.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// Une rangée d'outil. Un clic n'importe où sur la rangée fait l'action ; l'interrupteur aussi.
/// Le menu reste ouvert après une bascule, comme dans le menu Bluetooth, sauf si `closesMenu`.
final class ModuleRow: NSView {
    struct State {
        var on: Bool
        var subtitle: String?
    }

    private let action: () -> Void
    private let state: () -> State
    private let closesMenu: Bool
    private let circle: IconCircle
    private let subtitleField = NSTextField(labelWithString: "")
    private let toggle: NSSwitch?
    private var hovering = false { didSet { needsDisplay = true } }

    init(icon: NSImage, title: String, hasSwitch: Bool, closesMenu: Bool = false,
         state: @escaping () -> State, action: @escaping () -> Void) {
        self.action = action
        self.state = state
        self.closesMenu = closesMenu
        circle = IconCircle(icon: icon)
        toggle = hasSwitch ? NSSwitch() : nil
        super.init(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 46))

        let titleField = NSTextField(labelWithString: title)
        titleField.font = .menuFont(ofSize: 0)
        subtitleField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        subtitleField.textColor = .secondaryLabelColor
        subtitleField.lineBreakMode = .byTruncatingTail
        let text = NSStackView(views: [titleField, subtitleField])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1

        for view in [circle, text] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        var constraints = [
            circle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: rowInset),
            circle.centerYAnchor.constraint(equalTo: centerYAnchor),
            text.leadingAnchor.constraint(equalTo: circle.trailingAnchor, constant: 10),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]
        if let toggle {
            toggle.controlSize = .small
            toggle.focusRingType = .none
            toggle.refusesFirstResponder = true
            toggle.target = self
            toggle.action = #selector(switchFlipped)
            toggle.translatesAutoresizingMaskIntoConstraints = false
            addSubview(toggle)
            constraints += [
                toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -rowInset),
                toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
                text.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -8),
            ]
        } else {
            constraints.append(text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -rowInset))
        }
        NSLayoutConstraint.activate(constraints)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refresh() {
        let current = state()
        circle.on = current.on
        toggle?.state = current.on ? .on : .off
        subtitleField.stringValue = current.subtitle ?? ""
        subtitleField.isHidden = current.subtitle == nil
    }

    private func perform() {
        if closesMenu { enclosingMenuItem?.menu?.cancelTracking() }
        action()
        refresh()
    }

    @objc private func switchFlipped() { perform() }

    override func mouseUp(with event: NSEvent) { perform() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func draw(_ dirtyRect: NSRect) {
        guard hovering else { return }
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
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
