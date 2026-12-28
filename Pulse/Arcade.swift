import SwiftUI
import SpriteKit
import AVFoundation

// MARK: - Open-Source Integrations & Attribution
// Includes adapted/bundled open-source components:
// - HapticKey by Yoshimasa Niwa (MIT): https://github.com/niw/HapticKey
// - TouchBarDino by Yuhui Li (MIT): https://github.com/yuhuili/TouchBarDino
// - Pac-Bar by Henry Franks (MIT): https://github.com/henryefranks/pac-bar
// - TouchBarSpaceFight by Guilherme Rambo (BSD-2-Clause): https://github.com/insidegui/TouchBarSpaceFight

enum ArcadeMode: String, CaseIterable, Identifiable {
    case dino, pacbar, spacefight
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dino: return "TouchBarDino · 跳恐龙"
        case .pacbar: return "Pac-Bar · 吃豆人"
        case .spacefight: return "SpaceFight · 太空战机"
        }
    }
    var author: String {
        switch self {
        case .dino: return "Yuhui Li"
        case .pacbar: return "Henry Franks"
        case .spacefight: return "Guilherme Rambo"
        }
    }
    var license: String {
        switch self {
        case .dino, .pacbar: return "MIT"
        case .spacefight: return "BSD-2-Clause"
        }
    }
    var repo: String {
        switch self {
        case .dino: return "https://github.com/yuhuili/TouchBarDino"
        case .pacbar: return "https://github.com/henryefranks/pac-bar"
        case .spacefight: return "https://github.com/insidegui/TouchBarSpaceFight"
        }
    }
    var icon: String {
        switch self {
        case .dino: return "hare"
        case .pacbar: return "circle.lefthalf.filled"
        case .spacefight: return "airplane"
        }
    }
    var summary: String {
        switch self {
        case .dino: return "点击 Touch Bar 任意位置或按空格键控制小恐龙跳跃躲避仙人掌。"
        case .pacbar: return "方向键或滑动 Touch Bar 控制吃豆人走位吃豆、躲避幽灵追击。"
        case .spacefight: return "上下移动躲避敌机并用方向键/空格或 Touch Bar 拖动开火。"
        }
    }
    var controlsHint: String {
        switch self {
        case .dino: return "轻点 Touch Bar 或按 Space / ↑ 跳跃"
        case .pacbar: return "方向键 ↑↓←→ 或在 Touch Bar 上滑动转向"
        case .spacefight: return "方向键移动 + Space 开火（或 Touch Bar 拖拽移动并自动射击）"
        }
    }
}

private func arcadeURL(_ folder: String, _ file: String) -> URL? {
    Bundle.main.resourceURL?.appendingPathComponent("Arcade/\(folder)/\(file)")
}

private func symbolTexture(_ name: String) -> SKTexture {
    let spec: (CGFloat, CGFloat, NSColor, String?)
    switch name {
    case "DinoSprite": spec = (45,45,.systemMint,"hare.fill")
    case "Obstacle": spec = (24,49,.systemOrange,"triangle.fill")
    case "rocket": spec = (23,17,.cyan,"paperplane.fill")
    case "enemy": spec = (43,16,.systemPink,"diamond.fill")
    case "shot": spec = (7,4,.yellow,nil)
    case "life": spec = (11,10,.systemRed,"heart.fill")
    case "Dot": spec = (2,2,.white,nil)
    default:
        if name.hasPrefix("Pacman") { spec = (13,13,.cyan,"circle.fill") }
        else if name.hasPrefix("Blinky") { spec = (14,14,.systemPink,"diamond.fill") }
        else if name.hasPrefix("gameover") { spec = (15,13,.orange,"sparkle") }
        else { spec = (name.hasSuffix("s") ? 58 : 214,4,.systemBlue,nil) }
    }
    let image = NSImage(size:NSSize(width:spec.0,height:spec.1), flipped:false) { rect in
        spec.2.setFill()
        if let key = spec.3, let icon = NSImage(systemSymbolName:key, accessibilityDescription:nil) {
            icon.draw(in:rect)
            rect.fill(using:.sourceAtop)
        } else { NSBezierPath(roundedRect:rect,xRadius:2,yRadius:2).fill() }
        return true
    }
    return SKTexture(image:image)
}

private func arcadeTexture(_ folder: String, _ name: String, retinaScale: CGFloat = 1) -> SKTexture {
    guard let url = arcadeURL(folder, name + ".png"), let img = NSImage(contentsOf: url) else {
        return symbolTexture(name)
    }
    if retinaScale > 1, let rep = img.representations.first {
        img.size = NSSize(width: CGFloat(rep.pixelsWide) / retinaScale, height: CGFloat(rep.pixelsHigh) / retinaScale)
    }
    return SKTexture(image: img)
}

@MainActor
private final class ArcadeAudio {
    static let shared = ArcadeAudio()
    private var players: [String: AVAudioPlayer] = [:]
    var muted = false
    func play(_ folder: String, _ file: String, loop: Bool = false) {
        guard !muted, let url = arcadeURL(folder, file) else { return }
        let key = "\(folder)/\(file)"
        if let existing = players[key] {
            existing.numberOfLoops = loop ? -1 : 0
            existing.currentTime = 0
            existing.play()
            return
        }
        if let p = try? AVAudioPlayer(contentsOf: url) {
            p.numberOfLoops = loop ? -1 : 0
            p.prepareToPlay()
            p.play()
            players[key] = p
        }
    }
    func stop(_ folder: String, _ file: String) {
        players["\(folder)/\(file)"]?.stop()
    }
    func stopAll() {
        for p in players.values { p.stop() }
    }
}

private func wrapTouchBarView(_ child: NSView) -> NSView {
    let wrap = NSView(frame: NSRect(x: 0, y: 0, width: 920, height: 30))
    wrap.translatesAutoresizingMaskIntoConstraints = false
    let w = wrap.widthAnchor.constraint(equalToConstant: 920)
    w.priority = .defaultHigh
    NSLayoutConstraint.activate([
        w,
        wrap.widthAnchor.constraint(greaterThanOrEqualToConstant: 640),
        wrap.widthAnchor.constraint(lessThanOrEqualToConstant: 1004),
        wrap.heightAnchor.constraint(equalToConstant: 30)
    ])
    child.frame = wrap.bounds
    child.autoresizingMask = [.width, .height]
    wrap.addSubview(child)
    return wrap
}

// MARK: - 1. TouchBarDino (MIT, Yuhui Li)

