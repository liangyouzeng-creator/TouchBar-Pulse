import AppKit

enum Part:String,Codable,CaseIterable,Identifiable {
    case esc="Esc",shot="截图",apps="应用",ssd="SSD",ram="RAM",graph="曲线",battery="电池",net="网速"
    var id:String { rawValue }
    var symbol:String {
        switch self {
        case .esc:return "escape"
        case .shot:return "camera.viewfinder"
        case .apps:return "square.grid.2x2"
        case .ssd:return "internaldrive"
        case .ram:return "memorychip"
        case .graph:return "chart.bar.fill"
        case .battery:return "battery.75"
        case .net:return "arrow.up.arrow.down"
        }
    }
}
enum Format:String,Codable,CaseIterable {
    case full="完整",percent="百分比",amount="容量",mini="极简"
    var width:Int {
        switch self {case .full:return 152;case .percent:return 116;case .amount:return 120;case .mini:return 76}
    }
    func display(_ text:String)->String {
        let fields=text.split(separator:" ")
        guard fields.count==3 else{return text}
        switch self {
        case .full:return text
        case .percent:return fields[0]+" "+fields[2]
        case .amount:return fields[0]+" "+fields[1]
        case .mini:return String(fields[2])
        }
    }
    var filter:String {
        switch self {
        case .full:return ""
        case .percent:return " | /usr/bin/awk '{printf \"%s %s\", $1, $3 ? $3 : \"--\"}'"
        case .amount:return " | /usr/bin/awk '{printf \"%s %s\", $1, $2}'"
        case .mini:return " | /usr/bin/awk '{printf \"%s\", $3 ? $3 : \"--\"}'"
        }
    }
}
enum FunctionKey:String,Codable,CaseIterable {
    case screen="区域截图",capture="截图工具栏",search="聚焦搜索",window="切换窗口",copy="复制",paste="粘贴",undo="撤销",save="保存",returnKey="回车",delete="退格",space="空格",custom="自定义快捷键"
    var symbol:String {
        switch self {
        case .screen:return "camera.viewfinder"
        case .capture:return "rectangle.dashed"
        case .search:return "magnifyingglass"
        case .window:return "macwindow.on.rectangle"
        case .copy:return "doc.on.doc"
        case .paste:return "doc.on.clipboard"
        case .undo:return "arrow.uturn.backward"
        case .save:return "square.and.arrow.down"
        case .returnKey:return "return"
        case .delete:return "delete.left"
        case .space:return "space"
        case .custom:return "keyboard"
        }
    }
}
struct Features:Codable,Equatable {
    var key=FunctionKey.screen
    var keyWidth=48
    var code=0
    var cmd=true,shift=false,control=false,option=false
    var battery=false,net=false,zh=false,trend=false
    static let keys:[(String,Int)]=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").enumerated().map{
        (String($0.element),[0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6][$0.offset])
    } + [("0",29),("1",18),("2",19),("3",20),("4",21),("5",23),("6",22),("7",26),("8",28),("9",25),("Tab",48),("Space",49),("Return",36),("Esc",53),("←",123),("→",124),("↓",125),("↑",126),("F1",122),("F2",120),("F3",99),("F4",118),("F5",96),("F6",97),("F7",98),("F8",100),("F9",101),("F10",109),("F11",103),("F12",111)]
    var language:String {zh ? "zh":"en"}
    var style:String {trend ? "trend":"ring"}
    var useSymbols:Bool?
    var icons:Bool {
        get {useSymbols ?? true}
        set {useSymbols=newValue}
    }
    var revision:Int?
    func keySpec(_ customShot:Bool)->(String,String) {
        switch key {
        case .screen:return customShot ? ("⇧⌘A","0 using {command down, shift down}"):("⌃⇧⌘4","21 using {control down, shift down, command down}")
        case .capture:return ("⇧⌘5","23 using {shift down, command down}")
        case .search:return ("⌘ Space","49 using {command down}")
        case .window:return ("⌘`","50 using {command down}")
        case .copy:return ("⌘C","8 using {command down}")
        case .paste:return ("⌘V","9 using {command down}")
        case .save:return ("⌘S","1 using {command down}")
        case .undo:return ("⌘Z","6 using {command down}")
        case .returnKey:return ("↩","36")
        case .delete:return ("⌫","51")
        case .space:return ("Space","49")
        case .custom:
            let mods=[(control,"⌃","control down"),(option,"⌥","option down"),(shift,"⇧","shift down"),(cmd,"⌘","command down")].filter{$0.0}
            let title=mods.map{$0.1}.joined()+(Self.keys.first{$0.1==code}?.0 ?? "?")
            return (title,String(code)+(mods.isEmpty ? "":" using {"+mods.map{$0.2}.joined(separator:", ")+"}"))
        }
    }
}

