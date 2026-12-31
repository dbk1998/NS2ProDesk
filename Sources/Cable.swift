import Foundation
import IOKit.hid
import IOUSBHost

// IOUSBHost technique from procon2-mac. Minimal non-pairing commands from
// switch2bridge-macos. No firmware writes, driver detachment or exclusive HID.
final class Cable {
    var status: (String)->Void = {_ in}
    var input: (Pad, String)->Void = {_,_ in}
    var lost: ()->Void = {}
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var serial = 0
    private var received = false
    private var unified = false
    private let worker = DispatchQueue(label:"NS2ProDesk.usb")
    func start() {
        stop()
        let m = IOHIDManagerCreate(nil, 0)
        manager = m
        let match: [String:Any] = [kIOHIDVendorIDKey:0x057e,kIOHIDProductIDKey:0x2069,kIOHIDTransportKey:"USB"]
        IOHIDManagerSetDeviceMatching(m,match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m,{ ctx,_,_,dev in
            Unmanaged<Cable>.fromOpaque(ctx!).takeUnretainedValue().attach(dev)
        },ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m,{ ctx,_,_,dev in
            let s = Unmanaged<Cable>.fromOpaque(ctx!).takeUnretainedValue()
            if s.device == dev {
                s.serial += 1; s.device = nil; s.lost(); s.status("USB 已拔出，等待重新连接")
            }
        },ctx)
        IOHIDManagerRegisterInputReportCallback(m,{ ctx,result,sender,_,id,ptr,n in
            guard result == 0, (id == 9 || id == 5), let sender, n >= 62, n <= 64 else { return }
            let s = Unmanaged<Cable>.fromOpaque(ctx!).takeUnretainedValue()
            guard let dev = s.device, Unmanaged.passUnretained(dev).toOpaque() == sender,
                  let p = Pad.parse(Array(UnsafeBufferPointer(start:ptr,count:n)),id:Int(id)) else { return }
            s.received = true
            if id == 5 && p.motion != nil { s.unified = true }
            s.input(p, "USB-C · 0\(id)")
        },ctx)
        IOHIDManagerScheduleWithRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        let result = IOHIDManagerOpen(m,0)
        status(result == 0 ? "等待 USB-C 数据线接入，按 A 唤醒手柄" : "USB 访问失败 · \(String(result,radix:16))")
    }
    func stop() {
        serial += 1
        if let m = manager {
            IOHIDManagerUnscheduleFromRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(m,0)
        }
        manager = nil; device = nil
    }
    private func attach(_ d: IOHIDDevice) {
        guard device == nil, manager != nil else { return }
        device = d; received = false; unified = false; serial += 1
        let token = serial
        status("已识别 NS2 Pro，正在启动 USB 输入…")
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [weak self] in
            guard let self, self.serial == token, !self.unified else { return }
            self.worker.async {
                var errorText = ""
                do { try Self.initialize(5) } catch { errorText = error.localizedDescription }
                let msg = errorText
                DispatchQueue.main.asyncAfter(deadline:.now()+1.4) {
                    guard self.serial == token, !self.received else { return }
                    if msg.isEmpty {
                        self.worker.async { try? Self.initialize(9) }
                    }
                    self.status(msg.isEmpty ? "没有 USB 输入，请重插数据线或切换蓝牙" : "USB 初始化失败 · " + msg)
                }
            }
        }
    }
    private static func initialize(_ report:UInt8) throws {
        let match = IOServiceMatching("IOUSBHostInterface") as NSMutableDictionary
        match["IOPropertyMatch"] = ["idVendor":0x057e,"idProduct":0x2069,"bInterfaceNumber":1]
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,match,&it) == 0 else { throw fault("无法枚举 USB 接口") }
        defer { IOObjectRelease(it) }
        let obj = IOIteratorNext(it)
        guard obj != 0 else { throw fault("未找到接口 1，请重新接入") }
        defer { IOObjectRelease(obj) }
        let second = IOIteratorNext(it)
        if second != 0 { IOObjectRelease(second); throw fault("请只接一只 NS2 Pro") }
        let port = try IOUSBHostInterface(__ioService:obj,options:[],queue:nil,interestHandler:nil)
        defer { port.destroy() }
        let out = try port.copyPipe(withAddress:0x02)
        let reply = try? port.copyPipe(withAddress:0x82)
        let steps: [(UInt8,UInt8,[UInt8])] = [
            (3,13,[1,0,255,255,255,255,255,255]),
            (12,2,[39,0,0,0]),(12,4,[39,0,0,0]),(3,10,[report,0,0,0]),
            (9,7,[1,0,0,0,0,0,0,0])
        ]
        for (cmd,sub,payload) in steps {
            let b: [UInt8] = [cmd,0x91,0,sub,0,UInt8(payload.count),0,0]+payload
            var count: UInt = 0
            try out.__sendIORequest(with:NSMutableData(bytes:b,length:b.count),bytesTransferred:&count,completionTimeout:0.7)
            guard count == b.count else { throw fault("USB 命令传输不完整") }
            try? reply?.__sendIORequest(with:NSMutableData(length:96)!,bytesTransferred:&count,completionTimeout:0.15)
            Thread.sleep(forTimeInterval:0.04)
        }
    }
    private static func fault(_ text:String)->Error {
        NSError(domain:"NS2ProDesk",code:1,userInfo:[NSLocalizedDescriptionKey:text])
    }
}
