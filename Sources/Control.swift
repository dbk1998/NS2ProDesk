import Foundation

enum Action:String, CaseIterable, Codable {
    case click = "左键 / 拖拽", context = "右键", voice = "按住说话", fine = "精细移动"
    case tab = "Tab", backTab = "上一个焦点", escape = "Esc", back = "退格", space = "空格"
    case copy = "复制", paste = "粘贴", cut = "剪切", undo = "撤销", select = "全选", save = "保存"
    case apps = "切换应用", search = "聚焦搜索", find = "查找", newTab = "新标签页"
    case next = "下一标签页", prev = "上一标签页", shift = "按住 Shift", none = "无"
}
enum Voice:String,CaseIterable {
    case fn = "Fn", option = "右 Option", control = "右 Control", left = "左 Option"
    var code: UInt16 { switch self { case .fn:63; case .option:61; case .control:62; case .left:58 } }
}
enum Output: Equatable {
    case hold(Action,Bool), tap(Action), arrow(PadKey), enter, pause
    case motion(Int,Int,Bool), wheel(Int,Int)
}

final class Control {
    static let standard: [PadKey:Action] = [.a:.click,.b:.escape,.x:.context,.y:.back,.r:.tab,.zr:.click,
        .zl:.fine,.c:.voice,.gl:.copy,.gr:.paste,.plus:.space,.minus:.undo,.ls:.search,.rs:.apps,.capture:.backTab]
    static let layer: [PadKey:Action] = [.a:.select,.b:.undo,.x:.copy,.y:.paste,.r:.apps,
        .up:.search,.left:.prev,.right:.next,.plus:.save,.minus:.find]
    var fineHeld:Bool { held.values.contains(.fine) }
    var dragging:Bool { held.values.contains(.click) }
    var busy:Bool { dragging || held.values.contains(.context) || held.values.contains(.voice) || held.values.contains(.shift) }
    var map = standard
    var send: (Output)->Void = {_ in}
    var center = [2048,2048,2048,2048]
    var speed = 1.0, scroll = 1.0, zone = 0.14
    var reverse = false
    private var last = Set<PadKey>()
    private var held = [PadKey:Action]()
    private var repeatKey: PadKey?
    private var nextRepeat = 0.0
    private var residual = [Double](repeating:0,count:4)
    private var expiry = 0.0
    private var didEnter = false
    func armed(_ now: Double)->Bool { expiry > now && !didEnter && last.contains(.l) }
    func reset() {
        for a in Set(held.values) { send(.hold(a,false)) }
        held.removeAll(); last.removeAll(); expiry = 0; didEnter = false; repeatKey = nil
        residual = [0,0,0,0]
    }
    func update(_ state:Pad, _ now:Double) {
        let keys = state.keys, added = keys.subtracting(last), removed = last.subtracting(keys)
        if added.contains(.home) { reset(); send(.pause); return }
        for k in removed {
            if let a = held.removeValue(forKey:k), !held.values.contains(a) { send(.hold(a,false)) }
            if repeatKey == k { repeatKey = nil }
        }
        let layer = keys.contains(.l)
        if !layer { expiry = 0; didEnter = false }
        if layer && !last.contains(.l) { repeatKey = nil }
        // Require three distinct steps and a fresh ZR edge. Never repeat Return.
        if layer && last.contains(.l) && added == [.down] && keys == [.l,.down] && !didEnter { expiry = now+2 }
        if layer && added.contains(.zr) && armed(now) && added == [.zr] && keys.isSubset(of:[.l,.down,.zr]) && held.isEmpty {
            send(.enter); expiry = 0; didEnter = true
        }
        if !added.subtracting([.down,.zr]).isEmpty { expiry = 0 }
        last = keys
        for key in PadKey.allCases where added.contains(key) {
            if layer {
                if let action = Self.layer[key], held.isEmpty { send(.tap(action)) }
                continue
            }
            if [.up,.down,.left,.right].contains(key) {
                send(.arrow(key)); repeatKey = key; nextRepeat = now+0.39
            } else if let a = map[key], a != .none {
                switch a {
                case .click,.context,.voice,.shift,.fine:
                    if !held.values.contains(a) { send(.hold(a,true)) }
                    held[key] = a
                default:
                    send(.tap(a))
                    if a == .back { repeatKey = key; nextRepeat = now+0.45 }
                }
            }
        }
    }
    func tick(_ state:Pad, _ now:Double, _ dt:Double) {
        if let k = repeatKey, now >= nextRepeat && last.contains(k) {
            send(map[k] == .back ? .tap(.back) : .arrow(k)); nextRepeat = now+0.075
        }
        for j in [0,2] {
            let x = Double(state.axes[j]-center[j])/1460
            let y = Double(state.axes[j+1]-center[j+1])/1460
            let length = hypot(x,y)
            guard length > zone else { residual[j] = 0; residual[j+1] = 0; continue }
            let u = min(1,(length-zone)/(1-zone))
            let rate = j == 0 ? 1550*speed*(held.values.contains(.fine) ? 0.18 : 1) : 1750*scroll
            let scale = min(0.04,dt)*rate*(0.08*u+0.92*u*u)/length
            residual[j] += x*scale; residual[j+1] += y*scale
            let dx = Int(residual[j]), dy = Int(residual[j+1])
            residual[j] -= Double(dx); residual[j+1] -= Double(dy)
            if dx != 0 || dy != 0 {
                if j == 0 { send(.motion(dx,-dy,held.values.contains(.click))) }
                else { send(.wheel(reverse ? dx : -dx,reverse ? -dy : dy)) }
            }
        }
    }
}