struct Options:Codable,Equatable {
    var widgets:Toolbox?
    var extra:Features?
    var features:Features {
        get {extra ?? Features()}
        set {extra=newValue}
    }
    var order=Part.allCases
    var parts:[Part] {order+Part.allCases.filter{!order.contains($0)}}
    func name(_ part:Part)->String {
        switch part {
        case .shot:return features.key.rawValue
        case .graph:return features.trend ? "趋势":"圆环"
        default:return part.rawValue
        }
    }
    func icon(_ part:Part)->String {
        if part == .shot {return features.key.symbol}
        if part == .graph && !features.trend {return "circle.dotted"}
        return part.symbol
    }
    var groups=[String:String]()
    var margin=32, stride=48, graphWidth=276, points=9, interval=3, diskInterval=10, mode=0
    var disk=Format.full, memory=Format.full
    var autoFit=true, shot=true, esc=true
    func valid()->Bool {
        tools.valid && parts.count==Part.allCases.count && Set(order).isSuperset(of:[.esc,.shot,.ssd,.ram,.apps,.graph]) &&
        Features.keys.contains(where:{$0.1==features.code}) && (38...100).contains(features.keyWidth) &&
        (16...64).contains(margin) && (38...88).contains(stride) &&
        (180...340).contains(graphWidth) && (5...13).contains(points) &&
        [1,2,3,5,10].contains(interval) && [5,10,30,60].contains(diskInterval) &&
        (0...2).contains(mode) && groups.values.allSatisfy{!$0.isEmpty && $0.count<=8 && $0.utf8.count<100}
    }
}
enum Launcher:Identifiable {
    case single(Shortcut), group(String,[Shortcut])
    var id:String { switch self {case .single(let a):return "app:"+a.id;case .group(let n,_):return "group:"+n} }
}
extension Layout {
    var prefs:Options {
        get { options ?? Options() }
        set { options=newValue }
    }
    var launchers:[Launcher] {
        var seen=Set<String>()
        let map=prefs.groups
        return apps.compactMap{app in
            guard let key=map[app.id] else{return .single(app)}
            guard seen.insert(key).inserted else{return nil}
            return .group(key,apps.filter{map[$0.id]==key})
        }
    }
    var visible:[Part] {prefs.parts.filter{
        switch $0 {
        case .esc:return prefs.esc
        case .shot:return prefs.shot
        case .apps:return true
        case .ssd:return ssd
        case .ram:return ram
        case .graph:return graph
        case .battery:return prefs.features.battery
        case .net:return prefs.features.net
        }
    }}
    func side(_ p:Part)->String {
        if p == .apps {return "center"}
        return (prefs.parts.firstIndex(of:p) ?? 0) < (prefs.parts.firstIndex(of:.apps) ?? 2) ? "left":"right"
    }
    // 912 pt leaves the physical edges and MTMR's inter-item gaps outside this budget.
    // Reserve whole buttons before deciding how much detail will fit on the main bar.
    var points:Int {prefs.autoFit ? min(prefs.points,max(5,(prefs.graphWidth-128)/16)):prefs.points}
    var graphMinimum:Int {prefs.features.trend ? 128+points*16 : 148}
    func label(_ p:Part)->String {
        if p == .ssd {return prefs.features.zh ? "硬盘":"SSD"}
        return prefs.features.zh ? "内存":"RAM"
    }
    func natural(_ p:Part)->Int {
        switch p {
        case .ssd:return prefs.features.icons ? [Format.full:150,.percent:100,.amount:110,.mini:90][prefs.disk]! : prefs.disk.width
        case .ram:return prefs.features.icons ? [Format.full:150,.percent:100,.amount:110,.mini:90][prefs.memory]! : prefs.memory.width
        case .apps:return 0
        case .shot:return prefs.features.keyWidth
        case .esc:return 60
        case .graph:return prefs.features.trend ? (prefs.autoFit ? max(prefs.graphWidth,graphMinimum):prefs.graphWidth):graphMinimum
        case .battery:return 118
        case .net:return 154
        }
    }
    var plan:BarPlan {BarPlan(self)}
    var width:Int {plan.width}
    var capacity:Int {plan.count}
    var compact:Bool {plan.compact}
    var fits:Bool {plan.fits}
    func size(_ p:Part)->Int {plan.sizes[p] ?? natural(p)}
    func format(_ p:Part)->Format {
        let f=p == .ssd ? prefs.disk:prefs.memory
        return plan.sizes[p]==106 && f == .full ? .percent:f
    }
    func display(_ p:Part,_ text:String)->String {
        format(p).display(text).replacingOccurrences(of:p.rawValue,with:label(p))
    }
    mutating func replace(_ index:Int,with app:Shortcut)throws {
        guard apps.indices.contains(index),!apps.enumerated().contains(where:{$0.offset != index && $0.element.id==app.id}) else{throw Failure("此应用已在列表中。")}
        let name=prefs.groups.removeValue(forKey:apps[index].id)
        apps[index]=app
        prefs.groups[app.id]=name
    }
    mutating func remove(_ id:String) {
        apps.removeAll{$0.id==id}
        prefs.groups[id]=nil
    }
    func validate()throws {
        guard prefs.valid(), apps.count<=100,Set(apps.map(\.id)).count==apps.count,
              apps.allSatisfy({ !$0.id.isEmpty && $0.id.utf8.count<256 && $0.id.range(of:"[^a-zA-Z0-9._-]",options:.regularExpression)==nil }),
              Set(prefs.groups.keys).isSubset(of:Set(apps.map(\.id))) else { throw Failure("方案格式不正确，请使用 Pulse 导出的 JSON。") }
    }
    func portable()throws->Data {
        var copy=self
        if copy.options?.widgets != nil {copy.prefs.tools.address=""}
        for i in apps.indices {copy.apps[i].path=""}
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        return try encoder.encode(copy)
    }
    static func load(_ bytes:Data,external:Bool=false)throws->Layout {
        guard bytes.count<2_000_000 else {throw Failure("方案文件过大。")}
        var result=try JSONDecoder().decode(Layout.self,from:bytes)
        try result.validate()
        if external && result.options?.widgets != nil {result.prefs.tools.address=""}
        if external {
            for i in result.apps.indices {
                result.apps[i].path=NSWorkspace.shared.urlForApplication(withBundleIdentifier:result.apps[i].id)?.path ?? ""
            }
        }
        return result
    }
}

