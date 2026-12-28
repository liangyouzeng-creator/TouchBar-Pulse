import SwiftUI
import IOKit

enum Page:String,CaseIterable {
    case home="使用引导", apps="快捷应用", layout="布局编辑", stats="性能监控",widgets="组件库", arcade="开源扩展", plans="配置方案", restore="恢复与备份"
    var icon:String {
        switch self {
        case .home:return "house"
        case .apps:return "square.grid.2x2"
        case .layout:return "slider.horizontal.3"
        case .widgets:return "square.grid.3x3"
        case .arcade:return "sparkles"
        case .stats:return "waveform.path.ecg"
        case .plans:return "square.stack.3d.up"
        case .restore:return "clock.arrow.circlepath"
        }
    }
}
struct Plan:Codable,Identifiable {
    var id=UUID()
    var title:String
    var layout:Layout
}
struct Sample {
    var disk="SSD --",memory="RAM --",graph="…",battery="…",net="…"
}
final class Meter {
    let queue=DispatchQueue(label:"pulse.sample",qos:.utility)
    let folder=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var value=Sample()
    var lastRAM=Date.distantPast,lastDisk=Date.distantPast
    var mode=0,count=0
    var lastFeatures:Features?
    func flip(){queue.async{[self] in _=run("monitor",["flip"]);lastRAM = .distantPast}}
    init(){try? fm.createDirectory(at:folder,withIntermediateDirectories:true)}
    deinit {try? fm.removeItem(at:folder)}
    func run(_ name:String,_ args:[String]=[])->String {
        let task=Process(), pipe=Pipe()
        task.currentDirectoryURL=folder
        let exe=Bundle.main.resourceURL!.appendingPathComponent(name)
        task.executableURL=name=="monitor" ? exe : URL(fileURLWithPath:"/bin/sh")
        task.arguments=name=="monitor" ? args:[exe.path]
        task.standardOutput=pipe
        task.standardError=FileHandle.nullDevice
        do {try task.run()}catch{return "--"}
        let bytes=pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return bytes.isEmpty ? "--":String(decoding:bytes,as:UTF8.self)
    }
    func update(_ opt:Options,_ points:Int,_ selected:Int,done:@escaping(Sample)->Void) {
        queue.async { [self] in
            let now=Date()
            let f=opt.features
            let args=[String(points),String(selected),f.language,f.style]
            if lastFeatures != f {
                lastFeatures=f
                lastRAM = .distantPast
                lastDisk = .distantPast
            }
            if count != points || mode != selected {
                count=points;mode=selected
                try? fm.removeItem(at:folder.appendingPathComponent(".monitor-v2"))
                lastRAM = .distantPast
            }
            if now.timeIntervalSince(lastRAM)>=Double(opt.interval)-0.15 {
                value.memory=run("monitor",["ram"])
                value.graph=run("monitor",["read"]+args)
                if f.net {value.net=run("monitor",["net"]+args)}
                lastRAM=now
            }
            if now.timeIntervalSince(lastDisk)>=Double(opt.diskInterval)-0.15 {
                value.disk=run("ssd_touchbar.sh")
                if f.battery {value.battery=run("monitor",["battery"]+args)}
                lastDisk=now
            }
            let result=value
            DispatchQueue.main.async {done(result)}
        }
    }
}
extension Store {
    var plans:URL {base.appendingPathComponent("Plans.json")}
    var backups:[URL] {
        ((try? fm.contentsOfDirectory(at:history,includingPropertiesForKeys:nil)) ?? []).filter{$0.pathExtension=="json"}.sorted{$0.lastPathComponent > $1.lastPathComponent}
    }
}
enum Action {case apply,native,restore(URL),remove(UUID)}
extension Editor {
    func sample() {
        guard !sampling else{return}
        sampling=true
        meter.update(layout.prefs,layout.points,previewMode){ [weak self] val in self?.readings=val; self?.sampling=false }
    }
    func switchMode(){
        previewMode=(previewMode+1)%3
        sample()
    }
    func refreshMTMR() {
        let active=NSRunningApplication.runningApplications(withBundleIdentifier:mtmrID).contains{!$0.isTerminated}
        if running != active {running=active}
        let installed=active || mtmr != nil
        if hasMTMR != installed {hasMTMR=installed}
    }
    func check() {
        let service=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceNameMatching("lcddfr"))
        hardware=service != 0 || NSClassFromString("DFRElement") != nil && FileManager.default.fileExists(atPath:"/dev/touchbar")
        if service != 0 {IOObjectRelease(service)}
        refreshMTMR()
        resources=["monitor","ssd_touchbar.sh","mem_touchbar.sh"].allSatisfy{fm.fileExists(atPath:Bundle.main.resourceURL!.appendingPathComponent($0).path)}
        backups=store.backups
    }
    func updatePlans(_ list:[Plan]) {
        do {
            try fm.createDirectory(at:store.base,withIntermediateDirectories:true)
            try JSONEncoder().encode(list).write(to:store.plans,options:.atomic)
            plans=list
            message="方案已保存到本机";problem=false
        } catch {fail(error)}
    }
    func savePlan(){
        let title=planName.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty,!plans.contains(where:{$0.title==title}) else{fail(Failure("请输入不同的方案名称。"));return}
        updatePlans([Plan(title:title,layout:layout)]+plans)
        planName=""
    }
    func load(_ value:Layout) {
        edit{$0=value}
        previewMode=value.prefs.mode
        openGroup=nil
        sample()
    }
    func exportPlan(){
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.json]
        panel.nameFieldStringValue="Touch Bar pulse最终版.json"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {
            guard url.standardizedFileURL != store.live.standardizedFileURL else{throw Failure("请选择其他文件，不能覆盖 MTMR 配置。")}
            try layout.portable().write(to:url,options:.atomic)
            message="已导出方案，不含本机路径和应用图标";problem=false
        }catch{fail(error)}
    }
    func importPlan(){
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.json]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {
            let value=try Layout.load(Data(contentsOf:url),external:true)
            load(value)
            page = .apps
            message="已导入到预览，请检查应用后再应用"
        }catch{fail(error)}
    }
    func ask(_ request:Action){
        action=request
        switch request {
        case .apply:
            prompt="应用到 Touch Bar？"
            detail="将备份并替换整份 MTMR 配置，然后重启 MTMR。其他自定义组件不会合并。"
        case .native:
            prompt="切换回系统 Touch Bar？"
            detail="将退出 MTMR，保留所有配置和登录项。重新打开 MTMR 即可恢复。其他 Touch Bar 工具仍可能接管显示。"
        case .restore(let url):
            prompt="恢复选中的备份？"
            detail="将先备份当前配置，再载入 "+backupTitle(url)+" 的配置并重启 MTMR。未应用的修改会丢失。"
        case .remove:
            prompt="删除本机方案？"
            detail="只删除已保存的方案，不影响当前 Touch Bar。"
        }
        showConfirm=true
    }
    func backupTitle(_ url:URL)->String {
        let ms=Double(url.lastPathComponent.split(separator:"-").first ?? "") ?? 0
        return Date(timeIntervalSince1970:ms/1000).formatted(date:.numeric,time:.standard)
    }
    func perform(){
        do {
            switch action {
            case .remove(let id):updatePlans(plans.filter{$0.id != id}); return
            case .native:try endLive();restart(stop:true);return
            case .apply,.restore:
                guard mtmr != nil else{throw Failure("请先安装 MTMR。")}
                try endLive()
                let data:Data
                if case .restore(let url)=action { data=try Data(contentsOf:url) }
                else {data=try store.render(layout)}
                try store.commit(data,expected:original)
                reload()
                restart(stop:false)
            }
        }catch{fail(error)}
    }
    func restart(stop:Bool) {
        busy=true; problem=false
        message=stop ? "正在退出 MTMR…":"正在打开 MTMR…"
        Task {
            defer{check();busy=false}
            let processes=NSRunningApplication.runningApplications(withBundleIdentifier:mtmrID)
            for p in processes {_=p.terminate()}
            for _ in 0..<40 where processes.contains(where:{!$0.isTerminated}) {
                try? await Task.sleep(nanoseconds:100_000_000)
            }
            guard !processes.contains(where:{!$0.isTerminated}) else{fail(Failure("MTMR 仍在运行，请手动退出。"));return}
            if stop {message="MTMR 已退出，配置已保留";return}
            guard let url=mtmr else{fail(Failure("未找到 MTMR。"));return}
            let cfg=NSWorkspace.OpenConfiguration()
            cfg.activates=false
            do { _=try await NSWorkspace.shared.openApplication(at:url,configuration:cfg)
                message="MTMR 已启动，请检查实体 Touch Bar"
            }catch{fail(error)}
        }
    }
}
