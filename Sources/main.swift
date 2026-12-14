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
    var composer = Composer()
    var anchor:Target?
    var token = ""
    var undo:(Target,String,String)?
    var tap:CFMachPort?
    var paused = false
    var excluded = Set(prefs.stringArray(forKey:"excluded") ?? [])
    var expiry:Timer?
    var retry:Timer?

    func applicationDidFinishLaunching(_ notification:Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(clear),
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
        tap = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,
            eventsOfInterest:mask,callback:{ _,type,event,ptr in
                let agent = Unmanaged<Agent>.fromOpaque(ptr!).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    agent.clear()
                    if let tap = agent.tap { CGEvent.tapEnable(tap:tap,enable:true) }
                } else if type != .keyDown {
                    if agent.anchor != nil || agent.undo != nil { agent.clear() }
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
        item.button?.title = tap == nil ? ":!" : paused ? ":Ⅱ" : ":)"
        item.button?.toolTip = tap == nil ? "Emojio needs Accessibility access" : "Emojio"
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        func add(_ label:String,_ action:Selector?) {
            let entry = menu.addItem(withTitle:label,action:action,keyEquivalent:"")
            entry.target = self
        }
        add("Emojio  ·  Type :sob: or :sku then Tab",nil)
        if tap == nil { add("Allow Accessibility…",#selector(authorize)) }
        add(paused ? "Resume" : "Pause",#selector(toggle))
        if let front = NSWorkspace.shared.frontmostApplication,let id = front.bundleIdentifier {
            add((excluded.contains(id) ? "Enable in " : "Disable in ") + (front.localizedName ?? id),#selector(exclude(_:)))
            menu.items.last?.representedObject = id
        }
        add("Edit shortcuts…",#selector(edit))
        add("Reload shortcuts",#selector(reload))
        add("Forget recent choices",#selector(forget))
        add("Open at login",#selector(login))
        menu.items.last?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        add("Quit Emojio",#selector(quit))
    }
    @objc func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { SMAppService.openSystemSettingsLoginItems() }
    }
    @objc func toggle() { clear(); paused.toggle(); status() }
    @objc func exclude(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if excluded.remove(id) == nil { excluded.insert(id) }
        prefs.set(Array(excluded),forKey:"excluded")
        clear()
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
    @objc func reload() { clear(); catalog = Catalog(path:resource,custom:aliases(),defaults:prefs) }
    @objc func forget() { prefs.removeObject(forKey:"recent"); reload() }
    @objc func quit() { app.terminate(nil) }
    @objc func clear() {
        expiry?.invalidate()
        composer.cancel()
        token = ""
        anchor = nil
        undo = nil
        picker.hide()
    }
    func expire() {
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval:12,repeats:false) { [weak self] _ in self?.clear() }
    }
    func process(_ event:CGEvent) -> Bool {
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        guard event.flags.intersection([.maskCommand,.maskControl,.maskAlternate]).isEmpty,
              !IsSecureEventInputEnabled() else {
            if anchor != nil || undo != nil { clear() }
            return false
        }
        var ch:UniChar = 0, n = 0
        event.keyboardGetUnicodeString(maxStringLength:1,actualStringLength:&n,unicodeString:&ch)
        guard anchor != nil || undo != nil || ch == 58 else { return false }
        guard let front = NSWorkspace.shared.frontmostApplication,
              !excluded.contains(front.bundleIdentifier ?? ""),
              let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let kind = TISGetInputSourceProperty(source,kTISPropertyInputSourceType),
              (Unmanaged<CFString>.fromOpaque(kind).takeUnretainedValue() as String) == (kTISTypeKeyboardLayout as String)
              else { clear(); return false }
        if let (start,glyph,original) = undo {
            clear()
            if key == 51,let target = Target(front),target.matches(start,glyph) {
                return target.replace(glyph,with:original) != .untouched
            }
        }
        if anchor == nil {
            guard ch == 58,let target = Target(front),target.boundary else { return false }
            anchor = target
            token = ":"
            _ = composer.type(":",boundary:true)
            picker.show(catalog.search(""),at:target.point)
            expire()
            return false
        }
        guard let start = anchor,let target = Target(front),target.matches(start,token) else { clear(); return false }
        expire()
        if key == 53 { let visible = picker.panel.isVisible; clear(); return visible }
        if (key == 125 || key == 126) && picker.selected != nil {
            if event.flags.contains(.maskShift) || (event.flags.contains(.maskSecondaryFn) && !event.flags.contains(.maskNumericPad)) { clear(); return false }
            picker.move(key == 125 ? 1 : -1)
            return true
        }
        if key == 48 || ch == 58 {
            let name = key == 48 ? picker.selected?.name : composer.query
            let original = token + (ch == 58 ? ":" : "")
            defer { if undo == nil { clear() } }
            guard !((key == 48) && event.flags.contains(.maskShift)),
                  let name, let glyph = catalog.exact(name) else { return false }
            switch target.replace(token,with:glyph) {
            case .uncertain: return true
            case .untouched: return false
            case .committed: break
            }
            clear()
            catalog.learn(name)
            undo = (start,glyph,original)
            expire()
            return true
        }
        if key == 51 {
            composer.backspace()
            token.removeLast()
        } else if n == 1, ch < 128, let scalar = UnicodeScalar(Int(ch)), Composer.valid(Character(scalar)) {
            _ = composer.type(Character(scalar),boundary:false)
            token.append(Character(scalar))
        } else { clear(); return false }
        if let query = composer.query { picker.show(catalog.search(query),at:target.point) }
        else { clear() }
        return false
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
