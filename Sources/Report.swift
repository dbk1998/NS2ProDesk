import Foundation

// Raw values correspond to the Pro 2's 0x09 report, excluding its report ID.
enum PadKey: Int, CaseIterable, Codable {
    case b, a, y, x, r, zr, plus, rs, down, right, left, up, l, zl, minus, ls, home, capture, gr, gl, c
    var name: String {
        ["B","A","Y","X","R","ZR","+","RS","↓","→","←","↑","L","ZL","−","LS","HOME","截图","GR","GL","C"][rawValue]
    }
    var bit05: Int { [2,3,0,1,6,7,9,10,16,18,19,17,22,23,8,11,12,13,24,25,14][rawValue] }
}
struct Pad {
    var keys = Set<PadKey>()
    var axes = [2048,2048,2048,2048]
    var motion: MotionSample?
    var label: String { PadKey.allCases.filter(keys.contains).map(\.name).joined(separator: " + ") }
    var centered: Bool { axes.allSatisfy { abs($0-2048) < 460 } }
    static func matches(_ d: [UInt8]) -> Bool {
        guard d.count >= 4 else { return false }
        if d.count >= 9, d[5] == 0x7e, d[6] == 5 { return d[7] == 0x69 && d[8] == 0x20 }
        return (d[0] == 0x53 || d[0] == 0x7e) && d[1] == 5 &&
            (2..<(d.count-1)).contains { d[$0] == 0x69 && d[$0+1] == 0x20 }
    }
    static func parse(_ data: [UInt8], id: Int) -> Pad? {
        guard [5,9].contains(id), data.count == 63 || data.count == 62 || (data.count == 64 && data[0] == id) else { return nil }
        let offset = data.count == 64 ? 1 : 0
        let buttons = offset + (id == 5 ? 4 : 2)
        let sticks = offset + (id == 5 ? 10 : 5)
        var pad = Pad()
        for k in PadKey.allCases {
            let bit = id == 5 ? k.bit05 : k.rawValue
            if data[buttons+bit/8] & (1 << (bit%8)) != 0 { pad.keys.insert(k) }
        }
        for i in 0...1 {
            let p = sticks+i*3
            pad.axes[i*2] = Int(data[p]) + Int(data[p+1]&15)*256
            pad.axes[i*2+1] = Int(data[p+1]>>4) + Int(data[p+2])*16
        }
        guard !pad.axes.allSatisfy({$0 == 0 || $0 == 4095}) else { return nil }
        if id == 5 { pad.motion = MotionSample.decode(data,offset:offset) }
        return pad
    }
}
