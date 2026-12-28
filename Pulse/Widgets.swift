import SwiftUI
import UniformTypeIdentifiers

// Configuration adapter for MTMR by Anton Palgunov and contributors.
// https://github.com/Toxblh/MTMR (MIT). See THIRD_PARTY_NOTICES.md.
enum LyricColor:String,Codable,CaseIterable {
    case red,amber,green,cyan,blue,magenta,white
    var title:String {
        switch self {
        case .red:return "红色"
        case .amber:return "金黄"
        case .green:return "绿色"
        case .cyan:return "青色"
        case .blue:return "蓝色"
        case .magenta:return "紫色"
        case .white:return "纯白"
        }
    }
    var sgr:Int {
        switch self {
        case .red:return 91
        case .amber:return 93
        case .green:return 92
        case .cyan:return 96
        case .blue:return 94
        case .magenta:return 95
        case .white:return 97
        }
    }
    var color:Color {
        switch self {
        case .red:return Color(red:1.0,green:0.30,blue:0.28)
        case .amber:return Color(red:1.0,green:0.80,blue:0.24)
        case .green:return Color(red:0.28,green:0.90,blue:0.45)
        case .cyan:return Color(red:0.30,green:0.88,blue:0.95)
        case .blue:return Color(red:0.35,green:0.65,blue:1.0)
        case .magenta:return Color(red:0.85,green:0.48,blue:1.0)
        case .white:return .white
        }
    }
}
enum LyricBaseColor:String,Codable,CaseIterable {
    case white,gray,dim
    var title:String {
        switch self {
        case .white:return "亮白"
        case .gray:return "浅灰"
        case .dim:return "暗灰"
        }
    }
    var sgr:Int {
        switch self {
        case .white:return 97
        case .gray:return 37
        case .dim:return 90
        }
    }
    var color:Color {
        switch self {
        case .white:return Color.white.opacity(0.95)
        case .gray:return Color.white.opacity(0.68)
        case .dim:return Color.white.opacity(0.42)
        }
    }
}
enum LyricPlayer:String,Codable,CaseIterable {
    case netease,qq,apple,spotify
    var title:String {
        switch self {
        case .netease:return "网易云音乐"
        case .qq:return "QQ 音乐"
        case .apple:return "Apple Music"
        case .spotify:return "Spotify"
        }
    }
}
enum Widget:String,Codable,CaseIterable,Identifiable {
    case dock, pomodoro, timeButton, music, lyrics, airpodsBattery, weather, currency, nightShift, dnd, displaySleep, volume, brightness
    var id:String { rawValue }
    var title:String {
        switch self {
        case .dock:return "动态 Dock"
        case .pomodoro:return "番茄钟"
        case .timeButton:return "本地时间"
        case .lyrics:return "同步歌词"
        case .music:return "正在播放"
        case .airpodsBattery:return "AirPods 电量"
        case .weather:return "实时天气"
        case .currency:return "实时汇率"
        case .nightShift:return "夜览模式"
        case .dnd:return "专注勿扰"
        case .displaySleep:return "一键息屏"
        case .volume:return "音量滑块"
        case .brightness:return "亮度滑块"
        }
    }
    var icon:String {
        switch self {
        case .dock:return "dock.rectangle"
        case .pomodoro:return "timer"
        case .timeButton:return "clock"
        case .lyrics:return "text.bubble"
        case .music:return "music.note"
        case .airpodsBattery:return "airpods"
        case .weather:return "cloud.sun"
        case .currency:return "dollarsign.arrow.circlepath"
        case .nightShift:return "moon.stars"
        case .dnd:return "moon.fill"
        case .displaySleep:return "display"
        case .volume:return "speaker.wave.2"
        case .brightness:return "sun.max"
        }
    }
    var slider:Bool {self == .volume || self == .brightness}
    func caption(_ zh:Bool)->String {
        self == .volume ? (zh ? "音量":"Vol") : (zh ? "亮度":"Bri")
    }
    var span:Int {
        switch self {
        case .dock:return 80
        case .pomodoro:return 104
        case .timeButton:return 84
        case .lyrics:return 264
        case .music:return 146
        case .airpodsBattery:return 182
        case .weather:return 84
        case .currency:return 104
        case .nightShift,.dnd,.displaySleep:return 56
        case .volume,.brightness:return 174
        }
    }
    var hint:String {
        switch self {
        case .dock:return "打开后由 MTMR 显示应用，左右滑动查看更多。"
        case .pomodoro:return "轻点开始专注，长按开始休息，计时中轻点重置。"
        case .timeButton:return "按本机时区显示 24 小时时间。"
        case .lyrics:return "按播放器选择桌面歌词或本地 LRC。独立使用即可。"
        case .music:return "由 MTMR 读取播放信息，可能需要自动化权限。"
        case .airpodsBattery:return "未连接时自动隐藏。设备地址仅保存在本机，导出时移除。"
        case .weather:return "由 MTMR（MIT）读取天气温度，需要系统定位权限。"
        case .currency:return "由 MTMR（MIT）从 Coinbase 获取实时货币汇率。"
        case .nightShift:return "由 MTMR（MIT）提供，一键开关屏幕夜览。"
        case .dnd:return "由 MTMR（MIT）提供，一键切换系统勿扰状态。"
        case .displaySleep:return "由 MTMR（MIT）提供，轻点立即关闭显示器。"
        case .volume,.brightness:return "在实体栏上滑动调节。"
        }
    }
}
struct Toolbox:Codable,Equatable {
    var enabled=[Widget]()
    var work=25,rest=5
    var lyricSource:LyricPlayer?
    var selectedPlayer:LyricPlayer {
        get {lyricSource ?? .netease}
        set {lyricSource=newValue}
    }
    var address=""
    var currencyFrom:String?
    var currencyTo:String?
    var fromCode:String {["USD","EUR","JPY","HKD","GBP"].contains(currencyFrom ?? "") ? currencyFrom! : "USD"}
    var toCode:String {["CNY","USD","EUR","HKD"].contains(currencyTo ?? "") ? currencyTo! : "CNY"}
    var lyricWidth:Int?
    var lyricAlign:String?
    var lyricColor:LyricColor?
    var lyricBaseColor:LyricBaseColor?
    var lyricKaraoke:Bool?
    var activeColor:LyricColor {lyricColor ?? .red}
    var dimColor:LyricBaseColor {lyricBaseColor ?? .gray}
    var karaokeEnabled:Bool {lyricKaraoke ?? true}
    var lyricSpan:Int {max(120,min(420,lyricWidth ?? 264))}
    var lyricPosition:String {["left","center","right"].contains(lyricAlign ?? "") ? (lyricAlign ?? "right") : "right"}
    func span(_ w:Widget)->Int {w == .lyrics ? lyricSpan : w.span}
    var paired:Bool {address.range(of:"^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$",options:.regularExpression) != nil && address.utf8.count==17}
    var active:[Widget] {Widget.allCases.filter{enabled.contains($0) && ($0 != .airpodsBattery || paired)}}
    var width:Int {active.isEmpty ? 0:76}
    var valid:Bool {(1...120).contains(work) && (1...60).contains(rest) && address.utf8.count<=32 && Set(enabled).count==enabled.count}
    func rows(_ widgets:[Widget],_ zh:Bool,overflow:Bool,script:String)->[Item] {
        let close:Item=["type":"close","width":52,"align":"left"]
        var rows=[Item]()
        for widget in widgets {
            var row:Item=["type":widget.rawValue,"align":"center"]
            let align=overflow ? "center":"right"
            switch widget {
            case .dock:
                row=["type":"group","align":"center","title":"Dock","width":80,"items":[close,["type":"dock","align":"center","autoResize":true] as Item]]
            case .pomodoro:row["workTime"]=work*60;row["restTime"]=rest*60;row["width"]=104
            case .timeButton:row["formatTemplate"]="HH:mm";row["width"]=84
            case .airpodsBattery:row["device"]=address.uppercased();row["width"]=182
            case .weather:row["refreshInterval"]=1800;row["units"]="metric";row["icon_type"]="text";row["width"]=84
            case .currency:row["refreshInterval"]=600;row["from"]=fromCode;row["to"]=toCode;row["full"]=false;row["width"]=104
            case .nightShift,.dnd,.displaySleep:row["width"]=56
            case .lyrics:
                row["type"]="shellScriptTitledButton"
                row["source"]=["filePath":script]
                row["bordered"]=false
                row["refreshInterval"]=1
            case .music:row["width"]=146;row["refreshInterval"]=3
            case .volume,.brightness:
                rows.append(["type":"staticButton","title":widget.caption(zh),"bordered":false,"width":46,"align":align])
                row["image"]=["systemName":widget == .volume ? "speaker.wave.2.fill":"sun.max.fill"]
                row["refreshInterval"]=0.5
            }
            row["align"]=overflow ? "center" : (widget == .lyrics ? lyricPosition : align)
            row["width"]=span(widget) - (widget.slider ? 46:0)
            rows.append(row)
        }
        return rows
    }
    func group(_ widgets:[Widget],_ zh:Bool,script:String)->Item {
        let close:Item=["type":"close","width":52,"align":"left"]
        var children=rows(widgets,zh,overflow:true,script:script)
        if children.reduce(52,{$0+($1["width"] as? Int ?? 0)})>912 {
            for i in children.indices {
                switch children[i]["type"] as? String {
                case "volume","brightness":children[i]["width"]=98
                case "music":children[i]["width"]=110
                case "airpodsBattery":children[i]["width"]=144
                default:break
                }
            }
        }
        if children.reduce(52,{$0+($1["width"] as? Int ?? 0)})>912 {
            let media=children.filter{["music","shellScriptTitledButton"].contains($0["type"] as? String ?? "")}
            children.removeAll{["music","shellScriptTitledButton"].contains($0["type"] as? String ?? "")}
            children.append(["type":"group","title":zh ? "音乐":"Audio","width":76,"align":"center","items":[close]+media])
        }
        if children.reduce(52,{$0+($1["width"] as? Int ?? 0)})>912 {
            let utilTypes=Set(["weather","currency","nightShift","dnd","displaySleep"])
            let utils=children.filter{utilTypes.contains($0["type"] as? String ?? "")}
            children.removeAll{utilTypes.contains($0["type"] as? String ?? "")}
            children.append(["type":"group","title":zh ? "实用":"Tools","width":76,"align":"center","items":[close]+utils])
        }
        return ["type":"group","title":zh ? "更多":"More","align":"right","width":width,"items":[close]+children]
    }
}
extension Options {
    var tools:Toolbox {
        get {widgets ?? Toolbox()}
        set {widgets=newValue}
    }
}
#if !CHECKS
extension EditorView {
    @ViewBuilder var widgetsPanel:some View {
        VStack(alignment:.leading,spacing:13){
            HStack{
                Text("工具页").font(.headline)
                Spacer()
                Text("已启用 \(opt.tools.active.count) 项").foregroundStyle(.secondary)
            }
            Text("组件优先显示在首页，空间不足时收进「更多」。预览中的滑块仅示意位置，实际数值以实体栏为准。").font(.callout).foregroundStyle(.secondary)
            ForEach(Widget.allCases){widget in
                Divider()
                HStack{
                    Image(systemName:widget.icon).frame(width:28).foregroundStyle(teal)
                    VStack(alignment:.leading,spacing:3){
                        Text(widget.title).fontWeight(.medium)
                        Text(widget.hint).foregroundStyle(.secondary).font(.callout)
                    }
                    Spacer()
                    Toggle(widget.title,isOn:Binding(get:{opt.tools.enabled.contains(widget)},set:{on in
                        m.edit{ value in
                            var box=value.prefs.tools
                            box.enabled.removeAll{$0==widget}
                            if on {box.enabled.append(widget)}
                            value.prefs.tools=box
                        }
                    })).labelsHidden().toggleStyle(.switch)
                }
                if widget == .lyrics && opt.tools.enabled.contains(.lyrics) {
                    VStack(alignment:.leading,spacing:8){
                        Picker("位置",selection:Binding(get:{opt.tools.lyricPosition},set:{pos in
                            m.edit{$0.prefs.tools.lyricAlign=pos}
                        })){
                            Text("靠左").tag("left")
                            Text("居中").tag("center")
                            Text("靠右").tag("right")
                        }.pickerStyle(.segmented)
                        HStack{
                            Text("歌词宽度").frame(width:72,alignment:.leading)
                            Slider(value:Binding(get:{Double(opt.tools.lyricSpan)},set:{v in
                                m.edit{$0.prefs.tools.lyricWidth=Int(v.rounded())}
                            }),in:120...420,step:8)
                            Text("\(opt.tools.lyricSpan) pt").monospacedDigit().foregroundStyle(.secondary).frame(width:56,alignment: .trailing)
                        }
                        HStack(spacing:10){
                            Text("高亮颜色").frame(width:72,alignment:.leading)
                            ForEach(LyricColor.allCases,id:\.self){c in
                                Button{
                                    m.edit{$0.prefs.tools.lyricColor=c}
                                }label:{
                                    Circle().fill(c.color).frame(width:20,height:20)
                                        .overlay(Circle().stroke(Color.primary.opacity(opt.tools.activeColor == c ? 0.9:0.18),lineWidth:opt.tools.activeColor == c ? 2.5:1))
                                }.buttonStyle(.plain).help(c.title)
                            }
                            Spacer()
                            Toggle("逐字覆盖",isOn:Binding(get:{opt.tools.karaokeEnabled},set:{v in
                                m.edit{$0.prefs.tools.lyricKaraoke=v}
                            })).toggleStyle(.switch).controlSize(.small)
                        }
                        HStack{
                            Text("未唱底色").frame(width:72,alignment:.leading)
                            Picker("未唱底色",selection:Binding(get:{opt.tools.dimColor},set:{c in
                                m.edit{$0.prefs.tools.lyricBaseColor=c}
                            })){
                                ForEach(LyricBaseColor.allCases,id:\.self){c in Text(c.title).tag(c)}
                            }.labelsHidden().pickerStyle(.segmented).frame(width:210)
                        }
                        Picker("播放器",selection:setting(\.prefs.tools.selectedPlayer)){
                            ForEach(LyricPlayer.allCases,id:\.self){p in Text(p.title).tag(p)}
                        }.pickerStyle(.segmented)
                        if [.netease,.qq].contains(opt.tools.selectedPlayer) {
                            Text(opt.tools.selectedPlayer == .netease ? "优先通过 media-control 读取网易云的歌曲和时间，无需桌面歌词。系统数据不可用时才尝试录屏识别。自动匹配「音乐」里的 LRC 和 LyricsX 本地 LRCX，仅显示当前歌词，无匹配时隐藏。" : "开启 QQ 音乐单行桌面歌词，允许 MTMR 使用辅助功能。").fixedSize(horizontal:false,vertical:true)
                            Button(opt.tools.selectedPlayer == .netease ? "备用识别 · MTMR 录屏权限":"打开辅助功能设置"){
                                NSWorkspace.shared.open(URL(string:opt.tools.selectedPlayer == .netease ? "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture":"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                            }
                        }
                        if [.apple,.spotify].contains(opt.tools.selectedPlayer) {
                            Text("将 UTF-8 歌词命名为「歌手 - 歌名.lrc」或「歌名.lrc」。").fixedSize(horizontal:false,vertical:true)
                            HStack {
                            Button("导入 LRC…"){
                                let panel=NSOpenPanel()
                                panel.allowedContentTypes=[UTType(filenameExtension:"lrc") ?? .plainText]
                                panel.canChooseDirectories=false
                                panel.prompt="导入"
                                panel.message="请选择与歌曲同名的 UTF-8 LRC 文件。原文件会保留。"
                                guard panel.runModal() == .OK,let url=panel.url else {return}
                                do {
                                    let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
                                    guard info.isRegularFile==true,(info.fileSize ?? 0)<524288 else {throw Failure("请选择小于 512 KB 的 LRC 文件。")}
                                    let data=try Data(contentsOf:url)
                                    guard let text=String(data:data,encoding:.utf8),text.range(of:#"\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]"#,options:.regularExpression) != nil else {throw Failure("请检查 UTF-8 编码和歌词时间戳。")}
                                    let dir=fm.homeDirectoryForCurrentUser.appendingPathComponent("Music/TouchBar Pulse/Lyrics")
                                    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                                    let file=dir.appendingPathComponent(url.deletingPathExtension().lastPathComponent).appendingPathExtension("lrc")
                                    guard !fm.fileExists(atPath:file.path) else {throw Failure("已存在同名歌词，未覆盖。")}
                                    try data.write(to:file,options:.withoutOverwriting)
                                    m.problem=false
                                    m.message="已导入 "+file.lastPathComponent
                                } catch {m.problem=true;m.message=error.localizedDescription}
                            }
                            Button("打开本地歌词文件夹"){
                                let dir=fm.homeDirectoryForCurrentUser.appendingPathComponent("Music/TouchBar Pulse/Lyrics")
                                do {
                                    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                                    NSWorkspace.shared.open(dir)
                                } catch {m.message=error.localizedDescription}
                            }
                            }
                        }
                    }.padding(.leading,36)
                }
                if widget == .pomodoro && opt.tools.enabled.contains(widget) {
                    HStack(spacing:26){
                        Stepper("专注 \(opt.tools.work) 分钟",value:setting(\.prefs.tools.work),in:1...120)
                        Stepper("休息 \(opt.tools.rest) 分钟",value:setting(\.prefs.tools.rest),in:1...60)
                    }.fixedSize().padding(.leading,36)
                }
                if widget == .airpodsBattery && opt.tools.enabled.contains(widget) {
                    HStack{
                        TextField("蓝牙地址 AA:BB:CC:DD:EE:FF",text:setting(\.prefs.tools.address)).textFieldStyle(.roundedBorder).frame(width:258)
                        Text(opt.tools.paired ? "已配置":"请填写地址后启用").foregroundStyle(.secondary)
                        Button("打开系统信息"){NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Utilities/System Information.app"))}
                    }.padding(.leading,36)
                }
                if widget == .currency && opt.tools.enabled.contains(widget) {
                    HStack(spacing:12){
                        Text("货币对").foregroundStyle(.secondary)
                        Picker("货币对",selection:Binding(get:{opt.tools.fromCode},set:{v in m.edit{$0.prefs.tools.currencyFrom=v;$0.prefs.tools.currencyTo="CNY"}})){
                            Text("USD → CNY").tag("USD")
                            Text("EUR → CNY").tag("EUR")
                            Text("JPY → CNY").tag("JPY")
                            Text("HKD → CNY").tag("HKD")
                            Text("GBP → CNY").tag("GBP")
                        }.labelsHidden().pickerStyle(.segmented).frame(width:400)
                    }.padding(.leading,36)
                }
            }
        }.panel()
        VStack(alignment:.leading,spacing:10){
            Text("作者与来源").font(.headline)
            Link("Lyrimuse · Yudaotor · 播放信息读取方案参考",destination:URL(string:"https://github.com/Yudaotor/lyrimuse")!)
            Link("media-control · ungive · 可选播放器工具",destination:URL(string:"https://github.com/ungive/media-control")!)
            Link("LyricsX · ddddxxx 与贡献者 · 本地歌词格式参考",destination:URL(string:"https://github.com/ddddxxx/LyricsX")!)
            Link("MTMR · Anton Palgunov 与贡献者 · MIT",destination:URL(string:"https://github.com/Toxblh/MTMR")!)
            Text("以上组件由 MTMR 提供。Pulse 生成配置。要用双指调音量、三指调亮度，请在 MTMR 菜单中开启 Volume/Brightness gestures。").foregroundStyle(.secondary)
            Divider()
            Link("可选触觉反馈 · HapticKey · Yoshimasa Niwa · MIT",destination:URL(string:"https://github.com/niw/HapticKey")!)
            Text("独立应用，需另行安装。Pulse 不会安装它或替你授权。").foregroundStyle(.secondary)
        }.panel()
    }
}
#endif
