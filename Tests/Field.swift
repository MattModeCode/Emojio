import AppKit

// Drive the production event handler and AX adapter against our own NSTextView.
// No global event tap, login item, external document or pasteboard access.
func runFieldTests() {
    prefs.removePersistentDomain(forName:"EmojioFieldTests")
    let agent = Agent()
    app.setActivationPolicy(.regular)
    let win = NSWindow(contentRect:NSRect(x:300,y:300,width:500,height:220),
                       styleMask:[.titled,.closable],backing:.buffered,defer:false)
    let text = NSTextView(frame:win.contentView!.bounds)
    win.title = "Emojio field tests"
    win.contentView = text
    win.makeKeyAndOrderFront(nil)
    win.makeFirstResponder(text)
    app.activate(ignoringOtherApps:true)
    DispatchQueue.main.asyncAfter(deadline:.now()+0.8) {
        precondition(app.isActive && Target(NSRunningApplication.current) != nil)
        func key(_ code:CGKeyCode,_ c:Character,flags:CGEventFlags = []) -> Bool {
            let event = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:true)!
            event.flags = flags
            var u = c.utf16.first!
            event.keyboardSetUnicodeString(stringLength:1,unicodeString:&u)
            return agent.process(event)
        }
        func type(_ input:String) {
            for c in input where !key(c == "\t" ? 48 : (c == ":" ? 41 : 1),c) {
                text.insertText(String(c),replacementRange:text.selectedRange())
            }
        }
        type(":sob: :sku\t :pi:")
        precondition(text.string == "😭 💀 π")
        precondition(key(51,"\u{7f}") && text.string == "😭 💀 :pi:")
        type(" :arrow")
        precondition(key(125,"\u{f701}"))
        type("\t")
        precondition(text.string.hasSuffix(" ←"))
        type(" :lam")
        precondition(key(53,"\u{1b}"))
        type("bda:")
        precondition(text.string.hasSuffix(" :lambda:"))
        type(" :sob")
        text.setSelectedRange(NSRange(location:0,length:0))
        precondition(!key(48,"\t") && text.string.hasSuffix(" :sob"))
        type(":sk")
        precondition(!key(125,"\u{f701}",flags:.maskShift))
        type(" :pi")
        let other = NSTextView(frame:text.bounds)
        win.contentView = other
        win.makeFirstResponder(other)
        precondition(!key(48,"\t") && other.string.isEmpty)
        print("Passed AppKit replacement, undo, navigation, escape, cursor and focus checks")
        app.terminate(nil)
    }
    app.run()
}
