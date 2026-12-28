import SwiftUI
import UniformTypeIdentifiers

private let timer=Timer.publish(every:1,on:.main,in:.common).autoconnect()
private final class Motion:ObservableObject { @Published var offset:CGFloat=0 }
struct Slide<Content:View>:View {
    let index:Int,total:Int
    let unit:CGFloat
    let onMove:(Int)->Void
    @ViewBuilder var content:()->Content
    @StateObject private var motion=Motion()
    var body:some View {
        content().contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance:6,coordinateSpace:.global)
                .onChanged{v in motion.offset=max(-CGFloat(index)*unit,min(CGFloat(total-1-index)*unit,v.translation.width))}
                .onEnded{v in
                    let target=min(total-1,max(0,index+Int((v.translation.width/unit).rounded())))
                    motion.offset=0
                    if target != index {withAnimation(.easeOut(duration:0.16)){onMove(target)}}
                })
            .offset(x:motion.offset).zIndex(motion.offset==0 ? 0:1)
    }
}
extension View {
    func panel()->some View {
        padding(16).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(Color.primary.opacity(0.08)))
    }
}

struct Reading {
    let title:String,percent:String,color:Color,fraction:Double
    init(_ raw:String) {
        let lines=raw.split(separator:"\n")
        let caption=lines.first?.split(separator:" ") ?? []
        let code=String(lines.dropFirst().first ?? "gray0")
        title=String(caption.first ?? "—")
        percent=String(caption.last ?? "--")
        color=Color(nsColor:Ring.colors[code.filter{$0.isLetter}] ?? .systemGray)
        fraction=min(1,max(0,(Double(percent.dropLast()) ?? 0)/100))
    }
}
struct ActivityRing:View {
    let data:Reading
    let diameter:CGFloat
    var body:some View {
        ZStack{
            Circle().stroke(data.color.opacity(0.22),lineWidth:diameter*0.128)
            Circle().trim(from:0,to:data.fraction)
                .stroke(data.color,style:StrokeStyle(lineWidth:diameter*0.128,lineCap:.round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration:0.32),value:data.fraction)
        }.frame(width:diameter*0.86,height:diameter*0.86).frame(width:diameter,height:diameter)
    }
}
struct LiveBar:View {
    @ObservedObject var m:Editor
    var l:Layout {m.layout}
    var statusTitle:String {l.prefs.features.zh ? "状态":"Stats"}
    func readout(_ part:Part,_ value:String)->some View {
        let cap=Int(value.filter{$0.isNumber}) ?? 0
        let battery=value.contains("⚡") ? "battery.100.bolt":"battery."+String(min(4,(cap+12)/25)*25)
        let icon=part == .battery ? battery:part.symbol
        let text=value.replacingOccurrences(of:"网速",with:"").replacingOccurrences(of:"NET",with:"")
        let short=(part == .net ? text:value.split(separator:" ").dropFirst().joined(separator:" "))
        return HStack(spacing:5){
            if l.prefs.features.icons {Image(systemName:icon).font(.system(size:15,weight:.medium))}
            Text(l.prefs.features.icons && !short.isEmpty ? short:value)
        }
    }
    func icon(_ a:Shortcut)->some View {
        Button{
            if let url=a.url {NSWorkspace.shared.open(url)}
            else {m.fail(Failure("找不到该应用。"))}
        } label:{
            Image(nsImage:a.icon).resizable().frame(width:27,height:27)
        }.help("打开 "+a.name)
    }
    func chip(_ title:String, _ tap:@escaping()->Void)->some View {
        Button(action:tap){Text(title).padding(.horizontal,8).padding(.vertical,5)
            .background(.white.opacity(0.14),in:RoundedRectangle(cornerRadius:7))}
    }
    @ViewBuilder func entry(_ item:Launcher)->some View {
        switch item {
        case .single(let a):icon(a)
        case .group(let name,_):chip(name){m.openGroup=name}
        }
    }
    @ViewBuilder func part(_ p:Part, _ plan:BarPlan)->some View {
        switch p {
        case .apps:
            HStack(spacing:0){
                ForEach(Array(l.launchers.prefix(plan.count))){ item in
                    entry(item).frame(width:CGFloat(item.span(plan.width))*0.81)
                }
                if !plan.extraApps.isEmpty {
                    chip("•••"){m.moreApps=true}.frame(width:CGFloat(BarPlan.moreWidth)*0.81).help("更多应用")
                }
            }.frame(maxWidth: (plan.frontTools.contains(.lyrics) && l.prefs.tools.lyricPosition == "center") ? nil : .infinity)
        case .esc:Text("esc").padding(.vertical,5).padding(.horizontal,10).background(.white.opacity(0.16),in:RoundedRectangle(cornerRadius:6))
        case .shot:Button{m.page = .layout}label:{Image(systemName:l.prefs.features.key.symbol).font(.system(size:16))}.help("编辑 "+l.prefs.features.key.rawValue+" · "+l.prefs.features.keySpec(l.customShot).0)
        case .battery:Button{NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Battery-Settings.extension")!)}label:{readout(p,m.readings.battery)}.help("打开电池设置")
        case .net:Button{m.meter.flip();m.sample()}label:{readout(p,m.readings.net)}.help("切换上传和下载")
        case .ssd:Button{NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.settings.Storage")!)}label:{readout(p,l.display(p,m.readings.disk))}.help("打开储存空间")
        case .ram:Button{
            if let u=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.ActivityMonitor"){NSWorkspace.shared.open(u)}
        }label:{readout(p,l.display(p,m.readings.memory))}.help("打开活动监视器")
        case .graph:
            Button{m.switchMode()}label:{
                if l.prefs.features.trend && !m.readings.graph.contains("\n"){Text(m.readings.graph)}
                else {
                    let data=Reading(m.readings.graph)
                    HStack(spacing:6){
                        ActivityRing(data:data,diameter:21)
                        Text(data.title).foregroundStyle(.white.opacity(0.82))
                        Text(data.percent).fontWeight(.semibold)
                    }
                }
            }.help("切换预览指标")
        }
    }
    func back(_ action:@escaping()->Void)->some View {
        Button(action:action){Label("返回",systemImage:"chevron.backward.circle.fill")}.padding(.horizontal,12)
    }
    func toolPreview(_ w:Widget)->some View {
        HStack(spacing:4){
            if w.slider {
                Text(w.caption(l.prefs.features.zh)).font(.system(size:11,weight:.medium))
                Capsule().fill(Color.white.opacity(0.86)).frame(height:3)
                Image(systemName:w == .volume ? "speaker.wave.2.fill":"sun.max.fill").font(.system(size:13))
                Capsule().fill(Color.white.opacity(0.28)).frame(height:3)
            } else if w == .lyrics {
                Image(systemName:w.icon).foregroundStyle(l.prefs.tools.activeColor.color)
                if l.prefs.tools.karaokeEnabled {
                    HStack(spacing:0){
                        Text("同步").foregroundStyle(l.prefs.tools.activeColor.color)
                        Text("歌词").foregroundStyle(l.prefs.tools.dimColor.color)
                    }.font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(w.title).foregroundStyle(l.prefs.tools.activeColor.color).font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.7)
                }
            } else {
                Image(systemName:w.icon)
                Text(w == .dock ? "Dock":w.title).font(.system(size:11)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }.foregroundStyle(.white)
            .frame(width:CGFloat(l.prefs.tools.span(w))*0.81-2,height:30)
            .background(w == .lyrics ? Color.white.opacity(0.09) : Color.clear,in:RoundedRectangle(cornerRadius:6))
            .help(w.title)
    }
    var body:some View {
        let plan=l.plan
        HStack(spacing:2){
            if let group=m.openGroup {
                back{m.openGroup=nil}
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:14){ForEach(l.apps.filter{l.prefs.groups[$0.id]==group}){a in icon(a)}}
                }
            }else if m.moreApps && !plan.extraApps.isEmpty {
                back{m.moreApps=false}
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:14){ForEach(plan.extraApps){app in entry(app)}}
                }
            }else if m.moreStats && !plan.hidden.isEmpty {
                back{m.moreStats=false}
                ForEach(plan.hidden){p in part(p,plan).frame(width:CGFloat(l.size(p))*0.81)}
                Spacer(minLength:0)
            }else if m.moreTools {
                back{m.moreTools=false}
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:16){ForEach(plan.extraTools){w in toolPreview(w)}}
                }
            }else if !plan.fits {
                Label("布局超宽，缩短趋势或启用自动适配",systemImage:"arrow.left.and.right")
            }else{
                Color.clear.frame(width:CGFloat(l.prefs.margin)*0.78)
                let lyricFront = plan.frontTools.contains(.lyrics)
                let lyricPos = l.prefs.tools.lyricPosition
                let appsIdx = plan.primary.firstIndex(of:.apps) ?? plan.primary.count
                let leftParts = Array(plan.primary.prefix(appsIdx))
                let rightParts = Array(plan.primary.dropFirst(appsIdx).filter{$0 != .apps})
                ForEach(leftParts){p in part(p,plan).frame(width:CGFloat(l.size(p))*0.81)}
                if lyricFront && lyricPos == "left" {
                    toolPreview(.lyrics)
                }
                if plan.primary.contains(.apps) {
                    part(.apps,plan)
                }
                if lyricFront && lyricPos == "center" {
                    Spacer(minLength:0)
                    toolPreview(.lyrics)
                    Spacer(minLength:0)
                } else if !plan.primary.contains(.apps) {
                    Spacer(minLength:0)
                }
                ForEach(rightParts){p in part(p,plan).frame(width:CGFloat(l.size(p))*0.81)}
                if !plan.hidden.isEmpty {
                    chip(statusTitle+" "+String(plan.hidden.count)){m.moreStats=true}.frame(width:CGFloat(BarPlan.statusWidth)*0.81).help("查看其他监控")
                }
                let tailTools = (lyricFront && lyricPos != "right") ? plan.frontTools.filter{$0 != .lyrics} : plan.frontTools
                ForEach(tailTools){w in toolPreview(w)}
                if !plan.extraTools.isEmpty {
                    chip(l.prefs.features.zh ? "更多":"More"){m.moreTools=true}.frame(width:62)
                }
            }
        }.buttonStyle(.plain).font(.system(size:13,weight:.medium)).monospacedDigit().foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.75).padding(.trailing,8).frame(maxWidth:.infinity).frame(height:58)
            .background(LinearGradient(colors:[Color(white:0.115),Color(white:0.035)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:14))
            .shadow(color:.black.opacity(0.12),radius:5,y:3)
    }
}

