// Rend l'écran du MacBook jusqu'à deux fois plus lumineux, dans la réserve que macOS garde aux
// vidéos HDR. Un voile transparent couvre l'écran et multiplie l'image ; dessiné en HDR, il fait
// aussi monter le rétroéclairage. Pas de table de couleurs (`CGSetDisplayTransferByTable`), la
// méthode habituelle : sur les M5 Pro et Max, macOS l'accepte sans rien changer à l'écran.
// Le voile disparaît avec Tray, même sur un plantage.
import AppKit
import Metal
import QuartzCore

final class ExtraBrightness {
    enum Status { case off, on, noScreen, hot, noRoom }

    var onChange: (() -> Void)?
    private(set) var status = Status.off { didSet { if status != oldValue { onChange?() } } }
    private(set) var enabled = false
    private var veil: Veil?
    private var shownAt = Date.distantPast
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var wakeObserver: NSObjectProtocol?

    var subtitle: String {
        switch status {
        case .off: "Écran du MacBook, jusqu'à 2 fois plus"
        case .on: "Actif, use plus de batterie"
        case .noScreen: "En attente de l'écran du MacBook"
        case .hot: "En pause, le Mac chauffe"
        case .noRoom: "L'écran est déjà à son maximum"
        }
    }

    func toggle() {
        enabled.toggle()
        if enabled {
            let center = NotificationCenter.default
            observers = [NSApplication.didChangeScreenParametersNotification,
                         ProcessInfo.thermalStateDidChangeNotification].map {
                center.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in self?.update() }
            }
            // Un voile dessiné avant la veille ne rouvre pas forcément la marge au réveil : un neuf, si.
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                    guard let self else { return }
                    veil?.close()
                    veil = nil
                    update()
                }
            // Pour la montée progressive, et pour suivre la marge quand le curseur bouge.
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.update() }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else {
            timer?.invalidate()
            timer = nil
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            wakeObserver.map(NSWorkspace.shared.notificationCenter.removeObserver)
            wakeObserver = nil
        }
        update()
    }

    /// De combien multiplier l'image. `headroom` est le rapport entre le pic de l'écran (1600 nits)
    /// et le blanc du moment : le blanc poussé reste sous les 1000 nits qu'Apple garantit en continu
    /// sur tout l'écran. Quand macOS réduit la marge, parce que l'écran chauffe, le facteur suit.
    static func factor(headroom: Double) -> Double {
        min(max(headroom * 1000 / 1600, 1), 2)
    }

    /// `headroom` est absent quand l'écran du MacBook l'est. La marge met environ une seconde à
    /// s'ouvrir une fois le voile affiché : avant `settled`, une marge nulle ne veut rien dire.
    static func status(headroom: Double?, heat: ProcessInfo.ThermalState, settled: Bool) -> Status {
        guard let headroom else { return .noScreen }
        if heat.rawValue >= ProcessInfo.ThermalState.serious.rawValue { return .hot }
        return settled && factor(headroom: headroom) == 1 ? .noRoom : .on
    }

    private func update() {
        guard enabled else { return hide(.off) }
        let screen = Self.builtInScreen
        let headroom = screen.map { Double($0.maximumExtendedDynamicRangeColorComponentValue) }
        let next = Self.status(headroom: headroom, heat: ProcessInfo.processInfo.thermalState,
                               settled: veil != nil && -shownAt.timeIntervalSinceNow > 3)
        guard let screen, let headroom, next != .hot else { return hide(next) }
        if veil == nil {
            veil = Veil()
            shownAt = Date()
        }
        veil?.show(on: screen, factor: Self.factor(headroom: headroom))
        status = next
    }

    private func hide(_ status: Status) {
        veil?.close()
        veil = nil
        self.status = status
    }

    /// L'écran intégré, absent capot fermé et quand il recopie un autre écran.
    private static var builtInScreen: NSScreen? {
        NSScreen.screens.first {
            guard let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0 && $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 2
        }
    }
}

/// La fenêtre transparente qui multiplie ce qu'elle recouvre. Elle laisse passer les clics.
private final class Veil {
    private let window: NSWindow
    private let layer = CAMetalLayer()
    private let queue: MTLCommandQueue
    private var factor = 1.0
    private var drawn = 0.0

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
        layer.device = device
        layer.pixelFormat = .rgba16Float
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        layer.wantsExtendedDynamicRangeContent = true
        layer.isOpaque = false
        layer.compositingFilter = "multiplyBlendMode"
        // Une couleur unie : quelques pixels étirés suffisent.
        layer.drawableSize = CGSize(width: 8, height: 8)

        window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.sharingType = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSView()
        view.layer = layer
        view.wantsLayer = true
        window.contentView = view
    }

    /// Avance vers `target` à petits pas, pour que l'écran ne saute pas.
    func show(on screen: NSScreen, factor target: Double) {
        if window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
        if !window.isVisible { window.orderFrontRegardless() }
        // Vers le bas, tout de suite : au-delà de la marge, les blancs se confondent.
        factor = min(target, factor + 0.25)
        // La marge ne s'ouvre que pour un contenu HDR, donc au-dessus de 1 : à peine, pour que le
        // plafond tienne. Rien à redessiner tant que la valeur ne bouge pas.
        let value = max(factor, 1.002)
        if abs(value - drawn) > 0.001, draw(value) { drawn = value }
    }

    func close() { window.close() }

    private func draw(_ value: Double) -> Bool {
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: value, green: value, blue: value, alpha: 1)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        buffer.present(drawable)
        buffer.commit()
        return true
    }
}
