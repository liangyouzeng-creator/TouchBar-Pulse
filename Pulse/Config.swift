import AppKit
import CryptoKit

struct Failure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
let fm = FileManager.default
typealias Item = [String:Any]

struct Shortcut: Codable, Identifiable, Equatable {
    let id: String
    var path: String
    init(_ url: URL) throws {
        let url = url.standardizedFileURL
        guard url.pathExtension.lowercased() == "app",
              let b = Bundle(url:url), let id = b.bundleIdentifier, !id.isEmpty,
              id.range(of:"[^a-zA-Z0-9._-]", options:.regularExpression) == nil,
              let exe = b.executableURL, fm.isExecutableFile(atPath:exe.path) else {
            throw Failure("请选择有效的 .app 应用程序。")
        }
        self.id = id
        path = url.path
    }
    var url: URL? {
        if !path.isEmpty, Bundle(path:path)?.bundleIdentifier == id, fm.fileExists(atPath:path) { return URL(fileURLWithPath:path) }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)
    }
    var name: String {
        guard let url else { if path.isEmpty {return id}; return URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent }
        let title = fm.displayName(atPath:url.path)
        return title.hasSuffix(".app") ? String(title.dropLast(4)) : title
    }
    var icon: NSImage { NSWorkspace.shared.icon(forFile:url?.path ?? path) }
    func png() throws -> String {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:96,pixelsHigh:96,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
              let ctx = NSGraphicsContext(bitmapImageRep:rep) else { throw Failure("无法创建图标。") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        icon.draw(in:NSRect(x:0,y:0,width:96,height:96))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using:.png,properties:[:]) else { throw Failure("无法读取图标。") }
        return data.base64EncodedString()
    }
}

struct Layout: Codable, Equatable {
    var apps: [Shortcut]
    var options:Options?
    var ssd = true, ram = true, graph = true, customShot = false
    static var defaults: Layout {
        let urls = ["/System/Library/CoreServices/Finder.app","/Applications/Safari.app","/System/Applications/Notes.app","/System/Applications/Utilities/Terminal.app"]
        return Layout(apps:urls.compactMap { try? Shortcut(URL(fileURLWithPath:$0)) })
    }
    mutating func add(_ app: Shortcut) throws {
        guard !apps.contains(where:{$0.id == app.id}) else { throw Failure("已添加「\(app.name)」。") }
        guard apps.count < 100 else { throw Failure("单个方案最多添加 100 个应用。") }
        apps.append(app)
    }
    mutating func move(_ id: String, to target: Int) {
        guard let i = apps.firstIndex(where:{$0.id==id}), apps.indices.contains(target) else { return }
        let entry = apps.remove(at:i)
        apps.insert(entry,at:target)
    }
}

let marker = "// TouchBar Pulse v1 "
func parse(_ data: Data) throws -> [Item] {
    let json = String(decoding:data,as:UTF8.self).components(separatedBy:"\n").filter {
        !$0.trimmingCharacters(in:.whitespaces).hasPrefix("//")
    }.joined(separator:"\n")
    guard let items = try JSONSerialization.jsonObject(with:Data(json.utf8)) as? [Item] else { throw Failure("无法解析 MTMR 配置。") }
    return items
}
func imported(_ data: Data?) -> Layout? {
    guard let data, let items = try? parse(data) else { return nil }
    if let line = String(decoding:data,as:UTF8.self).components(separatedBy:"\n").first(where:{$0.hasPrefix(marker)}),
       let bytes = Data(base64Encoded:String(line.dropFirst(marker.count))),
       let profile = try? Layout.load(bytes) { return profile }
    // Legacy personal preset, read only. Never execute imported scripts.
    guard items.count == 10, items[1]["title"] as? String == "esc",
          (items.last?["source"] as? Item)?["filePath"] as? String == fm.homeDirectoryForCurrentUser.path+"/.mtmr/mem_curve.sh" else { return nil }
    let apps = items[3...6].compactMap { item -> Shortcut? in
        guard let command = (item["actionAppleScript"] as? Item)?["inline"] as? String,
              let path = command.split(separator:"'").dropFirst().first else { return nil }
        return try? Shortcut(URL(fileURLWithPath:String(path)))
    }
    return apps.count == 4 ? Layout(apps:apps,customShot:true) : nil
}