private final class DinoTouchView: SKView {
    let dinoScene = DinoGameScene(size: CGSize(width: 1005, height: 30))
    var onStatus: ((String) -> Void)?
    func start() {
        allowedTouchTypes = [.direct]
        dinoScene.scaleMode = .aspectFit
        dinoScene.onStatus = onStatus
        presentScene(dinoScene)
    }
    override func touchesBegan(with event: NSEvent) {
        if !event.touches(matching: .began, in: self).isEmpty { dinoScene.jump() }
    }
    override func mouseDown(with event: NSEvent) { dinoScene.jump() }
}

private final class DinoGameScene: SKScene, SKPhysicsContactDelegate {
    private enum Cat {
        static let character: UInt32 = 0b10
        static let obstacle: UInt32 = 0b1000
    }
    var onStatus: ((String) -> Void)?
    private var sceneCreated = false
    private var gameStarted = false
    private var isJumping = false
    private var currentScore = 0
    private var spawnGen = 0
    private let dinoScale: CGFloat = 0.32
    private var groundY: CGFloat { (dinoNode.texture?.size().height ?? 45) * dinoScale / 2 + 1 }
    private let dark = SKColor(red: 83/255, green: 83/255, blue: 83/255, alpha: 1)
    private let titleNode = SKLabelNode(fontNamed: "Courier")
    private let subtitleNode = SKLabelNode(fontNamed: "Courier")
    private let scoreNode = SKLabelNode(fontNamed: "Courier")
    private let dinoNode = SKSpriteNode(texture: arcadeTexture("dino", "DinoSprite", retinaScale: 2))
    private let obstacleTex = arcadeTexture("dino", "Obstacle", retinaScale: 2)

    override func didMove(to view: SKView) {
        guard !sceneCreated else { return }
        sceneCreated = true
        backgroundColor = SKColor(white: 0.90, alpha: 1)
        physicsWorld.contactDelegate = self
        physicsWorld.gravity = .zero

        titleNode.text = "TouchBarDino"
        titleNode.fontSize = 11
        titleNode.fontColor = dark
        titleNode.position = CGPoint(x: frame.midX, y: frame.midY + 1)
        titleNode.zPosition = 50
        addChild(titleNode)

        subtitleNode.text = "Touch or press Space to jump..."
        subtitleNode.fontSize = 8
        subtitleNode.fontColor = dark
        subtitleNode.position = CGPoint(x: frame.midX, y: frame.midY - 10)
        subtitleNode.zPosition = 50
        addChild(subtitleNode)

        scoreNode.text = "0000000"
        scoreNode.fontSize = 13
        scoreNode.fontColor = dark
        scoreNode.horizontalAlignmentMode = .right
        scoreNode.position = CGPoint(x: frame.maxX - 10, y: frame.midY + 2)
        scoreNode.zPosition = 80
        addChild(scoreNode)

        dinoNode.setScale(dinoScale)
        dinoNode.position = CGPoint(x: 84, y: groundY)
        let pb = SKPhysicsBody(rectangleOf: CGSize(width: dinoNode.size.width * 0.65, height: dinoNode.size.height * 0.78))
        pb.isDynamic = true
        pb.affectedByGravity = false
        pb.allowsRotation = false
        pb.categoryBitMask = Cat.character
        pb.collisionBitMask = 0
        pb.contactTestBitMask = Cat.obstacle
        dinoNode.physicsBody = pb
        addChild(dinoNode)
        onStatus?("准备就绪 · 点击 Touch Bar 或按空格键开始（得分 0）")
    }

    private func startStride() {
        guard gameStarted, !isJumping else { return }
        let up = SKAction.scaleY(to: dinoScale * 0.92, duration: 0.11)
        let down = SKAction.scaleY(to: dinoScale * 1.03, duration: 0.11)
        dinoNode.run(SKAction.repeatForever(SKAction.sequence([up, down])), withKey: "stride")
    }

    func startGame() {
        spawnGen += 1
        let gen = spawnGen
        isPaused = false
        children.filter { $0.name == "obstacle" }.forEach { $0.removeAllActions(); $0.removeFromParent() }
        dinoNode.removeAllActions()
        dinoNode.setScale(dinoScale)
        dinoNode.position = CGPoint(x: 84, y: groundY)
        gameStarted = true
        isJumping = false
        currentScore = 0
        scoreNode.text = "0000000"
        titleNode.isHidden = true
        subtitleNode.isHidden = true
        startStride()
        spawnObstacle(gen: gen)
        tickScore(gen: gen)
        onStatus?("进行中 · 分数 0")
    }

    func jump() {
        if !gameStarted {
            startGame()
            return
        }
        guard !isJumping else { return }
        isJumping = true
        dinoNode.removeAction(forKey: "stride")
        dinoNode.setScale(dinoScale)
        let rise = SKAction.moveTo(y: groundY + 15.5, duration: 0.22)
        rise.timingMode = .easeOut
        let fall = SKAction.moveTo(y: groundY, duration: 0.24)
        fall.timingMode = .easeIn
        dinoNode.run(SKAction.sequence([rise, fall, SKAction.run { [weak self] in
            self?.isJumping = false
            self?.startStride()
        }]), withKey: "jump")
    }

    func endGame() {
        guard gameStarted else { return }
        spawnGen += 1
        isJumping = false
        gameStarted = false
        dinoNode.removeAllActions()
        titleNode.text = "GAME OVER · \(currentScore)"
        subtitleNode.text = "Touch or Space to restart"
        titleNode.isHidden = false
        subtitleNode.isHidden = false
        for node in children where node.name == "obstacle" {
            node.removeAllActions()
        }
        onStatus?("碰撞结束 · 最终得分 \(currentScore)（轻点 Touch Bar 或按空格重来）")
    }

    private func spawnObstacle(gen: Int) {
        guard gameStarted && gen == spawnGen else { return }
        let ob = SKSpriteNode(texture: obstacleTex)
        ob.name = "obstacle"
        let s = CGFloat.random(in: 0.20...0.26)
        ob.setScale(s)
        ob.position = CGPoint(x: 1020, y: ob.size.height / 2)
        let pb = SKPhysicsBody(rectangleOf: CGSize(width: ob.size.width * 0.65, height: ob.size.height * 0.80))
        pb.isDynamic = true
        pb.affectedByGravity = false
        pb.allowsRotation = false
        pb.categoryBitMask = Cat.obstacle
        pb.contactTestBitMask = Cat.character
        pb.collisionBitMask = 0
        ob.physicsBody = pb
        addChild(ob)

        let travel = max(2.2, 4.2 - Double(currentScore) / 350.0)
        ob.run(SKAction.sequence([
            SKAction.moveTo(x: -40, duration: travel),
            SKAction.removeFromParent()
        ]))

        let delay = max(0.95, Double.random(in: 1.15...1.95) - Double(currentScore) / 900.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.spawnObstacle(gen: gen)
        }
    }

