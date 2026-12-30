// Rend l'écran du MacBook jusqu'à deux fois plus lumineux, dans la réserve que macOS garde aux
// vidéos HDR. Un voile transparent couvre l'écran et multiplie l'image ; dessiné en HDR, il fait
// aussi monter le rétroéclairage. Pas de table de couleurs (`CGSetDisplayTransferByTable`), la
// méthode habituelle : sur les M5 Pro et Max, macOS l'accepte sans rien changer à l'écran.
//
// Le piège : une seconde environ après le dernier dessin, macOS envoie le voile seul à l'écran, sans
// le mélanger, et tout devient blanc. Une capture d'écran ne le montre pas, seul l'œil le voit. D'où
// un dessin en continu, sur sa propre file, un voile retiré dès que ce dessin prend du retard, et une
// question à la première utilisation sur chaque version de macOS. Le voile disparaît avec Tray, même sur un plantage.
import AppKit
import Metal
import QuartzCore

final class ExtraBrightness {
    enum Status { case off, on, noScreen, hot, noRoom, paused }

    var onChange: (() -> Void)?
    private(set) var status = Status.off { didSet { if status != oldValue { onChange?() } } }
    private(set) var enabled = false
    private var veil: Veil?
    private var factor = 1.0
    private var shownAt = Date.distantPast
    private var notBefore = Date.distantPast
    private var retryDelay = 2.0
    private var asleep = false
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var question: ImageQuestion?

    var subtitle: String {
        switch status {
        case .off: "Écran du MacBook, jusqu'à 2 fois plus"
        case .on: "Actif, use plus de batterie"
        case .noScreen: "En attente de l'écran du MacBook"
        case .hot: "En pause, le Mac chauffe"
        case .noRoom: "L'écran est déjà à son maximum"
        case .paused: "En pause"
        }
    }

    func toggle() {
        enabled.toggle()
        if enabled { start() } else { stop() }
        update()
    }

