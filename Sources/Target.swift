import AppKit
import Carbon

func read(_ element:AXUIElement,_ key:String) -> CFTypeRef? {
    var value:CFTypeRef?
    guard AXUIElementCopyAttributeValue(element,key as CFString,&value) == .success else { return nil }
    return value
}

struct Target {
    let field: AXUIElement
    let position: Int
    let pid: pid_t
    private let recipient: NSRunningApplication
    private let wasActive: Bool

    init?(_ app:NSRunningApplication,field focused:AXUIElement? = nil) {
        recipient = app
        wasActive = app.isActive
        pid = app.processIdentifier
        guard let element = focused ?? Composition.focused(app) else { return nil }
        field = element
        guard let selection = read(field,kAXSelectedTextRangeAttribute),
              CFGetTypeID(selection) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue,.cfRange,&range), range.length == 0,
              range.location >= 0 else { return nil }
        position = range.location
    }
    func range(_ length:Int) -> AXValue {
        var r = CFRange(location:position-length,length:length)
        return AXValueCreate(.cfRange,&r)!
    }
    func before(_ length:Int) -> String? {
        guard position >= length else { return nil }
        var value:CFTypeRef?
        AXUIElementCopyParameterizedAttributeValue(field,kAXStringForRangeParameterizedAttribute as CFString,
                                                    range(length),&value)
        return value as? String
    }
    var point:NSPoint {
        var value:CFTypeRef?
        AXUIElementCopyParameterizedAttributeValue(field,kAXBoundsForRangeParameterizedAttribute as CFString,
                                                    range(0),&value)
        var rect = CGRect.zero
        if let value, CFGetTypeID(value) == AXValueGetTypeID(),
           AXValueGetValue(value as! AXValue,.cgRect,&rect), !rect.isNull, rect.height > 0,
           let screen = NSScreen.screens.first {
            return NSPoint(x:rect.minX,y:screen.frame.maxY-rect.maxY)
        }
        return NSEvent.mouseLocation
    }
    func matches(_ start:Target,_ token:String) -> Bool {
        pid == start.pid && CFEqual(field,start.field) && position == start.position+token.utf16.count
            && before(token.utf16.count)?.utf16.elementsEqual(token.utf16) == true
    }
    var stillFocused: Bool {
        guard !recipient.isTerminated, recipient.isActive == wasActive, !IsSecureEventInputEnabled() else { return false }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.035)
        guard let focused = read(root,kAXFocusedUIElementAttribute) else { return false }
        return CFEqual(field,focused)
    }
    func replace(_ token:String, with text:String) -> Replacement {
        var writable:DarwinBoolean = false
        guard stillFocused,
              AXUIElementIsAttributeSettable(field,kAXSelectedTextAttribute as CFString,&writable) == .success,
              writable.boolValue else { return .untouched }
        let selection = kAXSelectedTextRangeAttribute as CFString
        let value = kAXSelectedTextAttribute as CFString
        let result = AXUIElementSetAttributeValue(field,selection,range(token.utf16.count))
        if result == .success, read(field,kAXSelectedTextAttribute) as? String == token,
           stillFocused,
           AXUIElementSetAttributeValue(field,value,text as CFString) == .success {
            return .committed
        }
        // A timed-out write might have succeeded. Never forward Delete or
        // a closing colon into a selection we may have left behind.
        if read(field,kAXSelectedTextAttribute) as? String == token {
            AXUIElementSetAttributeValue(field,selection,range(0))
        }
        guard stillFocused, let current = Target(recipient), CFEqual(field,current.field),
              current.position == position, current.before(token.utf16.count) == token
        else { return .uncertain }
        return .untouched
    }
}