    private func tickScore(gen: Int) {
        guard gameStarted && gen == spawnGen else { return }
        currentScore += 1
        scoreNode.text = String(format: "%07d", currentScore)
        onStatus?("进行中 · 得分 \(currentScore)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.tickScore(gen: gen)
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let mask = contact.bodyA.categoryBitMask | contact.bodyB.categoryBitMask
        if (mask & Cat.obstacle) != 0 && (mask & Cat.character) != 0 {
            endGame()
        }
    }
}

// MARK: - 2. Pac-Bar (MIT, Henry Franks)

private final class PacBarTouchView: SKView {
    let pacScene = PacBarScene(size: CGSize(width: 700, height: 30))
    var onStatus: ((String) -> Void)?
    private var dragStart: NSPoint?
    func start() {
        allowedTouchTypes = [.direct]
        pacScene.onStatus = onStatus
        presentScene(pacScene)
        addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(handleTap)))
        addGestureRecognizer(NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:))))
    }
    @objc private func handleTap() {
        if pacScene.state == .waitingForRestart { pacScene.restart() }
        else if pacScene.state == .ready { pacScene.beginPlay() }
    }
    @objc private func handlePan(_ g: NSPanGestureRecognizer) {
        guard g.state == .changed || g.state == .ended else { return }
        let t = g.translation(in: self)
        guard hypot(t.x, t.y) > 12 else { return }
        if pacScene.state == .ready { pacScene.beginPlay() }
        if abs(t.x) >= abs(t.y) { pacScene.steer(t.x > 0 ? .right : .left) }
        else { pacScene.steer(t.y > 0 ? .up : .down) }
        g.setTranslation(.zero, in: self)
    }
    override func mouseDown(with event: NSEvent) {
        dragStart = convert(event.locationInWindow, from: nil)
        if pacScene.state == .waitingForRestart { pacScene.restart() }
        else if pacScene.state == .ready { pacScene.beginPlay() }
    }
    override func mouseUp(with event: NSEvent) {
        guard let s = dragStart else { return }
        let e = convert(event.locationInWindow, from: nil)
        let dx = e.x - s.x, dy = e.y - s.y
        if hypot(dx, dy) > 10 {
            if abs(dx) >= abs(dy) { pacScene.steer(dx > 0 ? .right : .left) }
            else { pacScene.steer(dy > 0 ? .up : .down) }
        }
        dragStart = nil
    }
}

private final class PacBarScene: SKScene, SKPhysicsContactDelegate {
    enum Dir { case up, down, left, right }
    enum State { case ready, playing, gameOver, waitingForRestart }
    private enum Cat {
        static let pac: UInt32 = 1
        static let dot: UInt32 = 2
        static let ghost: UInt32 = 4
    }
    var onStatus: ((String) -> Void)?
    private(set) var state: State = .ready
    private var score = 0
    private var level = 0
    private var numDots = 85
    private var counter = 0
    private var dirCache: Dir?
    private var pacDir: Dir = .right
    private var ghostDir: Dir = .right
    private var canChangeGhost = true
    private var munchToggle = false
    private var gen = 0
    private var highScore: Int {
        get { UserDefaults.standard.integer(forKey: "PulsePacBarHighScore") }
        set { UserDefaults.standard.set(newValue, forKey: "PulsePacBarHighScore") }
    }

    private let dotTex = arcadeTexture("pacbar", "Dot")
    private lazy var pacFrames = (1...3).map { arcadeTexture("pacbar", "Pacman\($0)") }
    private lazy var overFrames = (1...11).map { arcadeTexture("pacbar", "gameover\($0)") }
    private lazy var ghostSide = (1...2).map { arcadeTexture("pacbar", "BlinkySide\($0)") }
    private lazy var ghostUp = (1...2).map { arcadeTexture("pacbar", "BlinkyUp\($0)") }
    private lazy var ghostDown = (1...2).map { arcadeTexture("pacbar", "BlinkyDown\($0)") }
    private var pacman = SKSpriteNode()
    private var blinky = SKSpriteNode()

    override func didMove(to view: SKView) {
        scaleMode = .aspectFit
        backgroundColor = .black
        physicsWorld.contactDelegate = self
        setupRun()
    }

    func restart() {
        isPaused = false
        removeAllChildren()
        removeAllActions()
        setupRun()
    }

    private func setupRun() {
        gen += 1
        score = 0; level = 0; numDots = 85; state = .ready
        pacDir = .right; ghostDir = .right; dirCache = nil; counter = 0; canChangeGhost = true
        createBorders()
        createDots()

        pacman = SKSpriteNode(texture: pacFrames[2], size: CGSize(width: 13, height: 13))
        pacman.position = CGPoint(x: 300, y: 15)
        pacman.zPosition = 5
        let pb = SKPhysicsBody(rectangleOf: pacman.size)
        pb.categoryBitMask = Cat.pac
        pb.contactTestBitMask = Cat.ghost | Cat.dot
        pb.collisionBitMask = 0
        pb.isDynamic = true
        pb.affectedByGravity = false
        pacman.physicsBody = pb
        addChild(pacman)

        blinky = SKSpriteNode(texture: ghostSide[0], size: CGSize(width: 14, height: 14))
        blinky.position = CGPoint(x: 50, y: 15)
        blinky.zPosition = 4
        let bb = SKPhysicsBody(rectangleOf: blinky.size)
        bb.categoryBitMask = Cat.ghost
        bb.contactTestBitMask = Cat.pac
        bb.collisionBitMask = 0
        bb.isDynamic = true
        bb.affectedByGravity = false
        blinky.physicsBody = bb
        addChild(blinky)

        onStatus?("已重置 · 得分 0 · 最高分 \(highScore)（按方向键或滑动 Touch Bar 开始）")
    }

