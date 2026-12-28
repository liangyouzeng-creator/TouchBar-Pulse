import SwiftUI
import UniformTypeIdentifiers

let teal = Color(nsColor:NSColor(name:nil){$0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? .systemMint:NSColor(srgbRed:0,green:0.46,blue:0.41,alpha:1)})
let mtmrID = "Toxblh.MTMR"

@MainActor final class Editor: ObservableObject {
    let store:Store
    let session:PreviewSession
    @Published var live=false
    @Published var tips=false
    var pending:Task<Void,Never>?
    var original:Data?
    @Published var layout = Layout.defaults
    @Published var initial:Layout?
    @Published var message = ""
    @Published var problem = false
    @Published var drop = false
    @Published var busy = false
    @Published var showConfirm = false
    @Published var page:Page = .home
    @Published var prompt=""
    var detail=""
    var action:Action = .apply
    @Published var plans=[Plan]()
    @Published var backups=[URL]()
    @Published var planName=""
    @Published var groupName=""
    @Published var groupApp:Shortcut?
    @Published var openGroup:String?
    @Published var moreTools=false
    @Published var moreApps=false
    @Published var moreStats=false
    @Published var previewMode=0
    @Published var readings=Sample()
    @Published var running=false
    @Published var hasMTMR=false
    @Published var hardware=false
    @Published var resources=false
    var sampling=false
    let meter=Meter()
    var changed:Bool { layout != initial }
    var mtmr: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier:mtmrID) }
    init(store:Store) {
        self.store=store
        session=PreviewSession(store)
        do { try session.recover() } catch { fail(error);return }
        reload()
        if let data=try? Data(contentsOf:store.plans) {
            do { let saved=try JSONDecoder().decode([Plan].self,from:data)
                for plan in saved {try plan.layout.validate()}
                plans=saved
            }catch{fail(error)}
        }
        check()
        sample()
    }
    func reload() {
        do {
            try endLive()
            original = try store.read()
            initial = imported(original)
            layout = initial ?? .defaults
            layout.prefs.features.revision=6
            previewMode=layout.prefs.mode;openGroup=nil
            message = initial == nil ? "已载入默认布局，应用前会备份现有配置。" : (changed ? "新布局尚未应用，可开启实体预览":"已读取本机配置")
            problem = false
        } catch { fail(error) }
    }
    func fail(_ error:Error) { message=error.localizedDescription; problem=true }
    func edit(_ block:(inout Layout)throws->Void) {
        do {
            var value = layout
            try block(&value)
            layout = value
            problem = false
            message = changed ? "有未应用的更改" : "已读取本机配置"
        } catch { fail(error) }
    }
    func choose(_ index:Int?=nil) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes=[.applicationBundle]
        panel.directoryURL=URL(fileURLWithPath:"/Applications")
        panel.allowsMultipleSelection=index==nil
        panel.canChooseDirectories=false
        panel.prompt=index==nil ? "添加":"替换"
        panel.message="选择要放到 Touch Bar 上的应用"
        if panel.runModal() == .OK {
            if let index,let url=panel.url { edit{try $0.replace(index,with:Shortcut(url))} }
            else {add(panel.urls)}
        }
    }
    func add(_ urls:[URL]) {
        edit { value in for url in urls { try value.add(Shortcut(url)) } }
    }
}

final class AppDelegate:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification){
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
@main struct PulseApp:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = Editor(store:Store(root:fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]))
    var body:some Scene {
        Window("TouchBar Pulse 0.9.0",id:"pulse"){ EditorView(model:model) }
            .windowResizability(.contentSize).windowStyle(.hiddenTitleBar)
    }
}