    private func start() {
        let app = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        observe(app, NSApplication.didChangeScreenParametersNotification) { $0.update() }
        observe(app, ProcessInfo.thermalStateDidChangeNotification) { $0.update() }
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observe(workspace, name) { $0.asleep = true; $0.update() }
        }
        // Un voile d'avant la veille ne rouvre pas toujours la marge : le réveil en crée un neuf.
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observe(workspace, name) {
                $0.hide(.paused)
                $0.asleep = false
                $0.notBefore = .distantPast
                $0.retryDelay = 2
                $0.update()
            }
        }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach { $0.removeObserver($1) }
        observers = []
        asleep = false
        notBefore = .distantPast
        retryDelay = 2
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping (ExtraBrightness) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let self { action(self) }
        }))
    }

    /// De combien multiplier l'image. `headroom` est le rapport entre le pic de l'écran (1600 nits)
    /// et le blanc du moment : le blanc poussé reste sous les 1000 nits qu'Apple garantit en continu
    /// sur tout l'écran. Quand macOS réduit la marge, parce que l'écran chauffe, le facteur suit.
    static func factor(headroom: Double) -> Double {
        min(max(headroom * 1000 / 1600, 1), 2)
    }

    /// `headroom` est absent quand l'écran du MacBook l'est. La marge met environ une seconde à
    /// s'ouvrir une fois le voile affiché : avant `settled`, une marge nulle ne veut rien dire.
    static func status(headroom: Double?, heat: ProcessInfo.ThermalState, blocked: Bool, settled: Bool) -> Status {
        guard let headroom else { return .noScreen }
        if heat.rawValue >= ProcessInfo.ThermalState.serious.rawValue { return .hot }
        if blocked { return .paused }
        return settled && factor(headroom: headroom) == 1 ? .noRoom : .on
    }

    private func update() {
        guard enabled else { return hide(.off) }
        let screen = Self.builtInScreen
        let headroom = screen.map { Double($0.maximumExtendedDynamicRangeColorComponentValue) }
        let next = Self.status(headroom: headroom, heat: ProcessInfo.processInfo.thermalState,
                               blocked: asleep || Self.authorizing,
                               settled: veil != nil && -shownAt.timeIntervalSinceNow > 3)
        guard let screen, let headroom, next == .on || next == .noRoom else { return hide(next) }
        if let veil, veil.late {
            // En panne avant même d'être confirmé : on n'insiste pas.
            if question != nil { return toggle() }
            notBefore = Date(timeIntervalSinceNow: retryDelay)
            retryDelay = min(retryDelay * 2, 60)
            return hide(.paused)
        }
        guard notBefore.timeIntervalSinceNow <= 0 else { return }
        if veil == nil {
            guard let new = Veil(frame: screen.frame) else { return hide(.paused) }
            veil = new
            shownAt = Date()
            factor = 1
        }
        if -shownAt.timeIntervalSinceNow > 10 { retryDelay = 2 }
        // Vers le haut par paliers, vers le bas tout de suite : au-delà de la marge, les blancs se
        // confondent.
        factor = min(Self.factor(headroom: headroom), factor + 0.1)
        veil?.show(frame: screen.frame, factor: factor)
        if veil?.seen == true { askOnce(on: screen) }
        status = next
    }

    private func hide(_ status: Status) {
        question?.close()
        question = nil
        veil?.close()
        veil = nil
        self.status = status
    }

    /// Une version de macOS peut casser le mélange sans que Tray puisse le voir : la première fois sur
    /// chacune, l'image est à confirmer, sinon la luminosité revient à la normale.
    private func askOnce(on screen: NSScreen) {
        let version = ProcessInfo.processInfo.operatingSystemVersionString
        guard question == nil, UserDefaults.standard.string(forKey: "brightnessConfirmedOn") != version else { return }
        question = ImageQuestion(on: screen) { [weak self] good in
            self?.question = nil
            if good { UserDefaults.standard.set(version, forKey: "brightnessConfirmedOn") } else { self?.toggle() }
        }
    }

    /// Le voile cacherait la demande de Touch ID ou de mot de passe, et la feuille d'achat de l'App Store.
    /// L'agent de Touch ID tourne en permanence et passe devant quand il demande ; celui des mots de
    /// passe n'existe que le temps de sa demande.
    private static var authorizing: Bool {
        ["com.apple.AppStore", "com.apple.LocalAuthentication.UIAgent"]
            .contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
            || !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.SecurityAgent").isEmpty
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
final class Veil {
    private let window: NSWindow
    private let painter: Painter

    init?(frame: NSRect) {
        guard let painter = Painter() else { return nil }
        self.painter = painter
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // Le niveau que macOS réserve à ce qui couvre tout : le voile suit ainsi les changements de bureau.
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.sharingType = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.layer = painter.layer
        view.wantsLayer = true
        window.contentView = view
        // Invisible jusqu'au premier dessin : une fenêtre vide n'est pas encore mélangée.
        window.alphaValue = 0
        window.orderFrontRegardless()
        painter.start()
    }

    /// Rien n'est arrivé à l'écran depuis plus d'une demi-seconde : le blanc est proche.
    var late: Bool { painter.silence > 0.6 }

    /// Au moins une image est arrivée à l'écran.
    var seen: Bool { painter.presented }

    func show(frame: NSRect, factor: Double) {
        if window.frame != frame { window.setFrame(frame, display: true) }
        painter.factor = factor
        if painter.drawn, window.alphaValue == 0 {
            window.alphaValue = 1
            painter.resetSilence()
        }
    }

    func close() {
        window.alphaValue = 0
        window.close()
        painter.stop()
    }

    /// Pour les essais : simule un dessin en panne.
    func freeze() { painter.stop() }
}

/// Redessine le voile cinq fois par seconde sur sa propre file : un menu ouvert ou un calcul long dans
/// Tray ne l'arrête pas.
private final class Painter {
    let layer = CAMetalLayer()
    private let commands: MTLCommandQueue
    private let queue = DispatchQueue(label: "local.tray.veil", qos: .userInteractive)
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private var target = 1.0
    private var last = CACurrentMediaTime()
    private var hasDrawn = false
    private var hasPresented = false
    private var activity: NSObjectProtocol?

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let commands = device.makeCommandQueue() else { return nil }
        self.commands = commands
        layer.device = device
        layer.pixelFormat = .rgba16Float
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        layer.wantsExtendedDynamicRangeContent = true
        layer.isOpaque = false
        layer.compositingFilter = "multiplyBlendMode"
        // Une couleur unie : quelques pixels étirés suffisent.
        layer.drawableSize = CGSize(width: 8, height: 8)
    }

    var factor: Double {
        get { lock.withLock { target } }
        set { lock.withLock { target = newValue } }
    }
    var drawn: Bool { lock.withLock { hasDrawn } }
    var presented: Bool { lock.withLock { hasPresented } }
    /// Secondes depuis la dernière image arrivée à l'écran.
    var silence: Double { lock.withLock { CACurrentMediaTime() - last } }
    /// Une fenêtre invisible ne reçoit aucune image : le compte part de son apparition.
    func resetSilence() { lock.withLock { last = CACurrentMediaTime() } }

    func start() {
        // Sans quoi macOS ralentit une app en arrière-plan, et le dessin avec.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Luminosité")
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 0.2, leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in self?.paint() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = nil
    }

    private func paint() {
        guard let drawable = layer.nextDrawable(), let buffer = commands.makeCommandBuffer() else { return }
        // La marge ne s'ouvre que pour un contenu HDR, donc au-dessus de 1 : à peine, pour que le
        // plafond tienne.
        let value = max(factor, 1.002)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: value, green: value, blue: value, alpha: 1)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        drawable.addPresentedHandler { [weak self] drawable in
            // Zéro pour une image que macOS a jetée sans l'afficher.
            guard let self, drawable.presentedTime > 0 else { return }
            lock.withLock { self.last = CACurrentMediaTime(); self.hasPresented = true }
        }
        buffer.addCompletedHandler { [weak self] _ in
            guard let self else { return }
            lock.withLock { self.hasDrawn = true }
        }
        buffer.present(drawable)
        buffer.commit()
    }
}