    func beginPlay() {
        guard state == .ready else { return }
        state = .playing
        Task { @MainActor in ArcadeAudio.shared.play("pacbar", "intro.wav") }
        pacman.run(SKAction.repeatForever(SKAction.animate(with: pacFrames, timePerFrame: 0.05)), withKey: "eat")
        blinky.run(SKAction.repeatForever(SKAction.animate(with: ghostSide, timePerFrame: 0.05)), withKey: "gmove")
        onStatus?("得分 0 · 最高分 \(highScore)")
    }

    func steer(_ d: Dir) {
        if state == .ready { beginPlay() }
        guard state == .playing else { return }
        let opp: [Dir: Dir] = [.left: .right, .right: .left, .up: .down, .down: .up]
        if opp[pacDir] == d {
            applyPacDir(d); dirCache = nil
        } else if pacDir != d {
            counter = 18; dirCache = d
        }
    }

    private func applyPacDir(_ d: Dir) {
        switch d {
        case .up:
            pacman.position.x = abs(pacman.position.x - 214) < 8 ? 214 : 642
            pacman.xScale = 1; pacman.zRotation = .pi * 0.5
        case .down:
            pacman.position.x = abs(pacman.position.x - 214) < 8 ? 214 : 642
            pacman.xScale = 1; pacman.zRotation = .pi * 1.5
        case .left:
            pacman.position.y = 15; pacman.xScale = -1; pacman.zRotation = 0
        case .right:
            pacman.position.y = 15; pacman.xScale = 1; pacman.zRotation = 0
        }
        pacDir = d
    }

    private func createDots() {
        var x: CGFloat = 7
        for i in 0..<85 {
            let dot = SKSpriteNode(texture: dotTex, size: dotTex.size())
            dot.position = CGPoint(x: x, y: 15)
            dot.name = "Dot\(i)"
            let pb = SKPhysicsBody(rectangleOf: dot.size)
            pb.categoryBitMask = Cat.dot
            pb.contactTestBitMask = Cat.pac
            pb.collisionBitMask = 0
            pb.isDynamic = true
            pb.affectedByGravity = false
            dot.physicsBody = pb
            addChild(dot)
            x += 8
        }
        level += 1
    }

    private func createBorders() {
        let names = ["barR", "bbarR", "barL", "bbarL", "barR", "bbarR"]
        var x: CGFloat = 107
        for (i, n) in names.enumerated() {
            let b = SKSpriteNode(texture: arcadeTexture("pacbar", n))
            b.name = "Bar\(i)"
            b.position = CGPoint(x: x, y: i.isMultiple(of: 2) ? 28 : 2)
            addChild(b)
            if !i.isMultiple(of: 2) { x += 214 }
        }
        for (i, n) in ["barLs", "bbarLs"].enumerated() {
            let b = SKSpriteNode(texture: arcadeTexture("pacbar", n))
            b.name = "Bar\(i + 6)"
            b.position = CGPoint(x: 671, y: i == 0 ? 28 : 2)
            addChild(b)
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        guard state == .playing else { return }
        let mask = contact.bodyA.categoryBitMask | contact.bodyB.categoryBitMask
        if mask == (Cat.pac | Cat.dot) {
            let dot = contact.bodyA.categoryBitMask == Cat.dot ? contact.bodyA.node : contact.bodyB.node
            dot?.removeFromParent()
            score += 10
            numDots -= 1
            onStatus?("得分 \(score) · 最高分 \(highScore)")
            munchToggle.toggle()
            let f = munchToggle ? "munch A.wav" : "munch B.wav"
            Task { @MainActor in ArcadeAudio.shared.play("pacbar", f) }
        } else if mask == (Cat.pac | Cat.ghost) {
            state = .gameOver
            if score > highScore { highScore = score }
            blinky.removeFromParent()
            enumerateChildNodes(withName: "Dot*") { n, _ in n.removeFromParent() }
            pacman.removeAction(forKey: "eat")
            pacman.xScale = 1; pacman.zRotation = 0
            onStatus?("GAME OVER · 得分 \(score) · 最高分 \(highScore)（点击触控栏重开）")
            Task { @MainActor in ArcadeAudio.shared.play("pacbar", "death.wav") }
            let activeGen = gen
            pacman.run(SKAction.sequence([
                SKAction.animate(with: overFrames, timePerFrame: 0.09),
                SKAction.run { [weak self] in
                    guard let self, self.gen == activeGen else { return }
                    self.pacman.removeFromParent()
                    self.state = .waitingForRestart
                }
            ]))
        }
    }

    private func wrap(_ node: SKSpriteNode) {
        if node.position.x < 0 { node.position.x = 700 }
        else if node.position.x > 700 { node.position.x = 0 }
        if node.position.y < 0 || node.position.y > 30 {
            node.position.x = abs(node.position.x - 214) < 10 ? 642 : 214
            node.position.y = node.position.y < 0 ? 30 : 0
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard state == .playing else { return }
        switch pacDir {
        case .up: pacman.position.y += 1
        case .down: pacman.position.y -= 1
        case .left: pacman.position.x -= 1
        case .right: pacman.position.x += 1
        }
        wrap(pacman)

        if abs(blinky.position.y - 15) < 0.6 && (abs(blinky.position.x - 214) < 0.6 || abs(blinky.position.x - 642) < 0.6) {
            if canChangeGhost {
                canChangeGhost = false
                let bx = (blinky.position.x / 14).rounded(.towardZero), by = (blinky.position.y / 14).rounded(.towardZero)
                let px = (pacman.position.x / 14).rounded(.towardZero), py = (pacman.position.y / 14).rounded(.towardZero)
                let dx2 = pow(bx - px, 2), dy2 = pow(by - py, 2)
                let opts: [(Dir, CGFloat)] = [
                    (.up, ghostDir == .down ? -1 : dx2 + pow(by + 1 - py, 2)),
                    (.down, ghostDir == .up ? -1 : dx2 + pow(by - 1 - py, 2)),
                    (.left, ghostDir == .right ? -1 : dy2 + pow(bx - 1 - px, 2)),
                    (.right, ghostDir == .left ? -1 : dy2 + pow(bx + 1 - px, 2))
                ]
                if let best = opts.filter({ $0.1 >= 0 }).min(by: { $0.1 < $1.1 })?.0, best != ghostDir {
                    ghostDir = best
                    switch best {
                    case .up: blinky.position.x = abs(blinky.position.x - 214) < 8 ? 214 : 642; blinky.run(SKAction.repeatForever(SKAction.animate(with: ghostUp, timePerFrame: 0.05)), withKey: "gmove")
                    case .down: blinky.position.x = abs(blinky.position.x - 214) < 8 ? 214 : 642; blinky.run(SKAction.repeatForever(SKAction.animate(with: ghostDown, timePerFrame: 0.05)), withKey: "gmove")
                    case .left, .right: blinky.position.y = 15; blinky.xScale = best == .right ? 1 : -1; blinky.run(SKAction.repeatForever(SKAction.animate(with: ghostSide, timePerFrame: 0.05)), withKey: "gmove")
                    }
                }
            }
        } else { canChangeGhost = true }

        let sp: CGFloat = numDots <= 10 ? 1.22 : (numDots <= 30 ? 1.14 : 1.08)
        switch ghostDir {
        case .up: blinky.position.y += sp
        case .down: blinky.position.y -= sp
        case .left: blinky.position.x -= sp
        case .right: blinky.position.x += sp
        }
        wrap(blinky)

        if counter > 0 {
            counter -= 1
            if let dc = dirCache, abs(pacman.position.y - 15) < 1.2 && (abs(pacman.position.x - 214) < 1.2 || abs(pacman.position.x - 642) < 1.2) {
                applyPacDir(dc); dirCache = nil; counter = 0
            }
            if counter == 0 { dirCache = nil }
        }
        if numDots < 1 {
            numDots = 85
            createDots()
        }
    }
}

// MARK: - 3. TouchBarSpaceFight (BSD-2-Clause, Guilherme Rambo)

private final class SpaceFightTouchView: SKView {
    let spaceScene = SpaceFightScene(size: CGSize(width: 685, height: 30))
    var onStatus: ((String) -> Void)?
    func start() {
        allowedTouchTypes = [.direct]
        spaceScene.scaleMode = .aspectFit
        spaceScene.onStatus = onStatus
        presentScene(spaceScene)
        addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(handleTap(_:))))
        addGestureRecognizer(NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:))))
    }
    override func touchesBegan(with event: NSEvent) {
        if spaceScene.isGameOver { spaceScene.restart(); return }
        if let t = event.touches(matching: .began, in: self).first {
            let nx = t.normalizedPosition.x * spaceScene.size.width
            let ny = t.normalizedPosition.y * spaceScene.size.height
            spaceScene.touchControl(point: NSPoint(x: nx, y: ny), firing: true)
        }
    }
    override func touchesMoved(with event: NSEvent) {
        if let t = event.touches(matching: .moved, in: self).first {
            let nx = t.normalizedPosition.x * spaceScene.size.width
            let ny = t.normalizedPosition.y * spaceScene.size.height
            spaceScene.touchControl(point: NSPoint(x: nx, y: ny), firing: true)
        }
    }
    override func touchesEnded(with event: NSEvent) {
        spaceScene.touchControl(point: nil, firing: false)
    }
    @objc private func handleTap(_ g: NSClickGestureRecognizer) {
        if spaceScene.isGameOver { spaceScene.restart(); return }
        let p = g.location(in: self)
        spaceScene.touchControl(point: toScene(p), firing: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.spaceScene.touchControl(point: nil, firing: false)
        }
    }
    @objc private func handlePan(_ g: NSPanGestureRecognizer) {
        if spaceScene.isGameOver { spaceScene.restart(); return }
        let p = toScene(g.location(in: self))
        let active = (g.state == .began || g.state == .changed)
        spaceScene.touchControl(point: active ? p : nil, firing: active)
    }
    private func toScene(_ p: NSPoint) -> NSPoint {
        guard bounds.width > 0, bounds.height > 0 else { return p }
        return NSPoint(x: p.x / bounds.width * spaceScene.size.width, y: p.y / bounds.height * spaceScene.size.height)
    }
    override func mouseDown(with event: NSEvent) {
        if spaceScene.isGameOver { spaceScene.restart(); return }
        spaceScene.touchControl(point: toScene(convert(event.locationInWindow, from: nil)), firing: true)
    }
    override func mouseDragged(with event: NSEvent) {
        spaceScene.touchControl(point: toScene(convert(event.locationInWindow, from: nil)), firing: true)
    }
    override func mouseUp(with event: NSEvent) {
        spaceScene.touchControl(point: nil, firing: false)
    }
}

