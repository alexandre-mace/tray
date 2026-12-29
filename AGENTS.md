# Tray

App de barre des menus qui regroupe les outils sous une seule icône : Vitals, Backpack, Mirror
et Casque. Chaque outil vit dans son dépôt (`~/dev/alex/<outil>`), où il garde son app
autonome ; Tray ne fait que les assembler (`Sources/Tray/main.swift`). Seule exception,
« Rester éveillé » (`Sources/Tray/KeepAwake.swift`), trop petit pour un dépôt : l'équivalent de
`caffeinate -di`, sans effet capot fermé, contrairement au mode sac à dos.

- **Les dépendances** : `Package.swift` prend le dossier voisin quand il existe, sinon le dépôt
  GitHub (branche `main`). Un changement dans un outil arrive dans Tray en reconstruisant Tray.
- **Le contrat d'un outil** : une classe `<Outil>Tool` dans le module `<Outil>Kit`, avec
  `start()`, `onChange` et `menuItems()` (le menu de l'app autonome), sans élément de barre des
  menus. Pour Tray, elle expose aussi son état (`active` ou `enabled`, `subtitle`) et son action
  (`toggle()`, `openAfterMenu()`). Backpack a aussi `stop()`, à appeler en quittant pour
  rétablir la veille. Pas de protocole commun : il faudrait un sixième dépôt que les quatre
  importent.
- **Le menu** suit les menus Son et Bluetooth de macOS (`Sources/Tray/Rows.swift`) : un titre en
  gras, une rangée par outil avec sa pastille ronde (bleue quand l'outil est actif) et son
  interrupteur, puis les réglages. Relancer Tray (`open -a Tray`) ouvre le menu : c'est aussi
  le moyen de le capturer.
- **L'icône** est celle de Vitals (CPU, RAM, température), avec à sa droite la tasse quand la
  veille est empêchée et le sac plein en mode sac à dos. Toutes sont des images modèles, pour que macOS les teinte ensemble.
- **Les réglages** de chaque outil restent dans le domaine de son app autonome
  (`UserDefaults(suiteName: "local.mirror")`…) : ils sont les mêmes dans les deux apps.
- **La caméra** de Mirror est demandée au nom de Tray. La signature fixe son exigence sur
  `local.tray`, pour que l'accès survive aux recompilations.
- **Construire** : `./build-app.sh` (dans `build/`) ou `./build-app.sh --install`
  (copie dans `/Applications` et relance).