struct EditorView:View {
    @ObservedObject var model:Editor
    var m:Editor {model}
    var l:Layout {m.layout}
    var opt:Options {l.prefs}
    func setting<T>(_ path:WritableKeyPath<Layout,T>)->Binding<T> {
        Binding(get:{l[keyPath:path]},set:{value in m.edit{$0[keyPath:path]=value}})
    }
    func slider(_ title:String,_ path:WritableKeyPath<Layout,Int>,_ range:ClosedRange<Int>,_ step:Int=2)->some View {
        HStack{
            Text(title).frame(width:118,alignment:.leading)
            Slider(value:Binding(get:{Double(l[keyPath:path])},set:{v in m.edit{$0[keyPath:path]=Int(v)}}),in:Double(range.lowerBound)...Double(range.upperBound),step:Double(step))
            Text("\(l[keyPath:path])"+(title=="采样点数" ? " 点":" pt")).monospacedDigit().frame(width:68,alignment:.trailing)
        }
    }
    func status(_ title:String,_ text:String,_ ok:Bool)->some View {
        HStack{
            Image(systemName:ok ? "checkmark.circle.fill":"questionmark.circle").foregroundStyle(ok ? teal:Color.orange)
            Text(title).fontWeight(.medium)
            Spacer()
            Text(text).foregroundStyle(.secondary)
        }
    }
    func permissionRow(_ name:String,_ note:String,_ pane:String)->some View {
        HStack(spacing:12) {
            Text(name).frame(width:126,alignment:.leading)
            Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Button("打开设置"){
                if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_"+pane) {
                    NSWorkspace.shared.open(url)
                }
            }.accessibilityLabel("打开"+name+"设置")
        }
    }
    var home:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("本机环境").font(.headline)
                Spacer()
                Button("重新检测"){m.check()}
            }
            status("Touch Bar",m.hardware ? "检测到设备":"未检测到设备，请检查机型",m.hardware)
            status("MTMR",m.running ? "正在运行":(m.hasMTMR ? "已安装，未运行":"未安装"),m.running)
            status("监控组件",m.resources ? "已就绪":"资源缺失",m.resources)
            status("当前布局",m.initial==nil ? "使用默认方案":"已识别本机配置",m.initial != nil)
            Divider()
            HStack {
                Text("首次使用 · 权限清单").font(.headline)
                Spacer()
                if let url=m.mtmr {
                    Button("在访达中显示 MTMR"){NSWorkspace.shared.activateFileViewerSelecting([url])}
                }
            }
            Text("先启动 MTMR。下面的授权对象是 MTMR。系统会按功能分别确认，随时可在隐私与安全性中撤销。")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            permissionRow("辅助功能","Esc、截图和模拟按键需要。请在列表中打开 MTMR。","Accessibility")
            permissionRow("自动化","首次使用快捷键时允许控制“系统事件”。播放控制按需授权。","Automation")
            permissionRow("屏幕录制 · 可选","仅网易云备用识别使用。一般布局和性能监控无需开启。","ScreenCapture")
            Text("建议先打开实体实时预览，试按截图键。若自动化列表为空，先触发一次相关操作。无需授予完全磁盘访问权限。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.panel()
    }
    func tile(_ app:Shortcut,_ i:Int)->some View {
        Slide(index:i,total:l.apps.count,unit:108,onMove:{j in m.edit{$0.move(app.id,to:j)}}){
            VStack(spacing:6){
                ZStack(alignment:.topTrailing){
                    Image(nsImage:app.icon).resizable().frame(width:52,height:52).frame(width:90,height:70)
                        .background(Color.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:13))
                        .contentShape(Rectangle()).onTapGesture{m.choose(i)}.help("点击替换，拖动排序")
                    Button{m.edit{$0.remove(app.id)}} label:{
                        Image(systemName:"minus.circle.fill").font(.system(size:16)).foregroundStyle(.secondary)
                    }.buttonStyle(.plain).padding(3).accessibilityLabel("移除 "+app.name)
                }
                Text(app.name).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(app.url==nil ? Color.orange:Color.primary)
                Button(opt.groups[app.id] ?? "＋ 分组"){
                    m.groupName=opt.groups[app.id] ?? ""
                    m.groupApp=app
                }.buttonStyle(.plain).foregroundStyle(teal).lineLimit(1)
            }.font(.system(size:12)).frame(width:96)
            .contextMenu{
                Button("替换应用"){m.choose(i)}
                Button("向左移动"){m.edit{$0.move(app.id,to:i-1)}}.disabled(i==0)
                Button("向右移动"){m.edit{$0.move(app.id,to:i+1)}}.disabled(i==l.apps.count-1)
                Button("移除"){m.edit{$0.remove(app.id)}}
            }
        }
    }
    var apps:some View {
        VStack(alignment:.leading,spacing:15){
            HStack{
                Text("已添加 \(l.apps.count) 个应用").font(.headline)
                Spacer()
                Button{m.choose()}label:{Label("添加应用",systemImage:"plus")}.keyboardShortcut("o")
            }
            Text("点击图标替换，拖动排序，或从访达拖入应用。相同组名会合并成一个入口。").foregroundStyle(.secondary)
            ScrollView(.horizontal,showsIndicators:true){
                HStack(spacing:12){
                    ForEach(Array(l.apps.enumerated()),id:\.element.id){i,a in tile(a,i)}
                    Button{m.choose()}label:{
                        Image(systemName:"plus").font(.title).foregroundStyle(teal).frame(width:90,height:70)
                            .background(teal.opacity(0.05),in:RoundedRectangle(cornerRadius:13))
                            .overlay(RoundedRectangle(cornerRadius:13).stroke(teal.opacity(0.5),style:StrokeStyle(lineWidth:1,dash:[4,3])))
                    }.buttonStyle(.plain).padding(.bottom,43).help("添加应用")
                }.padding(.vertical,10)
            }
            Divider()
            Text("首页显示 \(l.plan.count) 个入口。其余应用点「•••」展开，按关闭键返回。").foregroundStyle(.secondary)
        }.panel().overlay(RoundedRectangle(cornerRadius:15).stroke(teal,lineWidth:m.drop ? 2:0))
        .onDrop(of:[UTType.fileURL],isTargeted:$model.drop){ providers in
            for p in providers {
                p.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in
                    guard let data,let url=URL(dataRepresentation:data,relativeTo:nil) else{return}
                    DispatchQueue.main.async{m.add([url])}
                }
            }
            return !providers.isEmpty
        }
    }
    func groupEditor(_ app:Shortcut)->some View {
        VStack(alignment:.leading,spacing:16){
            Text("为「"+app.name+"」选择分组").font(.headline)
            TextField("组名，最多 8 个字",text:$model.groupName)
            if !opt.groups.isEmpty {
                Menu("选择已有分组"){
                    ForEach(Array(Set(opt.groups.values)).sorted(),id:\.self){n in Button(n){m.groupName=n}}
                }
            }
            HStack{
                Button("取消分组"){m.edit{$0.prefs.groups[app.id]=nil};m.groupApp=nil}
                Spacer()
                Button("取消"){m.groupApp=nil}.keyboardShortcut(.cancelAction)
                Button("确定"){
                    m.edit{$0.prefs.groups[app.id]=m.groupName.trimmingCharacters(in:.whitespacesAndNewlines)}
                    m.groupApp=nil
                }.disabled(m.groupName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || m.groupName.count>8).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:380)
    }
    var keyPanel:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                Toggle("独立功能键",isOn:setting(\.prefs.shot))
                Image(systemName:opt.features.key.symbol).foregroundStyle(teal).frame(width:22)
                Picker("按键操作",selection:setting(\.prefs.features.key)){
                    ForEach(FunctionKey.allCases,id:\.self){k in Text(k.rawValue).tag(k)}
                }.labelsHidden().frame(width:148)
                if opt.features.key == .screen {
                    Picker("截图快捷键",selection:setting(\.customShot)){Text("⌃⇧⌘4").tag(false);Text("⇧⌘A").tag(true)}.labelsHidden().frame(width:100)
                } else {Text(opt.features.keySpec(l.customShot).0).foregroundStyle(.secondary)}
                Spacer()
                Picker("位置",selection:Binding(get:{opt.parts.firstIndex(of:.shot) ?? 1},set:{j in
                    m.edit{ var a=$0.prefs.parts.filter{$0 != .shot}; a.insert(.shot,at:j); $0.prefs.order=a }
                })){
                    let others=opt.parts.filter{$0 != .shot}
                    Text("最左侧").tag(0)
                    ForEach(others.indices,id:\.self){i in Text(i==others.count-1 ? "最右侧":opt.name(others[i])+"之后").tag(i+1)}
                }.frame(width:158)
            }
            if opt.features.key == .custom {
                HStack(spacing:18){
                    Toggle("⌃ Control",isOn:setting(\.prefs.features.control))
                    Toggle("⌥ Option",isOn:setting(\.prefs.features.option))
                    Toggle("⇧ Shift",isOn:setting(\.prefs.features.shift))
                    Toggle("⌘ Command",isOn:setting(\.prefs.features.cmd))
                    Picker("键",selection:setting(\.prefs.features.code)){
                        ForEach(Features.keys,id:\.1){entry in Text(entry.0).tag(entry.1)}
                    }.frame(width:124)
                }.toggleStyle(.checkbox)
            }
            slider("功能键宽度",\.prefs.features.keyWidth,38...100)
        }.toggleStyle(.switch).controlSize(.small).panel()
    }
    @ViewBuilder var arrangement:some View {
        VStack(alignment:.leading,spacing:13){
            Text("拖动组件排序。优先保留前四个应用入口，其余按可用宽度排列。").foregroundStyle(.secondary)
            HStack(spacing:10){
                ForEach(Array(opt.parts.enumerated()),id:\.element){i,p in
                    Slide(index:i,total:8,unit:94,onMove:{j in
                        m.edit{var a=$0.prefs.parts;let x=a.remove(at:i);a.insert(x,at:j);$0.prefs.order=a}
                    }){
                        VStack(spacing:6){
                            Image(systemName:opt.icon(p)).font(.title3)
                            Text(opt.name(p)).lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(width:84,height:56)
                        .foregroundStyle(l.visible.contains(p) ? teal:Color.secondary)
                        .background((l.visible.contains(p) ? teal:Color.secondary).opacity(0.085),in:RoundedRectangle(cornerRadius:10))
                    }
                }
            }
            HStack{
                Toggle("Esc",isOn:setting(\.prefs.esc))
                Text("彩色组件已启用，灰色组件已隐藏").foregroundStyle(.secondary)
                Spacer()
                Toggle("自动适配",isOn:setting(\.prefs.autoFit))
            }.toggleStyle(.switch).controlSize(.small)
            Divider()
            slider("左侧留白",\.prefs.margin,16...64)
            slider("应用按钮宽度",\.prefs.stride,38...88)
            if opt.features.trend {slider("趋势宽度",\.prefs.graphWidth,180...340)}
            Text("实际按钮宽度 \(l.width) pt · 首页显示 \(l.plan.count) 个入口。空间不足时，部分监控将移入状态页。").font(.callout).foregroundStyle(.secondary)
        }.panel()
        keyPanel
    }
    func format(_ name:String,_ toggle:WritableKeyPath<Layout,Bool>,_ path:WritableKeyPath<Layout,Format>)->some View {
        HStack{
            Toggle(name,isOn:setting(toggle)).frame(width:128,alignment:.leading)
            Picker(name,selection:setting(path)){ForEach(Format.allCases,id:\.self){f in Text(f.rawValue).tag(f)}}.labelsHidden().pickerStyle(.segmented)
        }
    }
    @ViewBuilder var stats:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                Picker("样式",selection:setting(\.prefs.features.icons)){
                    Text("图标").tag(true);Text("文字").tag(false)
                }.pickerStyle(.segmented).frame(width:176)
                Picker("标签语言",selection:setting(\.prefs.features.zh)){
                    Text("中文").tag(true);Text("English").tag(false)
                }.labelsHidden().pickerStyle(.segmented).frame(width:168)
                Spacer()
                Toggle("电池",isOn:setting(\.prefs.features.battery))
                Toggle("网速",isOn:setting(\.prefs.features.net))
                Button{m.tips.toggle()} label:{Image(systemName:"info.circle")}.buttonStyle(.plain).help("监控显示说明")
                    .popover(isPresented:$model.tips){
                        VStack(alignment:.leading,spacing:12){
                            Text("监控显示").font(.headline)
                            Label("图标模式隐藏文字标签，语言仍影响圆环和状态入口。",systemImage:"character.bubble")
                            Label("电池轮廓按四档显示，闪电表示正在充电。点按打开电池设置。",systemImage:"battery.75")
                            Label("轻点网速切换上传和下载。首次读数需要两次采样。",systemImage:"arrow.up.arrow.down")
                            Label("状态旁的数字是收起的监控数量，点按展开。",systemImage:"square.stack")
                        }.padding(18).frame(width:318).fixedSize(horizontal:false,vertical:true)
                    }
            }
            Divider()
            format("SSD · 硬盘",\.ssd,\.prefs.disk)
            format("RAM · 内存",\.ram,\.prefs.memory)
            if l.compact {Text("硬盘或内存已精简为百分比，腾出空间给常用应用。").foregroundStyle(.secondary).font(.callout)}
            HStack {
                Picker("内存、网速与图表",selection:setting(\.prefs.interval)){ForEach([1,2,3,5,10],id:\.self){n in Text("\(n) 秒").tag(n)}}.frame(width:246)
                Spacer()
                Picker("硬盘与电池",selection:setting(\.prefs.diskInterval)){ForEach([5,10,30,60],id:\.self){n in Text("\(n) 秒").tag(n)}}.frame(width:192)
            }

        }.toggleStyle(.switch).controlSize(.small).panel()
        VStack(alignment:.leading,spacing:12){
            HStack{
                Toggle("性能指示",isOn:setting(\.graph))
                Spacer()
                Picker("图形",selection:setting(\.prefs.features.trend)){
                    Text("圆环").tag(false);Text("历史趋势").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:215)
            }
            HStack{
                Text("默认指标").frame(width:128,alignment:.leading)
                Picker("默认指标",selection:setting(\.prefs.mode)){
                    Text("内存占用").tag(0);Text("CPU 处理器").tag(1);Text("GPU 图形").tag(2)
                }.labelsHidden().pickerStyle(.segmented)
            }
            if opt.features.trend {
                slider("采样点数",\.prefs.points,5...13,1)
                Text("从左到右由旧到新，越高表示占用越高。当前 \(l.points) 点，每 \(opt.interval) 秒一次，最右侧为最新值。").foregroundStyle(.secondary)
            }else{
                let reading=Reading(m.readings.graph)
                HStack(spacing:18){
                    Button{m.switchMode()}label:{
                        ZStack{
                            ActivityRing(data:reading,diameter:78)
                            Text(reading.percent).font(.system(size:17,weight:.semibold,design:.rounded)).monospacedDigit()
                        }
                    }.buttonStyle(.plain).help("切换指标")
                    VStack(alignment:.leading,spacing:6){
                        Text(reading.title+" 占用").font(.headline)
                        Text("半圈为 50%，整圈为 100%。点击圆环切换指标。").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if m.previewMode == 0 {
                        HStack(spacing:6){
                            Circle().fill(reading.color).frame(width:9,height:9)
                            Text(m.readings.graph.contains("mint") ? "压力正常":m.readings.graph.contains("gold") ? "压力偏高":m.readings.graph.contains("red") ? "压力紧张":"正在采样")
                        }.font(.callout).padding(.horizontal,10).padding(.vertical,6).background(reading.color.opacity(0.12),in:Capsule())
                    }
                }
            }
            Text(m.previewMode == 0 ? "颜色表示系统内存压力，绿色正常、黄色偏高、红色紧张。":(m.previewMode == 1 ? "CPU 显示两次采样间全部核心的平均忙碌比例。持续接近满格时，可打开活动监视器排查。":"GPU 显示图形处理器的忙碌比例。运行图形任务时，观察它是否持续接近满格。")).font(.callout).foregroundStyle(.secondary)
        }.toggleStyle(.switch).controlSize(.small).panel()
    }
    var plans:some View {
        VStack(alignment:.leading,spacing:15){
            HStack{
                TextField("输入新方案名，例如「编程」",text:$model.planName).textFieldStyle(.roundedBorder)
                Button("保存当前方案"){m.savePlan()}
            }
            HStack{
                Button("导入 JSON…"){m.importPlan()}
                Button("导出当前方案…"){m.exportPlan()}
                Spacer()
                Text("导出仅包含应用标识和设置").foregroundStyle(.secondary)
            }
            Divider()
            if m.plans.isEmpty {Text("保存后可在这里切换方案。载入只更新预览。").foregroundStyle(.secondary)}
            ForEach(m.plans){plan in
                HStack{
                    Text(plan.title).fontWeight(.medium)
                    Text("\(plan.layout.apps.count) 个应用").foregroundStyle(.secondary)
                    Spacer()
                    Button("载入"){m.load(plan.layout)}
                    Button("删除"){m.ask(.remove(plan.id))}
                }
            }
        }.panel()
    }
    var restore:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                Button("载入 Pulse 默认布局"){m.load(.defaults)}
                Button("切回系统 Touch Bar…"){m.ask(.native)}.disabled(!m.running)
                Button("重新打开 MTMR"){m.restart(stop:false)}.disabled(m.running || !m.hasMTMR)
            }
            Text("系统模式仅退出 MTMR，不更改登录项。重新打开 MTMR 可恢复上次应用的布局。").foregroundStyle(.secondary)
            Divider()
            HStack{
                Text("历史备份").font(.headline)
                Spacer()
                Button("在访达中查看"){NSWorkspace.shared.open(m.store.history)}.disabled(m.backups.isEmpty)
            }
            if m.backups.isEmpty {Text("替换已有配置时会自动生成备份。").foregroundStyle(.secondary)}
            ForEach(m.backups,id:\.self){url in
                HStack{
                    Image(systemName:"clock.arrow.circlepath")
                    Text(m.backupTitle(url))
                    Spacer()
                    Button("恢复此版本…"){m.ask(.restore(url))}
                }
            }
        }.panel()
    }
    var sidebar:some View {
        VStack(alignment:.leading,spacing:7){
            HStack(spacing:9){
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:41,height:41)
                VStack(alignment:.leading,spacing:3){
                    Text("TouchBar Pulse").font(.system(size:15,weight:.bold))
                    Text("0.9.0  ·  测试版").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.bottom,23)
            ForEach(Page.allCases,id:\.self){page in
                Button{m.page=page;m.openGroup=nil;m.check()}label:{
                    HStack{
                        Image(systemName:page.icon).frame(width:22)
                        Text(page.rawValue).fontWeight(.medium)
                        Spacer()
                    }.padding(.horizontal,11).frame(height:37).contentShape(Rectangle())
                        .foregroundStyle(m.page==page ? teal:Color.primary)
                        .background(m.page==page ? teal.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
            }
            Spacer()
            HStack{Circle().fill(m.running ? teal:Color.secondary).frame(width:8,height:8);Text(m.running ? "MTMR 正在运行":(m.hasMTMR ? "MTMR 未运行":"未安装 MTMR")).font(.callout)}
                .padding(.leading,8).padding(.bottom,8)
        }.padding(.horizontal,14).padding(.top,32).padding(.bottom,16).frame(width:194).background(.thinMaterial)
    }
    @ViewBuilder var section:some View {
        switch m.page {
        case .home:
            home
            HStack{
                if !m.hasMTMR { Link("获取 MTMR",destination:URL(string:"https://github.com/Toxblh/MTMR/releases")!) }
                Text("开启右上角实体预览即可试用，点「应用更改」保留。").foregroundStyle(.secondary)
                Spacer()
                Button("开始编辑  →"){m.page = .apps}.buttonStyle(.borderedProminent)
            }
        case .apps:apps
        case .layout:arrangement
        case .widgets:widgetsPanel
        case .arcade:arcadePanel
        case .stats:stats
        case .plans:plans
        case .restore:restore
        }
    }
    var body:some View {
        HStack(spacing:0){
            sidebar
            Divider()
            VStack(alignment:.leading,spacing:17){
                HStack(alignment:.lastTextBaseline){
                    Text(m.page.rawValue).font(.system(size:23,weight:.bold))
                    Spacer()
                    Toggle(isOn:Binding(get:{m.live},set:{m.toggleLive($0)})){
                        Label(m.live ? "正在同步实体栏":"实体实时预览",systemImage:"keyboard")
                    }.toggleStyle(.switch).controlSize(.small).help("开启后临时替换 MTMR 布局，关闭或退出时恢复原件。")
                }
                VStack(alignment:.leading,spacing:8){
                    LiveBar(m:m).animation(.easeInOut(duration:0.2),value:l)
                    let plan=l.plan
                    if !plan.hidden.isEmpty || !plan.extraApps.isEmpty {
                        HStack(spacing:14) {
                            if !plan.hidden.isEmpty {
                                Label("已移入「"+(opt.features.zh ? "状态":"Stats")+"」  "+plan.hidden.map{p in p == .ssd || p == .ram ? l.label(p):opt.name(p)}.joined(separator:"、"),systemImage:"square.stack")
                            }
                            if !plan.extraApps.isEmpty {Text("「•••」中另有 \(plan.extraApps.count) 个入口")}
                        }.font(.callout).foregroundStyle(.secondary)
                    }
                }
                ScrollView{
                    VStack(alignment:.leading,spacing:16){ section }.padding(1)
                }
                Divider()
                HStack{
                    Image(systemName:m.problem || !l.fits ? "exclamationmark.triangle":m.live ? "dot.radiowaves.left.and.right":"info.circle").foregroundStyle(m.live ? teal:Color.secondary)
                    Text(l.fits ? m.message:"布局过宽或为空，请开启自动适配或调整组件。").lineLimit(2).foregroundStyle(m.problem || !l.fits ? Color.orange:Color.secondary)
                    Spacer()
                    Button(m.live ? "停止并还原":"重新读取"){if m.live {m.toggleLive(false)} else {m.reload()}}
                    Button("应用更改"){m.ask(.apply)}.buttonStyle(.borderedProminent).disabled(!l.fits || !m.changed || !m.hasMTMR)
                }.controlSize(.large)
            }.padding(.horizontal,26).padding(.vertical,24)
        }.tint(teal).frame(width:1040,height:686).disabled(m.busy)
        .onReceive(timer){_ in m.refreshMTMR();m.sample()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in m.refreshMTMR()}
        .onChange(of:opt.features){_ in m.sample()}
        .onChange(of:opt.mode){v in m.previewMode=v;m.sample()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in try? m.endLive()}
        .onDisappear {try? m.endLive()}
        .onChange(of:l){_ in m.queuePreview();m.openGroup=nil;m.moreStats=false;m.moreApps=false;m.moreTools=false}
        .onChange(of:m.page){_ in m.moreStats=false;m.moreApps=false;m.moreTools=false}
        .sheet(item:$model.groupApp){a in groupEditor(a)}
        .alert(m.prompt,isPresented:$model.showConfirm){
            Button("取消",role:.cancel){}
            Button("确认"){m.perform()}
        }message:{Text(m.detail)}
    }
}
