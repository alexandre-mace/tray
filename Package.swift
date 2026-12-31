// swift-tools-version: 5.10
import Foundation
import PackageDescription

/// Chaque outil vient de son dépôt : du dossier voisin quand il est là (le développement sur ce
/// Mac), sinon de GitHub.
func tool(_ name: String) -> Package.Dependency {
    let sibling = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent(name).path
    if FileManager.default.fileExists(atPath: sibling + "/Package.swift") {
        return .package(path: sibling)
    }
    return .package(url: "https://github.com/alexandre-mace/\(name).git", branch: "main")
}

let package = Package(
    name: "tray",
    platforms: [.macOS("14.4")],
    dependencies: ["vitals", "backpack", "mirror", "casque", "posture", "palette", "frappe"].map(tool),
    targets: [
        .executableTarget(name: "Tray", dependencies: [
            .product(name: "VitalsKit", package: "vitals"),
            .product(name: "BackpackKit", package: "backpack"),
            .product(name: "MirrorKit", package: "mirror"),
            .product(name: "CasqueKit", package: "casque"),
            .product(name: "PostureKit", package: "posture"),
            .product(name: "PaletteKit", package: "palette"),
            .product(name: "FrappeKit", package: "frappe"),
        ]),
        .testTarget(name: "TrayTests", dependencies: ["Tray"]),
    ]
)
