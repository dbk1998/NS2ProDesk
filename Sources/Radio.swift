import Foundation
import CoreBluetooth

final class Radio: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let serviceID = CBUUID(string:"AB7DE9BE-89FE-49AD-828F-118F09DF7FD0")
    private let channels = ["7492866C-EC3E-4619-8258-32755FFCC0F9","7492866C-EC3E-4619-8258-32755FFCC0F8","AB7DE9BE-89FE-49AD-828F-118F09DF7FD2"]
    private let commandID = "649D4AC9-8EB7-4E6C-AF44-1EA54FE5F005"
    private var central: CBCentralManager?
    private var peer: CBPeripheral?
    private var selected: CBCharacteristic?
    private var command: CBCharacteristic?
    private var routes = [CBCharacteristic]()
    private var seenIMU = Set<UInt32>()
    private var routeStart = 0.0
    private var broadcasts = 0
    private var attempt = 0, revision = 0
    private var active = false
    private var token = 0
    private var remembered: UUID?
    private var monitor = StreamCheck()
    private var sizes = Set<Int>()
    private var suspended = false
    private var now:Double { ProcessInfo.processInfo.systemUptime }
    var input: (Pad,String)->Void = {_,_ in}
    var status: (String)->Void = {_ in}
    var log: (String)->Void = {_ in}
    var lost: ()->Void = {}
    private func progress(_ msg:String) { status(msg); log(msg) }
    func start() {
        stop()
        active = true
        progress("等待蓝牙权限…")
        if let central { centralManagerDidUpdateState(central) }
        else { central = CBCentralManager(delegate:self,queue:.main) }
    }
    func stop() {
        active = false; remembered = nil
        clear()
    }
    private func clear() {
        token += 1; revision += 1; selected = nil; command = nil
        routes = []; attempt = 0; suspended = false
        central?.stopScan()
        if let p = peer {
            peer = nil; p.delegate = nil
            central?.cancelPeripheralConnection(p)
        }
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard active else { return }
        switch c.state {
        case .poweredOn: scan()
        case .unauthorized: clear(); lost(); progress("请在「隐私与安全性 → 蓝牙」中允许 NS2ProDesk")
        case .poweredOff: clear(); lost(); progress("请打开 Mac 蓝牙")
        case .unsupported: clear(); lost(); progress("此 Mac 不支持低功耗蓝牙")
        default: clear(); lost(); progress("蓝牙服务准备中…")
        }
    }
    private func scan() {
        guard active, let central, central.state == .poweredOn, peer == nil else { return }
        token += 1
        let t = token
        let known = central.retrieveConnectedPeripherals(withServices:[serviceID]).filter { p in
            if let remembered { return p.identifier == remembered }
            return p.name?.lowercased().contains("switch 2 pro controller") == true
        }
        if known.count == 1 { connect(known[0]); return }
        progress("搜索中 · 拔掉数据线，长按顶部 SYNC 至指示灯来回闪动")
        broadcasts = 0
        central.scanForPeripherals(withServices:nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+8) { [weak self] in
            guard let self, self.token == t, self.broadcasts == 0 else { return }
            self.progress("未收到蓝牙广播，正在刷新扫描…")
            central.stopScan()
            central.scanForPeripherals(withServices:nil, options:[CBCentralManagerScanOptionAllowDuplicatesKey:true])
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+60) { [weak self] in
            guard let self, self.token == t else { return }
            self.clear(); self.progress("搜索超时 · 点「重新连接」并再次长按 SYNC")
        }
    }
    private func retry(_ msg:String) {
        clear(); lost(); progress(msg)
        let t = token
        DispatchQueue.main.asyncAfter(deadline:.now()+1.2) { [weak self] in
            guard let self, self.token == t else { return }
            self.scan()
        }
    }
    func centralManager(_ c:CBCentralManager,didDiscover p:CBPeripheral,advertisementData ad:[String:Any],rssi:NSNumber) {
        guard active, c.isScanning, peer == nil, remembered == nil || remembered == p.identifier else { return }
        broadcasts += 1
        let m = ad[CBAdvertisementDataManufacturerDataKey] as? Data ?? Data()
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? "").lowercased()
        guard Pad.matches(Array(m)) || name.contains("switch 2 pro controller") || remembered == p.identifier else { return }
        connect(p)
    }
    private func connect(_ p:CBPeripheral) {
        central?.stopScan(); token += 1; peer = p; p.delegate = self
        progress("发现 NS2 Pro，正在连接…")
        central?.connect(p)
        let t = token
        DispatchQueue.main.asyncAfter(deadline:.now()+12) { [weak self] in
            guard let self, self.token == t, self.selected == nil else { return }
            self.retry("未找到输入通道，稍后重试")
        }
    }
    func centralManager(_ c:CBCentralManager,didConnect p:CBPeripheral) {
        guard p === peer else { return }
        progress("蓝牙已连接，正在查找输入通道…")
        p.discoverServices([serviceID])
    }
    func centralManager(_ c:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?) {
        if p === peer { retry("连接失败，稍后重试") }
    }
    func centralManager(_ c:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?) {
        if p === peer && p.state == .disconnected { retry("蓝牙已断开，已暂停键鼠") }
    }
    func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?) {
        guard p === peer else { return }
        guard let s = p.services?.first(where:{$0.uuid == serviceID}) else { retry("未找到蓝牙服务"); return }
        p.discoverCharacteristics(nil,for:s)
    }
    func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor service:CBService,error:Error?) {
        guard p === peer, service.uuid == serviceID, selected == nil else { return }
        let list = service.characteristics ?? []
        command = list.first { $0.uuid.uuidString == commandID && $0.properties.contains(.writeWithoutResponse) }
        // Command acknowledgement subscription is independent of the input channel.
        if let ack = list.first(where:{$0.uuid.uuidString == "C765A961-D9D8-4D36-A20A-5315B111836A" && $0.properties.contains(.notify)}) {
            p.setNotifyValue(true,for:ack)
        }
        routes = [channels[2],channels[2],channels[1],channels[0]].compactMap { id in list.first { $0.uuid.uuidString == id &&
            ($0.properties.contains(.notify) || $0.properties.contains(.indicate)) } }
        log("可用通道 " + routes.map { String($0.uuid.uuidString.suffix(4)) }.joined(separator:","))
        guard !routes.isEmpty else { retry("没有可用输入通道"); return }
        next()
    }
    // Unified 05 first. The controller prioritizes native reports if subscribed
    // simultaneously, so release the old CCC before enabling the next one.
    private func next() {
        guard let p = peer else { return }
        if let old = selected {
            selected = nil
            p.setNotifyValue(false,for:old)
        }
        revision += 1
        let rev = revision
        guard attempt < routes.count else { retry("蓝牙输入无响应，正在重新连接…"); return }
        let ch = routes[attempt]
        attempt += 1
        sizes.removeAll(); suspended = false
        let suffix = String(ch.uuid.uuidString.suffix(4))
        progress("蓝牙已连接 · 正在验证通道 " + suffix + "，请松开摇杆")
        var delay = 0.13
        if let command {
            var steps:[[UInt8]] = []
            if suffix == "7FD2" {
                // Raw IMU profile. A second try explicitly selects 0x05.
                steps = [[10,0x91,1,2,0,4,0,0,3,0,0,0],
                         [12,0x91,1,2,0,4,0,0,0x2F,0,0,0],
                         [12,0x91,1,4,0,4,0,0,0x2F,0,0,0]]
                if attempt == 2 {
                    steps.insert([7,0x91,1,1,0,0,0,0],at:0)
                    steps.append([3,0x91,1,10,0,4,0,0,5,0,0,0])
                }
            } else if suffix == "C0F8" {
                steps = [[3,0x91,1,10,0,4,0,0,9,0,0,0]]
            }
            for step in steps {
                DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                    guard let self, self.revision == rev, p === self.peer, p.canSendWriteWithoutResponse else { return }
                    p.writeValue(Data(step),for:command,type:.withoutResponse)
                }
                delay += 0.08
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
            guard let self, self.revision == rev, p === self.peer else { return }
            self.selected = ch; self.monitor.begin(self.now)
            self.routeStart = self.now; self.seenIMU.removeAll()
            p.setNotifyValue(true,for:ch)
        }
    }
    func tick(_ t:Double) {
        guard active, selected != nil else { return }
        if selected?.uuid.uuidString == channels[2] && attempt == 1 && t-routeStart > 1.45 && seenIMU.count < 3 {
            log("未检测到持续体感数据，切换初始化方式")
            lost(); next(); return
        }
        switch monitor.state(t) {
        case .stalled:
            if !suspended {
                suspended = true; lost(); progress("蓝牙仍连接 · 已松开按键，等待输入恢复…")
            }
        case .failed:
            log("切换通道 · 连续有效帧 \(monitor.count)")
            lost(); next()
        default: break
        }
    }
    func peripheral(_ p:CBPeripheral,didUpdateNotificationStateFor ch:CBCharacteristic,error:Error?) {
        guard p === peer, ch === selected else { return }
        if let error { log("订阅失败 " + error.localizedDescription); lost(); next(); return }
        if ch.isNotifying { log("已订阅 " + String(ch.uuid.uuidString.suffix(4))) }
    }
    func peripheral(_ p:CBPeripheral,didUpdateValueFor ch:CBCharacteristic,error:Error?) {
        guard p === peer, ch === selected, error == nil, let value = ch.value else { return }
        let suffix = String(ch.uuid.uuidString.suffix(4))
        let pad = Pad.parse(Array(value),id:suffix == "7FD2" ? 5 : 9)
        if sizes.insert(value.count).inserted { log("\(suffix) 长度 \(value.count) 解码 \(pad != nil)") }
        guard let pad else { return }
        if let imu = pad.motion, seenIMU.count < 3 { seenIMU.insert(imu.stamp) }
        let t = now
        if monitor.live && t-monitor.last > 0.4 { lost(); monitor.begin(t) }
        let wasLive = monitor.live
        guard monitor.receive(t) else { return }
        if !wasLive {
            remembered = p.identifier; suspended = false
            log("连续输入 " + suffix)
            if let command, p.canSendWriteWithoutResponse {
                p.writeValue(Data([9,0x91,1,7,0,8,0,0,1,0,0,0,0,0,0,0]),for:command,type:.withoutResponse)
            }
        }
        if suffix == "7FD2" && attempt == 1 && seenIMU.count < 3 { return }
        input(pad,"蓝牙 LE · " + suffix)
    }
}