private final class SpaceFightScene: SKScene, SKPhysicsContactDelegate {
    private enum Cat {
        static let enemy: UInt32 = 0b1
        static let shot: UInt32 = 0b10
        static let player: UInt32 = 0b100
        static let life: UInt32 = 0b1000
    }
    var onStatus: ((String) -> Void)?
    private(set) var isGameOver = false
    private var lives = 3, destroyed = 0, hits = 0
    private var velocity = CGVector.zero
    private var isShooting = false
    private var touchShooting = false
    private var lastShot: TimeInterval = 0
    private var startTime: TimeInterval = 0
    private var maxEnemyDuration: CGFloat = 1.85
    private var player = SKSpriteNode()
    private let rocketTex = arcadeTexture("spacefight", "rocket", retinaScale: 2)
    private let enemyTex = arcadeTexture("spacefight", "enemy", retinaScale: 2)
    private let shotTex = arcadeTexture("spacefight", "shot", retinaScale: 2)
    private let lifeTex = arcadeTexture("spacefight", "life", retinaScale: 2)
    private var invulnUntil: TimeInterval = 0
    private var statsTick = 0

    override func didMove(to view: SKView) {
        backgroundColor = .black
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
        restart()
    }

    func restart() {
        removeAllChildren(); removeAllActions()
        isGameOver = false; isPaused = false
        lives = 3; destroyed = 0; hits = 0; maxEnemyDuration = 1.85; invulnUntil = 0; startTime = 0; statsTick = 0
        player = SKSpriteNode(texture: rocketTex, size: CGSize(width: rocketTex.size().width * 0.68, height: rocketTex.size().height * 0.68))
        player.position = CGPoint(x: 24, y: 15)
        let pb = SKPhysicsBody(rectangleOf: CGSize(width: player.size.width * 0.8, height: player.size.height * 0.8))
        pb.isDynamic = true
        pb.categoryBitMask = Cat.player
        pb.contactTestBitMask = Cat.enemy | Cat.life
        pb.collisionBitMask = 0
        player.physicsBody = pb
        addChild(player)

        run(SKAction.repeatForever(SKAction.sequence([SKAction.run { [weak self] in self?.spawnEnemy() }, SKAction.wait(forDuration: 0.68)])))
        run(SKAction.repeatForever(SKAction.sequence([SKAction.wait(forDuration: 1.0), SKAction.run { [weak self] in self?.tickDifficulty() }])))
        Task { @MainActor in ArcadeAudio.shared.play("spacefight", "music.caf", loop: true) }
        report()
    }