extension Launcher {
    func span(_ slot:Int)->Int {
        switch self {
        case .single:return slot
        case .group(let name,_):return max(slot,min(172,24+18*name.count))
        }
    }
}
struct BarPlan {
    static let statusWidth=76, moreWidth=48
    let frontTools,extraTools:[Widget]
    let sizes:[Part:Int]
    let hidden:[Part]
    let width:Int,count:Int
    let compact:Bool,fits:Bool
    let used:Int
    let primary:[Part]
    let extraApps:[Launcher]
    init(_ l:Layout) {
        let entries=l.launchers, parts=l.visible, pref=l.prefs
        let available=912-pref.margin-pref.tools.width
        var sizes=Dictionary(uniqueKeysWithValues:parts.map{($0,l.natural($0))})
        var overflow=Set<Part>()
        func fixed()->Int { sizes.values.reduce(0,+)+(overflow.isEmpty ? 0:Self.statusWidth) }
        func required(_ n:Int,_ w:Int)->Int {
            entries.prefix(n).reduce(0){$0+$1.span(w)}+(n<entries.count ? Self.moreWidth:0)
        }
        let keep=min(4,entries.count)
        let minSlot=pref.autoFit ? min(48,pref.stride):pref.stride
        let reserve=required(keep,minSlot)
        var shortened=false
        if pref.autoFit && fixed()+reserve>available {
            for p in [Part.ssd,.ram] where (sizes[p] ?? 0)>=150 {
                sizes[p]=106
                shortened=true
            }
            if let graph=sizes[.graph] {sizes[.graph]=min(graph,l.graphMinimum)}
        }
        // Without auto-fit we still protect apps and keep the requested label formats.
        let priorities:[Part] = l.graph && pref.mode==0
            ? [.ram,.battery,.ssd,.net,.graph] : [.ssd,.battery,.net,.ram,.graph]
        for p in priorities where fixed()+reserve>available {
            if sizes.removeValue(forKey:p) != nil {overflow.insert(p)}
        }
        // Restore full data when collapsing the overflow group freed enough space.
        for p in [Part.ssd,.ram] where sizes[p]==106 && fixed()+reserve+46<=available {
            sizes[p]=l.natural(p)
        }
        let room=available-fixed()
        var n=0
        for i in 0...entries.count where required(i,minSlot)<=room {n=i}
        var slot=pref.stride
        if pref.autoFit {
            while slot>minSlot && required(n,slot)>room {slot-=1}
        }
        let baseWidth=pref.margin+fixed()+required(n,slot)
        let active=pref.tools.active
        var space=912-baseWidth
        if active.reduce(0,{$0+pref.tools.span($1)})>space {space-=pref.tools.width}
        var chosen=Set<Widget>()
        for w in active.filter({$0 == .lyrics})+active.filter({$0.slider})+active.filter({!$0.slider && $0 != .lyrics}) where pref.tools.span(w)<=space {
            chosen.insert(w)
            space-=pref.tools.span(w)
        }
        frontTools=active.filter{chosen.contains($0)}
        extraTools=active.filter{!chosen.contains($0)}
        let used=baseWidth+frontTools.reduce(0,{$0+pref.tools.span($1)})+(extraTools.isEmpty ? 0:pref.tools.width)
        self.sizes=sizes
        self.hidden=parts.filter{overflow.contains($0)}
        self.primary=parts.filter{!overflow.contains($0)}
        self.width=slot
        self.count=n
        self.extraApps=Array(entries.dropFirst(n))
        self.compact=shortened && (sizes[.ssd]==106 || sizes[.ram]==106)
        self.used=used
        self.fits=used<=912 && (!l.graph || l.natural(.graph)>=l.graphMinimum) && (parts.count>1 || !entries.isEmpty || pref.tools.width>0)
    }
}
