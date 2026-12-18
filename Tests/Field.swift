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
        func makeKey(_ code:CGKeyCode,_ c:Character,flags:CGEventFlags = []) -> CGEvent {
            let event = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:true)!
            event.flags = flags
            var u = c.utf16.first!
            event.keyboardSetUnicodeString(stringLength:1,unicodeString:&u)
            return event
        }
        func key(_ code:CGKeyCode,_ c:Character,flags:CGEventFlags = []) -> Bool {
            agent.process(makeKey(code,c,flags:flags))
        }
        func type(_ input:String) {
            for c in input {
                let event = makeKey(c == "\u{1b}" ? 53 : c == "\t" ? 48 : (c == ":" ? 41 : 1),c)
                if !agent.process(event), let output = NSEvent(cgEvent:event)?.characters {
                    text.insertText(output,replacementRange:text.selectedRange())
                }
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
            precondition(agent.process(colon))
            type("so\t")
            precondition(text.string == "😭")
            reset()
        } else { print("Skipped Shift-semicolon on a non-US layout") }

        // Undo must fail closed if the selection, text or field changes.
        type(":pi:")
        text.setSelectedRange(NSRange(location:0,length:1))
        precondition(!key(51,"\u{7f}") && text.string == "π")
        reset()
        type(":pi:")
        text.string = "x"
        text.setSelectedRange(NSRange(location:1,length:0))
        precondition(!key(51,"\u{7f}") && text.string == "x")
        reset()
        type(":sob: :sku\t :pi:")
        precondition(text.string == "😭 💀 π")
        precondition(key(51,"\u{7f}") && text.string == "😭 💀 :pi:")
        type(" :arrow")
        precondition(key(125,"\u{f701}"))
        type("\t")
        precondition(text.string.hasSuffix(" ←"))
        type(" :lam")
        type("\u{1b}")
        type("bda:")
        precondition(text.string.hasSuffix(" :lambda:"))
        let other = NSTextView(frame:text.bounds)
        other.string = ":pi:"
        reset()
        // Exercise the same handler as every app, with no client overrides.
        func consume(_ input:String) {
            for c in input {
                precondition(key(c == ":" ? 41 : 1,c), "did not consume \(c) in \(input)")
            }
            precondition(text.string.isEmpty)
        }
        func output(_ code:CGKeyCode,_ c:Character,_ expected:String) {
            let event = makeKey(code,c)
            precondition(!agent.process(event))
            precondition(NSEvent(cgEvent:event)?.characters == expected, "expected \(expected)")
            precondition(agent.composition == nil && text.string.isEmpty)
        }
        consume(":pen")
        precondition(agent.composition?.hits.first?.name == "pen")
        output(53,"\u{1b}",":pen")
        reset()
        consume(":pensive")
        output(41,":","😔")
        reset()
        consume(":pens")
        output(48,"\t","😔")
        reset()
        consume(":pen")
        precondition(agent.composition?.index == 0 && agent.composition?.hits.first?.name == "pensive")
        output(48,"\t","😔")
        reset()
        consume(":pen")
        precondition(key(125,"\u{f701}"))
        output(48,"\t","🖊️")
        reset()
        consume(":pen")
        output(41,":","🖊️")
        reset()
        agent.forget()
        consume(":pen")
        output(48,"\t","🖊️")
        reset()
        consume(":sob")
        output(41,":","😭")
        reset()
        consume(":sku")
        output(48,"\t","💀")
        reset()
        consume(":lam")
        output(53,"\u{1b}",":lam")
        reset()
        consume(":sox")
        precondition(key(51,"\u{7f}"))
        consume("b")
        output(41,":","😭")
        reset()
        consume(":")
        precondition(key(51,"\u{7f}") && agent.composition == nil)
        output(48,"\t","\t")
        precondition(!key(7,"x"))
        output(41,":",":")
        reset()
        consume(":sku")
        agent.endComposition(literal:false)
        output(48,"\t","\t")
        reset()
        consume(":so")
        win.contentView = other
        win.makeFirstResponder(other)
        output(48,"\t","\t")
        precondition(other.string == ":pi:")
        print("Passed AppKit replacement, composition, boundaries, undo, navigation, escape, cursor and focus checks")
        app.terminate(nil)
    }
    app.run()
}
