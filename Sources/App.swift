import SwiftUI
import AppKit

@main struct NS2ProDesk: App {
    @StateObject var model = Model()
    var body: some Scene {
        Window("NS2ProDesk",id:"main") {
            Panel(m:model)
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in model.stop() }
        }.windowResizability(.contentSize)
        MenuBarExtra {
            Tray(m:model)
        } label: {
            Image(systemName:model.voiceActive ? "mic.fill" : model.enabled ? "gamecontroller.fill" : "gamecontroller")
        }
    }
}
struct Tray:View {
    @Environment(\.openWindow) var open
    @ObservedObject var m:Model
    var body:some View {
        Text("NS2ProDesk · YH,the Dreamaker")
        Text(m.status)
        Button("打开 NS2ProDesk") { open(id:"main"); NSApp.activate(ignoringOtherApps:true) }
        Button(m.enabled ? "暂停键鼠" : "启用键鼠") { m.toggle() }.disabled(!m.calibrated)
        Button("重新连接") { m.connect(m.wireless) }
        Divider()
        Button("退出 NS2ProDesk") { m.stop(); NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct Stick:View {
    let x:Double, y:Double, title:String
    var body:some View {
        HStack(spacing:12) {
            ZStack {
                Circle().fill(.primary.opacity(0.06))
                Circle().stroke(.secondary.opacity(0.35))
                Rectangle().fill(.secondary.opacity(0.25)).frame(height:1)
                Rectangle().fill(.secondary.opacity(0.25)).frame(width:1)
                Circle().fill(Color.teal).frame(width:13,height:13).offset(x:x*22,y: -y*22)
            }.frame(width:60,height:60)
            Text(title).fontWeight(.medium)
        }
    }
}
struct Panel:View {
    @ObservedObject var m:Model
    var body:some View {
        VStack(spacing:16) {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:54,height:54)
                VStack(alignment:.leading,spacing:2) {
                    Text("NS2ProDesk").font(.system(size:24,weight:.bold,design:.rounded))
                    Text("Switch 2 Pro Controller").foregroundStyle(.secondary)
                }
                Spacer()
                Picker("连接方式",selection:Binding(get:{m.wireless},set:{m.connect($0)})) {
                    Text("USB-C").tag(false); Text("蓝牙").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:150)
                Button("重新连接") { m.connect(m.wireless) }
            }
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    Circle().fill(m.calibrated ? Color.green : Color.orange).frame(width:9,height:9)
                    Text(m.status).fontWeight(.medium).lineLimit(2)
                    Spacer()
                    if m.calibrated { Button("重新校准") { m.recenter() }.buttonStyle(.link) }
                    else if m.wireless { Button("蓝牙权限") { m.settings("Bluetooth") }.buttonStyle(.link) }
                }
                Divider()
                HStack {
                    Stick(x:m.sticks[0],y:m.sticks[1],title:"移动指针")
                    Spacer()
                    Stick(x:m.sticks[2],y:m.sticks[3],title:"滚动页面")
                    Spacer()
                    VStack(alignment:.trailing,spacing:4) {
                        Text("当前按键").font(.caption).foregroundStyle(.secondary)
                        Text(m.keyLabel).font(.system(size:18,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.55)
                    }.frame(width:160,alignment:.trailing)
                }
                HStack {
                    Text("输入上报").foregroundStyle(.secondary)
                    Spacer()
                    Text(m.rate).monospacedDigit()
                }.font(.callout).help("最近两秒到达应用的数据间隔。P95 表示 95% 的间隔小于或等于该值，不含系统与显示延迟。")
            }.padding(17).background(.background,in:RoundedRectangle(cornerRadius:15))
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text(m.voiceActive ? "正在按住语音键" : m.armed ? "按 ZR 确认回车" : m.enabled ? "键鼠已启用" : "仅测试手柄").font(.headline)
                    Text(m.enabled ? "按 HOME 立即暂停，断连自动松键" : m.trusted ? "启用后可控制前台应用" : "允许辅助功能后，才能移动鼠标和输入").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if !m.trusted { Button("授权辅助功能") { m.permission() } }
                Button(m.enabled ? "暂停键鼠" : "启用键鼠") { m.toggle() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(!m.calibrated || !m.trusted)
            }.padding(.horizontal,5)
            Picker("面板",selection:$m.page) {
                Text("使用指南").tag(0); Text("按键设置").tag(1); Text("摇杆与语音").tag(2); Text("体感与吸附").tag(3)
            }.labelsHidden().pickerStyle(.segmented)
            Group {
                if m.page == 0 { guide }
                else if m.page == 1 { keys }
                else if m.page == 2 { options }
                else { precision }
            }.frame(maxWidth:.infinity,minHeight:241,maxHeight:241,alignment:.topLeading)
        }.padding(22).frame(width:650)
    }
    var guide:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Label("桌面操作",systemImage:"cursorarrow").font(.headline)
                Spacer()
                Text("按住 \(m.clutchKeys) 转动手柄微调，松开停止").foregroundStyle(.secondary)
            }
            HStack {
                ForEach([PadKey.a,.x,.b,.y,.r,.zl],id:\.self) { k in
                    VStack(spacing:5) {
                        Text(k.name).font(.system(.headline,design:.rounded))
                        Text((m.mapping[k] ?? .none).rawValue).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth:.infinity).padding(.vertical,8).background(.quaternary.opacity(0.6),in:RoundedRectangle(cornerRadius:9))
                }
            }
            Text("按住 L，再按 A 全选、X 复制、Y 粘贴、B 撤销、R 切应用、← / → 换标签页。")
            Text("回车确认  ·  按住 L → 点 ↓ → 两秒内按 ZR。松开 L 取消。").fontWeight(.medium)
            Divider()
            Text("用 \(m.voice.rawValue) 触发输入法语音。先点击下方试打，试打内容不会由 NS2ProDesk 发送。").font(.callout).foregroundStyle(.secondary)
            TextField("在这里测试点击、语音和退格",text:$m.practice).textFieldStyle(.roundedBorder).controlSize(.large)
        }
    }
    var keys:some View {
        let order: [PadKey] = [.a,.b,.x,.y,.c,.gl,.gr,.zl,.zr,.r,.ls,.rs,.plus,.minus,.capture]
        return VStack(spacing:12) {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:16),count:3),spacing:10) {
                ForEach(order,id:\.self) { k in
                    HStack {
                        Text(k.name).bold().frame(width:34)
                        Picker(k.name,selection:Binding<Action>(get:{ m.mapping[k] ?? .none },set:{ m.mapping[k] = $0 })) {
                            ForEach(Action.allCases,id:\.self) { a in Text(a.rawValue).tag(a) }
                        }.labelsHidden()
                    }
                }
            }
            Divider()
            HStack {
                Text("改键时自动暂停。L、HOME 和方向键保留固定功能。").foregroundStyle(.secondary)
                Spacer()
                Button("恢复默认键位") { m.mapping = Control.standard }
            }
        }
    }
    var precision:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:12) {
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        Toggle("体感指针",isOn:$m.gyroEnabled).fontWeight(.semibold)
                        Text(m.clutchKeys).font(.headline).foregroundStyle(.teal)
                        Spacer()
                        Text(m.sensor).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Text("按住精细移动键，左右转动、抬起或压低手柄前端。松开可换手势。").font(.callout)
                    HStack(spacing:18) {
                        Toggle("反转左右",isOn:$m.flipX)
                        Toggle("反转上下",isOn:$m.flipY)
                        Spacer()
                        Button("体感归零") { m.gyro.reset() }
                    }
                }
                ZStack {
                    RoundedRectangle(cornerRadius:9).fill(.quaternary)
                    Rectangle().fill(.secondary.opacity(0.3)).frame(width:72,height:1)
                    Rectangle().fill(.secondary.opacity(0.3)).frame(width:1,height:50)
                    Circle().fill(.teal).frame(width:11,height:11).offset(x:m.preview.x,y:m.preview.y)
                }.frame(width:88,height:72).help("按住精细移动键即可预览，即使键鼠暂停也能测试。")
            }
            slider("体感速度",$m.sensitivity,0.25...2.5)
            Divider()
            HStack {
                Toggle("辅助吸附",isOn:$m.snapping).fontWeight(.semibold)
                Spacer()
                Text("本次已吸附 \(m.snaps) 次").foregroundStyle(.secondary)
            }
            HStack {
                Text("吸附范围").frame(width:75,alignment:.leading)
                Slider(value:$m.reach,in:6...28,step:1)
                Text("\(Int(m.reach)) pt").monospacedDigit().frame(width:55,alignment:.trailing)
            }.disabled(!m.snapping)
            Text("指针停在按钮、链接或输入框附近时轻推入内。不会自动点击，拖拽时暂停。")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
    var options:some View {
        VStack(alignment:.leading,spacing:11) {
            slider("指针速度",$m.speed,0.3...2.0)
            slider("滚动速度",$m.scroll,0.3...2.0)
            slider("摇杆死区",$m.zone,0.06...0.35)
            Toggle("反转滚动方向",isOn:$m.reverse)
            Divider()
            HStack {
                Text("按住说话").fontWeight(.medium)
                Picker("触发键",selection:$m.voice) {
                    ForEach(Voice.allCases,id:\.self) { v in Text(v.rawValue).tag(v) }
                }.labelsHidden().pickerStyle(.segmented)
            }
            Text("选择与豆包等输入法「按住说话」一致的键。使用 Mac 当前麦克风，应用本身不录音。").font(.callout).foregroundStyle(.secondary)
        }
    }
    func slider(_ name:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack {
            Text(name).frame(width:75,alignment:.leading)
            Slider(value:value,in:range,step:0.01)
            Text("\(Int((value.wrappedValue*100).rounded()))%").monospacedDigit().frame(width:55,alignment:.trailing)
        }
    }
}
