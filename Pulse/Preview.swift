import AppKit
import SwiftUI

// MTMR attaches a write listener to the existing inode, so an atomic rename
// would detach the listener. Keep a crash recovery copy before any live edit.
final class PreviewSession {
    let store:Store
    var folder:URL {store.base.appendingPathComponent("LivePreview")}
    var backup:URL {folder.appendingPathComponent("original.json")}
    var previous:Data?
    var last:Data?
    var mode:Int?
    let token=UUID().uuidString
    var marker:String {"[\n// Pulse temporary "+token+"\n"}
    init(_ store:Store){self.store=store}
    func write(_ data:Data)throws {
        let handle=try FileHandle(forWritingTo:store.live)
        defer {try? handle.close()}
        try handle.write(contentsOf:data)
        try handle.truncate(atOffset:UInt64(data.count))
        try handle.synchronize()
        guard try store.read()==data else{throw Failure("实体预览写入校验失败。")}
    }
    func recover()throws {
        guard fm.fileExists(atPath:backup.path) else{return}
        let original=try Data(contentsOf:backup)
        if let live=try store.read(),live.starts(with:Data("[\n// Pulse temporary ".utf8)) {
            try write(original)
        }
        try fm.removeItem(at:backup)
    }
    func start(_ original:Data?)throws{
        guard let original,try store.read()==original else{throw Failure("请先重新读取 MTMR 配置。")}
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        try original.write(to:backup,options:.withoutOverwriting)
        mode=nil
        previous=original
        last=original
    }
    func update(_ layout:Layout)throws {
        guard previous != nil else{return}
        guard try store.read()==last else{throw Failure("配置已由其他窗口更改，请关闭预览后重新读取。")}
        if mode != layout.prefs.mode {
            try? fm.removeItem(at:folder.appendingPathComponent(".monitor-v2"))
            mode=layout.prefs.mode
        }
        let rendered=try store.render(layout,preview:folder)
        let bytes=Data(marker.utf8)+rendered.dropFirst(2)
        guard try store.read()==last else{throw Failure("检测到外部配置更改，预览暂停。请关闭预览并重新读取。")}
        do {
            try write(bytes)
            last=bytes
        }catch{
            if let current=try? store.read(),current.starts(with:Data(marker.utf8)),let previous {
                try write(previous)
                last=previous
            }
            throw error
        }
    }
    func stop()throws {
        guard let original=previous else{return}
        let current=try store.read()
        let conflict=current != last && current != original
        if !conflict && current != original {try write(original)}
        if conflict {
            try fm.createDirectory(at:store.history,withIntermediateDirectories:true)
            try fm.moveItem(at:backup,to:store.history.appendingPathComponent("\(Int(Date().timeIntervalSince1970*1000))-preview.json"))
        }else {try fm.removeItem(at:backup)}
        previous=nil;last=nil
        if conflict {throw Failure("已保留外部更改，原配置已存入备份。请重新读取。")}
    }
}

extension Editor {
    func toggleLive(_ on:Bool) {
        do {
            if on {
                check()
                guard running else {throw Failure("请先启动 MTMR。")}
                try session.start(original)
                live=true
                queuePreview()
            }else{
                try endLive()
                message="已恢复原布局，编辑内容仍在窗口中"
                problem=false
            }
        }catch{fail(error)}
    }
    func endLive()throws {
        pending?.cancel()
        defer{ live=session.previous != nil }
        try session.stop()
    }
    func queuePreview(){
        guard live else{return}
        pending?.cancel()
        guard layout.fits else {message="布局超宽，保留上一次预览";return}
        pending=Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds:260_000_000)
            guard let self,!Task.isCancelled,self.live else{return}
            do {
                try self.session.update(self.layout)
                self.message="已发送到实体栏 · 关闭预览可还原"
                self.problem=false
            }catch{self.fail(error)}
        }
    }
}
