import AppKit
import Carbon
import ServiceManagement

let app = NSApplication.shared
#if FIELD_TEST
let prefs = UserDefaults(suiteName:"EmojioFieldTests")!
let resource = "Data/catalog.tsv"
#else
let prefs = UserDefaults.standard
let resource = Bundle.main.url(forResource:"catalog", withExtension:"tsv")!.path
#endif
let config = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Emojio/aliases.json")

func aliases() -> [String:String] {
    #if FIELD_TEST
    return [:]
    #else
    guard let data = try? Data(contentsOf:config), data.count < 65536,
          let dict = try? JSONDecoder().decode([String:String].self,from:data) else { return [:] }
    return dict.filter { (1...128).contains($0.key.count) && $0.key.allSatisfy(Composer.valid)
        && $0.key == $0.key.lowercased() && $0.value.count == 1 && $0.value.utf16.count <= 64
        && $0.value.rangeOfCharacter(from:.controlCharacters) == nil }
    #endif
}

final class Agent:NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let picker = Picker()
    var catalog = Catalog(path:resource,custom:aliases(),defaults:prefs)
    var composition:Composition?
    var compositionPoint = NSPoint.zero
    var lastWordPID:pid_t?
    var selectedAllPID:pid_t?
    var clearedPID:pid_t?
    var undo:(Target,String,String)?
    var tap:CFMachPort?
    var activeProxy:CGEventTapProxy?
    var currentKey:CGEvent?
    var revision = 0
    var afterSpace = false
    var paused = false
    var excluded = Set(prefs.stringArray(forKey:"excluded") ?? [])
    var expiry:Timer?
    var retry:Timer?

    func applicationDidFinishLaunching(_ notification:Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(cancelInput),
            name:NSWorkspace.didActivateApplicationNotification,object:nil)
        if !prefs.bool(forKey:"configured") {
            if Bundle.main.bundlePath.hasPrefix("/Applications/") { try? SMAppService.mainApp.register() }
            prefs.set(true,forKey:"configured")
            if !AXIsProcessTrusted() { authorize() }
        }
        connect()
        if tap == nil {
            retry = Timer.scheduledTimer(withTimeInterval:3,repeats:true) { [weak self] _ in self?.connect() }
        }
    }
    @objc func authorize() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    func connect() {
        defer { status() }
        guard tap == nil, AXIsProcessTrusted() else { return }
        let types:[CGEventType] = [.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown,.scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        tap = CGEvent.tapCreate(tap:.cgAnnotatedSessionEventTap,place:.headInsertEventTap,options:.defaultTap,
            eventsOfInterest:mask,callback:{ proxy,type,event,ptr in
                let agent = Unmanaged<Agent>.fromOpaque(ptr!).takeUnretainedValue()
                agent.activeProxy = proxy
                agent.currentKey = type == .keyDown ? event : nil
                defer { agent.activeProxy = nil; agent.currentKey = nil }
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    agent.cancelInput()
                    if let tap = agent.tap { CGEvent.tapEnable(tap:tap,enable:true) }
                } else if type != .keyDown {
                    agent.cancelInput()
                } else if !agent.paused && agent.process(event) { return nil }
                return Unmanaged.passUnretained(event)
            },userInfo:Unmanaged.passUnretained(self).toOpaque())
        if let tap {
            CFRunLoopAddSource(CFRunLoopGetMain(),CFMachPortCreateRunLoopSource(nil,tap,0),.commonModes)
            CGEvent.tapEnable(tap:tap,enable:true)
            retry?.invalidate()
        }
    }
    func status() {
        let symbol = tap == nil ? "exclamationmark.circle" : paused ? "pause.circle" : "face.smiling"
        let label = tap == nil ? "Emojio needs Accessibility access" : paused ? "Emojio paused" : "Emojio"
        let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.title = icon == nil ? "Emojio" : ""
        item.button?.toolTip = label
        item.button?.setAccessibilityLabel(label)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        @discardableResult
        func add(_ label: String, _ symbol: String, _ action: Selector?) -> NSMenuItem {
            let entry = menu.addItem(withTitle: label, action: action, keyEquivalent: "")
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            entry.target = self
            return entry
        }
        let title = tap == nil ? "Emojio needs permission" : paused ? "Emojio paused" : "Emojio"
        if #available(macOS 14.0, *) {
            menu.addItem(.sectionHeader(title: title))
        } else {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        }
        if tap == nil {
            add("Allow Accessibility…", "hand.raised", #selector(authorize))
        }
        add(paused ? "Resume" : "Pause", paused ? "play" : "pause", #selector(toggle))
        if let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier {
            let enable = excluded.contains(id)
            let label = (enable ? "Enable in " : "Disable in ") + (front.localizedName ?? id)
            add(label, enable ? "checkmark.circle" : "nosign", #selector(exclude(_:))).representedObject = id
        }
        menu.addItem(.separator())
        add("Edit shortcuts…", "square.and.pencil", #selector(edit))
        add("Reload shortcuts", "arrow.clockwise", #selector(reload))
        add("Forget recent choices", "clock.arrow.circlepath", #selector(forget))
        menu.addItem(.separator())
        let loginItem = add("Open at login", "power", #selector(login))
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        add("How to use Emojio…", "questionmark.circle", #selector(guide))
        menu.addItem(.separator())
        add("Quit Emojio", "power.circle", #selector(quit)).keyEquivalent = "q"
    }
    @objc func guide() {
        let alert = NSAlert()
        alert.messageText = "Type a colon to start"
        alert.informativeText = """
        In a text field, type :sob: to insert a crying face. Try :pi: for π.

        For suggestions, type :sku and use the arrow keys to choose. Press Tab to insert or Esc to keep your text.

        Emojio learns from your choices. If you often pick :pensive:, typing :pen can highlight it first. Type :pen: to get the pen every time.
        """
        if tap == nil {
            alert.informativeText += "\n\nAllow Accessibility access to enable shortcuts."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Later")
        } else {
            alert.addButton(withTitle: "Done")
        }
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn && tap == nil { authorize() }
    }
    @objc func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { SMAppService.openSystemSettingsLoginItems() }
    }
    @objc func toggle() { cancelInput(); paused.toggle(); status() }
    @objc func exclude(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if excluded.remove(id) == nil { excluded.insert(id) }
        prefs.set(Array(excluded),forKey:"excluded")
        cancelInput()
    }
    @objc func edit() {
        do {
            try FileManager.default.createDirectory(at:config.deletingLastPathComponent(),withIntermediateDirectories:true)
            if !FileManager.default.fileExists(atPath:config.path) {
                try "{\n  \"my_pi\": \"π\"\n}\n".write(to:config,atomically:true,encoding:.utf8)
            }
            NSWorkspace.shared.open([config],withApplicationAt:URL(fileURLWithPath:"/System/Applications/TextEdit.app"),configuration:NSWorkspace.OpenConfiguration())
        } catch { NSSound.beep() }
    }
    @objc func reload() { cancelInput(); catalog = Catalog(path:resource,custom:aliases(),defaults:prefs) }
    @objc func forget() { prefs.removeObject(forKey:"recent"); reload() }
    @objc func quit() { cancelInput(); app.terminate(nil) }
    @objc func cancelInput() {
        lastWordPID = nil
        selectedAllPID = nil
        clearedPID = nil
        endComposition(literal:true)
        afterSpace = false
        if undo != nil { clear() }
    }
    func clear() {
        expiry?.invalidate()
        undo = nil
        revision += 1
        picker.hide()
    }
    func expire() {
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval:12,repeats:false) { [weak self] _ in self?.clear() }
    }
    func process(_ event:CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == Agent.outputTag { return false }
        let destination = pid_t(truncatingIfNeeded:event.getIntegerValueField(.eventTargetUnixProcessID))
        let spaced = afterSpace || clearedPID == destination
        let selectedAll = selectedAllPID == destination
        selectedAllPID = nil
        clearedPID = nil
        afterSpace = false
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        guard event.flags.intersection([.maskCommand,.maskControl,.maskAlternate]).isEmpty,
              !IsSecureEventInputEnabled() else {
            cancelInput()
            if !IsSecureEventInputEnabled(), key == 0, event.flags.contains(.maskCommand),
               event.flags.intersection([.maskShift,.maskAlternate,.maskControl]).isEmpty {
                selectedAllPID = destination
            }
            return false
        }
        if selectedAll && (key == 51 || key == 117) { clearedPID = destination }
        // CGEvent can have an empty Unicode payload for real key codes.
        // AppKit resolves the keyboard layout and Shift (including Shift + ;).
        let chars = NSEvent(cgEvent:event)?.characters?.utf16
        let ch = chars?.count == 1 ? chars?.first ?? 0 : 0
        afterSpace = ch == 32 || ch == 13 || ch == 9
        let last = lastWordPID
        lastWordPID = ch >= 32 && ch != 127 && !(0xf700...0xf8ff).contains(ch) && key != 51 && key != 117 && !afterSpace && ![40,91,123,34,39].contains(ch) ? destination : nil
        guard composition != nil || undo != nil || ch == 58 else { return false }
        // Direct-to-app input can bypass the session tap. Use the actual
        // recipient, never the foreground app as a substitute for another PID.
        let recipient = destination > 0 ? NSRunningApplication(processIdentifier:destination) : NSWorkspace.shared.frontmostApplication
        guard let recipient, !recipient.isTerminated,
              !excluded.contains(recipient.bundleIdentifier ?? ""),
              let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let kind = TISGetInputSourceProperty(source,kTISPropertyInputSourceType),
              (Unmanaged<CFString>.fromOpaque(kind).takeUnretainedValue() as String) == (kTISTypeKeyboardLayout as String)
              else { cancelInput(); return false }
        if let (start,glyph,original) = undo {
            clear()
            if key == 51, let target = Target(recipient), target.matches(start,glyph) {
                return target.replace(glyph,with:original) != .untouched
            }
        }
        if composition == nil && last == destination { return false }
        return compose(event,recipient:recipient,key:key,ch:ch,spaced:spaced)
    }
}

#if FIELD_TEST
runFieldTests()
#else
let agent = Agent()
app.setActivationPolicy(.accessory)
app.delegate = agent
app.run()
#endif
