import AppKit
import SwiftUI
import ApplicationServices

final class Model: ObservableObject {
    @Published var practice = ""
    @Published var page = 0
    var gyro = Gyro()
    let assist = Assist()
    @Published var gyroEnabled = true { didSet { gyro.release(); prefs.set(gyroEnabled,forKey:"gyroOn") } }
    @Published var sensitivity = 1.0 { didSet { gyro.gain = sensitivity; prefs.set(sensitivity,forKey:"gyroGain") } }
    @Published var flipX = false { didSet { gyro.invertX = flipX; prefs.set(flipX,forKey:"gx") } }
    @Published var flipY = false { didSet { gyro.invertY = flipY; prefs.set(flipY,forKey:"gy") } }
    @Published var snapping = true { didSet {
        assist.enabled = snapping; assist.cancel(); prefs.set(snapping,forKey:"snapOn")
    } }
    @Published var reach = 14.0 { didSet { assist.radius = reach; prefs.set(reach,forKey:"reach") } }
    @Published var sensor = "等待手柄"
    @Published var snaps = 0
    @Published var preview = CGPoint.zero
    private var anglePeak = 0.0, gyroSteps = 0, gyroPackets = 0
    private var lastUI = 0.0, dot = CGPoint.zero
    var clutchKeys:String {
        let keys = PadKey.allCases.filter { mapping[$0] == .fine }.map(\.name).joined(separator:" / ")
        return keys.isEmpty ? "未设置精细移动键" : keys
    }
    let usb = Cable(), ble = Radio(), control = Control(), desktop = Desktop()
    let prefs = UserDefaults.standard
    @Published var wireless = false
    @Published var status = "等待手柄"
    @Published var connected = false
    @Published var enabled = false
    @Published var trusted = AXIsProcessTrusted()
    @Published var calibrated = false
    @Published var keyLabel = "—"
    @Published var sticks = [Double](repeating:0,count:4)
    @Published var armed = false
    @Published var voiceActive = false
    @Published var mapping = Control.standard {
        didSet { disable(); control.map = mapping
            if let data = try? JSONEncoder().encode(mapping) { prefs.set(data,forKey:"map") } }
    }
    @Published var voice = Voice.fn {
        didSet { disable(); desktop.voice = voice; prefs.set(voice.rawValue,forKey:"voice") }
    }
    @Published var speed = 1.0 { didSet { control.speed = speed; prefs.set(speed,forKey:"speed") } }
    @Published var scroll = 1.0 { didSet { control.scroll = scroll; prefs.set(scroll,forKey:"scroll") } }
    @Published var zone = 0.14 { didSet { control.zone = zone; prefs.set(zone,forKey:"zone") } }
    @Published var reverse = false { didSet { control.reverse = reverse; prefs.set(reverse,forKey:"reverse") } }
    @Published var rate = "等待数据"
    private var interval = [Double]()
    private var since = 0.0
    private var pad = Pad(), samples = [[Int]]()
    private var link = "", last = 0.0, lastTick = 0.0, lastDisplay = 0.0, lastCheck = 0.0
    private var timer: Timer?
    private var now:Double { ProcessInfo.processInfo.systemUptime }
    private var ready = false
    init() {
        restore()
        ble.log = { [weak self] text in self?.diagnostic(text) }
        usb.status = { [weak self] in self?.status = $0 }; ble.status = usb.status
        usb.input = { [weak self] in self?.read($0,$1) }; ble.input = usb.input
        usb.lost = { [weak self] in self?.clear() }; ble.lost = usb.lost
        control.send = { [weak self] event in
            if case .hold(.voice,let on) = event { self?.voiceActive = on }
            self?.output(event)
        }
        assist.onSnap = { [weak self] from,to in
            guard let self, self.enabled, self.ready, self.trusted, !self.control.busy,
                  self.now-self.last < 0.15 else { return }
            self.desktop.apply(.motion(Int((to.x-from.x).rounded()),Int((to.y-from.y).rounded()),false))
            self.snaps += 1
        }
        desktop.pause = { [weak self] in self?.disable() }
        let t = Timer(timeInterval:1/100,repeats:true) { [weak self] _ in self?.tick() }
        timer = t; RunLoop.main.add(t,forMode:.common)
        let nc = NSWorkspace.shared.notificationCenter
        for notification in [NSWorkspace.willSleepNotification,NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.screensDidSleepNotification] {
            nc.addObserver(forName:notification,object:nil,queue:.main) { [weak self] _ in self?.disable() }
        }
        connect(prefs.bool(forKey:"wireless"))
    }
    private func output(_ event:Output) {
        if case let .motion(dx,dy,drag) = event {
            let start = CGEvent(source:nil)?.location
            desktop.apply(event)
            if let start, snapping && !drag && !control.busy && pad.keys.isSubset(of:Set(mapping.filter{$0.value == .fine}.keys)) {
                assist.moved(to:CGPoint(x:start.x+CGFloat(dx),y:start.y+CGFloat(dy)),dx:dx,dy:dy)
            } else { assist.cancel() }
        } else {
            if case .hold(.fine,_) = event { } else { assist.cancel(0.20) }
            desktop.apply(event)
        }
    }
    private func restore() {
        prefs.register(defaults:["gyroOn":true,"gyroGain":1.0,"snapOn":true,"reach":14.0])
        gyroEnabled = prefs.bool(forKey:"gyroOn")
        sensitivity = min(2.5,max(0.25,prefs.double(forKey:"gyroGain")))
        flipX = prefs.bool(forKey:"gx"); flipY = prefs.bool(forKey:"gy")
        snapping = prefs.bool(forKey:"snapOn")
        reach = min(28,max(6,prefs.double(forKey:"reach")))
        prefs.register(defaults:["speed":1.0,"scroll":1.0,"zone":0.14])
        if let bytes = prefs.data(forKey:"map"), let dict = try? JSONDecoder().decode([PadKey:Action].self,from:bytes) {
            mapping = Control.standard.merging(dict) { _,new in new }
        }
        voice = Voice(rawValue:prefs.string(forKey:"voice") ?? "") ?? .fn
        speed = min(2,max(0.3,prefs.double(forKey:"speed")))
        scroll = min(2,max(0.3,prefs.double(forKey:"scroll")))
        zone = min(0.35,max(0.06,prefs.double(forKey:"zone")))
        reverse = prefs.bool(forKey:"reverse")
    }
    func stop() { disable(); usb.stop(); ble.stop() }
    func connect(_ radio: Bool) {
        stop(); clear(); wireless = radio
        if radio { ble.start() } else { usb.start() }
    }
    func clear() {
        gyro.reset(); sensor = "等待手柄"; dot = .zero; preview = .zero
        disable(); connected = false; calibrated = false; samples.removeAll()
        rate = "等待数据"; interval.removeAll()
        keyLabel = "—"; sticks = [0,0,0,0]; pad = Pad()
    }
    func disable() {
        gyro.release(); assist.cancel()
        control.reset(); enabled = false; ready = false; armed = false
    }
    func toggle() {
        if enabled { disable(); return }
        trusted = AXIsProcessTrusted()
        if trusted && connected && calibrated { enabled = true; ready = false }
        else if !trusted { permission() }
    }
    func permission() {
        let opt = ["AXTrustedCheckOptionPrompt":true] as CFDictionary
        trusted = AXIsProcessTrustedWithOptions(opt)
        if !trusted { settings("Accessibility") }
    }
    func settings(_ type:String) {
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_"+type) { NSWorkspace.shared.open(url) }
    }
    func recenter() {
        disable(); gyro.reset(); dot = .zero; preview = .zero; samples.removeAll(); calibrated = false
        status = "请松开摇杆和按键，正在校准…"
    }
    private func diagnostic(_ text:String) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of:"--metrics"), i+1 < args.count,
              let f = FileHandle(forWritingAtPath:args[i+1]) else { return }
        defer { try? f.close() }
        guard let pos = try? f.seekToEnd(), pos < 250000 else { return }
        try? f.write(contentsOf:Data((String(format:"%.3f ",now)+text+"\n").utf8))
    }
    private func read(_ p:Pad,_ via:String) {
        let t = now
        if connected && t-last > 0.4 { clear() }
        if connected { interval.append((t-last)*1000) } else { since = t }
        if t-since >= 2, interval.count > 4 {
            let ordered = interval.sorted()
            let hz = Double(ordered.count)/(t-since)
            rate = String(format:"%.0f Hz   ·   中位 %.1f ms   ·   P95 %.1f ms",hz,ordered[ordered.count/2],ordered[ordered.count*95/100])
            diagnostic("\(via)   \(rate)   AX=\(trusted)   输出=\(enabled)   校准=\(calibrated)")
            diagnostic("IMU=\(gyroPackets) peak=\(Int(anglePeak))°/s bias=\(gyro.stationary) motion=\(gyroSteps) snap=\(snaps)")
            anglePeak = 0; gyroSteps = 0; gyroPackets = 0
            interval.removeAll(keepingCapacity:true); since = t
        }
        let clickEdge = p.keys.subtracting(pad.keys).contains { mapping[$0] == .click || mapping[$0] == .context }
        pad = p; last = t
        if !connected {
            connected = true; link = via; prefs.set(wireless,forKey:"wireless"); recenter()
        }
        let hold = p.keys.contains { mapping[$0] == .fine } && !p.keys.contains(.l)
        gyro.sample(p.motion,time:t,clutch:hold && gyroEnabled && calibrated && (!enabled || ready) &&
                    !p.keys.contains(where:{ mapping[$0] == .voice }),clicking:clickEdge)
        if p.motion != nil { gyroPackets += 1; anglePeak = max(anglePeak,gyro.intensity) }
        if !calibrated {
            guard p.centered, p.keys.isEmpty else { samples.removeAll(); return }
            if let first = samples.first, zip(p.axes,first).contains(where:{ abs($0-$1)>55 }) { samples.removeAll() }
            samples.append(p.axes)
            if samples.count >= 22 {
                control.center = (0...3).map { i in samples.reduce(0) { $0 + $1[i] } / samples.count }
                calibrated = true; status = link + "    已连接"
            }
        }
        if enabled {
            if !ready { ready = p.keys.isEmpty && p.centered; return }
            control.update(p,t)
        }
    }
    private func tick() {
        let t = now, dt = t-lastTick; lastTick = t
        if t-lastCheck > 1 {
            lastCheck = t
            let ok = AXIsProcessTrusted()
            if ok != trusted { trusted = ok; if !ok { disable() } }
        }
        if wireless { ble.tick(t) }
        guard connected else { return }
        if !wireless && t-last > 0.4 {
            clear(); status = "输入中断，键鼠已暂停。请唤醒手柄或重新连接"
            return
        }
        if enabled && ready && t-last < 0.09 { control.tick(pad,t,dt) }
        if let (dx,dy) = gyro.step(t) {
            gyroSteps += 1
            if enabled && ready && control.fineHeld { output(.motion(dx,dy,control.dragging)) }
            if page == 3 {
                dot.x = min(35,max(-35,dot.x+CGFloat(dx)*0.3))
                dot.y = min(24,max(-24,dot.y+CGFloat(dy)*0.3))
            }
        } else if !gyro.pressed { dot = .zero }
        if t-lastUI > 0.10 {
            lastUI = t
            let text = gyro.hasData(t) ? (gyro.stationary ? "已校准" : "静置 1 秒可校准") + "  ·  " + String(format:"%.1f °/s",gyro.intensity) : "未收到体感数据"
            if sensor != text { sensor = text }
            if preview != dot { preview = dot }
        }
        if t-lastDisplay > 0.035 {
            lastDisplay = t
            let label = pad.keys.isEmpty ? "—" : pad.label
            if label != keyLabel { keyLabel = label }
            let positions = zip(pad.axes,control.center).map { min(1,max(-1,(Double($0-$1)/14.6).rounded()/100)) }
            if positions != sticks { sticks = positions }
            if armed != control.armed(t) { armed = control.armed(t) }
        }
    }
}
