import AppKit

final class Desktop {
    var source = CGEventSource(stateID:.hidSystemState)
    var voice = Voice.fn
    var post: (CGEvent)->Void = { $0.post(tap:.cghidEventTap) }
    var pause: ()->Void = {}
    private var flags = CGEventFlags()
    private var lastClick = -1.0, lastPoint = CGPoint.zero
    private var clicks: Int64 = 1
    private var rightDown = false
    private func key(_ code:UInt16,_ modifiers:CGEventFlags = []) {
        for down in [true,false] {
            guard let e = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:down) else { continue }
            e.flags = modifiers.union(flags); post(e)
        }
    }
    private func modifier(_ code:UInt16,_ mask:CGEventFlags,_ down:Bool) {
        if down { flags.insert(mask) } else { flags.remove(mask) }
        guard let e = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:down) else { return }
        e.type = .flagsChanged; e.flags = flags; post(e)
    }
    func apply(_ event:Output) {
        switch event {
        case .pause: pause()
        case .enter: key(36)
        case .arrow(let d):
            if let code = [PadKey.left:123,.right:124,.down:125,.up:126][d] { key(UInt16(code)) }
        case .hold(.shift,let down): modifier(56,.maskShift,down)
        case .hold(.voice,let down):
            modifier(voice.code,voice == .fn ? .maskSecondaryFn : voice == .control ? .maskControl : .maskAlternate,down)
        case .hold(let a,let down):
            guard a == .click || a == .context, let point = CGEvent(source:nil)?.location else { return }
            let left = a == .click
            if !left { rightDown = down }
            if left && down {
                let t = ProcessInfo.processInfo.systemUptime
                clicks = t-lastClick < NSEvent.doubleClickInterval && hypot(point.x-lastPoint.x,point.y-lastPoint.y)<5 ? min(clicks+1,3) : 1
                lastClick = t; lastPoint = point
            }
            let type: CGEventType = left ? (down ? .leftMouseDown : .leftMouseUp) : (down ? .rightMouseDown : .rightMouseUp)
            if let e = CGEvent(mouseEventSource:source,mouseType:type,mouseCursorPosition:point,mouseButton:left ? .left : .right) {
                e.setIntegerValueField(.mouseEventClickState,value:left ? clicks : 1); e.flags = flags; post(e)
            }
        case .motion(let dx,let dy,let drag):
            guard let point = CGEvent(source:nil)?.location else { return }
            let to = CGPoint(x:point.x+CGFloat(dx),y:point.y+CGFloat(dy))
            let type:CGEventType = drag ? .leftMouseDragged : rightDown ? .rightMouseDragged : .mouseMoved
            if let e = CGEvent(mouseEventSource:source,mouseType:type,mouseCursorPosition:to,mouseButton: rightDown && !drag ? .right : .left) {
                e.setIntegerValueField(.mouseEventDeltaX,value:Int64(dx))
                e.setIntegerValueField(.mouseEventDeltaY,value:Int64(dy))
                e.flags = flags; post(e)
            }
        case .wheel(let dx,let dy):
            if let e = CGEvent(scrollWheelEvent2Source:source,units:.pixel,wheelCount:2,wheel1:Int32(dy),wheel2:Int32(dx),wheel3:0) {
                e.flags = flags; post(e)
            }
        case .tap(let a):
            switch a {
            case .tab: key(48)
            case .backTab: key(48,.maskShift)
            case .escape: key(53)
            case .back: key(51)
            case .space: key(49)
            case .copy: key(8,.maskCommand)
            case .paste: key(9,.maskCommand)
            case .cut: key(7,.maskCommand)
            case .undo: key(6,.maskCommand)
            case .select: key(0,.maskCommand)
            case .save: key(1,.maskCommand)
            case .apps: key(48,.maskCommand)
            case .find: key(3,.maskCommand)
            case .newTab: key(17,.maskCommand)
            case .search: key(49,.maskCommand)
            case .next: key(48,.maskControl)
            case .prev: key(48,[.maskControl,.maskShift])
            default: break
            }
        }
    }
}
