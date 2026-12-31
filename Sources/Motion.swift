import Foundation

// Unified 0x05 input body. Sensor axes point right, towards USB, out of the face.
struct MotionSample {
    var gravity:SIMD3<Double>
    var dps:SIMD3<Double>
    var stamp:UInt32
    static func decode(_ b:[UInt8],offset i:Int) -> MotionSample? {
        guard i >= 0, b.count >= i+60 else { return nil }
        func word(_ n:Int)->UInt16 { UInt16(b[i+n]) | UInt16(b[i+n+1]) << 8 }
        func axis(_ n:Int)->Double { Double(Int16(bitPattern:word(n))) }
        let g = SIMD3<Double>(axis(48),axis(50),axis(52))/4096
        let speed = SIMD3<Double>(axis(54),axis(56),axis(58))/16.4
        let stamp = UInt32(word(42)) | UInt32(word(44)) << 16
        guard g != .zero || speed != .zero else { return nil }
        return MotionSample(gravity:g,dps:speed,stamp:stamp)
    }
}

struct Gyro {
    typealias V = SIMD3<Double>
    typealias P = SIMD2<Double>
    private var bias = V.zero, gravity = V(0,0,1), total = V.zero
    private var count = 0, stableSince:Double?
    private var stamp:UInt32?
    private var received:Double?
    private var previous = 0.0, suppressUntil = 0.0
    private var target = P.zero, smooth = P.zero, remaining = P.zero
    private(set) var stationary = false
    private(set) var pressed = false
    private(set) var intensity = 0.0
    var gain = 1.0, invertX = false, invertY = false
    func hasData(_ now:Double) -> Bool { if let received { return now-received < 0.18 }; return false }
    private func size(_ a:V)->Double { sqrt((a*a).sum()) }
    mutating func release() {
        pressed = false; target = .zero; smooth = .zero; remaining = .zero
    }
    mutating func reset() {
        let saved = (gain,invertX,invertY)
        self = Gyro()
        (gain,invertX,invertY) = saved
    }
    mutating func sample(_ imu: MotionSample?, time:Double, clutch:Bool, clicking:Bool) {
        if !clutch { release() }
        if clicking { suppressUntil = time+0.085; release() }
        guard let imu, stamp != imu.stamp else { return }
        stamp = imu.stamp
        let elapsed = time - (received ?? time)
        if elapsed > 0.16 { release(); count = 0; total = .zero; stableSince = nil }
        received = time
        let acc = size(imu.gravity)
        if (0.80...1.20).contains(acc) {
            let a = min(1,max(0,elapsed)*5)
            gravity = gravity*(1-a) + imu.gravity*(a/acc)
        }
        // Only learn bias while disengaged, close to 1 g and actually still.
        if !clutch && (0.90...1.10).contains(acc) && size(imu.dps) < 3.0 &&
            (count == 0 || size(imu.dps-total/Double(count)) < 1.0) {
            if stableSince == nil { stableSince = time }
            count += 1; total += imu.dps
            if count >= 10, time-(stableSince ?? time) >= 0.48 {
                let avg = total/Double(count)
                bias = stationary ? bias*0.85 + avg*0.15 : avg
                stationary = true; count = 0; total = .zero; stableSince = nil
            }
        } else { count = 0; total = .zero; stableSince = nil }
        let v = imu.dps-bias
        intensity = min(999,size(v))
        guard clutch, time >= suppressUntil else { return }
        if !pressed {
            pressed = true; previous = time
            target = .zero; smooth = .zero
            return
        }
        let h = hypot(gravity.y,gravity.z)
        let yaw = h > 0.35 ? (v.z*gravity.z + v.y*gravity.y)/h : v.z
        let delta = P(invertX ? yaw : -yaw, invertY ? v.x : -v.x)
        let rate = hypot(delta.x,delta.y)
        let threshold = stationary ? 0.78 : 1.65
        if rate < threshold || rate > 600 {
            target = .zero
        } else {
            let multiplier = 10.0 + 13.0*min(1,rate/49)
            target = delta * ((rate-threshold)/rate*multiplier*gain)
        }
    }
    mutating func step(_ now:Double) -> (Int,Int)? {
        guard pressed, let received, now-received <= 0.085 else { release(); return nil }
        let dt = min(0.024,max(0,now-previous)); previous = now
        let alpha = 1-exp(-dt/(target == .zero ? 0.010 : 0.023))
        smooth += (target-smooth)*alpha
        if target == .zero && hypot(smooth.x,smooth.y) < 3 { smooth = .zero }
        let speed = hypot(smooth.x,smooth.y)
        remaining += smooth*(dt*min(1,2000/max(1,speed)))
        let x = Int(remaining.x), y = Int(remaining.y)
        remaining -= P(Double(x),Double(y))
        return x == 0 && y == 0 ? nil : (x,y)
    }
}
