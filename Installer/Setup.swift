import SwiftUI

@main struct Setup:App {
    var body:some Scene {
        Window("安装 TouchBar Pulse",id:"setup") { SetupPanel() }
            .windowResizability(.contentSize)
    }
}
final class SetupState:ObservableObject {
    @Published var working=false
    @Published var error=""
}
struct SetupPanel:View {
    @StateObject private var state=SetupState()
    var working:Bool {
        get {state.working}
        nonmutating set {state.working=newValue}
    }
    var error:String {
        get {state.error}
        nonmutating set {state.error=newValue}
    }
    var hasMTMR:Bool {
        ["/Applications/MTMR.app",NSHomeDirectory()+"/Applications/MTMR.app"].contains { FileManager.default.fileExists(atPath:$0) }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            HStack(spacing:16){
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:68,height:68)
                VStack(alignment:.leading,spacing:4){
                    Text("TouchBar Pulse").font(.largeTitle.bold())
                    Text("0.9.0 Beta  ·  MacBook Pro  ·  macOS 13+").foregroundStyle(.secondary)
                }
            }
            Text("安装到个人「应用程序」文件夹。保留已有布局，安装后再决定是否应用新布局。").fixedSize(horizontal:false,vertical:true)
            GroupBox {
                VStack(alignment:.leading,spacing:14){
                    Label(hasMTMR ? "已找到 MTMR，将直接使用":"将从官方 GitHub 下载并校验 MTMR 0.29.1",systemImage:hasMTMR ? "checkmark.circle.fill":"arrow.down.circle").foregroundStyle(.teal)
                    Divider()
                    Text("安装后按需授权给 MTMR").font(.headline)
                    Label("辅助功能　用于 Esc、截图和模拟按键",systemImage:"accessibility")
                    Label("自动化　　首次调用系统事件或控制播放器时确认",systemImage:"gearshape.2")
                    Label("屏幕录制　可选，仅网易云备用识别使用",systemImage:"rectangle.dashed.badge.record")
                }.frame(maxWidth:.infinity,alignment:.leading).padding(10)
            }
            Text("安装不会替你授予权限。首次打开时，请按 macOS 的提示选择。").foregroundStyle(.secondary).font(.callout)
            if !error.isEmpty {Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)}
            HStack {
                if working {ProgressView().controlSize(.small); Text("正在安装并校验…")}
                Spacer()
                Button("取消"){NSApp.terminate(nil)}.disabled(working)
                Button(error.isEmpty ? "安装并打开":"重试"){install()}.buttonStyle(.borderedProminent).tint(.teal).disabled(working).keyboardShortcut(.defaultAction)
            }.controlSize(.large)
        }.padding(28).frame(width:520).interactiveDismissDisabled(working)
        .onAppear {NSApp.activate(ignoringOtherApps:true)}
    }
    func install(){
        guard let url=Bundle.main.url(forResource:"install",withExtension:"sh") else {error="安装文件不完整";return}
        working=true
        error=""
        DispatchQueue.global(qos:.userInitiated).async {
            let task=Process(), log=Pipe()
            task.executableURL=URL(fileURLWithPath:"/bin/bash")
            task.arguments=[url.path,"--install"]
            task.standardOutput=log; task.standardError=log
            do {
                try task.run()
                let data=log.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                let ok=task.terminationStatus==0
                let message=String(decoding:data,as:UTF8.self).split(separator:"\n").suffix(2).joined(separator:"\n")
                DispatchQueue.main.async {
                    working=false
                    if ok {NSApp.terminate(nil)}
                    else {error=message.isEmpty ? "安装中断，请检查网络和文件权限。":message}
                }
            } catch let failure {
                DispatchQueue.main.async { working=false; error=failure.localizedDescription }
            }
        }
    }
}