    func keyDown(_ code: UInt16) {
        if isGameOver && code == 49 { restart(); return }
        switch code {
        case 126: velocity.dy = 1.6
        case 125: velocity.dy = -1.6
        case 123: velocity.dx = -3.0
        case 124: velocity.dx = 3.0
        case 49: isShooting = true
        default: break
        }
    }

    func keyUp(_ code: UInt16) {
        switch code {
        case 125, 126: velocity.dy = 0
        case 123, 124: velocity.dx = 0
        case 49: isShooting = false
        default: break
        }
    }

    func touchControl(point: NSPoint?, firing: Bool) {
        touchShooting = firing
        if let p = point {
            let x = max(12, min(size.width * 0.45, p.x))
            let y = max(player.size.height / 2, min(size.height - player.size.height / 2, p.y))
            player.position = CGPoint(x: x, y: y)
        }
    }

    private func report() {
        if isGameOver {
            onStatus?("GAME OVER · 击毁 \(destroyed)（点击触控栏或按 Space 重来）")
        } else {
            onStatus?("生命 \(lives) · 击毁 \(destroyed) · 受击 \(hits)")
        }
    }

    private func tickDifficulty() {
        statsTick += 1
        if statsTick % 12 == 0 { maxEnemyDuration = max(0.95, maxEnemyDuration - 0.10) }
        if statsTick % 18 == 0 && Int.random(in: 0...2) == 0 { spawnLife() }
    }

    private func spawnEnemy() {
        let ew = enemyTex.size().width * 0.45
        let eh = enemyTex.size().height * 0.45
        let e = SKSpriteNode(texture: enemyTex, size: CGSize(width: ew, height: eh))
        e.name = "enemy"
        let startY = CGFloat.random(in: (eh / 2 + 1)...(size.height - eh / 2 - 1))
        let endY = max(eh / 2 + 1, min(size.height - eh / 2 - 1, startY + CGFloat.random(in: -11...11)))
        e.position = CGPoint(x: size.width + ew / 2, y: startY)
        let pb = SKPhysicsBody(rectangleOf: e.size)
        pb.isDynamic = true; pb.categoryBitMask = Cat.enemy; pb.contactTestBitMask = Cat.shot; pb.collisionBitMask = 0
        e.physicsBody = pb
        addChild(e)
        let d = TimeInterval(CGFloat.random(in: 0.90...max(1.0, maxEnemyDuration)))
        e.run(SKAction.sequence([SKAction.move(to: CGPoint(x: -ew, y: endY), duration: d), SKAction.removeFromParent()]))
    }

    private func spawnLife() {
        let l = SKSpriteNode(texture: lifeTex, size: CGSize(width: lifeTex.size().width * 0.75, height: lifeTex.size().height * 0.75))
        let y = CGFloat.random(in: l.size.height / 2...(size.height - l.size.height / 2))
        l.position = CGPoint(x: size.width + 12, y: y)
        let pb = SKPhysicsBody(rectangleOf: l.size)
        pb.isDynamic = true; pb.categoryBitMask = Cat.life; pb.contactTestBitMask = Cat.player; pb.collisionBitMask = 0
        l.physicsBody = pb
        addChild(l)
        l.run(SKAction.sequence([SKAction.moveTo(x: -16, duration: 2.8), SKAction.removeFromParent()]))
    }

    private func spawnShot(_ t: TimeInterval) {
        guard t - lastShot >= 0.24 else { return }
        guard children.filter({ $0.name == "shot" }).count < 3 else { return }
        lastShot = t
        let s = SKSpriteNode(texture: shotTex, size: CGSize(width: shotTex.size().width * 0.75, height: shotTex.size().height * 0.75))
        s.name = "shot"
        s.position = CGPoint(x: player.position.x + player.size.width * 0.6, y: player.position.y)
        let pb = SKPhysicsBody(rectangleOf: s.size)
        pb.isDynamic = true; pb.categoryBitMask = Cat.shot; pb.contactTestBitMask = Cat.enemy; pb.collisionBitMask = 0
        s.physicsBody = pb
        addChild(s)
        s.run(SKAction.sequence([SKAction.moveTo(x: size.width + 16, duration: 0.9), SKAction.removeFromParent()]))
        Task { @MainActor in ArcadeAudio.shared.play("spacefight", "shot.caf") }
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isGameOver else { return }
        if startTime == 0 { startTime = currentTime }
        player.position.x = max(12, min(size.width - 14, player.position.x + velocity.dx))
        player.position.y = max(player.size.height / 2, min(size.height - player.size.height / 2, player.position.y + velocity.dy))
        player.alpha = currentTime < invulnUntil ? 0.45 : 1.0
        if isShooting || touchShooting { spawnShot(currentTime) }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let mask = a.categoryBitMask | b.categoryBitMask
        if mask == (Cat.shot | Cat.enemy) {
            let enemy = a.categoryBitMask == Cat.enemy ? a.node : b.node
            let shot = a.categoryBitMask == Cat.shot ? a.node : b.node
            if let pos = enemy?.position {
                let flash = SKShapeNode(circleOfRadius: 6)
                flash.fillColor = .orange; flash.strokeColor = .yellow; flash.position = pos
                addChild(flash)
                flash.run(SKAction.sequence([SKAction.group([SKAction.scale(to: 2.2, duration: 0.16), SKAction.fadeOut(withDuration: 0.16)]), SKAction.removeFromParent()]))
            }
            enemy?.removeFromParent(); shot?.removeFromParent()
            destroyed += 1
            Task { @MainActor in ArcadeAudio.shared.play("spacefight", "enemykilled.caf") }
            report()
        } else if mask == (Cat.player | Cat.enemy) {
            let now = CACurrentMediaTime()
            guard now >= invulnUntil else { return }
            invulnUntil = now + 2.2
            lives -= 1; hits += 1
            if lives <= 0 {
                isGameOver = true; isPaused = true
                Task { @MainActor in ArcadeAudio.shared.stop("spacefight", "music.caf"); ArcadeAudio.shared.play("spacefight", "gameover.caf") }
            } else {
                Task { @MainActor in ArcadeAudio.shared.play("spacefight", "playerhit.caf") }
            }
            report()
        } else if mask == (Cat.player | Cat.life) {
            let life = a.categoryBitMask == Cat.life ? a.node : b.node
            life?.removeFromParent()
            lives += 1
            Task { @MainActor in ArcadeAudio.shared.play("spacefight", "life.caf") }
            report()
        }
    }
}

