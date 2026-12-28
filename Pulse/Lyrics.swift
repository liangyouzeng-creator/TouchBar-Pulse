import Cocoa

struct TimedLyric {
    let text:String
    let start:Double
    let end:Double
    let wordCuts:[(Double,Int)] // (time, charOffset) for enhanced LRC <mm:ss.xx> tags if present
}

func parseTimedLyric(_ rawText:String, at seconds:Double, fallbackDuration:Double?=nil)->TimedLyric? {
    let tag = try! NSRegularExpression(pattern:#"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)
    let wordTag = try! NSRegularExpression(pattern:#"<(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)>"#)
    let shift = rawText.range(of:#"(?i)\[offset:[+-]?\d+\]"#,options:.regularExpression)
        .flatMap{Double(rawText[$0].dropFirst(8).dropLast())} ?? 0
    let target = seconds + shift / 1000.0
    var entries:[(time:Double,raw:String)] = []
    for row in rawText.components(separatedBy:.newlines) {
        let s=row as NSString
        let tags=tag.matches(in:row,range:NSRange(location:0,length:s.length))
        guard let last=tags.last else {continue}
        let content=s.substring(from:NSMaxRange(last.range)).trimmingCharacters(in:.whitespaces)
        for match in tags {
            let minute=Double(s.substring(with:match.range(at:1))) ?? 0
            let second=Double(s.substring(with:match.range(at:2)).replacingOccurrences(of:":",with:".")) ?? 0
            entries.append((minute*60+second, content))
        }
    }
    entries.sort {
        if $0.time != $1.time { return $0.time < $1.time }
        return $0.raw.isEmpty && !$1.raw.isEmpty
    }
    guard let idx = entries.lastIndex(where: { $0.time <= target }) else { return nil }
    let cur = entries[idx]
    var cuts:[(Double,Int)] = []
    var cleanChars = ""
    let ns = cur.raw as NSString
    let wMatches = wordTag.matches(in:cur.raw,range:NSRange(location:0,length:ns.length))
    if wMatches.isEmpty {
        cleanChars = cur.raw
    } else {
        var cursor = 0
        for m in wMatches {
            if m.range.location > cursor {
                cleanChars += ns.substring(with:NSRange(location:cursor,length:m.range.location - cursor))
            }
            let minV = Double(ns.substring(with:m.range(at:1))) ?? 0
            let secV = Double(ns.substring(with:m.range(at:2)).replacingOccurrences(of:":",with:".")) ?? 0
            cuts.append((minV * 60 + secV, cleanChars.count))
            cursor = NSMaxRange(m.range)
        }
        if cursor < ns.length {
            cleanChars += ns.substring(from:cursor)
        }
    }
    let nextTime = entries.dropFirst(idx + 1).first(where: { $0.time > cur.time + 0.05 })?.time
    let estEnd = nextTime ?? min(fallbackDuration ?? (cur.time + 4.5), cur.time + 4.5)
    let clampedEnd = max(cur.time + 0.8, min(estEnd, cur.time + 8.0))
    return TimedLyric(text:cleanChars, start:cur.time, end:clampedEnd, wordCuts:cuts)
}

func line(_ text:String, at seconds:Double)->String? {
    parseTimedLyric(text, at:seconds)?.text
}

func sgrToNSColor(_ sgr:Int)->NSColor {
    switch sgr {
    case 91,31:return NSColor(srgbRed:1.0,green:0.27,blue:0.23,alpha:1.0) // vibrant Apple Red
    case 93,33:return NSColor(srgbRed:1.0,green:0.84,blue:0.04,alpha:1.0) // Gold
    case 92,32:return NSColor(srgbRed:0.19,green:0.82,blue:0.35,alpha:1.0) // Green
    case 96,36:return NSColor(srgbRed:0.39,green:0.82,blue:1.0,alpha:1.0)  // Cyan
    case 94,34:return NSColor(srgbRed:0.04,green:0.52,blue:1.0,alpha:1.0)  // Blue
    case 95,35:return NSColor(srgbRed:0.75,green:0.35,blue:0.95,alpha:1.0) // Purple
    case 97:return NSColor.white
    case 37:return NSColor(srgbRed:0.78,green:0.78,blue:0.82,alpha:1.0)    // Soft light gray
    case 90:return NSColor(srgbRed:0.48,green:0.48,blue:0.52,alpha:1.0)    // Dim gray
    default:return NSColor.white
    }
}

func karaokeProgress(_ item:TimedLyric, at seconds:Double, shiftMs:Double=0, displayCount:Int)->Double {
    let target = seconds + shiftMs / 1000.0
    if !item.wordCuts.isEmpty && displayCount > 0 {
        var passed = 0.0
        var prevT = item.start
        var prevOff = 0
        for (wt, offset) in item.wordCuts {
            let clampedOff = min(displayCount, max(prevOff, offset))
            if target >= wt {
                passed = Double(clampedOff)
                prevT = wt
                prevOff = clampedOff
            } else {
                let frac = max(0.0, min(1.0, (target - prevT) / max(0.05, wt - prevT)))
                passed = Double(prevOff) + Double(clampedOff - prevOff) * frac
                return max(0.0, min(1.0, passed / Double(displayCount)))
            }
        }
        let tailFrac = max(0.0, min(1.0, (target - prevT) / max(0.2, item.end - prevT)))
        passed = Double(prevOff) + Double(max(0, displayCount - prevOff)) * tailFrac
        return max(0.0, min(1.0, passed / Double(displayCount)))
    }
    let span = max(0.6, item.end - item.start)
    return max(0.0, min(1.0, (target - item.start) / span))
}

func renderLyricImageJSON(_ text:String, progress:Double, widthPt:Int, activeSGR:Int, baseSGR:Int, karaoke:Bool)->String? {
    let wPt = max(120, min(420, widthPt))
    let hPt = 30
    let scale = 2
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: wPt * scale,
        pixelsHigh: hPt * scale,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: wPt, height: hPt)
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext

    let font = NSFont.systemFont(ofSize: 15, weight: .medium)
    let activeColor = sgrToNSColor(activeSGR)
    let dimColor = sgrToNSColor(baseSGR)
    let baseAttr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: karaoke ? dimColor : activeColor]
    let activeAttr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: activeColor]

    let baseStr = NSAttributedString(string: text, attributes: baseAttr)
    let activeStr = NSAttributedString(string: text, attributes: activeAttr)
    let textSize = baseStr.size()
    let padX: CGFloat = 6
    let availW = CGFloat(wPt) - padX * 2
    let drawX: CGFloat
    if textSize.width <= availW {
        drawX = (CGFloat(wPt) - textSize.width) / 2.0
    } else {
        // Keep the active sweep cursor centered as long lyrics smoothly pan across
        let sweepX = textSize.width * CGFloat(progress)
        let idealOffset = sweepX - availW * 0.55
        let maxScroll = textSize.width - availW
        let scroll = max(0, min(maxScroll, idealOffset))
        drawX = padX - scroll
    }
    let drawY = (CGFloat(hPt) - textSize.height) / 2.0 + 0.5

    // Draw base lyric line
    baseStr.draw(at: NSPoint(x: drawX, y: drawY))

    // Clip and draw active highlighted sweep pixel-by-pixel
    if karaoke && progress > 0 {
        cg.saveGState()
        let clipW = textSize.width * CGFloat(min(1.0, max(0.0, progress)))
        cg.clip(to: CGRect(x: drawX, y: 0, width: clipW, height: CGFloat(hPt)))
        activeStr.draw(at: NSPoint(x: drawX, y: drawY))
        cg.restoreGState()
    }

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
    let b64 = png.base64EncodedString()
    return "{\"title\":\"\",\"image\":{\"base64\":\"\(b64)\"}}"
}

