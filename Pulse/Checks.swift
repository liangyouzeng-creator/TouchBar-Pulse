import AppKit
@main struct Checks {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let tmp = fm.temporaryDirectory.appendingPathComponent("Pulse's test "+UUID().uuidString)
        defer { try? fm.removeItem(at:tmp) }
        let store = Store(root:tmp)
        let base=Layout.defaults
        print("Default:",base.apps.map(\.name))
        precondition(base.apps.count==4)
        // Generate fixtures in the temporary workspace, independent of the user's preset.
        let fixture=try ["Calculator","Calendar","Preview","TextEdit"].map {
            try Shortcut(URL(fileURLWithPath:"/System/Applications/"+$0+".app"))
        }
        let original=try store.render(Layout(apps:fixture))
        guard var edited=imported(original) else {throw Failure("Could not import fixture")}
        try store.commit(original,expected:nil)
        let finder=base.apps[0]
        try edited.add(finder)
        edited.move(finder.id,to:0)
        precondition(edited.apps[0].id==finder.id && edited.capacity>=5)
        try edited.add(base.apps[2])
        precondition(edited.capacity>=4 && edited.fits)
        edited.ssd=false
        try edited.add(base.apps[1])
        edited.apps.remove(at:1)
        do { try edited.add(finder); fatalError() } catch {}
        let current=try store.render(base)
        guard let prev=imported(current) else{throw Failure("Preset round trip failed")}
        try edited.replace(0,with:base.apps[3])
        var grouped=edited
        grouped.prefs.groups[grouped.apps[0].id]="工作"
        grouped.prefs.groups[grouped.apps[1].id]="工作"
        grouped.prefs.order=[.ram,.esc,.apps,.graph,.shot,.ssd]
        grouped.prefs.mode=2
        grouped.prefs.points=13
        grouped.prefs.graphWidth=340
        let groupedData=try store.render(grouped)
        let items=try parse(groupedData)
        let g=items.first{$0["type"] as? String == "group"}
        precondition((g?["items"] as? [Item])?.count==3)
        precondition(items[1]["align"] as? String=="left" && items.last?["align"] as? String=="right")
        let json=try grouped.portable()
        precondition(!String(decoding:json,as:UTF8.self).contains("/Users/"))
        let other=try Layout.load(json,external:true)
        precondition(other.prefs==grouped.prefs && other.apps.map(\.id)==grouped.apps.map(\.id))
        var variants=[base,edited,prev]
        for style in Format.allCases {
            var v=base
            v.prefs.memory=style;v.prefs.disk=style
            v.prefs.mode=2;v.prefs.points=7
            variants.append(v)
        }
        var full=base
        full.prefs.features.battery=true
        full.prefs.features.net=true
        full.prefs.features.zh=true
        full.prefs.features.key = .custom
        full.prefs.features.shift=true
        full.prefs.features.code=8
        full.prefs.order=[.esc,.apps,.ssd,.ram,.graph,.battery,.net,.shot]
        precondition(full.fits && full.plan.hidden.contains(.ram) && full.side(.shot)=="right")
        let migrated=try Layout.load(full.portable(),external:true)
        precondition(migrated.prefs==full.prefs)
        let generated=try parse(store.render(full))
        let keyButton=generated.first{($0["image"] as? Item)?["systemName"] as? String=="keyboard"}
        precondition(keyButton?["align"] as? String=="right")
        precondition((keyButton?["actionAppleScript"] as? Item)?["inline"] as? String == "tell application \"System Events\" to key code 8 using {shift down, command down}")
        variants.append(full)
        var tools=full
        tools.prefs.tools.enabled=Widget.allCases
        tools.prefs.tools.address=["AA","BB","CC","DD","EE","01"].joined(separator:":")
        let portableTools=try tools.portable()
        precondition(!String(decoding:portableTools,as:UTF8.self).contains(tools.prefs.tools.address))
        let importedTools=try Layout.load(portableTools,external:true)
        precondition(!importedTools.prefs.tools.active.contains(.airpodsBattery))
        let toolRows=try parse(store.render(tools))
        let overflowRows=toolRows.last?["items"] as? [Item] ?? []
        precondition(overflowRows.reduce(0,{$0+($1["width"] as? Int ?? 0)})<=912)
        var simple=base
        simple.ssd=false
        simple.ram=false
        simple.graph=false
        simple.prefs.tools.enabled=[.volume,.brightness]
        let direct=try parse(store.render(simple))
        precondition(simple.plan.extraTools.isEmpty && simple.plan.frontTools == [.volume,.brightness])
        precondition(direct.suffix(4).compactMap{$0["type"] as? String} == ["staticButton","volume","staticButton","brightness"])
        variants.append(simple)
        for position in ["left","center","right"] {
            var saved=simple
            saved.prefs.tools.enabled=[.lyrics]
            saved.prefs.tools.lyricAlign=position
            saved.prefs.tools.lyricWidth=416
            saved.prefs.tools.lyricColor = .cyan
            saved.prefs.tools.lyricBaseColor = .dim
            saved.prefs.tools.lyricKaraoke = true
            let config=try store.render(saved)
            precondition(imported(config)==saved)
            let rows=try parse(config).filter{($0["type"] as? String)=="shellScriptTitledButton"}
            precondition(rows.count==1 && rows[0]["width"] as? Int==416 && rows[0]["align"] as? String==position)
            let path=(rows[0]["source"] as! Item)["filePath"] as! String
            let body=try String(contentsOfFile:path,encoding:.utf8)
            precondition(body.contains("netease 96 90 1 416") && !body.contains("touchbar_pulse_frame"))
        }
        for mask in 0..<256 {
            simple.prefs.tools.enabled=Widget.allCases.enumerated().filter{mask & (1 << $0.offset) != 0}.map{$0.element}
            simple.prefs.tools.address=tools.prefs.tools.address
            let plan=simple.plan
            precondition(plan.fits && plan.used<=912 && Set(plan.frontTools+plan.extraTools)==Set(simple.prefs.tools.active))
            precondition(plan.extraTools.allSatisfy{$0.span>912-plan.used})
        }
        variants.append(tools)
        full.prefs.features.trend=true
        precondition(full.fits && full.plan.count>=4)
        variants.append(full)
        var trend=base
        trend.prefs.features.trend=true
        trend.prefs.features.zh=true
        variants.append(trend)
        for key in FunctionKey.allCases {
            var f=Features()
            f.key=key
            var err:NSDictionary?
            let keyScript="tell application \"System Events\" to key code "+f.keySpec(true).1
            guard NSAppleScript(source:keyScript)?.compileAndReturnError(&err)==true else {throw Failure("Key script failed")}
            if NSImage(systemSymbolName:key.symbol,accessibilityDescription:nil)==nil { print("Missing symbol",key.symbol) }
        }
        var crowded=full
        for app in edited.apps where !crowded.apps.contains(where:{$0.id==app.id}) {try crowded.add(app)}
        variants.append(crowded)
        // Validate the actual 2x frame used on the hardware, including alpha and direction.
        let frame=try Ring.png("blue",12)
        let png=NSBitmapImageRep(data:Data(base64Encoded:frame)!)!
        precondition(png.colorAt(x:24,y:24)!.alphaComponent<0.01)
        precondition(png.colorAt(x:37,y:10)!.alphaComponent>0.85)
        precondition(png.colorAt(x:10,y:10)!.alphaComponent<0.4)
        var count=0
        for mask in 0..<32 {
            for automatic in [true,false] {
                for trend in [true,false] {
                    for stride in [38,48,88] {
                        var trial=crowded
                        trial.ssd=mask&1 != 0;trial.ram=mask&2 != 0;trial.graph=mask&4 != 0
                        trial.prefs.features.net=mask&8 != 0; trial.prefs.features.battery=mask&16 != 0
                        trial.prefs.features.trend=trend
                        trial.prefs.stride=stride;trial.prefs.autoFit=automatic
                        let plan=trial.plan
                        precondition(plan.fits && plan.count>=4 && plan.used<=912)
                        precondition(plan.count+plan.extraApps.count==trial.launchers.count)
                        precondition(Set(plan.primary+plan.hidden)==Set(trial.visible))
                        count+=1
                    }
                }
            }
        }
        print("Layout matrix:",count)
        func flat(_ rows:[Item])->[Item]{ rows.flatMap { [$0]+flat($0["items"] as? [Item] ?? []) } }
        for layout in variants {
            let output=try store.render(layout)
            let restored=imported(output)
            precondition(restored==layout)
            var icons=0
            let root=try parse(output)
            precondition(root.reduce(0){$0+($1["width"] as? Int ?? 0)}==layout.plan.used)
            for item in flat(root) {
                if item["type"] as? String=="appleScriptTitledButton" {
                    let script=(item["source"] as! Item)["inline"] as! String
                    let frames=item["alternativeImages"] as! [String:[String:String]]
                    var error:NSDictionary?
                    let result=NSAppleScript(source:script)!.executeAndReturnError(&error)
                    if let error {throw Failure(error.description)}
                    if frames["charging"] != nil {
                        guard let key=result.atIndex(2)?.stringValue,frames[key] != nil else {throw Failure("Battery frame missing")}
                        print("Battery",result.atIndex(1)?.stringValue ?? "",key);continue
                    }
                    guard let key=result.atIndex(2)?.stringValue,let png=frames[key]?["base64"],let bitmap=NSBitmapImageRep(data:Data(base64Encoded:png)!) else {throw Failure("Ring data missing")}
                    precondition(bitmap.pixelsWide==48 && bitmap.pixelsHigh==48)
                    print("ring",result.atIndex(1)?.stringValue ?? "missing",key)
                }
                if let encoded=(item["image"] as? Item)?["base64"] as? String {
                    let rep=NSBitmapImageRep(data:Data(base64Encoded:encoded)!)!
                    precondition(rep.pixelsWide==96 && rep.pixelsHigh==96)
                    icons+=1
                }
                let action=(item["actions"] as? [Item])?.first ?? item
                if let script=(action["actionAppleScript"] as? Item)?["inline"] as? String {
                    var err:NSDictionary?
                    guard NSAppleScript(source:script)?.compileAndReturnError(&err)==true else {throw Failure("Script compilation failed")}
                }
                if let path=(item["source"] as? Item)?["filePath"] as? String {
                    if path.hasSuffix("/lyrics.sh") {
                        let body=try String(contentsOfFile:path,encoding:.utf8)
                        precondition(body.contains("netease"))
                        continue
                    }
                    let proc=Process()
                    proc.executableURL=URL(fileURLWithPath:"/bin/zsh")
                    proc.arguments=[path]
                    try proc.run()
                    proc.waitUntilExit()
                    precondition(proc.terminationStatus==0)
                    print()
                }
            }
            precondition(icons==layout.apps.count)
            try store.commit(output,expected:original)
            do {try store.commit(original,expected:original);fatalError()} catch {}
            let backup=try Data(contentsOf:store.latest!)
            precondition(backup==original)
            try store.commit(backup,expected:output)
            let read=try store.read()
            precondition(read==original)
        }
        print("PASS")
    }
}