// MARK: - Touch Bar Arcade Host Window (System Modal Touch Bar)

private final class ArcadeWindow: NSWindow {
    var onKeyDown: ((NSEvent) -> Void)?
    var onKeyUp: ((NSEvent) -> Void)?
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) { onKeyDown?(event) }
    override func keyUp(with event: NSEvent) { onKeyUp?(event) }
}

@MainActor
final class ArcadeWindowController: NSWindowController, NSTouchBarDelegate, NSWindowDelegate {
    static let shared = ArcadeWindowController()
    private var mode: ArcadeMode = .dino
    private var hudStatus = NSTextField(labelWithString: "")
    private var hudTitle = NSTextField(labelWithString: "")
    private var hudCredit = NSTextField(labelWithString: "")
    private var activeModalBar: NSTouchBar?
    private var presentTask: Task<Void, Never>?
    private var restoreMTMR = false
    private var dinoView: DinoTouchView?
    private var pacView: PacBarTouchView?
    private var spaceView: SpaceFightTouchView?

    private init() {
        let win = ArcadeWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 158),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)
        win.delegate = self
        win.onKeyDown = { [weak self] e in self?.handleKeyDown(e) }
        win.onKeyUp = { [weak self] e in self?.handleKeyUp(e) }
        setupHUD()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupHUD() {
        guard let content = window?.contentView else { return }
        hudTitle.font = .boldSystemFont(ofSize: 15)
        hudCredit.font = .systemFont(ofSize: 11)
        hudCredit.textColor = .secondaryLabelColor
        hudStatus.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)

        let actBtn = NSButton(title: "跳跃 / 开火", target: self, action: #selector(primaryAction))
        let muteBtn = NSButton(title: "静音切换", target: self, action: #selector(toggleMute))
        muteBtn.isHidden = Bundle.main.url(forResource:"Arcade",withExtension:nil) == nil
        let resetBtn = NSButton(title: "重开本局", target: self, action: #selector(restartCurrent))
        let closeBtn = NSButton(title: "退出并恢复状态栏", target: self, action: #selector(closeArcade))
        closeBtn.bezelStyle = .rounded
        for b in [actBtn, muteBtn, resetBtn, closeBtn] { b.refusesFirstResponder = true }

        let buttons = NSStackView(views: [actBtn, resetBtn, muteBtn, closeBtn])
        buttons.spacing = 10
        let stack = NSStackView(views: [hudTitle, hudStatus, hudCredit, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])
    }

    func launch(_ m: ArcadeMode) {
        tearDownBar()
        ArcadeAudio.shared.stopAll()
        mode = m
        dinoView = nil; pacView = nil; spaceView = nil
        window?.title = m.title
        hudTitle.stringValue = m.title
        hudCredit.stringValue = "原作者：\(m.author) · \(m.license) · \(m.controlsHint)"
        hudStatus.stringValue = "正在切换 Touch Bar…"

        let mtmrs = NSRunningApplication.runningApplications(withBundleIdentifier: mtmrID).filter { !$0.isTerminated }
        if !mtmrs.isEmpty {
            restoreMTMR = true
            for p in mtmrs { _ = p.terminate() }
        }

        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        presentTask = Task { @MainActor [weak self] in
            for _ in 0..<25 where mtmrs.contains(where: { !$0.isTerminated }) {
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            if !mtmrs.isEmpty { try? await Task.sleep(nanoseconds: 100_000_000) }
            guard let self, !Task.isCancelled, self.window?.isVisible == true else { return }
            let bar = NSTouchBar()
            bar.delegate = self
            bar.defaultItemIdentifiers = [NSTouchBarItem.Identifier("pulse.arcade.\(self.mode.rawValue)")]
            self.activeModalBar = bar
            if PulsePresentSystemModalTouchBar(bar) {
                self.hudStatus.stringValue = "已投送到实体 Touch Bar（\(self.mode.controlsHint)）"
            } else {
                self.hudStatus.stringValue = "未能接管 Touch Bar"
            }
        }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let status: (String) -> Void = { [weak self] text in
            DispatchQueue.main.async { self?.hudStatus.stringValue = text }
        }
        switch mode {
        case .dino:
            let v = DinoTouchView(frame: NSRect(x: 0, y: 0, width: 920, height: 30))
            v.onStatus = status
            v.start()
            dinoView = v
            item.view = wrapTouchBarView(v)
        case .pacbar:
            let v = PacBarTouchView(frame: NSRect(x: 0, y: 0, width: 920, height: 30))
            v.onStatus = status
            v.start()
            pacView = v
            item.view = wrapTouchBarView(v)
        case .spacefight:
            let v = SpaceFightTouchView(frame: NSRect(x: 0, y: 0, width: 920, height: 30))
            v.onStatus = status
            v.start()
            spaceView = v
            item.view = wrapTouchBarView(v)
        }
        return item
    }

    private func tearDownBar() {
        presentTask?.cancel(); presentTask = nil
        if let bar = activeModalBar {
            PulseDismissSystemModalTouchBar(bar)
            activeModalBar = nil
        }
    }

    @objc private func primaryAction() {
        switch mode {
        case .dino: dinoView?.dinoScene.jump()
        case .pacbar:
            if pacView?.pacScene.state == .waitingForRestart { pacView?.pacScene.restart() }
            else if pacView?.pacScene.state == .ready { pacView?.pacScene.beginPlay() }
            else { pacView?.pacScene.steer(.left) }
        case .spacefight:
            if spaceView?.spaceScene.isGameOver == true { spaceView?.spaceScene.restart() }
            else {
                spaceView?.spaceScene.keyDown(49)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.spaceView?.spaceScene.keyUp(49) }
            }
        }
    }

    func handleKeyDown(_ event: NSEvent) {
        switch mode {
        case .dino:
            if event.keyCode == 49 || event.keyCode == 126 { dinoView?.dinoScene.jump() }
        case .pacbar:
            switch event.keyCode {
            case 123: pacView?.pacScene.steer(.left)
            case 124: pacView?.pacScene.steer(.right)
            case 125: pacView?.pacScene.steer(.down)
            case 126: pacView?.pacScene.steer(.up)
            case 49:
                if pacView?.pacScene.state == .waitingForRestart { pacView?.pacScene.restart() }
                else if pacView?.pacScene.state == .ready { pacView?.pacScene.beginPlay() }
            default: break
            }
        case .spacefight:
            spaceView?.spaceScene.keyDown(event.keyCode)
        }
        if event.keyCode == 53 { closeArcade() }
    }

    func handleKeyUp(_ event: NSEvent) {
        if mode == .spacefight { spaceView?.spaceScene.keyUp(event.keyCode) }
    }

    @objc private func toggleMute() {
        ArcadeAudio.shared.muted.toggle()
        if ArcadeAudio.shared.muted { ArcadeAudio.shared.stopAll() }
        else if mode == .spacefight { ArcadeAudio.shared.play("spacefight", "music.caf", loop: true) }
    }

    @objc private func restartCurrent() {
        switch mode {
        case .dino: dinoView?.dinoScene.startGame()
        case .pacbar: pacView?.pacScene.restart()
        case .spacefight: spaceView?.spaceScene.restart()
        }
    }

    @objc private func closeArcade() { window?.close() }
    func windowWillClose(_ notification: Notification) {
        tearDownBar()
        ArcadeAudio.shared.stopAll()
        if restoreMTMR {
            restoreMTMR = false
            if let mtmrURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: mtmrID) {
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.activates = false
                NSWorkspace.shared.openApplication(at: mtmrURL, configuration: cfg)
            }
        }
    }
}

// MARK: - HapticKey Manager (MIT, Yoshimasa Niwa)

@MainActor
final class HapticManager: ObservableObject {
    static let shared = HapticManager()
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "PulseHapticEnabled"); apply(prompt: enabled) }
    }
    @Published var strength: Int {
        didSet { UserDefaults.standard.set(strength, forKey: "PulseHapticStrength"); apply(prompt: false) }
    }
    @Published var sound: Bool {
        didSet { UserDefaults.standard.set(sound, forKey: "PulseHapticSound"); apply(prompt: false) }
    }
    @Published var trusted: Bool = PulseHapticIsTrusted(false)

    private init() {
        let d = UserDefaults.standard
        self.enabled = d.bool(forKey: "PulseHapticEnabled")
        self.strength = d.object(forKey: "PulseHapticStrength") as? Int ?? 1
        self.sound = d.bool(forKey: "PulseHapticSound")
        apply(prompt: false)
    }

    func refreshTrust() {
        trusted = PulseHapticIsTrusted(false)
        if enabled && trusted { _ = PulseHapticSetEnabled(true, strength, sound) }
    }

    func apply(prompt: Bool) {
        trusted = PulseHapticIsTrusted(prompt)
        let active = PulseHapticSetEnabled(enabled, strength, sound)
        if enabled && !trusted { enabled = false }
        else if active && prompt { PulseHapticPulseTest(strength) }
    }

    func testPulse() {
        PulseHapticPulseTest(strength)
    }
}

