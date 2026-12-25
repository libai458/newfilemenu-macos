import Cocoa
import FinderSync

@objc(NewFileFinderSyncPrincipal)
class FinderSync: FIFinderSync {
    override init() {
        super.init()
        var urls: Set<URL> = [
            URL(fileURLWithPath: "/"),
            FileManager.default.homeDirectoryForCurrentUser
        ]
        if let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil,
            options: [.skipHiddenVolumes]
        ) {
            for vol in volumes {
                urls.insert(vol)
            }
        }
        FIFinderSyncController.default().directoryURLs = urls
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        switch menuKind {
        case .contextualMenuForContainer, .contextualMenuForItems, .toolbarItemMenu:
            let menu = NSMenu(title: "")
            let item = NSMenuItem(title: "新建文件…", action: #selector(createNewFile(_:)), keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: "新建文件")
            menu.addItem(item)
            return menu
        default:
            return nil
        }
    }

    @objc private func createNewFile(_ sender: AnyObject?) {
        let controller = FIFinderSyncController.default()
        var targetDir: URL?

        if let selected = controller.selectedItemURLs(), let first = selected.first {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: first.path, isDirectory: &isDir), isDir.boolValue {
                targetDir = first
            } else {
                targetDir = first.deletingLastPathComponent()
            }
        }

        if targetDir == nil {
            targetDir = controller.targetedURL()
        }

        guard let dir = targetDir else { return }

        var comps = URLComponents()
        comps.scheme = "newfilemenu"
        comps.host = "create"
        comps.queryItems = [URLQueryItem(name: "dir", value: dir.path)]
        if let url = comps.url {
            NSWorkspace.shared.open(url)
        }
    }
}