func colorizeLyric(_ item:TimedLyric, at seconds:Double, shiftMs:Double=0, activeSGR:Int=91, baseSGR:Int=37, karaoke:Bool=true, imageWidthPt:Int?=nil)->String {
    let clean = item.text.components(separatedBy:.controlCharacters).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
    guard !clean.isEmpty else { return "" }
    let display = String(clean.prefix(120))
    let frac = karaokeProgress(item, at: seconds, shiftMs: shiftMs, displayCount: display.count)
    let safePrefix = display.hasPrefix("{") ? "\u{200B}" : ""
    guard karaoke else {
        return "\u{001B}[\(activeSGR)m\(safePrefix)\(display)\u{001B}[0m"
    }
    let totalCount = display.count
    let splitCount = max(0, min(totalCount, Int((Double(totalCount) * frac).rounded())))
    let idx = display.index(display.startIndex, offsetBy: splitCount)
    let sung = String(display[..<idx])
    let rest = String(display[idx...])
    var out = safePrefix
    if !sung.isEmpty { out += "\u{001B}[\(activeSGR)m\(sung)" }
    if !rest.isEmpty { out += "\u{001B}[\(baseSGR)m\(rest)" }
    out += "\u{001B}[0m"
    return out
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
func timed(_ player:String,activeSGR:Int?=nil,baseSGR:Int=37,karaoke:Bool=true,imageWidthPt:Int?=nil)->String {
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
    guard let pos=data.atIndex(3)?.doubleValue else {return ""}
    return localLine(title,artist,pos+0.20,activeSGR:activeSGR,baseSGR:baseSGR,karaoke:karaoke,imageWidthPt:imageWidthPt) ?? ""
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
func localLine(_ title:String,_ artist:String,_ pos:Double?,fraction:Double?=nil,trackDuration:Double?=nil,dir:URL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music"),compensateDelay:Bool=true,activeSGR:Int?=nil,baseSGR:Int=37,karaoke:Bool=true,imageWidthPt:Int?=nil)->String? {
    for url in candidates(title,artist,dir) {
        guard FileManager.default.fileExists(atPath:url.path) else {continue}
        guard let info=try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
              info.isRegularFile==true,info.isSymbolicLink != true,(info.fileSize ?? 0)<524288,
              let raw=try? String(contentsOf:url,encoding:.utf8) else {continue}
        let text=url.pathExtension.lowercased()=="lrcx" ? primaryLines(raw):raw
        guard let length=duration(text) else {continue}
        guard let time=pos ?? fraction.map({$0*length}) else {return nil}
        guard let timedItem = parseTimedLyric(text, at:time, fallbackDuration:trackDuration ?? length) else {return ""}
        if let sgr = activeSGR {
            let shift = text.range(of:#"(?i)\[offset:[+-]?\d+\]"#,options:.regularExpression)
                .flatMap{Double(text[$0].dropFirst(8).dropLast())} ?? 0
            return colorizeLyric(timedItem, at:time, shiftMs:shift, activeSGR:sgr, baseSGR:baseSGR, karaoke:karaoke, imageWidthPt:imageWidthPt)
        }
        return timedItem.text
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
struct TrackSnapshot:Codable {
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
    func render(dir:URL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music"),compensateDelay:Bool=true,activeSGR:Int?=nil,baseSGR:Int=37,karaoke:Bool=true,imageWidthPt:Int?=nil)->String? {
        guard let pos=elapsedTimeNow ?? elapsedTime,pos.isFinite,pos>=0 else {return nil}
        if playing == false {return ""}
        // Slight +0.20s lead compensates for visual reading delay.
        let leadPos = compensateDelay ? (pos + 0.20) : pos
        let res = localLine(title,artist ?? "",leadPos,trackDuration:duration,dir:dir,compensateDelay:compensateDelay,activeSGR:activeSGR,baseSGR:baseSGR,karaoke:karaoke,imageWidthPt:imageWidthPt) ?? ""
        return res
    }
}

struct CachedPlayback:Codable {
    let snapshot:TrackSnapshot
    let basePos:Double
    let sampledAt:Double
}

func neteaseSnapshot(activeSGR:Int?=nil,baseSGR:Int=37,karaoke:Bool=true,imageWidthPt:Int?=nil)->String? {
    let cacheURL=FileManager.default.temporaryDirectory.appendingPathComponent("touchbar_pulse_mc_cache.json")
    let now=Date().timeIntervalSince1970
    if let data=try? Data(contentsOf:cacheURL),
       let cached=try? JSONDecoder().decode(CachedPlayback.self,from:data) {
        let age=now-cached.sampledAt
        // Interpolate locally for 1.2s when playing (or 0.6s when paused) to skip heavy media-control fork/XPC.
        let ttl=(cached.snapshot.playing == true) ? 1.2 : 0.6
        if age >= 0 && age < ttl {
            let estPos = (cached.snapshot.playing == true) ? (cached.basePos + age) : cached.basePos
            let interp = TrackSnapshot(
                title:cached.snapshot.title,
                artist:cached.snapshot.artist,
                playing:cached.snapshot.playing,
                duration:cached.snapshot.duration,
                elapsedTimeNow:estPos,
                elapsedTime:estPos,
                bundleIdentifier:cached.snapshot.bundleIdentifier
            )
            return interp.render(activeSGR:activeSGR,baseSGR:baseSGR,karaoke:karaoke,imageWidthPt:imageWidthPt)
        }
    }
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
    guard done.wait(timeout:.now()+0.75) == .success else {if p.isRunning {p.terminate()};return nil}
    guard p.terminationStatus==0 else {return nil}
    guard let snap=TrackSnapshot.decode(pipe.fileHandleForReading.readDataToEndOfFile()) else {return nil}
    if let pos=snap.elapsedTimeNow ?? snap.elapsedTime,pos.isFinite,pos>=0 {
        let entry=CachedPlayback(snapshot:snap,basePos:pos,sampledAt:Date().timeIntervalSince1970)
        if let encoded=try? JSONEncoder().encode(entry) {
            try? encoded.write(to:cacheURL,options:.atomic)
        }
    }
    return snap.render(activeSGR:activeSGR,baseSGR:baseSGR,karaoke:karaoke,imageWidthPt:imageWidthPt)
}

func readPlayer(_ mode:String,activeSGR:Int?=nil,baseSGR:Int=37,karaoke:Bool=true,imageWidthPt:Int?=nil)->String {
    let players=[("netease","com.netease.163music","网易云音乐"),("qq","com.tencent.QQMusicMac","QQ音乐"),("apple","com.apple.Music","Music"),("spotify","com.spotify.client","Spotify")]
    for (id,bundle,name) in players where mode==id || mode=="auto" {
        guard let app=NSRunningApplication.runningApplications(withBundleIdentifier:bundle).first else {continue}

        return id=="qq" ? desktop(app):timed(name,activeSGR:activeSGR,baseSGR:baseSGR,karaoke:karaoke,imageWidthPt:imageWidthPt)
    }
    return ""
}
func output(_ raw:String)->String {
    if raw.hasPrefix("{\"title\":") || raw.contains("\u{001B}[") {
        return raw.trimmingCharacters(in:.whitespacesAndNewlines)
    }
    let clean=raw.components(separatedBy:.controlCharacters).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
    guard !clean.isEmpty else {return ""}
    // Prevent lyrics that look like JSON from being interpreted as MTMR metadata.
    return (clean.hasPrefix("{") ? "\u{200B}":"")+String(clean.prefix(120))
}
func emit(_ raw:String) {
    let text=output(raw)
    // MTMR displays "error" if a shellScriptTitledButton prints 0 bytes.
    let out = text.isEmpty ? " " : text
    FileHandle.standardOutput.write(Data(out.utf8))
}
let cliArgs=Array(CommandLine.arguments.dropFirst())
let mode=cliArgs.first ?? "netease"
let argActiveSGR:Int? = cliArgs.count>1 ? Int(cliArgs[1]) : 91
let argBaseSGR:Int = (cliArgs.count>2 ? Int(cliArgs[2]) : nil) ?? 37
let argKaraoke:Bool = cliArgs.count>3 ? (cliArgs[3] != "0") : true
let argWidthPt:Int? = cliArgs.count>4 ? Int(cliArgs[4]) : nil
if mode=="test" {
    let sample="[offset:+100]\n[00:02.50][00:05.00]A\n[00:04]B\n[00:06.000]"
    precondition(line(sample,at:2)==nil && line(sample,at:2.41)=="A")
    precondition(line(sample,at:4)=="B" && line(sample,at:5)=="A" && line(sample,at:6)=="")
    precondition(playbackTime("01:23 / 03:00")==83 && playbackTime("1:02:03")==3723 && playbackTime("02:65")==nil)
    precondition(duration("[length:03:20]")==200 && duration(sample)==6)
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:folder)}
    precondition(localLine("Demo","Artist",0,dir:folder,compensateDelay:false)==nil)
    try ("[length:00:10]\n"+sample).write(to:folder.appendingPathComponent("Demo.lrc"),atomically:true,encoding:.utf8)
    precondition(localLine("Demo","Artist",nil,dir:folder,compensateDelay:false)==nil)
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
    precondition(TrackSnapshot.decode(testData)?.render(dir:folder,compensateDelay:false)=="Test B")
    let paused=TrackSnapshot(title:"Unknown",artist:nil,playing:false,duration:60,elapsedTimeNow:nil,elapsedTime:30,bundleIdentifier:"com.netease.163music")
    precondition(paused.render(dir:folder,compensateDelay:false)=="")
    precondition(TrackSnapshot.decode(Data(#"[{"bundleIdentifier":"other","title":"ABC"}]"#.utf8))==nil)
    precondition(TrackSnapshot.decode(Data("[]".utf8))==nil)
    let missing=TrackSnapshot(title:"Unknown",artist:nil,playing:true,duration:60,elapsedTimeNow:30,elapsedTime:30,bundleIdentifier:"com.netease.163music")
    precondition(missing.render(dir:folder,compensateDelay:false)=="")
    precondition(localLine("Demo","Artist",6,dir:folder)=="")
    let karaokeSample=parseTimedLyric("[00:00.00]ABCD\n[00:04.00]EFGH",at:2.0)!
    let kOut=colorizeLyric(karaokeSample,at:2.0,activeSGR:91,baseSGR:37,karaoke:true)
    precondition(kOut=="\u{001B}[91mAB\u{001B}[37mCD\u{001B}[0m")
    precondition(colorizeLyric(karaokeSample,at:2.0,activeSGR:93,baseSGR:37,karaoke:false)=="\u{001B}[93mABCD\u{001B}[0m")
    let imgJson=renderLyricImageJSON("ABCD", progress: 0.5, widthPt: 256, activeSGR: 91, baseSGR: 37, karaoke: true) ?? ""
    precondition(imgJson.hasPrefix("{\"title\":\"\",\"image\":{\"base64\":\""))
    print("Lyrics only PASS")
} else if mode=="netease",let app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.netease.163music").first {
    if let text=neteaseSnapshot(activeSGR:argActiveSGR,baseSGR:argBaseSGR,karaoke:argKaraoke,imageWidthPt:argWidthPt) {
        emit(text)
        exit(0)
    }
    _ = CGMainDisplayID()
    if #available(macOS 14.0,*),CGPreflightScreenCaptureAccess() {
        alarm(5)
        let pid=app.processIdentifier
        let result=try? await Task.detached(operation:{try await detect(pid)}).value
        emit(result ?? "")
    } else {
        emit("")
    }
} else {
    alarm(3)
    emit(readPlayer(mode,activeSGR:argActiveSGR,baseSGR:argBaseSGR,karaoke:argKaraoke,imageWidthPt:argWidthPt))
}