func quote(_ s:String) -> String {
    "'" + s.replacingOccurrences(of:"'",with:"'\\''") + "'"
}
func shell(_ command:String) -> String {
    let escaped = command.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
    return "do shell script \"\(escaped)\""
}

struct Store {
    let root: URL
    var live: URL { root.appendingPathComponent("MTMR/items.json") }
    var base: URL { root.appendingPathComponent("TouchBar Pulse") }
    var history: URL { base.appendingPathComponent("Backups") }
    var latest: URL? {
        (try? fm.contentsOfDirectory(at:history,includingPropertiesForKeys:nil))?
            .filter{$0.pathExtension=="json"}.sorted{$0.lastPathComponent > $1.lastPathComponent}.first
    }
    func read() throws -> Data? {
        guard fm.fileExists(atPath:live.path) else { return nil }
        return try Data(contentsOf:live)
    }
    // A new runtime version never overwrites files used by an older backup.
    func runtime() throws -> URL {
        let files = try ["monitor","lyrics","ssd_touchbar.sh","mem_touchbar.sh"].map { name -> (String,Data) in
            guard let url = Bundle.main.resourceURL?.appendingPathComponent(name) else { throw Failure("程序资源缺失。") }
            return (name,try Data(contentsOf:url))
        }
        var hash = SHA256()
        for (_,bytes) in files { hash.update(data:bytes) }
        let key = hash.finalize().prefix(10).map { String(format:"%02x",$0) }.joined()
        let dir = base.appendingPathComponent("Runtime/"+key)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        for (name,bytes) in files {
            let url = dir.appendingPathComponent(name)
            if (try? Data(contentsOf:url)) != bytes { try bytes.write(to:url,options:.atomic) }
            try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:url.path)
        }
        return dir
    }
    func render(_ layout:Layout,preview:URL?=nil) throws -> Data {
        try layout.validate()
        guard layout.fits else { throw Failure("空间不足，请减少应用或监控项。") }
        var rows = [String]()
        func append(_ label:String,_ item:Item) throws {
            let bytes = try JSONSerialization.data(withJSONObject:item,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
            let title = label.components(separatedBy:.newlines).joined(separator:" ")
            rows.append("// "+title+"\n"+String(decoding:bytes,as:UTF8.self))
        }
        func button(_ width:Int,_ script:String) -> Item {
            ["type":"staticButton","width":width,"title":"","bordered":false,"align":"left",
             "action":"appleScript","actionAppleScript":["inline":script]]
        }
        let opt=layout.prefs
        try append("安全留白",["type":"staticButton","width":opt.margin,"title":"","bordered":false,"align":"left"])
        func launcher(_ app:Shortcut)throws->Item {
            guard let url=app.url,try Shortcut(url).id==app.id else{throw Failure("未安装「\(app.name)」，请替换或移除。")}
            var item=button(layout.width,shell("/usr/bin/open -b "+quote(app.id)))
            item["align"]="center"
            item["image"]=["base64":try app.png()]
            return item
        }
        let dir=try runtime()
        let session=preview ?? dir.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:session,withIntermediateDirectories:true)
        let lyricScript=session.appendingPathComponent("lyrics.sh")
        if opt.tools.active.contains(.lyrics) {
            let pArgs = "\(opt.tools.selectedPlayer.rawValue) \(opt.tools.activeColor.sgr) \(opt.tools.dimColor.sgr) \(opt.tools.karaokeEnabled ? 1 : 0) \(opt.tools.lyricSpan)"
            let cmd = """
            #!/bin/sh
            exec \(quote(dir.appendingPathComponent("lyrics").path)) \(pArgs)

            """
            try Data(cmd.utf8).write(to:lyricScript,options:.atomic)
            try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:lyricScript.path)
        }
        let plan=layout.plan
        let close:Item=["type":"close","width":60,"align":"left"]
        var status=[Item]()
        let lyricFront = plan.frontTools.contains(.lyrics)
        let lyricPos = opt.tools.lyricPosition
        let lyricRows = lyricFront ? opt.tools.rows([.lyrics],opt.features.zh,overflow:false,script:lyricScript.path) : []
        var lyricInserted = false
        func insertLyrics(_ pos:String)throws {
            guard !lyricInserted else {return}
            if pos == "center" {
                let appsW = plan.count == 0 ? 0 : (layout.launchers.prefix(plan.count).reduce(0){$0+$1.span(layout.width)} + (plan.extraApps.isEmpty ? 0 : BarPlan.moreWidth))
                let leftUsed = opt.margin + layout.visible.filter{layout.side($0) == "left"}.reduce(0){$0+layout.size($1)} + appsW
                let rightUsed = layout.visible.filter{layout.side($0) == "right" && !plan.hidden.contains($0)}.reduce(0){$0+layout.size($1)} + (plan.hidden.isEmpty ? 0 : BarPlan.statusWidth) + plan.frontTools.filter{$0 != .lyrics}.reduce(0){$0+opt.tools.span($1)}
                let lyricW = opt.tools.span(.lyrics)
                let maxPad = max(0, 912 - leftUsed - rightUsed - lyricW)
                let idealPad = max(0, (960 - lyricW) / 2 - leftUsed)
                let pad = min(maxPad, idealPad)
                if pad > 12 {
                    try append("居中左侧占位",["type":"staticButton","title":"","bordered":false,"width":pad,"align":"center"])
                }
            }
            for row in lyricRows { try append("MTMR · Anton Palgunov & contributors",row) }
            lyricInserted = true
        }
        for part in layout.visible {
            if lyricFront && lyricPos == "left" && !lyricInserted && part == .apps {
                try insertLyrics("left")
            }
            let side=layout.side(part)
            let width=layout.size(part)
            switch part {
            case .apps:
                func shortcut(_ entry:Launcher)throws->(String,Item) {
                    switch entry {
                    case .single(let app):return (app.name,try launcher(app))
                    case .group(let name,let apps):
                        let children=[close]+(try apps.map(launcher))
                        return ("分组 "+name,["type":"group","align":"center","title":name,"bordered":true,"width":entry.span(layout.width),"items":children])
                    }
                }
                for entry in layout.launchers.prefix(plan.count) {
                    let (name,item)=try shortcut(entry)
                    try append(name,item)
                }
                if !plan.extraApps.isEmpty {
                    let children=[close]+(try plan.extraApps.map{try shortcut($0).1})
                    try append("更多应用",["type":"group","align":"center","title":"•••","bordered":true,"width":BarPlan.moreWidth,"items":children])
                }
                if lyricFront && lyricPos == "center" && !lyricInserted {
                    try insertLyrics("center")
                }
            case .esc,.shot:
                let shot=opt.features.keySpec(layout.customShot).1
                var item=button(width,"tell application \"System Events\" to key code "+(part == .esc ? "53":shot))
                item["align"]=side
                if part == .esc {item["title"]="esc";item.removeValue(forKey:"bordered")}
                else {item["image"]=["systemName":opt.features.key.symbol]}
                try append(opt.name(part),item)
            default:
                let command:String, source:String
                if part == .graph || part == .net || part == .battery {
                    let run="cd "+quote(session.path)+" && "+quote(dir.appendingPathComponent("monitor").path)
                    let args=" \(layout.points) \(opt.mode) \(opt.features.language) \(opt.features.style)"
                    switch part {
                    case .net:command=run+" flip"+args; source=run+" net"+args+(opt.features.icons ? " | /usr/bin/sed -E 's/^(网速|NET)//'":"")
                    case .battery:command="/usr/bin/open x-apple.systempreferences:com.apple.Battery-Settings.extension";source=run+" battery"+args
                    default:command=run+" next"+args;source=run+" read"+args
                    }
                } else {
                    let disk=part == .ssd
                    command=disk ? "/usr/bin/open x-apple.systempreferences:com.apple.settings.Storage":"/usr/bin/open -b com.apple.ActivityMonitor"
                    let filter=opt.features.icons ? " | /usr/bin/sed 's/^"+part.rawValue+" //'" : " | /usr/bin/sed 's/^"+part.rawValue+"/"+layout.label(part)+"/'"
                    let read=disk ? "/bin/sh "+quote(dir.appendingPathComponent("ssd_touchbar.sh").path) : "cd "+quote(session.path)+" && "+quote(dir.appendingPathComponent("monitor").path)+" ram"
                    source=read+layout.format(part).filter+filter
                }
                let action:Item=["trigger":"singleTap","action":"appleScript","actionAppleScript":["inline":shell(command)]]
                var item:Item=["width":width,"bordered":false,"align":plan.hidden.contains(part) ? "center":side,"refreshInterval":(part == .ssd || part == .battery) ? opt.diskInterval:opt.interval,"actions":[action]]
                if part == .graph && !opt.features.trend {
                    // The helper returns a caption followed by a ring frame key on line two.
                    let code="set rowsOut to paragraphs of ("+shell(source)+")\nif (count of rowsOut) < 2 then return {\"--\", \"gray0\"}\nreturn {item 1 of rowsOut, item 2 of rowsOut}"
                    item["type"]="appleScriptTitledButton"
                    item["source"]=["inline":code]
                    item["alternativeImages"]=try Ring.images.get()
                }else{
                    let script=session.appendingPathComponent(part.rawValue+".sh")
                    try Data(("#!/bin/sh\nexec 2>/dev/null\n"+source+"\nexit 0\n").utf8).write(to:script,options:.atomic)
                    try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:script.path)
                    item["type"]="shellScriptTitledButton"
                    item["source"]=["filePath":script.path]
                }
                if opt.features.icons && [.ssd,.ram,.net].contains(part) {item["image"]=["systemName":part.symbol]}
                if part == .battery && opt.features.icons {
                    item["type"]="appleScriptTitledButton"
                    item["source"]=["inline":"set rawValue to "+shell(source)+"\nset cap to last word of rawValue\nif rawValue starts with \"⚡\" then return {cap & \"%\", \"charging\"}\ntry\nset pct to cap as integer\nreturn {cap & \"%\", ((round (pct / 25)) as text)}\non error\nreturn {\"--\", \"0\"}\nend try"]
                    var pictures=["charging":["systemName":"battery.100.bolt"]]
                    for n in 0...4 {pictures[String(n)]=["systemName":"battery."+String(n*25)]}
                    item["alternativeImages"]=pictures
                }
                if plan.hidden.contains(part) {status.append(item)}
                else {try append(opt.name(part),item)}
            }
        }
        if !status.isEmpty {
            try append("收纳的监控",["type":"group","align":"right","title":(opt.features.zh ? "状态 ":"Stats ")+String(status.count),"width":BarPlan.statusWidth,"bordered":true,"items":[close]+status])
        }
        let tailTools = lyricInserted ? plan.frontTools.filter{$0 != .lyrics} : plan.frontTools
        for row in opt.tools.rows(tailTools,opt.features.zh,overflow:false,script:lyricScript.path) {
            try append("MTMR · Anton Palgunov & contributors",row)
        }
        if !plan.extraTools.isEmpty {try append("MTMR · Anton Palgunov & contributors · github.com/Toxblh/MTMR",opt.tools.group(plan.extraTools,opt.features.zh,script:lyricScript.path))}
        let metadata = try JSONEncoder().encode(layout).base64EncodedString()
        let data = Data(("[\n"+marker+metadata+"\n"+rows.joined(separator:",\n")+"\n]\n").utf8)
        guard try parse(data).count == rows.count else { throw Failure("布局校验失败。") }
        return data
    }
    func commit(_ bytes:Data, expected:Data?) throws {
        guard try read()==expected else { throw Failure("MTMR 配置已被其他程序修改，请重新读取后再试。") }
        try fm.createDirectory(at:live.deletingLastPathComponent(),withIntermediateDirectories:true)
        if let old=expected {
            try fm.createDirectory(at:history,withIntermediateDirectories:true)
            let file = history.appendingPathComponent("\(Int(Date().timeIntervalSince1970*1000))-\(UUID().uuidString).json")
            try old.write(to:file,options:.withoutOverwriting)
        }
        try bytes.write(to:live,options:.atomic)
    }
}
