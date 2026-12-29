// L'équivalent de `caffeinate -di` : ni l'écran ni le Mac ne s'endorment tout seuls. Une assertion
// ne retient pas la veille à la fermeture du capot : c'est le rôle du mode sac à dos.
// macOS la relâche quand Tray quitte, même sur un plantage.
import Foundation

final class KeepAwake {
    var onChange: (() -> Void)?
    private var activity: NSObjectProtocol?

    var active: Bool { activity != nil }

    var subtitle: String { active ? "Écran et Mac éveillés, capot ouvert" : "Empêcher la veille, capot ouvert" }

    func toggle() {
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        } else {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: "Tray")
        }
        onChange?()
    }
}
