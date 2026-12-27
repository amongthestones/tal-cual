import AppKit

/// The menus at the top of the screen, seen while the notes window is open. Their
/// shortcuts (⌘C, ⌘Z, ⌘W…) work in every Tal Cual window.
@MainActor
enum MainMenu {
    static func make(target: AnyObject, newNote: Selector, settings: Selector) -> NSMenu {
        func item(_ title: String, _ action: Selector, _ key: String, target: AnyObject? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = target
            return item
        }
        func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem()
            holder.submenu = menu
            return holder
        }
        let hideOthers = item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        let window = menu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:)), "")
        ])
        NSApp.windowsMenu = window.submenu

        let main = NSMenu()
        for entry in [
            menu("Tal Cual", [
                item("About Tal Cual", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
                .separator(),
                item("Settings…", settings, ",", target: target),
                .separator(),
                item("Hide Tal Cual", #selector(NSApplication.hide(_:)), "h"),
                hideOthers,
                .separator(),
                item("Quit Tal Cual", #selector(NSApplication.terminate(_:)), "q")
            ]),
            menu("File", [
                item("New Note", newNote, "n", target: target),
                .separator(),
                item("Close", #selector(NSWindow.performClose(_:)), "w")
            ]),
            menu("Edit", [
                item("Undo", Selector(("undo:")), "z"),
                item("Redo", Selector(("redo:")), "Z"),
                .separator(),
                item("Cut", #selector(NSText.cut(_:)), "x"),
                item("Copy", #selector(NSText.copy(_:)), "c"),
                item("Paste", #selector(NSText.paste(_:)), "v"),
                item("Select All", #selector(NSText.selectAll(_:)), "a")
            ]),
            window
        ] { main.addItem(entry) }
        return main
    }
}