/// « L'image est-elle normale ? », au-dessus du voile pour rester lisible s'il est blanc. Sans
/// réponse, c'est non.
final class ImageQuestion {
    private let window: NSPanel
    private let countdown = NSTextField(labelWithString: "")
    private var remaining = 12
    private var timer: Timer?
    private let answer: (Bool) -> Void

    init(on screen: NSScreen, answer: @escaping (Bool) -> Void) {
        self.answer = answer
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 140),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        let title = NSTextField(labelWithString: "L'image est-elle normale ?")
        title.font = .boldSystemFont(ofSize: 15)
        countdown.textColor = .secondaryLabelColor
        let keep = NSButton(title: "Oui, garder", target: self, action: #selector(yes))
        keep.bezelColor = .controlAccentColor
        let revert = NSButton(title: "Non, revenir", target: self, action: #selector(no))
        let stack = NSStackView(views: [title, countdown, NSStackView(views: [revert, keep])])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        window.contentView = stack
        window.setFrameOrigin(NSPoint(x: screen.frame.midX - window.frame.width / 2, y: screen.frame.midY))
        window.orderFrontRegardless()
        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard remaining > 0 else { return no() }
        countdown.stringValue = "Sans réponse, retour à la normale dans \(remaining) s"
        remaining -= 1
    }

    @objc private func yes() { close(); answer(true) }
    @objc private func no() { close(); answer(false) }

    func close() {
        timer?.invalidate()
        timer = nil
        window.close()
    }
}
