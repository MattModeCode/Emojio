import AppKit
import Carbon

// Some editors expose a focus identity but no usable selection or writable
// text range. Compose in the picker, so we never guess how many keys to erase.
struct Composition {
    let app:NSRunningApplication
    let field:AXUIElement
    var start:Target?
    var text = ":"
    var hits:[Hit]
    var index = 0
    var composer = Composer()
    // Keep terminal input out of learning and AX writes, including terminal
    // prompts that do not report macOS secure input.
    var permitsHistory:Bool { app.bundleIdentifier != "com.apple.Terminal" }

    static func focused(_ app:NSRunningApplication) -> AXUIElement? {
        guard !IsSecureEventInputEnabled(), !app.isTerminated else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.035)
        var focused = read(root,kAXFocusedUIElementAttribute)
        if focused == nil {
            // Electron can lazily expose its AX tree to assistive applications.
            var supported:DarwinBoolean = false
            let attribute = "AXManualAccessibility" as CFString
            if AXUIElementIsAttributeSettable(root,attribute,&supported) == .success, supported.boolValue,
               AXUIElementSetAttributeValue(root,attribute,kCFBooleanTrue) == .success {
                focused = read(root,kAXFocusedUIElementAttribute)
            }
        }
        guard let obj = focused,
              CFGetTypeID(obj) == AXUIElementGetTypeID() else { return nil }
        let field = obj as! AXUIElement
        AXUIElementSetMessagingTimeout(field,0.035)
        guard let role = read(field,kAXRoleAttribute) as? String,
              ["AXTextArea","AXTextField","AXComboBox","AXSearchField"].contains(role),
              read(field,kAXSubroleAttribute) as? String != "AXSecureTextField",
              read(field,"AXProtectedContent") as? Bool != true else { return nil }
        return field
    }
    var valid:Bool {
        guard let current = Self.focused(app) else { return false }
        return CFEqual(field,current)
    }
    static func write(_ string:String, to event:CGEvent) {
        let units = Array(string.utf16)
        event.flags = []
        event.setIntegerValueField(.keyboardEventKeycode,value:0)
        event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
    }
    func flush(_ proxy:CGEventTapProxy?, before key:CGEvent?) {
        guard valid else { return }
        if let proxy, let key, [0,Int64(app.processIdentifier)].contains(key.getIntegerValueField(.eventTargetUnixProcessID)),
           let literal = key.copy() {
            // Preserve the directed event's window and routing information.
            Self.write(text,to:literal)
            literal.setIntegerValueField(.eventSourceUserData,value:Agent.outputTag)
            literal.tapPostEvent(proxy)
            return
        }
        for down in [true,false] {
            guard let event = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:down) else { return }
            Self.write(text,to:event)
            event.setIntegerValueField(.eventSourceUserData,value:Agent.outputTag)
            event.postToPid(app.processIdentifier)
        }
    }
}

extension Agent {
    static let outputTag:Int64 = 0x454d4f4a494f
    func endComposition(literal:Bool) {
        guard let session = composition else { return }
        composition = nil
        clear()
        if literal { session.flush(activeProxy,before:currentKey) }
    }
    func display(_ session:Composition) {
        composition = session
        revision += 1
        let id = revision
        DispatchQueue.main.async { [weak self] in
            guard let self, id == self.revision else { return }
            self.picker.show(session.hits,at:self.compositionPoint,query:session.text)
            if session.index != 0 { self.picker.move(session.index) }
        }
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval:12,repeats:false) { [weak self] _ in
            self?.endComposition(literal:true)
        }
    }
    func compose(_ event:CGEvent, recipient:NSRunningApplication, key:Int64, ch:UInt16, spaced:Bool) -> Bool {
        guard var session = composition else {
            guard ch == 58, let field = Composition.focused(recipient) else { return false }
            let target = recipient.bundleIdentifier == "com.apple.Terminal" ? nil : Target(recipient,field:field)
            if !spaced, let target, let preceding = target.before(1)?.first,
               !preceding.isWhitespace && !"([{\"'\u{feff}\u{200b}".contains(preceding) { return false }
            compositionPoint = target?.point ?? NSEvent.mouseLocation
            var session = Composition(app:recipient,field:field,start:target,hits:catalog.search(""))
            _ = session.composer.type(":",boundary:true)
            display(session)
            return true
        }
        guard session.app.processIdentifier == recipient.processIdentifier, session.valid else {
            endComposition(literal:false)
            return false
        }
        if key == 51 {
            session.composer.backspace()
            session.text.removeLast()
            if session.text.isEmpty { endComposition(literal:false); return true }
        } else if (key == 125 || key == 126) && !session.hits.isEmpty && !event.flags.contains(.maskShift) && !(event.flags.contains(.maskSecondaryFn) && !event.flags.contains(.maskNumericPad)) {
            session.index = (session.index + (key == 125 ? 1 : -1) + session.hits.count) % session.hits.count
            display(session)
            return true
        } else if ch == 58 || (key == 48 && !event.flags.contains(.maskShift) && !session.hits.isEmpty) {
            let name = ch == 58 ? (session.composer.query ?? "") : session.hits[session.index].name
            let result = catalog.exact(name)
            Composition.write(result ?? session.text + ":",to:event)
            if result != nil && session.permitsHistory { catalog.learn(name) }
            endComposition(literal:false)
            if let result, let start = session.start, session.permitsHistory {
                undo = (start,result,session.text + (ch == 58 ? ":" : ""))
                expire()
            }
            return false
        } else if session.text.count <= 128, ch < 128, let scalar = UnicodeScalar(Int(ch)), Composer.valid(Character(scalar)) {
            _ = session.composer.type(Character(scalar),boundary:false)
            session.text.append(Character(scalar))
        } else {
            if key == 53 || (ch >= 32 && ch < 127) {
                let suffix = key == 53 ? "" : String(UnicodeScalar(ch)!)
                Composition.write(session.text + suffix,to:event)
                endComposition(literal:false)
            } else { endComposition(literal:true) }
            return false
        }
        session.hits = catalog.search(session.composer.query ?? "")
        session.index = 0
        display(session)
        return true
    }
}
