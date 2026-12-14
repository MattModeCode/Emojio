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
        func reset() {
            agent.cancelInput()
            text.string = ""
            text.setSelectedRange(NSRange(location:0,length:0))
        }
        // No injected Unicode. Resolve Shift-semicolon through the active US layout.
        let colon = CGEvent(keyboardEventSource:nil,virtualKey:41,keyDown:true)!
        colon.flags = .maskShift
        if NSEvent(cgEvent:colon)?.characters == ":" {
            precondition(!agent.process(colon))
            text.insertText(":",replacementRange:text.selectedRange())
            type("so\t")
            precondition(text.string == "😭")
            reset()
        } else { print("Skipped Shift-semicolon on a non-US layout") }

        // Simulate TextEdit publishing the literal only after the callback.
        let recipient = NSRunningApplication.current
        func queuePi() {
            agent.queue(Target(recipient)!,recipient,":pi:","pi","π",":pi:")
            text.insertText(":pi:",replacementRange:text.selectedRange())
        }
        queuePi()
        type(" x")
        agent.finishEdit()
        precondition(text.string == "π x" && text.selectedRange().location == 3)
        reset()
        queuePi()
        type("  :so")
        agent.queue(Target(recipient)!.offset(-3),recipient,":so\t","sob","😭",":so")
        text.insertText("\t",replacementRange:text.selectedRange())
        agent.clear()
        agent.finishEdit()
        precondition(text.string == "π  😭")
        precondition(key(51,"\u{7f}") && text.string == "π  :so")
        reset()
        queuePi()
        let selection = NSRange(location:1,length:2)
        text.setSelectedRange(selection)
        agent.finishEdit()
        precondition(text.string == ":pi:" && text.selectedRange() == selection)
        reset()
        queuePi()
        text.string = ":no:"
        text.setSelectedRange(NSRange(location:4,length:0))
        agent.finishEdit()
        precondition(text.string == ":no:")
        reset()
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
        win.contentView = text
        win.makeFirstResponder(text)
        reset()
        queuePi()
        win.contentView = other
        win.makeFirstResponder(other)
        other.insertText(":pi:",replacementRange:other.selectedRange())
        agent.finishEdit()
        precondition(other.string == ":pi:" && text.string == ":pi:")
        print("Passed AppKit replacement, delayed edits, undo, navigation, escape, cursor and focus checks")
        app.terminate(nil)
    }
    app.run()
}
