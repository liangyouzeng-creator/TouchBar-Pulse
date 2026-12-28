import Cocoa

func line(_ text:String, at seconds:Double)->String? {
    let tag = try! NSRegularExpression(pattern:#"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)
    let shift = text.range(of:#"(?i)\[offset:[+-]?\d+\]"#,options:.regularExpression)
        .flatMap{Double(text[$0].dropFirst(8).dropLast())} ?? 0
    var best = -Double.infinity, result:String?
    for row in text.components(separatedBy:.newlines) {
        let s=row as NSString
        let tags=tag.matches(in:row,range:NSRange(location:0,length:s.length))
        guard let last=tags.last else {continue}
        for match in tags {
            let minute=Double(s.substring(with:match.range(at:1))) ?? 0
            let second=Double(s.substring(with:match.range(at:2)).replacingOccurrences(of:":",with:".")) ?? 0
            let time=minute*60+second
            if time<=seconds+shift/1000 && time>=best {
                best=time
                result=s.substring(from:NSMaxRange(last.range)).trimmingCharacters(in:.whitespaces)
            }
        }
    }
    return result
}

func attribute(_ element:AXUIElement,_ name:String)->CFTypeRef? {
    var value:CFTypeRef?
    AXUIElementCopyAttributeValue(element,name as CFString,&value)
    return value
}
func desktop(_ app:NSRunningApplication)->String {
    guard AXIsProcessTrusted() else {return ""}
    let root=AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.1)
    let windows=attribute(root,"AXWindows") as? [AXUIElement] ?? []
    for window in windows.prefix(12) {
        let name=attribute(window,"AXTitle") as? String ?? ""
        let sub=attribute(window,"AXSubrole") as? String ?? ""
        var size=CGSize.zero
        if let raw=attribute(window,"AXSize"),CFGetTypeID(raw)==AXValueGetTypeID() {
            AXValueGetValue(raw as! AXValue,.cgSize,&size)
        }
        let labeled=name.contains("桌面歌词") || name.contains("桌面歌詞") || name.lowercased().contains("desktop lyric")
        let overlay=name.isEmpty && ["AXFloatingWindow","AXUnknown"].contains(sub) && size.width>=320 && size.height>25 && size.height<=200
        guard labeled || overlay else {continue}
        var queue=[window], lines=[String](), i=0
        while i<queue.count && i<48 {
            let node=queue[i]; i+=1
            if attribute(node,"AXRole") as? String == "AXStaticText",
               let raw=attribute(node,"AXValue") as? String {
                let t=raw.trimmingCharacters(in:.whitespacesAndNewlines)
                if !t.isEmpty && t != name {lines.append(t)}
            }
            queue.append(contentsOf:(attribute(node,"AXChildren") as? [AXUIElement] ?? []).prefix(48))
        }
        if (labeled || lines.count<=2),let first=lines.first {return first}
    }
    return ""
}
func timed(_ player:String)->String {
    let source="""
    with timeout of 1 second
        tell application "\(player)"
            if player state is stopped then return {}
            return {name of current track, artist of current track, player position, player state is playing}
        end tell
    end timeout
    """
    var err:NSDictionary?
    guard let script=NSAppleScript(source:source) else {return ""}
    let data=script.executeAndReturnError(&err)
    if err != nil {return ""}
    guard data.numberOfItems==4,let title=data.atIndex(1)?.stringValue else {return ""}
    let artist=data.atIndex(2)?.stringValue ?? ""
    guard data.atIndex(4)?.booleanValue==true,let pos=data.atIndex(3)?.doubleValue else {return ""}
    return localLine(title,artist,pos) ?? ""
}
func candidates(_ title:String,_ artist:String,_ root:URL)->[URL] {
    let fm=FileManager.default
    let names = artist.isEmpty ? [title] : [artist+" - "+title,title+" - "+artist,title]
    let keys=names.filter{!$0.isEmpty}.flatMap{ name -> [String] in
        let safe=name.replacingOccurrences(of:"/",with:":")
        return [safe+".lrc",safe+".lrcx"]
    }
    var files=keys.map{root.appendingPathComponent("TouchBar Pulse/Lyrics").appendingPathComponent($0)}
    files += keys.map{root.appendingPathComponent("LyricsX").appendingPathComponent($0)}
    if files.contains(where:{fm.fileExists(atPath:$0.path)}) {return files}
    guard let it=fm.enumerator(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles,.skipsPackageDescendants]) else {return files}
    var hits=[[URL]](repeating:[],count:keys.count)
    for case let url as URL in it.prefix(3000) {
        if it.level>6 {it.skipDescendants();continue}
        if let index=keys.firstIndex(where:{$0.caseInsensitiveCompare(url.lastPathComponent) == .orderedSame}) {
            hits[index].append(url)
        }
    }
    files += hits.filter{$0.count==1}.compactMap{$0.first}
    return files
}
// LyricsX line-level compatibility. Ignore attachment rows so timing metadata
// and translations never replace the primary line at the same timestamp.
func primaryLines(_ input:String)->String {
    input.components(separatedBy:.newlines).compactMap { row -> String? in
        let cleaned=row.replacingOccurrences(of:#"^(?:\[\d+:\d+(?:[.:]\d+)?\])+"#,with:"",options:.regularExpression)
        if cleaned != row && cleaned.hasPrefix("[") {return nil}
        if let marker=row.range(of:"【"),row.hasSuffix("】") {return String(row[..<marker.lowerBound])}
        return row
    }.joined(separator:"\n")
}
func localLine(_ title:String,_ artist:String,_ pos:Double?,fraction:Double?=nil,dir:URL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music"))->String? {
    for url in candidates(title,artist,dir) {
        guard FileManager.default.fileExists(atPath:url.path) else {continue}
        guard let info=try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
              info.isRegularFile==true,info.isSymbolicLink != true,(info.fileSize ?? 0)<524288,
              let raw=try? String(contentsOf:url,encoding:.utf8) else {continue}
        let text=url.pathExtension.lowercased()=="lrcx" ? primaryLines(raw):raw
        guard let length=duration(text) else {continue}
        guard let time=pos ?? fraction.map({$0*length}) else {return nil}
        return line(text,at:time) ?? ""
    }
    return nil
}
func playbackTime(_ text:String)->Double? {
    let raw=text.components(separatedBy:"/")[0].trimmingCharacters(in:.whitespaces)
    let fields=raw.split(separator:":",omittingEmptySubsequences:false)
    guard (2...3).contains(fields.count),fields.allSatisfy({(1...2).contains($0.count) && $0.allSatisfy(\.isNumber)}),
          fields.dropFirst().allSatisfy({$0.count==2 && (Int($0) ?? 60)<60}) else {return nil}
    return fields.reduce(0){$0*60+(Double($1) ?? 0)}
}
import ScreenCaptureKit
import Vision
@available(macOS 14.0,*)
func detect(_ pid:pid_t) async throws -> String {
    let list=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
    guard let w=list.windows.first(where:{$0.owningApplication?.processID==pid && $0.frame.width>650 && $0.frame.height>340}) else {return ""}
    let filter=SCContentFilter(desktopIndependentWindow:w)
    let config=SCStreamConfiguration()
    config.sourceRect=CGRect(x:0,y:w.frame.height-86,width:w.frame.width,height:86)
    config.width=Int(w.frame.width*2);config.height=172
    config.showsCursor=false
    let image=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
    let width=image.width,height=image.height
    var pixels=[UInt8](repeating:0,count:width*height*4)
    let fraction:Double?=pixels.withUnsafeMutableBytes { data in
        guard let ctx=CGContext(data:data.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:1) else {return nil}
        ctx.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
        var longest=0
        for y in 0..<min(26,height) {
            var edge=0
            for x in 0..<width {
                let i=(y*width+x)*4
                if Int(data[i])-Int(data[i+1])>60 {edge=x+1}
                else if x-edge>8 {break}
            }
            longest=max(longest,edge)
        }
        return longest>0 ? Double(longest)/Double(width):nil
    }
    let req=VNRecognizeTextRequest()
    req.recognitionLanguages=["zh-Hans","en-US"]
    req.recognitionLevel = .fast
    req.usesLanguageCorrection=false
    try VNImageRequestHandler(cgImage:image,options:[:]).perform([req])
    let labels:[(CGFloat,CGFloat,String)]=(req.results ?? []).compactMap { r in
        guard let t=r.topCandidates(1).first?.string else {return nil}
        return (r.boundingBox.minX,r.boundingBox.midY,t)
    }
    let names=labels.filter{$0.0>0.025 && $0.0<0.24}.sorted{$0.1>$1.1}
    guard let top=names.first else {return ""}
    let title=top.2.replacingOccurrences(of:#"(?i)\s+VIP[\]j|!]*$"#,with:"",options:.regularExpression)
    let artist=names.first{$0.1<top.1-0.13}?.2 ?? ""
    let position=labels.sorted{$0.0<$1.0}.compactMap{playbackTime($0.2)}.first
    return localLine(title,artist,position,fraction:fraction) ?? ""
}
func duration(_ text:String)->Double? {
    if let range=text.range(of:#"(?i)\[length:\s*\d{1,2}:\d{2}\]"#,options:.regularExpression),
       let value=playbackTime(String(text[range].dropFirst(8).dropLast())) {return value}
    let regex=try! NSRegularExpression(pattern:#"\[(\d{1,2}:\d{2})(?:[.:]\d{1,3})?\]"#)
    let s=text as NSString
    return regex.matches(in:text,range:NSRange(location:0,length:s.length)).compactMap{playbackTime(s.substring(with:$0.range(at:1)))}.max()
}
// Pulse adapter for the public JSON CLI of ungive/media-control.
// Architectural reference: Yudaotor/Lyrimuse. No upstream code is bundled.
struct TrackSnapshot:Decodable {
    let title:String
    let artist:String?
    let playing:Bool?
    let duration,elapsedTimeNow,elapsedTime:Double?
    let bundleIdentifier:String
    static func decode(_ data:Data)->TrackSnapshot? {
        guard let tracks=try? JSONDecoder().decode([TrackSnapshot].self,from:data) else {return nil}
        let matches=tracks.filter{$0.bundleIdentifier=="com.netease.163music" && !$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
        return matches.first{$0.playing==true} ?? matches.first
    }
    func render(dir:URL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music"))->String? {
        guard let pos=elapsedTimeNow ?? elapsedTime,pos.isFinite,pos>=0 else {return nil}
        guard playing != false else {return ""}
        return localLine(title,artist ?? "",pos,dir:dir) ?? ""
    }
}
func neteaseSnapshot()->String? {
    let paths=["/opt/homebrew/bin/media-control","/usr/local/bin/media-control"]
    guard let path=paths.first(where:FileManager.default.isExecutableFile(atPath:)) else {return nil}
    let p=Process(), pipe=Pipe()
    p.executableURL=URL(fileURLWithPath:path)
    p.arguments=["get","--bundle-id=com.netease.163music","--now","--no-artwork"]
    p.standardOutput=pipe
    p.standardError=FileHandle.nullDevice
    let done=DispatchSemaphore(value:0)
    p.terminationHandler={_ in done.signal()}
    do {try p.run()} catch {return nil}
    guard done.wait(timeout:.now()+1.4) == .success else {if p.isRunning {p.terminate()};return nil}
    guard p.terminationStatus==0 else {return nil}
    return TrackSnapshot.decode(pipe.fileHandleForReading.readDataToEndOfFile())?.render()
}

func readPlayer(_ mode:String)->String {
    let players=[("netease","com.netease.163music","网易云音乐"),("qq","com.tencent.QQMusicMac","QQ音乐"),("apple","com.apple.Music","Music"),("spotify","com.spotify.client","Spotify")]
    for (id,bundle,name) in players where mode==id || mode=="auto" {
        guard let app=NSRunningApplication.runningApplications(withBundleIdentifier:bundle).first else {continue}

        return id=="qq" ? desktop(app):timed(name)
    }
    return ""
}
func output(_ raw:String)->String {
    let clean=raw.components(separatedBy:.controlCharacters).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
    guard !clean.isEmpty else {return ""}
    // Prevent lyrics that look like JSON from being interpreted as MTMR metadata.
    return (clean.hasPrefix("{") ? "\u{200B}":"")+String(clean.prefix(120))
}
func emit(_ raw:String) {
    print(output(raw),terminator:"")
}
let mode=CommandLine.arguments.dropFirst().first ?? "netease"
if mode=="test" {
    let sample="[offset:+100]\n[00:02.50][00:05.00]A\n[00:04]B\n[00:06.000]"
    precondition(line(sample,at:2)==nil && line(sample,at:2.41)=="A")
    precondition(line(sample,at:4)=="B" && line(sample,at:5)=="A" && line(sample,at:6)=="")
    precondition(playbackTime("01:23 / 03:00")==83 && playbackTime("1:02:03")==3723 && playbackTime("02:65")==nil)
    precondition(duration("[length:03:20]")==200 && duration(sample)==6)
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:folder)}
    precondition(localLine("Demo","Artist",0,dir:folder)==nil)
    try ("[length:00:10]\n"+sample).write(to:folder.appendingPathComponent("Demo.lrc"),atomically:true,encoding:.utf8)
    precondition(localLine("Demo","Artist",nil,dir:folder)==nil)
    precondition(output("")=="" && output("Test A")=="Test A")
    let album=folder.appendingPathComponent("Album")
    try FileManager.default.createDirectory(at:album,withIntermediateDirectories:true)
    try FileManager.default.moveItem(at:folder.appendingPathComponent("Demo.lrc"),to:album.appendingPathComponent("Artist - Demo.lrc"))
    precondition(localLine("Demo","Artist",0,dir:folder)=="")
    precondition(localLine("Demo","Artist",nil,fraction:0.4,dir:folder)=="B")
    let lx=folder.appendingPathComponent("LyricsX")
    try FileManager.default.createDirectory(at:lx,withIntermediateDirectories:true)
    let synthetic="[length:00:10]\n[00:01.00]Test A【a】\n[00:01.00][tr]a\n[00:03.00]Test B\n[00:03.00][tt]<3000,100>"
    try synthetic.write(to:lx.appendingPathComponent("Track - Artist.lrcx"),atomically:true,encoding:.utf8)
    precondition(localLine("Track","Artist",2,dir:folder)=="Test A")
    precondition(localLine("Track","Artist",nil,fraction:0.4,dir:folder)=="Test B")
    let testData=Data(#"[{"bundleIdentifier":"com.netease.163music","title":"Track","artist":"Artist","duration":10,"elapsedTime":1,"elapsedTimeNow":4,"playing":true}]"#.utf8)
    precondition(TrackSnapshot.decode(testData)?.render(dir:folder)=="Test B")
    let paused=TrackSnapshot(title:"Unknown",artist:nil,playing:false,duration:60,elapsedTimeNow:nil,elapsedTime:30,bundleIdentifier:"com.netease.163music")
    precondition(paused.render(dir:folder)=="")
    precondition(TrackSnapshot.decode(Data(#"[{"bundleIdentifier":"other","title":"ABC"}]"#.utf8))==nil)
    precondition(TrackSnapshot.decode(Data("[]".utf8))==nil)
    let missing=TrackSnapshot(title:"Unknown",artist:nil,playing:true,duration:60,elapsedTimeNow:30,elapsedTime:30,bundleIdentifier:"com.netease.163music")
    precondition(missing.render(dir:folder)=="")
    precondition(localLine("Demo","Artist",6,dir:folder)=="")
    print("Lyrics only PASS")
} else if mode=="netease",let app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.netease.163music").first {
    if let text=neteaseSnapshot() {
        emit(text)
        exit(0)
    }
    _ = CGMainDisplayID()
    if #available(macOS 14.0,*),CGPreflightScreenCaptureAccess() {
        alarm(5)
        let pid=app.processIdentifier
        let result=try? await Task.detached(operation:{try await detect(pid)}).value
        emit(result ?? "")
    }
} else {
    alarm(3)
    emit(readPlayer(mode))
}
