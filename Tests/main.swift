import AppKit
var n = 0
func check(_ b: Bool,_ message:String) {
    precondition(b,message)
    n += 1
}
check(Pad.matches([83,5,0,0,3,126,5,105,32]),"advertisement")
check(!Pad.matches([83,5,0,0,3,126,5,102,32]),"wrong device")
check(Pad.parse([9,0,0],id:9) == nil,"truncated")
for (i,bit) in [2,3,0,1,6,7,9,10,16,18,19,17,22,23,8,11,12,13,24,25,14].enumerated() {
    for id in [5,9] {
        let p = id == 5 ? bit : i
        var b = [UInt8](repeating:0,count:63)
        let pos = id == 5 ? 10 : 5
        b[(id == 5 ? 4 : 2)+p/8] = 1 << (p%8)
        b.replaceSubrange(pos..<pos+6,with:[0xd0,0x57,0x8b,0xdb,0xf8,0x85])
        let state = Pad.parse(b,id:id)!
        check(state.keys == [PadKey(rawValue:i)!],"button")
        check(state.axes == [2000,2229,2267,2143],"12-bit sticks")
        check(Pad.parse([UInt8(id)]+b,id:id)?.keys == state.keys,"prefixed ID")
    }
}
let c = Control()
var events = [Output]()
c.send = { events.append($0) }
func press(_ ks:Set<PadKey>,_ t:Double) { c.update(Pad(keys:ks),t) }
press([.a],1); press([.a,.zr],1.1); press([.zr],1.2); press([],1.3)
check(events == [.hold(.click,true),.hold(.click,false)],"duplicate bindings")
events = []
press([.c],2); c.reset()
check(events == [.hold(.voice,true),.hold(.voice,false)],"disconnect")
events = []
press([.l,.down,.zr],3); press([],3.1); press([.l],3.2); press([.l,.down],3.3); press([.l,.zr],5.5)
check(events.isEmpty,"no accidental enter")
press([],6); press([.l],6.1); press([.l,.down],6.2); press([.l],6.3); press([.l,.zr],6.4); press([.l],6.5); press([.l,.zr],6.6)
check(events == [.enter],"one enter")
c.reset(); events = []
c.center = [2000,2229,2267,2143]
c.tick(Pad(axes:[2014,2220,2266,2142]),7,0.02)
check(events.isEmpty,"stationary")
c.tick(Pad(axes:[2013,3727,2266,2143]),7.1,0.02)
if case let .motion(_,dy,_) = events.first {check(dy<0,"up")} else {fatalError("motion")}
let d = Desktop()
var injected = [CGEvent]()
d.post = { injected.append($0) }
for e in [Output.hold(.click,true),.motion(12,12,true),.hold(.click,false),.wheel(0,9),.tap(.copy),.hold(.voice,true),.hold(.voice,false),.enter] { d.apply(e) }
check(injected.map(\.type) == [.leftMouseDown,.leftMouseDragged,.leftMouseUp,.scrollWheel,.keyDown,.keyUp,.flagsChanged,.flagsChanged,.keyDown,.keyUp],"CGEvent types")
check(injected[4].flags.contains(.maskCommand) && injected[4].getIntegerValueField(.keyboardEventKeycode) == 8,"Cmd-C")
check(injected[6].flags.contains(.maskSecondaryFn) && injected[7].flags.isEmpty,"Fn down/up")
// Reproduce the observed 112-byte C0F9 -> 63-byte C0F8 fallback.
var route = StreamCheck()
route.begin(0)
for i in 0..<80 {
    if Pad.parse([UInt8](repeating:1,count:112),id:9) != nil { _ = route.receive(Double(i)/32) }
}
check(route.state(2.52) == .failed,"unsupported packet cannot pin the first route")
route.begin(2.53)
var sample = [UInt8](repeating:0,count:63)
sample.replaceSubrange(5..<11,with:[0xd0,0x57,0x8b,0xdb,0xf8,0x85])
for i in 0..<64 {
    if Pad.parse(sample,id:9)?.centered == true { _ = route.receive(2.54+Double(i)/32) }
}
check(route.state(4.54) == .live,"second route at 32 Hz")
var stream = StreamCheck()
stream.begin(10)
check(!stream.receive(10.03),"reject isolated packet")
check(stream.state(10.51) == .waiting,"single packet never treated as live")
check(stream.state(12.6) == .failed,"advance to second channel")
stream.begin(13)
for i in 1...4 { check(!stream.receive(13+Double(i)*0.015),"hold output during probe") }
check(stream.receive(13.091),"stable channel")
check(stream.state(13.13) == .live,"fresh frames")
check(stream.state(13.51) == .stalled,"release on silence")
check(stream.state(14.5) == .failed,"switch away from frozen stream")
check(!stream.receive(14.55),"don't inject stale input after a gap")
stream.begin(15)
for _ in 0...10 { check(!stream.receive(15.001),"burst alone not sufficient") }
check(stream.receive(15.11),"steady subsequent input")
// Report 05 encoded IMU, frame freshness, clutch, drift, orientation and limits.
var body = [UInt8](repeating:0,count:63)
body.replaceSubrange(10..<16,with:[0,8,128,0,8,128])
body[42] = 0x4d; body[43] = 1
body[53] = 16; body[54] = 164; body[58] = 92; body[59] = 255
let raw = Pad.parse([5]+body,id:5)?.motion
check(raw?.gravity.z == 1 && raw?.stamp == 333,"sensor layout")
check(abs((raw?.dps.x ?? 0)-10)<0.0001 && abs((raw?.dps.z ?? 0)+10)<0.0001,"signed rates")
check(Pad.parse(body,id:9)?.motion == nil,"never interpret packed 09 as raw 05")
check(MotionSample.decode([UInt8](repeating:0,count:63),offset:0) == nil,"ignore disabled sensor")
var gyro = Gyro()
func feed(_ n:Int,_ x:Double,_ z:Double,_ hold:Bool = true,_ click:Bool = false) {
    let sample = MotionSample(gravity:SIMD3(0,0,1),dps:SIMD3(x,0,z),stamp:UInt32(n))
    gyro.sample(sample,time:Double(n)*0.03,clutch:hold,clicking:click)
}
for i in 1...30 { feed(i,0.5,-0.2,false); check(gyro.step(Double(i)*0.03) == nil,"no movement off") }
check(gyro.stationary,"auto zero")
for i in 31...50 { feed(i,0.52,-0.3); check(gyro.step(Double(i)*0.03) == nil,"no drift") }
feed(51,20,-20)
let travel = gyro.step(1.54)!
check(travel.0 > 0 && travel.1 < 0,"physical right and up")
feed(52,20,-20,true,true)
check(gyro.step(1.57) == nil,"click freeze")
feed(56,10,10); feed(57,10,10)
check(gyro.step(1.72) != nil,"movement after click")
feed(58,10,10,false)
check(gyro.step(1.75) == nil,"immediate release")
feed(59,10,10); feed(60,10,10)
check(gyro.step(1.91) == nil,"stop on stale data")
gyro.invertX = true; gyro.invertY = true; gyro.reset()
feed(70,20,-20); feed(71,20,-20)
let inv = gyro.step(2.14)!
check(inv.0 < 0 && inv.1 > 0,"inverted axes")
let small = CGRect(x:50,y:50,width:18,height:18)
check(SnapGeometry.match(small,from:CGPoint(x:41,y:59),radius:14,field:false)?.point == CGPoint(x:59,y:59),"small button center")
check(SnapGeometry.match(small,from:CGPoint(x:32,y:59),radius:14,field:false) == nil,"no long jump")
let wide = CGRect(x:50,y:50,width:500,height:32)
check(SnapGeometry.match(wide,from:CGPoint(x:97,y:71),radius:14,field:true) == nil,"respect insertion point")
check(SnapGeometry.match(wide,from:CGPoint(x:97,y:43),radius:14,field:true)?.point == CGPoint(x:97,y:56),"enter field near edge")
check(SnapGeometry.match(wide,from:CGPoint(x:53,y:48),radius:0,field:false) == nil,"disabled snap")
check(SnapGeometry.match(CGRect(x:0,y:0,width:1000,height:700),from:.zero,radius:14,field:false) == nil,"avoid containers")
print("PASS · \(n) checks")
