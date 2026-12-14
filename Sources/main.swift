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
    var composition:Composition?
    var compositionPoint = NSPoint.zero
    var lastWordPID:pid_t?
    var selectedAllPID:pid_t?
    var clearedPID:pid_t?
    var anchor:Target?
    var token = ""
    var undo:(Target,String,String)?
    var tap:CFMachPort?
    var activeProxy:CGEventTapProxy?
    var currentKey:CGEvent?
    var suggestions = [Hit]()
    var selectedIndex = 0
    var revision = 0
    var afterSpace = false
    var pending: PendingEdit?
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
        pending = nil
        if anchor != nil || undo != nil { clear() }
    }
    func clear() {
        expiry?.invalidate()
        composer.cancel()
        token = ""
        anchor = nil
        undo = nil
        revision += 1
        suggestions = []
        selectedIndex = 0
        picker.hide()
    }
    func expire() {
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval:12,repeats:false) { [weak self] _ in self?.clear() }
    }
    func refresh(_ target:Target) {
        suggestions = catalog.search(composer.query ?? "")
        selectedIndex = 0
        draw(target)
    }
    func draw(_ target:Target) {
        revision += 1
        let version = revision
        DispatchQueue.main.async { [weak self] in
            guard let self, version == self.revision else { return }
            self.picker.show(self.suggestions,at:target.point)
            if self.selectedIndex != 0 { self.picker.move(self.selectedIndex) }
        }
    }
    // TextEdit may batch directed events before publishing the new AX range.
    // Coalesce adjacent shortcuts, then compare the entire literal range once.
    struct PendingEdit {
        let start:Target
        let recipient:NSRunningApplication
        var literal:String
        var names:[String]
        var result:String
        var original:String
        var glyph:String
        var trailing = 0
        var spaces = 0
        var earlier:[PendingEdit] = []
    }
    var generation = 0
    func scheduleEdit(retries:Int = 2) {
        generation += 1
        let id = generation
        DispatchQueue.main.asyncAfter(deadline:.now()+0.055) { [weak self] in
            guard let self, self.generation == id else { return }
            self.finishEdit(retries:retries)
        }
    }
    func finishEdit(retries:Int = 0) {
        guard let edit = pending else { return }
        pending = nil
        guard !paused, edit.start.stillFocused, !excluded.contains(edit.recipient.bundleIdentifier ?? ""),
              let current = Target(edit.recipient), CFEqual(current.field,edit.start.field) else { return }
        let end = current.offset(-edit.trailing)
        if retries > 0, end.position >= edit.start.position,
           end.position < edit.start.position + edit.literal.utf16.count {
            pending = edit
            scheduleEdit(retries:retries-1)
            return
        }
        guard end.position == edit.start.position + edit.literal.utf16.count else { return }
        // Work left to right. Only lengths cross the gaps between shortcuts.
        // Recheck the live caret before each write in case focus or text changed.
        var delta = 0
        for part in edit.earlier + [edit] {
            let start = part.start.offset(delta)
            let stop = start.offset(part.literal.utf16.count)
            let tail = current.position + delta - stop.position
            guard tail >= 0, let live = Target(edit.recipient), CFEqual(live.field,start.field),
                  live.position == current.position + delta, stop.matches(start,part.literal),
                  start.boundary, stop.replace(part.literal,with:part.result,trailing:tail) == .committed
                  else { return }
            for name in part.names { catalog.learn(name) }
            delta += part.result.utf16.count - part.literal.utf16.count
            if tail == 0 {
                undo = (edit.start.offset(edit.literal.utf16.count + delta - edit.glyph.utf16.count),
                        edit.glyph,edit.original)
                expire()
            }
        }
        if let next = anchor, next.pid == current.pid { anchor = next.offset(delta) }
    }
    func queue(_ start:Target,_ recipient:NSRunningApplication,_ literal:String,
               _ name:String,_ glyph:String,_ original:String) {
        if var edit = pending, edit.spaces > 0, edit.trailing == edit.spaces + token.utf16.count,
           edit.names.count < 16, CFEqual(start.field,edit.start.field) {
            let separator = String(repeating:" ",count:edit.spaces)
            edit.literal += separator + literal
            edit.result += separator + glyph
            edit.names.append(name)
            edit.glyph = glyph
            edit.original = original
            edit.trailing = 0
            edit.spaces = 0
            pending = edit
        } else {
            var next = PendingEdit(start:start,recipient:recipient,literal:literal,names:[name],
                                   result:glyph,original:original,glyph:glyph)
            if var previous = pending, CFEqual(start.field,previous.start.field),
               start.position >= previous.start.position + previous.literal.utf16.count {
                next.earlier = previous.earlier
                previous.earlier = []
                next.earlier.append(previous)
            }
            pending = next
        }
        scheduleEdit()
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
        guard composition != nil || pending != nil || anchor != nil || undo != nil || ch == 58 else { return false }
        // Direct-to-app input can bypass the session tap. Use the actual
        // recipient, never the foreground app as a substitute for another PID.
        let recipient = destination > 0 ? NSRunningApplication(processIdentifier:destination) : NSWorkspace.shared.frontmostApplication
        guard let recipient, !recipient.isTerminated,
              !excluded.contains(recipient.bundleIdentifier ?? ""),
              let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let kind = TISGetInputSourceProperty(source,kTISPropertyInputSourceType),
              (Unmanaged<CFString>.fromOpaque(kind).takeUnretainedValue() as String) == (kTISTypeKeyboardLayout as String)
              else { cancelInput(); return false }
        if composition != nil || Composition.supports(recipient) {
            if let (start,glyph,original) = undo {
                clear()
                if key == 51, let target = Target(recipient), target.matches(start,glyph) {
                    return target.replace(glyph,with:original) != .untouched
                }
            }
            if anchor != nil || pending != nil { cancelInput() }
            if composition == nil && last == destination { return false }
            return compose(event,recipient:recipient,key:key,ch:ch,spaced:spaced)
        }
        if let edit = pending {
            if edit.start.pid != recipient.processIdentifier || edit.trailing > 160 {
                cancelInput()
            } else if ch == 58 && anchor == nil && edit.earlier.count >= 15 {
                // Bound the number of separate ranges in one burst.
                finishEdit()
            } else if anchor != nil && (key == 48 || ch == 58 || key == 125 || key == 126) {
                // Completion and selection keys are handled below.
            } else if (32...126).contains(ch) {
                if ch == 32 && edit.trailing == edit.spaces { pending?.spaces += 1 }
                pending?.trailing += 1
                scheduleEdit()
            } else { finishEdit() }
        }
        if let (start,glyph,original) = undo {
            clear()
            if key == 51,let target = Target(recipient),target.matches(start,glyph) {
                return target.replace(glyph,with:original) != .untouched
            }
        }
        if anchor == nil {
            guard ch == 58,let target = Target(recipient) else { return false }
            if let edit = pending, spaced, edit.trailing > 1,
               CFEqual(edit.start.field,target.field) {
                anchor = edit.start.offset(edit.literal.utf16.count + edit.trailing - 1)
            } else if target.boundary { anchor = target }
            else if spaced && recipient.bundleIdentifier == "com.apple.TextEdit" { anchor = target.offset(1) }
            else { return false }
            token = ":"
            _ = composer.type(":",boundary:true)
            refresh(target)
            expire()
            return false
        }
        guard let start = anchor,let target = Target(recipient), CFEqual(target.field,start.field),
              (recipient.bundleIdentifier == "com.apple.TextEdit" || target.matches(start,token)) else { cancelInput(); return false }
        expire()
        if key == 53 { let visible = !suggestions.isEmpty; clear(); return visible }
        if (key == 125 || key == 126) && !suggestions.isEmpty {
            if event.flags.contains(.maskShift) || (event.flags.contains(.maskSecondaryFn) && !event.flags.contains(.maskNumericPad)) { clear(); return false }
            selectedIndex = (selectedIndex + (key == 125 ? 1 : -1) + suggestions.count) % suggestions.count
            draw(target)
            return true
        }
        if key == 48 || ch == 58 {
            let name = key == 48 ? (suggestions.isEmpty ? nil : suggestions[selectedIndex].name) : composer.query
            let original = token + (ch == 58 ? ":" : "")
            defer { if undo == nil { clear() } }
            guard !((key == 48) && event.flags.contains(.maskShift)),
                  let name, let glyph = catalog.exact(name) else {
                if pending != nil {
                    pending?.trailing += 1
                    scheduleEdit()
                }
                return false
            }
            if recipient.bundleIdentifier == "com.apple.TextEdit",
               !recipient.isActive || pending != nil || !target.matches(start,token) {
                queue(start,recipient,token + (key == 48 ? "\t" : ":"),name,glyph,original)
                return false
            }
            guard target.matches(start,token), start.boundary else { return false }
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
        } else if ch > 0, ch < 128, let scalar = UnicodeScalar(Int(ch)), Composer.valid(Character(scalar)) {
            _ = composer.type(Character(scalar),boundary:false)
            token.append(Character(scalar))
        } else { clear(); return false }
        if composer.query != nil { refresh(target) }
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
