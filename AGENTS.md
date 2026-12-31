# Tray

App de barre des menus qui regroupe les outils sous une seule icône : Vitals, Backpack, Mirror,
Casque, Posture, Palette et Frappe. Chaque outil vit dans son dépôt (`~/dev/alex/<outil>`), où il garde son app
autonome ; Tray ne fait que les assembler (`Sources/Tray/main.swift`). Deux exceptions, trop
petites pour un dépôt :

- « Rester éveillé » (`Sources/Tray/KeepAwake.swift`), l'équivalent de `caffeinate -di`, sans effet
  capot fermé, contrairement au mode sac à dos ;
- « Plus de luminosité » (`Sources/Tray/ExtraBrightness.swift`), qui pousse l'écran du MacBook
  dans sa réserve HDR par un voile qui multiplie l'image, sans que le blanc dépasse les 1000
  nits qu'Apple garantit en continu (une vidéo HDR est poussée aussi, dans la limite de macOS).
  Le Studio Display n'a pas cette réserve. Les tables de couleurs, la voie habituelle, sont sans
  effet sur les M5 Pro et Max (https://developer.apple.com/forums/thread/819331).

- **Les dépendances** : `Package.swift` prend le dossier voisin quand il existe, sinon le dépôt
  GitHub (branche `main`). Un changement dans un outil arrive dans Tray en reconstruisant Tray.
- **Le contrat d'un outil** : une classe `<Outil>Tool` dans le module `<Outil>Kit`, avec
  `start()`, `onChange` et `menuItems()` (le menu de l'app autonome), sans élément de barre des
  menus. Pour Tray, elle expose aussi son état (`active` ou `enabled`, `subtitle`) et son action
  (`toggle()`, `openAfterMenu()`). Backpack a aussi `stop()`, à appeler en quittant pour
  rétablir la veille. Pas de protocole commun : il faudrait un neuvième dépôt que les sept
  importent.
- **Le menu** suit les menus Son et Bluetooth de macOS (`Sources/Tray/Rows.swift`) : un titre en
  gras, une rangée par outil avec sa pastille ronde (bleue quand l'outil est actif) et son
  interrupteur, puis les réglages. Relancer Tray (`open -a Tray`) ouvre le menu : c'est aussi
  le moyen de le capturer.
- **L'icône** est celle de Vitals (CPU, RAM, température), avec à sa droite la tasse quand la
  veille est empêchée, le soleil quand la luminosité est poussée, le sac plein en mode sac à dos
  et la personne assise quand la posture est à corriger. Toutes sont des images modèles, pour
  que macOS les teinte ensemble.
- **Les réglages** de chaque outil restent dans le domaine de son app autonome
  (`UserDefaults(suiteName: "local.mirror")`…) : ils sont les mêmes dans les deux apps.
- **Palette** s'ouvre par ses raccourcis (⌘ Espace, ⌃⌥V, ⌃⌥E, ⌃⌥L, ⌃⌥T, ⌃⌥C), jamais par le menu, qui n'a que
  l'interrupteur de l'historique et ses réglages. `build-app.sh` copie ses ressources.
- **Frappe** se tait pendant un appel : `casque.onChange` met son `muted`. Ses sons sont sur le Mac, pas dans l'app.
- **La caméra** se règle une fois, dans l'entrée « Caméra » de Mirror, et Posture la suit
  (`hostCameraID`), sauf l'iPhone. L'accès est demandé au nom de Tray, comme celui aux capteurs des AirPods.
- **La signature** : `Tools/make-certificate.sh`, à lancer une fois par Mac, crée le certificat « Tray local ».
  macOS attache les autorisations à l'identifiant et à ce certificat : elles survivent aux
  recompilations, mais sont à redonner si le certificat est recréé ou absent (signature ad hoc). À la
  demande de `codesign`, répondre « Autoriser » : « Toujours autoriser » laisserait un autre programme
  signer avec la clé.
- **Vérifier** : `swift test`.
- **Construire** : `./build-app.sh` (dans `build/`) ou `./build-app.sh --install`
  (copie dans `/Applications` et relance).