// MARK: - SwiftUI Page: 开源扩展与署名

extension EditorView {
    @ViewBuilder var arcadePanel: some View {
        ArcadeSectionView(haptic: HapticManager.shared)
    }
}

private struct ArcadeSectionView: View {
    @ObservedObject var haptic: HapticManager
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "hand.tap").frame(width: 28).foregroundStyle(teal)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Touch Bar 触觉反馈 · HapticKey").fontWeight(.medium)
                    Text("原作者：Yoshimasa Niwa（niw/HapticKey · MIT License）").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("触觉反馈", isOn: $haptic.enabled).labelsHidden().toggleStyle(.switch)
            }
            Text("点击 Touch Bar 任意区域时，用触控板模拟物理轻震反馈（需「系统设置 → 隐私与安全性 → 辅助功能」授予 Touch Bar pulse最终版 权限）。")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Picker("震动强度", selection: $haptic.strength) {
                    Text("轻").tag(0)
                    Text("中").tag(1)
                    Text("强").tag(2)
                }.pickerStyle(.segmented).frame(width: 190)
                Toggle("点击音效", isOn: $haptic.sound).toggleStyle(.switch).controlSize(.small)
                Button("试震一下") { haptic.testPulse() }
                Spacer()
                Button(haptic.trusted ? "辅助功能已授权" : "打开辅助功能设置") {
                    haptic.refreshTrust()
                    if !haptic.trusted {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }
            }
        }.panel()

        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Touch Bar 开源互动模块").font(.headline)
                Spacer()
                Text("点击「启动」即在前台展示，关闭小窗自动切回状态栏").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(ArcadeMode.allCases) { mode in
                Divider()
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: mode.icon).frame(width: 28).foregroundStyle(teal)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(mode.title).fontWeight(.medium)
                            Text(mode.license).font(.caption).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(teal.opacity(0.14), in: Capsule()).foregroundStyle(teal)
                        }
                        Text("作者：\(mode.author) · \(mode.summary)").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Link("源码", destination: URL(string: mode.repo)!)
                    Button("启动") { ArcadeWindowController.shared.launch(mode) }.buttonStyle(.borderedProminent)
                }
            }
        }.panel()

        VStack(alignment: .leading, spacing: 8) {
            Text("开源致谢与来源声明").font(.headline)
            Text("Touch Bar pulse最终版 仅集成具备明确开源许可的项目，所有内置组件与交互模块均已保留原作者版权及完整许可文本：").font(.callout).foregroundStyle(.secondary)
            Link("MTMR · Anton Palgunov & Ivan Khokhlov · MIT License", destination: URL(string: "https://github.com/Toxblh/MTMR")!)
            Link("HapticKey · Yoshimasa Niwa · MIT License", destination: URL(string: "https://github.com/niw/HapticKey")!)
            Link("TouchBarDino · Yuhui Li · MIT License", destination: URL(string: "https://github.com/yuhuili/TouchBarDino")!)
            Link("Pac-Bar · Henry Franks · MIT License", destination: URL(string: "https://github.com/henryefranks/pac-bar")!)
            Link("TouchBarSpaceFight · Guilherme Rambo · BSD-2-Clause", destination: URL(string: "https://github.com/insidegui/TouchBarSpaceFight")!)
            if let noticeURL = Bundle.main.resourceURL?.appendingPathComponent("THIRD_PARTY_NOTICES.md") {
                Button("打开完整第三方开源声明 (THIRD_PARTY_NOTICES.md)") {
                    NSWorkspace.shared.open(noticeURL)
                }.padding(.top, 4)
            }
        }.panel()
    }
}
