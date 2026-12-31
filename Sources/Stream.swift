import Foundation

// A notification or two during setup doesn't prove the channel is streaming.
struct StreamCheck {
    enum State { case waiting, live, stalled, failed }
    private(set) var count = 0
    private(set) var last = 0.0
    private var first = 0.0
    private var started = 0.0
    private(set) var live = false
    mutating func begin(_ now:Double) {
        self = StreamCheck(); started = now
    }
    mutating func receive(_ now:Double) -> Bool {
        if count == 0 || now-last > 0.4 { first = now; count = 0; live = false }
        count += 1; last = now
        if count >= 5 && now-first >= 0.06 { live = true }
        return live
    }
    func state(_ now:Double) -> State {
        if live {
            if now-last > 1.25 { return .failed }
            return now-last > 0.4 ? .stalled : .live
        }
        return now-started > 2.5 ? .failed : .waiting
    }
}
