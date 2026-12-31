import AppKit
import ApplicationServices

struct SnapGeometry {
    struct Match {
        let point:CGPoint
        let score:Double
    }
    // Keep the cursor near its intended location even on very wide text fields.
    static func match(_ box:CGRect, from p:CGPoint, radius:Double, field:Bool) -> Match? {
        guard radius > 0, box.width >= 6, box.height >= 6,
              box.width <= (field ? 1250 : 520), box.height <= (field ? 170 : 98),
              !box.isInfinite, !box.isNull else { return nil }
        let inside = box.contains(p)
        if inside && field { return nil }
        func clamp(_ v:Double,_ lo:Double,_ hi:Double)->Double { min(hi,max(lo,v)) }
        let x = clamp(p.x,box.minX,box.maxX), y = clamp(p.y,box.minY,box.maxY)
        let gap = hypot(x-p.x,y-p.y)
        guard gap <= radius else { return nil }
        let mx = min(box.width/2,field ? 7 : 11)
        let my = min(box.height/2,field ? 6 : 10)
        let q = CGPoint(x:clamp(p.x,box.minX+mx,box.maxX-mx),y:clamp(p.y,box.minY+my,box.maxY-my))
        let travel = hypot(q.x-p.x,q.y-p.y)
        guard travel >= 1.5, travel <= radius+12 else { return nil }
        return Match(point:q,score:gap+0.08*travel)
    }
}

final class Assist {
    var enabled = true
    var radius = 14.0
    var onSnap: (CGPoint,CGPoint)->Void = {_,_ in}
    var onCount: ()->Void = {}
    private let worker = DispatchQueue(label:"NS2ProDesk.hit",qos:.userInitiated)
    private var pending:DispatchWorkItem?
    private var version = 0
    private var blockedUntil = 0.0
    private var inFlight = false
    private var lastDirection = CGPoint.zero
    private var scheduled = false
    private var expected = CGPoint.zero
    private var now:Double { ProcessInfo.processInfo.systemUptime }
    func cancel(_ seconds:Double = 0) {
        version &+= 1; pending?.cancel(); pending = nil; scheduled = false
        blockedUntil = max(blockedUntil,now+seconds)
    }
    func moved(to point:CGPoint,dx:Int,dy:Int) {
        guard enabled else { return }
        cancel()
        guard now >= blockedUntil else { return }
        expected = point; lastDirection = CGPoint(x:dx,y:dy)
        scheduled = true
        schedule(0.075)
    }
    private func schedule(_ delay:Double) {
        let stamp = version
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.scheduled, self.version == stamp, self.enabled else { return }
            if self.inFlight { self.schedule(0.025); return }
            self.scheduled = false
            guard let p = CGEvent(source:nil)?.location, hypot(p.x-self.expected.x,p.y-self.expected.y) < 3,
                  !Self.buttonDown else { return }
            self.inFlight = true
            let radius = self.radius, direction = self.lastDirection, started = self.now
            let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            self.worker.async {
                let q = Self.probe(from:p, radius:radius, direction:direction)
                DispatchQueue.main.async {
                    self.inFlight = false
                    guard self.version == stamp, self.enabled, let q, self.now-started < 0.19,
                          pid == NSWorkspace.shared.frontmostApplication?.processIdentifier,
                          !Self.buttonDown, let pos = CGEvent(source:nil)?.location,
                          hypot(pos.x-p.x,pos.y-p.y)<1.5 else { return }
                    self.blockedUntil = self.now+0.32
                    self.onSnap(pos,q); self.onCount()
                }
            }
        }
        pending = task; DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:task)
    }
    private static var buttonDown:Bool {
        CGEventSource.buttonState(.combinedSessionState,button:.left) ||
        CGEventSource.buttonState(.combinedSessionState,button:.right)
    }
    // Read only role, enabled state and geometry. No window inventory, text or imagery.
    private static func attr(_ e:AXUIElement,_ name:String) -> CFTypeRef? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(e,name as CFString,&result) == .success else { return nil }
        return result
    }
    private static func target(_ root:AXUIElement,_ p:CGPoint)->(AXUIElement,Bool)? {
        var found:AXUIElement?
        guard AXUIElementCopyElementAtPosition(root,Float(p.x),Float(p.y),&found) == .success, var node = found else { return nil }
        for _ in 0..<4 {
            AXUIElementSetMessagingTimeout(node,0.023)
            guard let role = attr(node,kAXRoleAttribute) as? String else { return nil }
            let field = ["AXTextField","AXTextArea","AXComboBox","AXSearchField"].contains(role)
            if field || ["AXButton","AXLink","AXMenuButton","AXPopUpButton","AXCheckBox","AXRadioButton","AXTab","AXSwitch","AXDisclosureTriangle"].contains(role) {
                if (attr(node,kAXEnabledAttribute) as? Bool) == false { return nil }
                return (node,field)
            }
            guard ["AXStaticText","AXImage","AXGroup","AXUnknown","AXHeading"].contains(role),
                  let parent = attr(node,kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            node = parent as! AXUIElement
        }
        return nil
    }
    private static func bounds(_ node:AXUIElement)->CGRect? {
        var position = CGPoint.zero, size = CGSize.zero
        guard let x = attr(node,kAXPositionAttribute), let y = attr(node,kAXSizeAttribute),
              CFGetTypeID(x) == AXValueGetTypeID(), CFGetTypeID(y) == AXValueGetTypeID(),
              AXValueGetValue(x as! AXValue,.cgPoint,&position),
              AXValueGetValue(y as! AXValue,.cgSize,&size) else { return nil }
        return CGRect(origin:position,size:size)
    }
    static func probe(from p:CGPoint,radius r:Double,direction:CGPoint)->CGPoint? {
        let root = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(root,0.025)
        let start = ProcessInfo.processInfo.systemUptime
        var best:(AXUIElement,SnapGeometry.Match)?
        let distance = max(1,hypot(direction.x,direction.y))
        let a = r*0.70
        let offsets:[(Double,Double)] = [(0,0),(r*direction.x/distance,r*direction.y/distance),
            (r,0),(-r,0),(0,r),(0,-r),(a,a),(-a,a),(a,-a),(-a,-a)]
        for (i,d) in offsets.enumerated() {
            if ProcessInfo.processInfo.systemUptime-start > 0.125 { break }
            let point = CGPoint(x:p.x+d.0,y:p.y+d.1)
            guard let (node,field) = target(root,point), let box = bounds(node) else { continue }
            let candidate = SnapGeometry.match(box,from:p,radius:r,field:field)
            if i == 0 && box.contains(p) {
                guard let candidate else { return nil }
                best = (node,candidate); break
            }
            if let candidate, candidate.score < (best?.1.score ?? .infinity) { best = (node,candidate) }
        }
        guard let (node,match) = best, let (other,_) = target(root,match.point),
              CFEqual(node,other) else { return nil }
        return match.point
    }
}
