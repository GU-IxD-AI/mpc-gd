
//
//  MainScene.swift
//  Engine
//
//  Created by Simon Colton on 09/10/2015.
//  Copyright © 2018 ThoseMetamakers. All rights reserved.
//
// Another dummy commit

import Foundation
import SpriteKit

class ConsentScrollBox: SKNode {
    private let contentNode: SKNode
    private let minContentY: CGFloat
    private let maxContentY: CGFloat
    private let scrollThumb: SKSpriteNode
    private let scrollMinY: CGFloat
    private let scrollMaxY: CGFloat
    private var lastTouchY: CGFloat? = nil
    private var touchStartY: CGFloat? = nil
    private var tapCandidateButton: HKButton? = nil
    private var hasDragged = false

    init(size: CGSize, contentSize: CGSize, contentNode: SKNode) {
        self.contentNode = contentNode
        minContentY = min(0, (size.height - contentSize.height)/2)
        maxContentY = max(0, (contentSize.height - size.height)/2)
        let thumbHeight = max(36, size.height * min(1, size.height / contentSize.height))
        scrollMinY = -size.height/2 + thumbHeight/2 + 8
        scrollMaxY = size.height/2 - thumbHeight/2 - 8
        scrollThumb = SKSpriteNode(color: UIColor.white.withAlphaComponent(0.65), size: CGSize(width: 4, height: thumbHeight))
        super.init()
        isUserInteractionEnabled = true

        let cropNode = SKCropNode()
        cropNode.maskNode = SKSpriteNode(texture: SKTexture(image: ImageUtils.getBlankImage(size, colour: UIColor.white)))
        addChild(cropNode)

        let border = SKShapeNode(rectOf: size, cornerRadius: 14)
        border.strokeColor = UIColor.white.withAlphaComponent(0.25)
        border.lineWidth = 1
        border.zPosition = 1
        addChild(border)

        let scrollTrack = SKSpriteNode(color: UIColor.white.withAlphaComponent(0.18), size: CGSize(width: 4, height: size.height - 16))
        scrollTrack.position = CGPoint(x: size.width/2 - 8, y: 0)
        scrollTrack.zPosition = 2
        addChild(scrollTrack)

        scrollThumb.position = CGPoint(x: scrollTrack.position.x, y: scrollMaxY)
        scrollThumb.zPosition = scrollTrack.zPosition + 1
        addChild(scrollThumb)

        contentNode.position.y = minContentY
        cropNode.addChild(contentNode)
        updateScrollThumb()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)
        lastTouchY = location.y
        touchStartY = location.y
        hasDragged = false
        tapCandidateButton = button(at: touch.location(in: contentNode))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let lastY = lastTouchY else { return }
        let y = touch.location(in: self).y
        if let startY = touchStartY, abs(y - startY) > 6 {
            hasDragged = true
            tapCandidateButton = nil
        }
        contentNode.position.y = min(max(contentNode.position.y + (y - lastY), minContentY), maxContentY)
        lastTouchY = y
        updateScrollThumb()
    }

    private func button(at location: CGPoint) -> HKButton? {
        for child in contentNode.children.reversed() {
            guard let button = child as? HKButton, button.enabled, button.alpha == 1.0 else { continue }
            let buttonLocation = contentNode.convert(location, to: button)
            if button.contains(buttonLocation) {
                return button
            }
        }
        return nil
    }

    private func dispatchTapIfNeeded(_ touches: Set<UITouch>) {
        guard HKDisableUserInteractions == false, !hasDragged, let touch = touches.first, let button = tapCandidateButton else { return }
        let endLocation = touch.location(in: contentNode)
        let buttonLocation = contentNode.convert(endLocation, to: button)
        guard button.contains(buttonLocation) else { return }
        button.tappedAt = touch.location(in: button)
        button.onTapStartCode?()
        button.tapCode?()
    }

    private func updateScrollThumb() {
        guard maxContentY > minContentY else {
            scrollThumb.position.y = scrollMaxY
            return
        }
        let progress = (contentNode.position.y - minContentY) / (maxContentY - minContentY)
        scrollThumb.position.y = scrollMaxY - (progress * (scrollMaxY - scrollMinY))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        dispatchTapIfNeeded(touches)
        lastTouchY = nil
        touchStartY = nil
        tapCandidateButton = nil
        hasDragged = false
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastTouchY = nil
        touchStartY = nil
        tapCandidateButton = nil
        hasDragged = false
    }
}

class FontCache {
    struct Entry {
        var size: CGFloat
        var name: String
        var font: UIFont!
        
        init(_ n: String, _ s: CGFloat, _ f: UIFont!) {
            size = s
            name = n
            font = f
        }
    }
    static var entries: [Entry] = []
    
    static func findOrAdd(_ name: String, _ size: CGFloat) -> UIFont! {
        for e in entries {
            if e.size == size && e.name == name {
                return e.font
            }
        }
        let font = UIFont(name: name, size: size)!
        //print(">>> FONTCACHE[\(entries.count)]: \(name)@\(size)")
        entries.append(Entry(name, size, font))
        return font
    }
}

func UIFontCache(_ dummy: Int=0, name: String, size: CGFloat) -> UIFont! {
    return FontCache.findOrAdd(name, size)
}

extension SKLabelNode {
    convenience init(_ font: UIFont!, _ color: UIColor? = nil) {
        self.init(fontNamed: font.fontName)
        self.fontSize = font.pointSize
        if color != nil {
            self.fontColor = color!
        }
    }

    convenience init(_ font: UIFont!, _ color: UIColor? = nil, text: String!) {
        self.init(fontNamed: font.fontName)
        self.fontSize = font.pointSize
        if color != nil {
            self.fontColor = color!
        }
        self.text = text
    }
}

class PDFCache {
    static var entries: [String : CGDataProvider?] = [:]
    
    static func request(_ name: String) -> CGDataProvider? {
        
        if let provider = entries[name] {
            return provider
        }
        
        let exactPath = Bundle.main.path(forResource: name, ofType: "pdf") ?? Bundle.main.path(forResource: name, ofType: "pdf", inDirectory: "Backgrounds")
        // Character names are title-cased in characters.csv, but several source
        // PDFs intentionally have lowercase filenames. Bundle resource lookup is
        // case-sensitive on device, so fall back to a case-insensitive basename
        // match without renaming the source assets.
        let bundledPDFs = (Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: "Backgrounds") ?? [])
        let caseInsensitivePath = bundledPDFs.first {
            $0.deletingPathExtension().lastPathComponent.compare(name, options: .caseInsensitive) == .orderedSame
        }?.path
        guard let path = exactPath ?? caseInsensitivePath else {
            Diagnostics.report("Missing bundled PDF resource: \(name).pdf")
            return nil
        }
        let url = URL(fileURLWithPath: path)
        guard let provider = CGDataProvider(url: url as CFURL) else { return nil }
        //        print(">> PDF File \(name) size = \(CFDataGetLength(provider.data!))")
        entries[name] = provider
        return provider
    }
}

func PDFImages(named name: String, sizes: [CGSize]) -> [UIImage]? {
    guard let provider = PDFCache.request(name) else { return nil }
    //guard let path = Bundle.main.path(forResource: name, ofType: "pdf") else { return nil }
    //let url = URL(fileURLWithPath: path)
    //guard let pdf = CGPDFDocument(url as CFURL) else { return nil }
    //let startTime = CFAbsoluteTimeGetCurrent()
    guard let pdf = CGPDFDocument(provider) else { return nil }
    guard let page = pdf.page(at: 1) else { return nil }
    let cropBox = page.getBoxRect(.cropBox)
    var images: [UIImage] = []
    
    for size in sizes {
        
        let dstRect = CGRect(origin: CGPoint.zero, size: size)
        let scale = size.height / cropBox.height
        
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0)
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.setFillColor(UIColor.clear.cgColor)
        ctx.fill(dstRect)
        ctx.translateBy(x: 0.0, y: size.height)
        ctx.scaleBy(x: 1.0, y: -1.0)
        UIGraphicsPushContext(ctx)
        var xfrm = page.getDrawingTransform(.cropBox, rect: dstRect, rotate: 0, preserveAspectRatio: true)
        if scale > 1 {
            xfrm = xfrm.translatedBy(x: cropBox.midX, y: cropBox.midY)
            xfrm = xfrm.scaledBy(x: scale, y: scale)
            xfrm = xfrm.translatedBy(x: -cropBox.midX, y: -cropBox.midY)
        }
        ctx.concatenate(xfrm)
        ctx.drawPDFPage(page)
        UIGraphicsPopContext()
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        images.append(image!)
    }
    
    //print("\(name).pdf @ \(sizes.count) sizes took \(1000.0 * (CFAbsoluteTimeGetCurrent() - startTime))ms")
    return images
}

func PDFImage(named name: String, size: CGSize) -> UIImage? {
    guard let images = PDFImages(named: name, sizes: [size]) else { return nil }
    return images[0]
}

class BackgroundTextureCache {
    struct Entry {
        let choice: Int
        let shade: Int
        let texture: SKTexture?
        let name: String?
        let isDark: Bool?
        
        init(_ choice: Int, _ shade: Int, _ texture: SKTexture?, _ name: String?, _ isDark: Bool? = nil) {
            self.choice = choice
            self.shade = shade
            self.texture = texture
            self.name = name
            self.isDark = isDark
        }
    }
    static let maxEntries = 12
    static let queue = DispatchQueue(label: "locker", attributes: .concurrent)
    static let semaphore = DispatchSemaphore(value: maxEntries)

    static var slots: [Int] = []
    static var entries: [Entry] = []
    static var locks: [DispatchSemaphore] = []
    
    static private var dimension: CGSize = CGSize.zero
    
    static func initialize(backgroundSize: CGSize) {
        slots.removeAll()
        entries.removeAll()
        locks.removeAll()
        for i in 0..<maxEntries {
            slots.append(i)
            entries.append(Entry(-1, -1, nil, nil))
            locks.append(DispatchSemaphore(value: 1))
        }
        dimension = backgroundSize
    }
    
    static private func dump(_ msg: String) {
        print(">>>>>>>>>>>>>> BackgroundImageCache: \(msg)")
        print(slots)
        for (i, e) in entries.enumerated() {
            print("\(i): \(e.name!)")
        }
    }

    static private func touch(_ slot: Int) {
        var i: Int = 0
        while i < maxEntries {
            if slots[i] == slot {
                break
            }
            i += 1
        }
        while i < maxEntries - 1 {
            slots[i] = slots[i+1]
            i += 1
        }
        slots[i] = slot
    }

    static func isBackgroundDark(choice: Int, shade: Int) -> Bool? {
        guard MainScene.backgroundIDs.indices.contains(choice), (0..<9).contains(shade) else { return nil }
        var dark: Bool? = nil
        queue.sync {
            dark = entries.first(where: { $0.choice == choice && $0.shade == shade })?.isDark
        }
        return dark
    }

    static func isImageDark(_ image: UIImage) -> Bool? {
        guard let cgImage = image.cgImage else { return nil }
        let sampleSize = 12
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard let context = CGContext(data: &pixels,
                                      width: sampleSize,
                                      height: sampleSize,
                                      bitsPerComponent: 8,
                                      bytesPerRow: sampleSize * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))
        var totalLuminance: CGFloat = 0
        var samples: CGFloat = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = CGFloat(pixels[index + 3]) / 255
            guard alpha > 0.05 else { continue }
            let red = CGFloat(pixels[index]) / 255
            let green = CGFloat(pixels[index + 1]) / 255
            let blue = CGFloat(pixels[index + 2]) / 255
            totalLuminance += ((0.2126 * red) + (0.7152 * green) + (0.0722 * blue)) * alpha
            samples += alpha
        }
        guard samples > 0 else { return nil }
        return (totalLuminance / samples) < 0.58
    }

    static func request(_ choice: Int, _ shade: Int, completion block: @escaping (SKTexture?) -> Swift.Void) {

        guard MainScene.backgroundIDs.indices.contains(choice), (0..<9).contains(shade) else {
            block(nil)
            return
        }

        var slot = 0
        while slot < maxEntries {
            if entries[slot].choice == choice && entries[slot].shade == shade {
                touch(slot)
                locks[slot].wait()
                queue.sync {
                    autoreleasepool {
                        block(entries[slot].texture)
                    }
                }
                locks[slot].signal()
                return
            }
            slot += 1
        }
        
        // Not found... Kick out LRU entry
        semaphore.wait()
        slot = slots[0]
        touch(slot)
        let lock = locks[slot]
        lock.wait()
        queue.sync(flags: .barrier) {
            entries[slot] = Entry(choice, shade, nil, nil)
        }

        DispatchQueue.global(qos: .userInteractive).async(flags: .barrier) {
            autoreleasepool {
                let name = "\(MainScene.backgroundIDs[choice])\(shade)" //TODO: setting scene background needs fixing as this place is hard to find
                guard let image = PDFImage(named: name, size: dimension) else {
                    block(nil)
                    lock.signal()
                    semaphore.signal()
                    return
                }
                let texture = SKTexture(image: image)
                let isDark = isImageDark(image)
                queue.sync(flags: .barrier) {
                    entries[slot] = Entry(choice, shade, texture, name, isDark)
                }
                block(texture)
                queue.async(flags: .barrier) {
                    lock.signal()
                    semaphore.signal()
                }
            }
        }
    }
}

class MainScene: BaseScene, UITextFieldDelegate{
    
    required init?(coder: NSCoder){
        super.init(coder: coder)
            
    }
    override init(size: CGSize){
        super.init(size: size)
    }
    override init(){
        super.init()
    }
    
    static let isTestFlight = true
    static let isDebugOverlayEnabled = true
    var pauseNode: SKLabelNode! = nil
    var debugLogNode: SKMultilineLabel! = nil
    var debugLogLines: [String] = []
    
    var backgroundSize: CGSize! = nil
    //NOTE: suegy integrate remote connection to db
    var db_client : DBConnection! = nil
    var pendingStudyGameRatingPayload: Dictionary<String, Any>? = nil
    var lastGenomeSnapshotByGame: [String: [String: Int]] = [:]
    var pendingDesignModificationStartTimeByGame: [String: TimeInterval] = [:]
    var pendingDesignModificationChangesByGame: [String: [String: (oldValue: Int, newValue: Int)]] = [:]
    var checkStudyMode : Bool = true
    var studyChoiceNode: SKNode? = nil
    let backgroundTintedTextNodeName = "BackgroundTintedText"
    
    static let backgroundIDs = ["CivicBioDome", "HanamiLantern", "MaghrebZellige", "NavajoSandPainting", "NordicAurora", "OceanicTapa", "SaffronMonsoon", "YorubaIndigoGold", "AndeanWeave"]
    //static let backgroundIDs = ["City", "City", "City", "City", "City", "City", "City", "City", "City"]
    
    var numTimesTwoFingersShown = 0
    
    var currentParticleEmitterBackgroundNum = -1
    
    var currentParticleEmitterBackgroundShade = -1
    
    var cycleBackgroundShade: Int = 0
    
    var cycleBackgroundShadePos: Int = 0
    
    var topLetterBoxNode = SKSpriteNode()
    
    var bottomLetterBoxNode = SKSpriteNode()
    
    var leftLetterBoxNode = SKSpriteNode()
    
    var rightLetterBoxNode = SKSpriteNode()
    
    let iPhoneLabel = SKLabelNode(UIFontCache(name: "HelveticaNeue-Thin", size: 17), Colours.getColour(.black), text: "iPhone")
    
    let iPadLabel = SKLabelNode(UIFontCache(name: "HelveticaNeue-Thin", size: 17), Colours.getColour(.black), text: "iPad")
    
    var iPhoneButton: HKButton! = nil
    
    var iPadButton: HKButton! = nil
    
    var testGameLabel: SKMultilineLabel! = nil

    var shareTexts: [[SKNode]] = []
    
    var deviceTickNode: SKSpriteNode! = nil
    
    var backgroundNode = SKSpriteNode()
    
    var backgroundMaskNode = SKSpriteNode()
    
    var oldBackgroundChoice: Int = -1
    
    var oldBackgroundShade: Int = -1
    
    var oldDayNightChoice: Int = -1
    
    var gameNameSize: CGSize! = nil
    
    var centralBoxSize: CGSize! = nil
    
    var transGraphic: UIImage! = nil
    
    let blackColour = Colours.getColour(.black)
    
    let whiteColour = Colours.getColour(.white)
    
    var openGames: [String:GeneratorScreen] = [:]
    
    var currentGamePack: GamePackScreen! = nil
    
    var gamePacks: [GamePackScreen] = []

    var allPackIDs : [String] = []
    
    var canPressPlay = false
    
    var scoreNode: SKNode! = nil
    var isShowingEndGameFlow = false
    
    var isAnimatingOpening = false
    
    var isAnimatingTutorial = false
    
    var isShaking = false
    
    //var okButton: HKButton! = nil
    
    var openingScreenNum = 0
    
    //var startInfoNode: SKSpriteNode! = nil
    
    var hideTutorialNode: SKLabelNode! = nil
    
    var tutorialNode: SKNode! = nil
    
    var showingTutorial: Int! = nil
    
    let infoPipsAddOn = CGFloat(12)
    
    var darkBlueColour = UIColor(red: CGFloat(68)/CGFloat(256), green: CGFloat(94)/CGFloat(256), blue: CGFloat(156)/CGFloat(256), alpha: 1)
    
    var unselectedPipColor = Colours.getColour(.steelBlue).withAlphaComponent(0.3)
    
    var LISGenomeString: String = ""
    
    var loadedMPCGDGenomes: [String: MPCGDGenome] = [:]
    
    var isLockedHash: [String : Bool] = [:]
    
    var savedGamesStartSlot = 0

    var gameNameTextBox: HKTextBox! = nil
    
    var dolceVitaFont = UIFontCache(name: "Dolce Vita", size: 45)!

    var dolceVitaLightFont = UIFontCache(name: "Dolce Vita Light", size: 45)!

    var dolceVitaHeavyFont = UIFontCache(name: "Dolce Vita Heavy", size: 45)!
    
    var textField: UITextField! = nil
    var textFieldStartText: String = ""
    var textFieldCompletionHandler: ((String) -> ())! = nil

    var keepGoingButton: HKButton! = nil
    
    var startOverButton: HKButton! = nil
    
    var quitThisButton: HKButton! = nil
    
    var aboutButton: HKButton! = nil
    
    var creditsButton: HKButton! = nil

    var labelFont = UIFontCache(name: "HelveticaNeue-Thin", size: 20)!
    
    var wIconNode: SKSpriteNode! = nil
    
    var infoCyclers: [String:HKComponentCycler] = [:]
    
    var logoImageCycler: HKComponentCycler! = nil
    
    var infoGraphicsImageCycler: HKComponentCycler! = nil
    
    var helpNode: SKMultilineLabel! = nil
    
    var isRestarting = false
    
    var endBackCardChooser: HKCardChooser! = nil
    
    var playAgainCardChooser: HKCardChooser! = nil
    
    var playButton: HKButton! = nil
    
    var infoButton: HKButton! = nil
    
    var settingsButton: HKButton! = nil
    
    var currentGameName = "LIS"
    
    var musicVolumeSlider: HKSlider! = nil
    
    var musicTrackCardChooser: HKCardChooser! = nil
    
    var sfxSlider: HKSlider! = nil
    
    #if os(iOS)
        var viewController: GameViewController! = nil
    #endif
    
    var infoNode: SKNode! = nil
    
    var creditNode: SKNode! = nil
    
    var aboutNode: SKNode! = nil
    
    var settingsNode: SKNode! = nil
    
    var fascinatorNode: SKNode! = nil
    
    var fascinator: Fascinator! = nil
    
    var lastUpdateTime : TimeInterval! = nil
    
    var flyIn: SKAction! = nil
    
    let fadeOut = SKAction.fadeOut(withDuration: 0.5)

    let fadeIn = SKAction.fadeIn(withDuration: 0.5)
    
    let fadePartiallyIn = SKAction.fadeAlpha(to: 0.7, duration: 0.5)
    
    let quickFadeOut = SKAction.fadeOut(withDuration: 0.3)
    
    let quickFadeIn = SKAction.fadeIn(withDuration: 0.3)
    
    let logoYPos = CGFloat(0.88)
    
    let MPCGDLogoYPos = CGFloat(0.9)
    
    var subTitleLabelYPos = CGFloat(0.76)
    
    var mainTextYPos = CGFloat(0.48)
    
    var buttonYPos = CGFloat(0.075)
    
    var topButtonsY = CGFloat(55)
    
    var infoGraphicsY = CGFloat(0.465)
    
    let buttonAction = SKAction.sequence([SKAction.scale(to: 1.1, duration: 0.075), SKAction.scale(to: 1.0,duration: 0.075), SKAction.wait(forDuration: 0.05)])
    
    let buttonAction2 = SKAction.sequence([SKAction.scale(to: 1.1, duration: 0.075), SKAction.scale(to: 1.0,duration: 0.075), SKAction.wait(forDuration: 0.2)])
    
    var tapsPerSession : Int = 0
    
    var downloadButton = HKButton(image: UIImage(named: "DownloadButton")!, dilateTapBy: CGSize(width: 2.5, height: 1.5))
    
    var generateButton = HKButton(image: UIImage(named: "Random")!, dilateTapBy: CGSize(width: 2.5, height: 1.5))
    
    fileprivate let scaleAction = SKAction.sequence([HKEasing.scaleTo(1.15, duration: 0.1, easingFunction: BackEaseOut), HKEasing.scaleTo(1.0, duration: 0.1, easingFunction: BackEaseOut), SKAction.wait(forDuration: 0.1)])
    
    static var instance: MainScene! = nil

    override func didMove(to view: SKView) {
        MainScene.instance = self
        self.viewController.setUser()
        
        super.didMove(to: view)
        HKDisableUserInteractions = false
        _ = shareDialog([])
        
        let baseImage = HKImage(image: UIImage(named: "BlankGraphic")!)
        centralBoxSize = baseImage.size
        gameNameSize = CGSize(width: baseImage.size.width, height: 57)

        // TURN THESE OFF BEFORE RELEASE!!!
        //view.showsPhysics = true
        //view.showsFPS = true
        //view.showsNodeCount = true
        
        dragType = DragType.xAndYStraight
        scaleMode = SKSceneScaleMode.aspectFit
        
        let device = UIDevice.current.model
        if device.contains("iPad"){
            DeviceType.isIPad = true
            DeviceType.isIPhone = false
            DeviceType.simulationIs = .iPad
            size = CGSize(width: 384, height: 512)
        } else {
            DeviceType.isIPad = false
            DeviceType.isIPhone = true
            DeviceType.simulationIs = .iPhone
            size = CGSize(width: 320, height: 568)
        }
        
        if DeviceType.isIPad{
            infoGraphicsY += 0.02
            backgroundSize = size
        }
        else{
            backgroundSize = CGSize(width: size.height * 0.75, height: size.height)
        }

        // Pre-cache all background PDFs
        for choice in 0..<9 {
            for shade in 0..<9 {
                let name = "\(MainScene.backgroundIDs[choice])\(shade)"
                _ = PDFCache.request(name)
            }
        }
        BackgroundTextureCache.initialize(backgroundSize: backgroundSize)
        
        let wG = MPCGDGenome()
        wG.backgroundChoice = 6
        loadBackgroundForSplashScreenFade(wG)
        physicsWorld.gravity = CGVector.zero
        setupBackgroundAndMaskNode()

        transGraphic = UIImage(named: "TransparentGraphic")!
        
        addStartupScreen()
        createSettingsScreen()
        createInfoScreen()
        
        CharacterIconHandler.initialise()

        FascinatorLoader.loadBaseCampFascinator("LISiPhone", baseCampType: .Base, scene: (self.scene as! MainScene))
        fascinatorNode.zPosition = 10
        
        allPackIDs = getUser().studyMode == 1 ? ["StudyPack"] : GameHandler.getPackNames()
        addPresetsToDatabase(_allPackIDs: allPackIDs)
        
        for _ in 0..<allPackIDs.count{
            shareTexts.append([])
        }
        addGamePacksLogo()
        


        // TODO: mjn 5/2025
        // Need a way of enabling/disabling the auto-playtester in the UI.
        // For now, uncomment the line below to enable.
        //fascinator.playtester = RandomDragsPlaytester(fascinator: fascinator)
        fascinator.pauseImmediately()
        fascinator.gameOverCode = gameOver
        MPCGDSounds.precache(packName: "arcade")
        MPCGDAudio.initialize()
        //MPCGDAudio.playStream(index: 0, path: MPCGDMusic.tracks[0])
        MPCGDAudioPlayer.loadAndPlayAudio(trackName: "Music_1_1.m4a", channelNum: 1, volume: 0.75, rate: 1)

        MPCGDGenomeGenerator.getSextuplets()
        fascinator.calculateImageLayers()
        GeneratorScreen.populateBackgroundIcons()

        LISGenomeString = fascinator.chromosome.getStringRepresentation()
        addTextFieldAndKeyboard()

        flyIn = SKAction.move(by: CGVector(dx: -scene!.size.width, dy: 0), duration: 0.1)
        
        addLetterBoxNodes()
        startOpeningAnimation()
        
        //BaseScene.enableGyro()
        playButton.alpha = 0.2
        playButton.isHidden = true
        fascinator.fascinatorSKNode.isHidden = true
        fascinator.artImageNode.alpha = 0
        
        pauseNode = SKLabelNode(text: "Paused")
        pauseNode.fontName = "Helvetica Neue Thin"
        pauseNode.position = CGPoint(x: scene!.size.width/2, y: DeviceType.isIPad ? 410 : 447)
        pauseNode.fontColor = Colours.getColour(.antiqueWhite)
        pauseNode.fontSize = 20
        pauseNode.zPosition = 1000
        pauseNode.alpha = 0
        addChild(pauseNode)
        setupDebugLogNode()
    }
    
    var menuNode : SKNode?
    
    enum GameState {
        case start
        case menu
        case playing

        case about
        case settings
        case paused
        case tutorial
        case opening
        case credits
    }
    
    var state : GameState = .opening
    
    func addPresetsToDatabase(_allPackIDs: [String]){
        if !UserHandler.presetsLoaded{
            UserHandler.setPresetsLoaded(existing: getUser())
            for gamePackID in _allPackIDs{
                addPresets(gamePackID)
            }
        } else {
            for gamePackID in _allPackIDs where GameHandler.retrieveGamePack(gamePackID).isEmpty {
                addPresets(gamePackID)
            }
        }
    }
    
    func getUser() -> User {
        return viewController.getUser()
    }

    func isStudyModeActive() -> Bool {
        return getUser().studyMode == 1 || db_client?.isStudyMode == true
    }

    func setupDebugLogNode() {
        guard MainScene.isDebugOverlayEnabled, MainScene.isTestFlight || DeviceType.isIPad else { return }
        if debugLogNode != nil { return }
        debugLogNode = SKMultilineLabel(text: "", size: CGSize(width: size.width * 0.84, height: size.height * 0.22), pos: CGPoint(x: size.width * 0.08, y: size.height * 0.88), fontName: "Helvetica Neue Thin", fontSize: 10, fontColor: Colours.getColour(.orange), alignment: .left, shouldShowBorder: false, spacing: 1.15)
        debugLogNode.zPosition = 5000
        debugLogNode.alpha = 0
        debugLogNode.isUserInteractionEnabled = false
        addChild(debugLogNode)
        Diagnostics.onError = { [weak self] message in
            self?.debugError(message)
        }
        Diagnostics.onClear = { [weak self] in
            self?.clearDebugErrors()
        }
        if let lastFatal = Diagnostics.consumeLastFatal() {
            debugError("Previous crash: \(lastFatal)")
        }
    }

    func debugLog(_ message: String) {
        let line = "\(Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000))): \(message)"
        print("MPCGD DEBUG: \(line)")
    }

    func debugError(_ message: String) {
        let line = "\(Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000))): ERROR: \(message)"
        print("MPCGD DEBUG: \(line)")
        guard MainScene.isDebugOverlayEnabled, MainScene.isTestFlight || DeviceType.isIPad else { return }
        if debugLogNode == nil {
            setupDebugLogNode()
        }
        debugLogLines.append(line)
        if debugLogLines.count > 7 {
            debugLogLines.removeFirst(debugLogLines.count - 7)
        }
        debugLogNode?.text = debugLogLines.joined(separator: "\n")
        debugLogNode?.alpha = 0.88
    }

    func clearDebugErrors() {
        debugLogLines.removeAll()
        debugLogNode?.text = ""
        debugLogNode?.run(SKAction.fadeOut(withDuration: 0.25))
    }

    func disableDebugOverlay() {
        debugLogLines.removeAll()
        debugLogNode?.removeAllActions()
        debugLogNode?.removeFromParent()
        debugLogNode = nil
        Diagnostics.onError = nil
        Diagnostics.onClear = nil
    }

    func removeEndGameNodes() {
        scoreNode?.removeAllActions()
        scoreNode?.removeFromParent()
        scoreNode = nil
        for child in children where child.name == "EndGameOKButton" || child.name == "EndGameScoreNode" {
            child.removeAllActions()
            child.removeFromParent()
        }
    }

    func addPresets(_ gamePackID: String){
        guard let path = Bundle.main.path(forResource: gamePackID, ofType: "txt"),
              let text = try? String(contentsOfFile: path, encoding: String.Encoding.utf8) else {
            print("Missing preset pack: \(gamePackID)")
            return
        }
        let lines = text.components(separatedBy: "\n")
        let MPCGDGenome = MPCGDGenome()
        for line in lines{
            if line != ""{
                let components = line.components(separatedBy: ",")
                guard components.count >= 2 else {
                    print("Bad preset line in \(gamePackID): \(line)")
                    continue
                }
                if MPCGDGenome.decodeFromBase64(components[0]) {
                    let gameName = components[1]
                    let timeString = String(Date().timeIntervalSince1970)
                    let gameID = gameName + "@" + timeString
                    _ = GameHandler.saveGame(MPCGDGenome, gameID: gameID, packID: gamePackID, isLocked: false, userID: getUser().userID)
                }
                else{
                    print("BAD: \(line)")
                }
            }
        }
    }
    
    func getGamePackScreen(_ packID: String, onGameTapCode: @escaping (String, GamePackScreen) -> ()) -> GamePackScreen{
        var savedGameIDs = GameHandler.retrieveGamePack(packID)
        var gameComponents: [HKButton] = []
        let sortFunction: (_: String, _: String) ->  Bool = {a,b in
            let d1 = a.components(separatedBy: "@")[1]
            let d2 = b.components(separatedBy: "@")[1]
            return Double(d1)! < Double(d2)!
        }
        savedGameIDs.sort(by: sortFunction)
        print("Loading pack: \(packID)")
        for gameID in savedGameIDs{
            let (MPCGDGenome, isLocked) = GameHandler.retrieveGame(gameID, packID: packID)
            let encoding = MPCGDGenome?.encodeAsBase64()
            print("\(encoding!),\(gameID.components(separatedBy: "@")[0])")
            loadedMPCGDGenomes[gameID] = MPCGDGenome
            isLockedHash[gameID] = isLocked
            gameComponents.append(getGamePackComponent(gameID, packID: packID))
        }
        print("---")
        let gamesPackScreen = GamePackScreen(size: centralBoxSize, gameButtons: gameComponents, gameIDs: savedGameIDs, packID: packID)
        gamesPackScreen.onGameTapCode = onGameTapCode
        gamesPackScreen.newGameAddedCode = handleNewGameAdded
        gamesPackScreen.inspirationCode = handleInspiringGameAdded
        return gamesPackScreen
    }
    
    let sema = DispatchSemaphore(value: 8)
    
    func getGamePackComponent(_ gameID: String, packID: String, overrideMPCGDGenome: MPCGDGenome! = nil, completion block: ((_ button: HKButton) -> ())? = nil) -> HKButton {
        let gameName = gameID.components(separatedBy: "@")[0]
        var MPCGDGenome = overrideMPCGDGenome
        if overrideMPCGDGenome == nil{
            MPCGDGenome = GameHandler.retrieveGame(gameID, packID: packID).0
        }
        let logoColour = getTextColourForMPCGDGenome(MPCGDGenome!)
        
        let logoComp = getLogoComponent(gameID: gameID, gameName: gameName, colour: logoColour, fontSize: 28)
        logoComp.position.y = 0
        
        let comp = HKButton(image: ImageUtils.getBlankImage(gameNameSize, colour: UIColor.clear))
        
        let choice = MPCGDGenome!.backgroundChoice
        let shade = MPCGDGenome!.dayNightCycle > 0 ? 0 : MPCGDGenome!.backgroundShade

        BackgroundTextureCache.request(choice, shade, completion: { (bgTexture: SKTexture?) in
            guard bgTexture != nil else { return }
            let backgroundImage = UIImage(cgImage: bgTexture!.cgImage())
            
            let h = floor(backgroundImage.size.width * (self.gameNameSize.height / self.gameNameSize.width))
            let randYPos = floor(RandomUtils.randomFloat(1, upperInc: h))
            let rect = CGRect(x: 0, y: randYPos, width: backgroundImage.size.width, height: h)
            let gameImage = ImageUtils.getSubImage(backgroundImage, rect: rect)
        
            DispatchQueue.main.async {
                let backingNode = SKSpriteNode(texture: SKTexture(image: gameImage))
                backingNode.size = CGSize(width: self.gameNameSize.width, height: self.gameNameSize.height)
                comp.addChild(backingNode)
                let textColour = self.getTextColourForImage(gameImage, fallbackGenome: MPCGDGenome!)
                self.setLabelColour(logoComp, textColour: textColour)
                if let bestLabel = comp.bestLabel {
                    bestLabel.fontColor = textColour
                }
                comp.addChild(logoComp)
                logoComp.zPosition = comp.zPosition + 1
                block?(comp)
            }
        })
        return comp
    }
    
    let infoButtonMinAlpha = CGFloat(0.2)
    
    func fadeInfoButtonOut() {
        guard infoButton.alpha > infoButtonMinAlpha else { return }
        infoButton.removeAllActions()
        infoButton.isHidden = false
        infoButton.isUserInteractionEnabled = false
        infoButton.run(SKAction.fadeAlpha(to: infoButtonMinAlpha, duration: 0.4), completion: { self.infoButton.alpha = self.infoButtonMinAlpha })
    }
    
    func fadeInfoButtonIn() {
        guard infoButton.alpha <= infoButtonMinAlpha + 0.001 else { return }
        infoButton.removeAllActions()
        infoButton.isHidden = false
        infoButton.isUserInteractionEnabled = false
        infoButton.run(SKAction.fadeIn(withDuration: 0.4), completion: { self.infoButton.isUserInteractionEnabled = true })
    }
    func createStartNode(image: UIImage) -> SKSpriteNode {
        let startInfoNode = SKSpriteNode(texture: SKTexture(image: image))
        startInfoNode.size = startInfoNode.size * ((scene!.size.width * 0.75)/startInfoNode.size.width);
        startInfoNode.position = CGPoint(x: scene!.size.width * 1.5, y: scene!.size.height * infoGraphicsY)
        startInfoNode.zPosition = 10
        return startInfoNode
    }

    func createWelcomeNode(textColour: UIColor? = nil) -> SKNode {
        let welcomeNode = SKNode()
        welcomeNode.name = backgroundTintedTextNodeName
        welcomeNode.position = CGPoint(x: scene!.size.width * 1.5, y: scene!.size.height * infoGraphicsY)
        welcomeNode.zPosition = 10

        let welcomeText = """
        Welcome to ~Game ~Design

        Here are four pre-designed games you can ~play and use as ~inspiration.

        Within a game, use a ~two-finger ~swipe 
        to ~pause and get to the ~menu.
        
        """

        let textWidth = scene!.size.width * 0.75
        let fontSize: CGFloat = DeviceType.isIPad ? 18 : 18
        let leading: Int = DeviceType.isIPad ? 15 : 18
        let textNode = SKMultilineLabel(
            text: welcomeText,
            size: CGSize(width: textWidth, height: scene!.size.height * 0.50),
            pos: CGPoint(x: 0, y: DeviceType.isIPad ? 12 : 24),
            fontName: "Dolce Vita",
            altFontName: "Dolce Vita Heavy Bold",
            fontSize: fontSize,
            fontColor: textColour ?? getTextColourForCurrentBackground(),
            leading: leading,
            alignment: .center,
            shouldShowBorder: false,
            spacing: 1.08
        )
        welcomeNode.addChild(textNode)

        if let handImage = UIImage(named: "swipe") ?? UIImage(named: "TapHand") {
            let handNode = SKSpriteNode(texture: SKTexture(image: handImage))
            let handSize = scene!.size.width * (DeviceType.isIPad ? 0.20 : 0.25)
            handNode.size = CGSize(width: handSize, height: handSize)
            handNode.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            handNode.position = CGPoint(x: textWidth * 0.30, y: -scene!.size.height * 0.19)
            handNode.zPosition = welcomeNode.zPosition + 1
            handNode.alpha = 0.85
            welcomeNode.addChild(handNode)
        }

        return welcomeNode
    }

    func createStudyStartingPointNode(textColour: UIColor? = nil) -> SKNode {
        let startNode = SKNode()
        startNode.name = backgroundTintedTextNodeName
        startNode.position = CGPoint(x: scene!.size.width * 1.5, y: scene!.size.height * infoGraphicsY)
        startNode.zPosition = 10

        let startText = """
        Here comes a ~starting ~point.

        Adjust the games to your liking and design games which you enjoy.
        
        For resetting the games, 
        delete all games 
        and you get the pre-designed games back.
        """

        let textWidth = scene!.size.width * 0.68
        let fontSize: CGFloat = DeviceType.isIPad ? 18 : 18
        let leading: Int = DeviceType.isIPad ? 15 : 18
        let textNode = SKMultilineLabel(
            text: startText,
            size: CGSize(width: textWidth, height: scene!.size.height * 0.50),
            pos: CGPoint(x: 0, y: DeviceType.isIPad ? 12 : 24),
            fontName: "Dolce Vita",
            altFontName: "Dolce Vita Heavy Bold",
            fontSize: fontSize,
            fontColor: textColour ?? getTextColourForCurrentBackground(),
            leading: leading,
            alignment: .center,
            shouldShowBorder: false,
            spacing: 1.08
        )
        startNode.addChild(textNode)

        return startNode
    }

    func createStudyConsentNode(textColour: UIColor? = nil) -> SKNode {
        let consentNode = SKNode()
        consentNode.name = backgroundTintedTextNodeName
        consentNode.position = CGPoint(x: scene!.size.width * 1.5, y: scene!.size.height * infoGraphicsY)
        consentNode.zPosition = 10

        let studyText = """
        We invite you to ~join a study about game design.

        If you join, we will show a detailed consent form before recording starts.

        You can also skip the study and use the app normally.

        To join the study you must be ~18+.
        
        ~Participate in the Study?
        """

        let textWidth = scene!.size.width * 0.75
        let fontSize: CGFloat = DeviceType.isIPad ? 18 : 18
        let leading: Int = DeviceType.isIPad ? 15 : 18
        let textNode = SKMultilineLabel(
            text: studyText,
            size: CGSize(width: textWidth, height: scene!.size.height * 0.62),
            pos: CGPoint(x: 0, y: DeviceType.isIPad ? 00 : 10),
            fontName: "Dolce Vita",
            altFontName: "Dolce Vita Heavy Bold",
            fontSize: fontSize,
            fontColor: textColour ?? getTextColourForCurrentBackground(),
            leading: leading,
            alignment: .center,
            shouldShowBorder: false,
            spacing: 1.2
        )
        consentNode.addChild(textNode)
        return consentNode
    }

    func createDetailedStudyConsentScrollBox(textColour: UIColor, buttonSize: CGSize, onYes: @escaping () -> (), onNo: @escaping () -> ()) -> ConsentScrollBox {
        let mainConsentText = """
        ~Consent ~Form
        
        ~Purpose of the study
        This study investigates how people play, modify and rate casual game designs. It explores the creative process of game design.
        
        ~Duration of the study
        This study will initially run for 6 months.

        ~Data collection and handling
        The app records interactions within the app, initial demographic answers, game ratings, game outcomes and game-design changes. Data is stored anonymized on a secure server and is not shared with third parties. The anonymized data will be used for research purposes only, and the outputs of the research will be made available on the project page. 

        ~Risks, ~benefits and personal data
        There is no foreseeable risk involved in participating. The benefit of the research and the app is to understand the creative processes of designing games as well as exploring computational thinking. No personal data is collected.

        ~Withdrawal
        You can withdraw from continued participation by deleting the app. This stops further participation and data collection.
        """

        let contactText = """
        ~Contact
        The study is conducted by Swen Gaudl, University of Gothenburg.
        """

        let projectWebsiteText = """
        ~Project website
        """

        let consentQuestionText = """
        Do you consent to participate?
        """

        let viewportSize = CGSize(width: scene!.size.width * 0.84, height: scene!.size.height * 0.62)
        let contentSize = CGSize(width: viewportSize.width, height: scene!.size.height * (DeviceType.isIPad ? 2.16 : 1.66))
        let contentNode = SKNode()
        contentNode.name = backgroundTintedTextNodeName

        let textWidth = viewportSize.width * 0.88
        let fontSize: CGFloat = DeviceType.isIPad ? 18 : 14
        let leading: Int = DeviceType.isIPad ? 17 : 14

        var cursorY = contentSize.height/2 - 12
        let mainTextNode = createConsentTextBlock(text: mainConsentText, textWidth: textWidth, contentHeight: contentSize.height, fontSize: fontSize, textColour: textColour, leading: leading)
        contentNode.addChild(mainTextNode)
        positionConsentNode(mainTextNode, topY: cursorY)
        cursorY = mainTextNode.calculateAccumulatedFrame().minY - 18


        let questionNode = SKMultilineLabel(
            text: consentQuestionText,
            size: CGSize(width: textWidth, height: contentSize.height * 0.16),
            pos: CGPoint.zero,
            fontName: "Dolce Vita",
            altFontName: "Dolce Vita Heavy Bold",
            fontSize: fontSize,
            fontColor: textColour,
            leading: leading,
            alignment: .center,
            shouldShowBorder: false,
            spacing: 1.08
        )
        contentNode.addChild(questionNode)
        positionConsentNode(questionNode, topY: cursorY)
        cursorY = questionNode.calculateAccumulatedFrame().minY - 34

        let yesButton = HKButton(image: UIImage(named: "JoinButton")!)
        yesButton.hkImage.size = buttonSize
        yesButton.position = CGPoint(x: -viewportSize.width * 0.22, y: 0)
        yesButton.zPosition = 10
        yesButton.onTapStartCode = onYes
        contentNode.addChild(yesButton)

        let noButton = HKButton(image: UIImage(named: "SkipButton")!)
        noButton.hkImage.size = buttonSize
        noButton.position = CGPoint(x: viewportSize.width * 0.22, y: 0)
        noButton.zPosition = 10
        noButton.onTapStartCode = onNo
        contentNode.addChild(noButton)

        let buttonFrame = yesButton.calculateAccumulatedFrame().union(noButton.calculateAccumulatedFrame())
        let buttonY = cursorY - buttonFrame.height/2
        yesButton.position.y = buttonY
        noButton.position.y = buttonY
        cursorY = noButton.calculateAccumulatedFrame().minY - 34
        
        let contactTextNode = createConsentTextBlock(text: contactText, textWidth: textWidth, contentHeight: contentSize.height, fontSize: fontSize, textColour: textColour, leading: leading)
        contentNode.addChild(contactTextNode)
        positionConsentNode(contactTextNode, topY: cursorY)
        cursorY = contactTextNode.calculateAccumulatedFrame().minY - 4

        let emailButton = createEmailLinkButton(textColour: textColour)
        emailButton.zPosition = 10
        contentNode.addChild(emailButton)
        positionConsentNode(emailButton, topY: cursorY)
        cursorY = emailButton.calculateAccumulatedFrame().minY - 18

        let projectWebsiteTextNode = createConsentTextBlock(text: projectWebsiteText, textWidth: textWidth, contentHeight: contentSize.height, fontSize: fontSize, textColour: textColour, leading: leading)
        contentNode.addChild(projectWebsiteTextNode)
        positionConsentNode(projectWebsiteTextNode, topY: cursorY)
        cursorY = projectWebsiteTextNode.calculateAccumulatedFrame().minY - 2

        let websiteButton = createWebsiteLinkButton(textColour: textColour)
        websiteButton.zPosition = 10
        contentNode.addChild(websiteButton)
        positionConsentNode(websiteButton, topY: cursorY)
        cursorY = websiteButton.calculateAccumulatedFrame().minY - 22

        let scrollBox = ConsentScrollBox(size: viewportSize, contentSize: contentSize, contentNode: contentNode)
        scrollBox.name = backgroundTintedTextNodeName
        scrollBox.position = CGPoint(x: scene!.size.width * 1.5, y: scene!.size.height * infoGraphicsY)
        scrollBox.zPosition = 10
        return scrollBox
    }

    func positionConsentNode(_ node: SKNode, topY: CGFloat) {
        node.position = CGPoint.zero
        let frame = node.calculateAccumulatedFrame()
        node.position = CGPoint(x: node.position.x - frame.midX, y: node.position.y + topY - frame.maxY)
    }

    func createConsentTextBlock(text: String, textWidth: CGFloat, contentHeight: CGFloat, fontSize: CGFloat, textColour: UIColor, leading: Int) -> SKMultilineLabel {
        return SKMultilineLabel(
            text: text,
            size: CGSize(width: textWidth, height: contentHeight * 0.68),
            pos: CGPoint.zero,
            fontName: "Dolce Vita",
            altFontName: "Dolce Vita Heavy Bold",
            fontSize: fontSize,
            fontColor: textColour,
            leading: leading,
            alignment: .center,
            shouldShowBorder: false,
            spacing: 1.08
        )
    }

    func createEmailLinkButton(textColour: UIColor) -> HKButton {
        let email = "info@interactions.se"
        let font = UIFontCache(name: "Dolce Vita Heavy Bold", size: DeviceType.isIPad ? 15 : 12) ?? UIFont.boldSystemFont(ofSize: DeviceType.isIPad ? 15 : 12)
        let textSize = NSString(string: email).size(withAttributes: [NSAttributedStringKey.font: font])
        let tapImage = ImageUtils.getBlankImage(CGSize(width: textSize.width + 28, height: textSize.height + 20), colour: UIColor.clear)
        let button = HKButton(image: tapImage, dilateTapBy: CGSize(width: 1.0, height: 1.0))

        let label = SKLabelNode(fontNamed: font.fontName)
        label.text = email
        label.fontSize = font.pointSize
        label.fontColor = textColour
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 1
        button.addChild(label)

        let underline = SKShapeNode(rectOf: CGSize(width: textSize.width, height: 1))
        underline.fillColor = textColour
        underline.strokeColor = textColour
        underline.position = CGPoint(x: 0, y: -textSize.height * 0.45)
        underline.zPosition = 1
        button.addChild(underline)

        button.onTapStartCode = {
            if let url = URL(string: "mailto:\(email)") {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }
        return button
    }

    func createWebsiteLinkButton(textColour: UIColor) -> HKButton {
        let website = "https://parametric.interactions.se/paravida/"
        let linkText = "parametric.interactions.se/paravida"
        let font = UIFontCache(name: "Dolce Vita Heavy Bold", size: DeviceType.isIPad ? 13 : 10) ?? UIFont.boldSystemFont(ofSize: DeviceType.isIPad ? 13 : 10)
        let textSize = NSString(string: linkText).size(withAttributes: [NSAttributedStringKey.font: font])
        let tapImage = ImageUtils.getBlankImage(CGSize(width: textSize.width + 28, height: textSize.height + 20), colour: UIColor.clear)
        let button = HKButton(image: tapImage, dilateTapBy: CGSize(width: 1.0, height: 1.0))

        let label = SKLabelNode(fontNamed: font.fontName)
        label.text = linkText
        label.fontSize = font.pointSize
        label.fontColor = textColour
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 1
        button.addChild(label)

        let underline = SKShapeNode(rectOf: CGSize(width: textSize.width, height: 1))
        underline.fillColor = textColour
        underline.strokeColor = textColour
        underline.position = CGPoint(x: 0, y: -textSize.height * 0.45)
        underline.zPosition = 1
        button.addChild(underline)

        button.onTapStartCode = {
            if let url = URL(string: website) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }
        return button
    }

    func createStudyDecisionButton(title: String, textColour: UIColor, tintColour: UIColor) -> HKButton {
        let buttonSize = CGSize(width: 100, height: 44)
        UIGraphicsBeginImageContextWithOptions(buttonSize, false, 0)
        let context = UIGraphicsGetCurrentContext()!
        let rect = CGRect(origin: .zero, size: buttonSize).insetBy(dx: 2, dy: 2)
        context.setFillColor(UIColor.clear.cgColor)
        context.fill(CGRect(origin: .zero, size: buttonSize))
        DrawingShapes.fillRoundedRectOnContext(context, rect: rect, colour: tintColour.withAlphaComponent(0.28), cornerRadius: 12)
        let borderPath = UIBezierPath(roundedRect: rect, cornerRadius: 12)
        tintColour.withAlphaComponent(0.72).setStroke()
        borderPath.lineWidth = 2
        borderPath.stroke()
        let font = UIFontCache(name: "Dolce Vita Heavy Bold", size: 18) ?? UIFont.boldSystemFont(ofSize: 18)
        let attributes = [NSAttributedStringKey.font: font, NSAttributedStringKey.foregroundColor: textColour]
        let textSize = NSString(string: title).size(withAttributes: attributes)
        let textRect = CGRect(x: (buttonSize.width - textSize.width)/2, y: (buttonSize.height - textSize.height)/2 - 1, width: textSize.width, height: textSize.height)
        NSString(string: title).draw(in: textRect, withAttributes: attributes)
        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return HKButton(image: image, dilateTapBy: CGSize(width: 1.4, height: 1.4))
    }
    
    func createOKButton() -> HKButton {
        let okButton = HKButton(image: UIImage(named: "OKButton")!)
        okButton.position = CGPoint(x: scene!.size.width/2, y: scene!.size.height * buttonYPos)
        okButton.zPosition = 10
        okButton.alpha = 0
        return okButton
    }
    
    func createLogoNode(label : String,size : CGFloat, textColour: UIColor? = nil) -> SKNode {
        let (fluidicLogoNodes, _) = getWordLabels(label, fontSize: size)
        let logoNode = SKNode()
        logoNode.name = backgroundTintedTextNodeName
        let resolvedTextColour = textColour ?? getTextColourForCurrentBackground()
        for node in fluidicLogoNodes{
            logoNode.addChild(node)
            node.position.y += scene!.size.height * logoYPos
            node.position.x += scene!.size.width * 1.5
            node.zPosition = 10
            setLabelColour(node, textColour: resolvedTextColour)
        }
        return logoNode
    }
    
    func createSliderNode(label: String, minValue: CGFloat?, maxValue: CGFloat?, posX: CGFloat, posY :CGFloat, values : [String]?) -> SKNode {
        let node  = SKNode()
        let font = UIFontCache(name: "HelveticaNeue-Thin", size: 20)
        let slider = HKSlider(size: CGSize(width: size.width * 0.68, height: 50))
        let valueNode = SKLabelNode(font, Colours.getColour(.antiqueWhite))
        
        if (minValue != nil && maxValue != nil){
            slider.minimumValue = Float(minValue!)
            slider.maximumValue = Float(maxValue!)
            slider.onDragCode = {
                valueNode.text = "\(Int(round(slider.value)))"
            }
        } else if (values == nil || values!.count < 1 ) { return node} else {
            slider.minimumValue = 0
            slider.maximumValue = Float(values!.count - 1)
            slider.onDragCode = {
                valueNode.text = "\(values![Int(round(slider.value))])"
            }
        }
        valueNode.name = "sliderValue"
        valueNode.text = "Select"
        node.addChild(valueNode)
        node.addChild(slider)
        slider.position.x = posX
        slider.position.y = posY
        slider.zPosition = 10
        
        
        let labelNode = SKLabelNode(font,  Colours.getColour(.antiqueWhite))
        labelNode.text = label
        labelNode.position.y = slider.y + 20
        labelNode.position.x = slider.x - (size.width * 0.1)
        labelNode.horizontalAlignmentMode = .right
        valueNode.position.x = slider.x - (size.width * 0.02)
        valueNode.position.y = slider.y + 20
        valueNode.horizontalAlignmentMode = .left
        node.addChild(labelNode)
    
        return node
    }

    func createStudyGameRatingPanel(textColour: UIColor, submitCode: @escaping (Dictionary<String, Int>) -> ()) -> SKNode {
        let panelNode = SKNode()
        panelNode.position = CGPoint.zero
        panelNode.zPosition = 20

        let panelSize = CGSize(width: scene!.size.width * 0.82, height: scene!.size.height * 0.70)
        let panel = SKSpriteNode(color: UIColor(red: 111/255, green: 168/255, blue: 210/255, alpha: 0.0), size: panelSize)
        panelNode.addChild(panel)

        let title = SKLabelNode(text: "Rank the game?")
        title.fontName = "HelveticaNeue-Thin"
        title.fontSize = 26
        title.fontColor = textColour
        title.position = CGPoint(x: 0, y: panelSize.height/2 - 56)
        panelNode.addChild(title)

        var ratingValues: Dictionary<String, Int> = [:]
        let rows = [
            ("Challenge", 7, 4),
            ("Creativity", 7, 4),
            ("Enjoyment", 7, 4),
            ("Visual Appeal", 7, 4)
        ]
        let rowYStart = panelSize.height/2 - 118
        for (pos, row) in rows.enumerated() {
            ratingValues[row.0] = row.2
            let rowNode = createStudyGameRatingSliderRow(label: row.0, maximumValue: row.1, initialValue: row.2, textColour: textColour) { value in
                ratingValues[row.0] = value
            }
            rowNode.position = CGPoint(x: 0, y: rowYStart - CGFloat(pos) * 68)
            panelNode.addChild(rowNode)
        }

        let okButton = createOKButton()
        okButton.position = CGPoint(x: 0, y: scene!.size.height * (buttonYPos - 0.5))
        okButton.zPosition = panelNode.zPosition + 1
        okButton.alpha = 1
        okButton.enabled = true
        okButton.isHot = true
        okButton.isUserInteractionEnabled = true
        okButton.onTapStartCode = {
            okButton.enabled = false
            okButton.isHot = false
            okButton.isUserInteractionEnabled = false
            submitCode(ratingValues)
        }
        panelNode.addChild(okButton)

        return panelNode
    }

    func createStudyGameRatingSliderRow(label: String, maximumValue: Int, initialValue: Int, textColour: UIColor, onChange: @escaping (Int) -> ()) -> SKNode {
        let rowNode = SKNode()
        let sliderWidth = scene!.size.width * 0.54
        let slider = HKSlider(size: CGSize(width: sliderWidth, height: 44))
        slider.minimumValue = 1
        slider.maximumValue = Float(maximumValue)
        slider.value = Float(initialValue)
        slider.position = CGPoint(x: 0, y: -8)
        slider.isUserInteractionEnabled = true

        let nameLabel = SKLabelNode(text: label)
        nameLabel.fontName = "HelveticaNeue-Thin"
        nameLabel.fontSize = 17
        nameLabel.fontColor = textColour
        nameLabel.horizontalAlignmentMode = .center
        nameLabel.verticalAlignmentMode = .center
        nameLabel.position = CGPoint(x: slider.position.x, y: 22)
        rowNode.addChild(nameLabel)

        let lowLabel = SKLabelNode(text: "1 = very low")
        lowLabel.fontName = "HelveticaNeue-Thin"
        lowLabel.fontSize = 11
        lowLabel.fontColor = textColour
        lowLabel.horizontalAlignmentMode = .left
        lowLabel.position = CGPoint(x: slider.position.x - sliderWidth/2, y: 5)
        rowNode.addChild(lowLabel)

        let highLabel = SKLabelNode(text: "\(maximumValue) = very high")
        highLabel.fontName = "HelveticaNeue-Thin"
        highLabel.fontSize = 11
        highLabel.fontColor = textColour
        highLabel.horizontalAlignmentMode = .right
        highLabel.position = CGPoint(x: slider.position.x + sliderWidth/2, y: 5)
        rowNode.addChild(highLabel)

        let valueLabel = SKLabelNode(text: "\(initialValue)")
        valueLabel.fontName = "HelveticaNeue-Thin"
        valueLabel.fontSize = 18
        valueLabel.fontColor = textColour
        valueLabel.horizontalAlignmentMode = .left
        valueLabel.verticalAlignmentMode = .center
        valueLabel.position = CGPoint(x: slider.position.x + sliderWidth/2 + 18, y: -8)
        rowNode.addChild(valueLabel)

        slider.onDragCode = {
            let value = Int(round(slider.value))
            valueLabel.text = "\(value)"
            onChange(value)
        }
        rowNode.addChild(slider)
        onChange(initialValue)

        return rowNode
    }

    func startOpeningAnimation(){
//        self.playButton.run(SKAction.fadeAlpha(to: 0.2, duration: 0.5), completion: {
//            HKDisableUserInteractions = false
//            self.playButton.enabled = true
//            self.playButton.isHidden = false
//        })
//        self.state = .start
//        self.isAnimatingOpening = false
//        self.playButton.isHidden = false
//        return
//


        let endpoint = HiddenParameters.endpoint
        let user = HiddenParameters.user
        let pwd = HiddenParameters.pwd
        
        //TODO: suegy fix db connection
        self.db_client = DBConnection(endpoint: endpoint,uuid: getUser().userID, isStudyMode: getUser().studyMode == 1)
        self.db_client.onError = { [weak self] message in
            DispatchQueue.main.async {
                self?.debugError(message)
            }
        }
        
        let sfLogo = SKSpriteNode(imageNamed: "MPCGDLogo")
        sfLogo.setScale(0.5 * size.width / sfLogo.width)
        sfLogo.position = CGPoint(x: size.width/2, y: 0.75 * size.height)
        sfLogo.zPosition = 10
        self.addChild(sfLogo)
        
        var action1 = SKAction.sequence([SKAction.wait(forDuration: 0.85), SKAction.scale(to: 1.1, duration: 2.0)])
        if DeviceType.isIPad{
            action1 = SKAction.sequence([SKAction.wait(forDuration: 0.85), SKAction.scale(to: 0.9, duration: 2.0)])
        }
        let action2 = SKAction.sequence([SKAction.wait(forDuration: 0.85), SKAction.fadeOut(withDuration: 2.0)])
        
        sfLogo.run(action1)
        sfLogo.run(action2)
        
        self.run(SKAction.wait(forDuration: 1), completion: {
            MPCGDAudio.playSound(path: MPCGDSounds.winGame)
        })
        
        let logoNode = createLogoNode(label: "Para Vida",size: 35)
        addChild(logoNode)
        
        let flyInFromRight = HKEasing.moveXBy(-size.width, duration: TimeInterval(0.4), easingFunction: BackEaseOut)
        let flyInFromRight2 = HKEasing.moveXBy(-size.width, duration: TimeInterval(0.4), easingFunction: BackEaseOut)
        let action3 = SKAction.sequence([SKAction.wait(forDuration: 3.0), flyInFromRight])
        let action4 = SKAction.sequence([SKAction.wait(forDuration: 3.2), flyInFromRight2])

        self.infoGraphicsImageCycler.position.x = (self.infoGraphicsImageCycler?.position.x)! + size.width
        self.logoImageCycler.position.x = self.logoImageCycler.position.x + size.width
        self.playButton.alpha = 0
        self.infoButton.alpha = 0
        self.settingsButton.alpha = 0
        self.settingsButton.isHidden = true
        
        let startInfoNode = createWelcomeNode()
        addChild(startInfoNode)
        
        let okButton = createOKButton()
        let buttonSize = okButton.hkImage.size
        addChild(okButton)
        logoNode.run(action3, completion: {
            okButton.run(self.fadeIn)
        })
        if getUser().studyMode  == -1//FIXME: Before Release: for release this should be -1; set to 2 for testing
        { //initial check for participating in study
              
            //MARK: Add code for joining our study and a short description
            okButton.onTapStartCode = {
                okButton.run(self.fadeOut,completion: {okButton.removeFromParent()})
                startInfoNode.run(self.fadeOut, completion: {
                    startInfoNode.removeFromParent()
                    logoNode.run(self.fadeOut,completion: {logoNode.removeFromParent()})
                    self.joinStudyStage1(user: user, pwd: pwd, buttonSize: buttonSize,actions: [action1,action2,action3,action4])
                })
            }
        
            
        } else { //NO Study mode check
            // initializing PocketBase Server
            if getUser().studyMode == 1 {
                self.db_client.auth(user: user, pwd: pwd)
            } else {
                self.db_client = nil

            }
            
            okButton.onTapStartCode = {
                okButton.run(self.fadeOut, completion: {})
                self.isAnimatingOpening = true
                startInfoNode.run(self.fadeOut, completion: {
                    startInfoNode.removeFromParent()
                })
                logoNode.run(self.fadeOut, completion: {
                    self.isAnimatingOpening = true
                    logoNode.removeFromParent()
                    self.initGame()
                })
                startInfoNode.run(self.fadeOut, completion: {
                    startInfoNode.removeFromParent()
                })
            }
        }
        startInfoNode.run(action4)
    }
    
    func skipStudy (){
        // removing PocketBase Server
        self.db_client = nil
        // enable study mode and not show choice again
        let _user = self.getUser()
        // FIXME: add remaining standard game packs
        self.db_client = nil
        UserHandler.saveUser(User(userID:_user.userID,userName: _user.userName,mode: 0))
        
        self.resetLoadedGamePacks(newPacks: GameHandler.getPackNames())
        self.initGame()
    }
    
    func joinStudyStage1 (user :String, pwd:String,buttonSize : CGSize, actions : [SKAction]) {
        
        self.isAnimatingOpening = true
        
        let studyTextColour = getTextColourForCurrentBackground()
        let startInfoNode = createStudyConsentNode(textColour: studyTextColour)
        let buttonJoin = HKButton(image: UIImage(named: "JoinButton")!)
        buttonJoin.position = CGPoint(x: scene!.size.width/3, y: scene!.size.height * buttonYPos)
        buttonJoin.zPosition = 10
        buttonJoin.hkImage.size = buttonSize
        buttonJoin.alpha = 0
        let buttonSkip = HKButton(image: UIImage(named: "SkipButton")!)
        buttonSkip.position = CGPoint(x: scene!.size.width*2/3, y: scene!.size.height * buttonYPos)
        buttonSkip.hkImage.size = buttonSize
        buttonSkip.zPosition = 10
        buttonSkip.alpha = 0
        let logoNode = createLogoNode(label: "Para Vida", size: 35, textColour: studyTextColour)
        let studyChoiceNode = SKNode()
        self.studyChoiceNode = studyChoiceNode
        
        studyChoiceNode.addChild(logoNode)
        //startInfoNode.position.y = logoNode.position.y + 10
        studyChoiceNode.addChild(startInfoNode)
        studyChoiceNode.addChild(buttonJoin)
        studyChoiceNode.addChild(buttonSkip)
        self.addChild(studyChoiceNode)
        updateStudyChoiceTextColour()
            
        startInfoNode.run(actions[3])
        logoNode.run(actions[2], completion: {
            buttonJoin.run(self.fadeIn)
            buttonSkip.run(self.fadeIn)
        })

        let dismissStudyChoice = { (completion: @escaping () -> ()) in
            buttonJoin.enabled = false
            buttonSkip.enabled = false
            buttonJoin.isHot = false
            buttonSkip.isHot = false
            if HKButton.lock === buttonJoin || HKButton.lock === buttonSkip {
                HKButton.lock = nil
            }
            studyChoiceNode.removeAllActions()
            for child in studyChoiceNode.children {
                child.removeAllActions()
            }
            studyChoiceNode.removeFromParent()
            self.studyChoiceNode = nil
            completion()
        }
              
        buttonSkip.onTapStartCode = {
            dismissStudyChoice {
                self.skipStudy()
            }
        }
                  
        buttonJoin.onTapStartCode =  {
            dismissStudyChoice {
                self.joinStudyConsentStage(user: user, pwd: pwd, buttonSize: buttonSize, actions: actions)
            }
        }
        
    }

    func joinStudyConsentStage(user: String, pwd: String, buttonSize: CGSize, actions: [SKAction]) {
        self.isAnimatingOpening = true

        let studyTextColour = getTextColourForCurrentBackground()
        let logoNode = createLogoNode(label: "Para Vida", size: 35, textColour: studyTextColour)
        let studyChoiceNode = SKNode()
        self.studyChoiceNode = studyChoiceNode

        let dismissDetailedConsent = { (completion: @escaping () -> ()) in
            HKButton.lock = nil
            studyChoiceNode.removeAllActions()
            for child in studyChoiceNode.children {
                child.removeAllActions()
            }
            studyChoiceNode.removeFromParent()
            self.studyChoiceNode = nil
            completion()
        }

        let consentNode = createDetailedStudyConsentScrollBox(
            textColour: studyTextColour,
            buttonSize: buttonSize,
            onYes: {
                dismissDetailedConsent {
                    self.joinStudyStage2(user: user, pwd: pwd, actions: actions)
                }
            },
            onNo: {
                dismissDetailedConsent {
                    self.skipStudy()
                }
            }
        )

        studyChoiceNode.addChild(logoNode)
        studyChoiceNode.addChild(consentNode)
        self.addChild(studyChoiceNode)
        updateStudyChoiceTextColour()

        consentNode.run(actions[3])
        logoNode.run(actions[2])
    }
        
    func joinStudyStage2 (user :String, pwd: String, actions : [SKAction]) {
        
        //MARK: initializing PocketBase Server
        self.db_client.isStudyMode = true
        self.db_client.auth(user: user, pwd: pwd)
        // enable study mode and not show choice again
        
        let _user = self.getUser()
        UserHandler.saveUser(User(userID:_user.userID,userName: _user.userName,mode: 1))
        setupDebugLogNode()
        
        //self.run(SKAction.wait(forDuration: 4), completion: { self.db_client.sendDesignPath(dataDict: ["key":"testing","key2":"testing2",])})
        
        let image = UIImage(named: "BlankGraphic")!
        let startInfoNode = createStartNode(image: image)
        let okButton = createOKButton()
        self.addChild(startInfoNode)
        self.addChild(okButton)
        
        let (fluidicLogoNodes, _) = getWordLabels("Demo Graphic", fontSize: 35)
        let logoNode = SKNode()
        for node in fluidicLogoNodes{
            logoNode.addChild(node)
            node.y += scene!.size.height * logoYPos
            node.x += scene!.size.width * 1.5
            node.zPosition = 10
            print(node.position)
        }
        self.addChild(logoNode)
        let sliderNode = createSliderNode(label: "Your Age:", minValue: 18, maxValue: 100, posX: 0, posY: 0, values: nil)
        let sliderNode2 = createSliderNode(label: "Gender:", minValue: nil, maxValue: nil, posX: 0, posY: 0, values: ["male","female","non-binary","no answer"])
        let sliderNode3 = createSliderNode(label: "Location:", minValue: nil, maxValue: nil, posX: 0, posY: 0, values: ["North America","South America","Europe","Africa","Asia","Oceania"])
        
        self.isAnimatingOpening = true
        
        startInfoNode.run(actions[3],completion: {
            sliderNode.x = startInfoNode.x
            sliderNode.y = startInfoNode.y + ( self.scene!.size.height * 0.15 )
            sliderNode.zPosition = 10
            self.addChild(sliderNode)
            sliderNode2.x = startInfoNode.x
            sliderNode2.y = sliderNode.y - ( self.scene!.size.height * 0.10 )
            sliderNode2.zPosition = 10
            self.addChild(sliderNode2)
            sliderNode3.x = startInfoNode.x
            sliderNode3.y = sliderNode2.y - ( self.scene!.size.height * 0.10 )
            sliderNode3.zPosition = 10
            self.addChild(sliderNode3)
        })

        logoNode.run(actions[2],completion:{

                okButton.run(self.fadeIn)
                okButton.onTapStartCode = {
                    let age = (sliderNode.childNode(withName: "sliderValue") as! SKLabelNode?)?.text
                    let gender = (sliderNode2.childNode(withName: "sliderValue") as! SKLabelNode?)?.text
                    let region = (sliderNode3.childNode(withName: "sliderValue") as! SKLabelNode?)?.text
                    if (age == nil || gender == nil || region == nil){
                        return
                    }
                    if (age == "Select" || gender == "Select" || region == "Select"){
                        return
                    }
                    okButton.enabled = false
                    okButton.isHot = false
                    okButton.isUserInteractionEnabled = false
                    //TODO: This is the call for logging something which we need to connect to UI elements
                    self.run(SKAction.wait(forDuration: 1), completion: { self.db_client.sendDesignPath(
                        dataDict: ["age": age ?? "none","gender": gender ?? "none","region": region ?? "none"]
                    )})
                    sliderNode.run(self.fadeOut, completion: sliderNode.removeFromParent)
                    sliderNode2.run(self.fadeOut, completion: sliderNode2.removeFromParent)
                    sliderNode3.run(self.fadeOut, completion: sliderNode3.removeFromParent)
                    
                    okButton.run(self.fadeOut,completion: okButton.removeFromParent)
                    logoNode.run(self.fadeOut, completion: logoNode.removeFromParent)
                    
                    startInfoNode.run(self.fadeOut, completion: {
                        startInfoNode.removeFromParent()
                        //MARK: next step or start game
                        self.joinStudyStage3(user: user, actions: actions)
                        //self.resetLoadedGamePacks(newPacks: ["StudyPack"])
                        //self.initGame()
                    })
                }
            
        })
     }
    
    func joinStudyStage3 (user :String, actions : [SKAction]) {
        
        
        
        let startInfoNode = createStudyStartingPointNode()
        let logoNode = createLogoNode(label: "Para vida", size: 35)
        let okButton = createOKButton()
        self.addChild(startInfoNode)
        self.addChild(okButton)
        self.addChild(logoNode)
            
        self.isAnimatingOpening = true
        startInfoNode.run(actions[3])
        logoNode.run(actions[2],completion: {okButton.run(self.fadeIn)})
    
            
        okButton.onTapStartCode = {
            okButton.enabled = false
            okButton.isHot = false
            okButton.isUserInteractionEnabled = false
            okButton.run(self.fadeOut, completion: {okButton.removeFromParent()})
            logoNode.run(self.fadeOut, completion: {logoNode.removeFromParent()})
            startInfoNode.run(self.fadeOut, completion: {
                startInfoNode.removeFromParent()
                self.resetLoadedGamePacks(newPacks: ["StudyPack"])
                self.initGame()
            })
        }
    }
    
    func resetLoadedGamePacks(newPacks: [String]){
        GameHandler.clearAllGames()
        self.shareTexts = []
        self.allPackIDs = newPacks
        UserHandler.presetsLoaded = false
        // clear gamePacks as well
        for pack in self.gamePacks {
            pack.removeAllActions()
            pack.removeFromParent()
        }
        self.logoImageCycler?.removeAllActions()
        self.logoImageCycler?.removeFromParent()
        self.infoGraphicsImageCycler?.removeAllActions()
        self.infoGraphicsImageCycler?.removeFromParent()
        self.gamePacks = []
        self.addPresetsToDatabase(_allPackIDs: self.allPackIDs)
        
        for _ in 0..<self.allPackIDs.count{
            self.shareTexts.append([])
        }
        self.addGamePacksLogo()
        guard let infoGraphicsImageCycler = self.infoGraphicsImageCycler, let logoImageCycler = self.logoImageCycler, let firstPackID = self.allPackIDs.first else { return }
        infoGraphicsImageCycler.position.x += size.width
        logoImageCycler.position.x += size.width
        let _ = infoGraphicsImageCycler.cycleToComponent(firstPackID)
    }

    func restoreDefaultGamesForCurrentMode() {
        debugLog("restoring default games study=\(isStudyModeActive())")
        resetLoadedGamePacks(newPacks: isStudyModeActive() ? ["StudyPack"] : GameHandler.getPackNames())
        initGame()
    }

    func initGame(){
        self.startTheGame()
        self.state = .start
        self.isAnimatingOpening = false
        self.playButton.isHidden = false
        self.infoButton.isUserInteractionEnabled = false
        self.infoButton.run(SKAction.fadeIn(withDuration: 1.0), completion: {
            self.infoButton.isUserInteractionEnabled = true
        })
        
        if !self.currentGamePack.gameIDs.isEmpty{
            let wG = self.currentGamePack.MPCGDGenomeShowingInBackground
            let colour = self.getTextColourForMPCGDGenome(wG!)
            self.changeBackground(wG!)
            self.changeInfoColours(wG!)
            self.changeSettingsColours(wG!)
            self.changeLogoPipsColour(colour)
        }
    }
    
    func startTheGame(){
        
        let flyInFromRight = HKEasing.moveXBy(-size.width, duration: TimeInterval(0.4), easingFunction: BackEaseOut)
        let action3 = flyInFromRight
        let action4 = SKAction.sequence([SKAction.wait(forDuration: 0.2), flyInFromRight])
        let action5 = SKAction.fadeIn(withDuration: 0.5)
        
        self.logoImageCycler.run(action3)
        self.infoGraphicsImageCycler.run(action4)
        self.playButton.run(SKAction.fadeAlpha(to: 0.2, duration: 0.5), completion: {
            HKDisableUserInteractions = false
            self.playButton.enabled = false
        })
        self.infoButton.run(action5)
        self.settingsButton.run(action5)
    }
    
    static var pooker = 0
    
    func addStartupScreen(){
        menuNode = SKNode()
        keepGoingButton = HKButton(image: UIImage(named: "KeepGoingButton")!)
        keepGoingButton.onTapStartCode = hideInfoCycler
        keepGoingButton.position = CGPoint(x: size.width * 0.2, y: size.height * buttonYPos)
        keepGoingButton.tapCode = keepGoing
        keepGoingButton.isHidden = true
        menuNode?.addChild(keepGoingButton)

        startOverButton = HKButton(image: UIImage(named: "StartOverButton")!)
        startOverButton.onTapStartCode = hideInfoCycler
        startOverButton.position = CGPoint(x: size.width * 0.5, y: size.height * buttonYPos)
        startOverButton.tapCode = startOver
        startOverButton.isHidden = true
        menuNode?.addChild(startOverButton)

        quitThisButton = HKButton(image: UIImage(named: "QuitThisButton")!)
        quitThisButton.position = CGPoint(x: size.width * 0.8, y: size.height * buttonYPos)
        quitThisButton.tapCode = handleQuitButtonTapped
        quitThisButton.isHidden = true
        menuNode?.addChild(quitThisButton)
        
        playButton = HKButton(image: UIImage(named: "PlayButton")!)
        playButton.tapCode = nil //handlePlayTap
        playButton.position = CGPoint(x: size.width/2, y: size.height * buttonYPos)
        playButton.onTapStartCode = {
            if self.canPressPlay{
                self.hideInfoCyclerAndFadeOutForPlayOnly()
            }
        }
        menuNode?.addChild(playButton)
        
        infoButton = HKButton(image: UIImage(named: "InfoButton")!, dilateTapBy: CGSize(width: 2.5, height: 2.0))
        infoButton.tapCode = handleInfoTap
        infoButton.position = CGPoint(x: size.width * 0.15, y: size.height * buttonYPos)
        infoButton.onTapStartCode = {
            self.createInfoScreen()
            self.hideInfoCycler()
        }
        menuNode?.addChild(infoButton)
        //infoButton.isHidden = true
        
        settingsButton = HKButton(image: UIImage(named: "SettingsButton")!, dilateTapBy: CGSize(width: 2.5, height: 2.0))
        settingsButton.tapCode = handleSettingsTap
        settingsButton.position = CGPoint(x: size.width * 0.85, y: size.height * buttonYPos)
        settingsButton.onTapStartCode = hideInfoCycler
        menuNode?.addChild(settingsButton)
        
        for button in [keepGoingButton, startOverButton, quitThisButton, playButton, infoButton, settingsButton]{
            button?.zPosition = 100
        }
        
        playButton.zPosition = 100
        infoButton.zPosition = 100
        settingsButton.zPosition = 100
        
        addChild(menuNode!)
    }
    
    func hideInfoCyclerAndFadeOutForPlayOnly() {
        HKDisableUserInteractions = true
        menuNode?.run(fadeOut)
        logoImageCycler.run(fadeOut)
        infoGraphicsImageCycler.run(fadeOut)
        infoGraphicsImageCycler.selectedHKComponent?.run(fadeOut)
        handlePlayTap()
    }

    func hideInfoCycler(){
        HKDisableUserInteractions = true
        infoGraphicsImageCycler.run(fadeOut)
        infoGraphicsImageCycler.selectedHKComponent?.run(fadeOut)
    }

    func getGeneratorScreen(_ gameID: String) -> (GeneratorScreen, Int)? {
        guard let cycler = infoCyclers[gameID] else { return nil }
        for (index, component) in cycler.hkComponents.enumerated() {
            if let generatorScreen = component as? GeneratorScreen {
                return (generatorScreen, index)
            }
        }
        return nil
    }

    func showInfoCycler(_ cycleToComp: Bool = true){
        infoGraphicsImageCycler.isHidden = false
        infoGraphicsImageCycler.selectedHKComponent?.run(fadeIn)
        infoGraphicsImageCycler.run(fadeIn, completion: { HKDisableUserInteractions = false })
        if cycleToComp{
            guard let (genScreen, genScreenIndex) = getGeneratorScreen(currentGameName) else { return }
            genScreen.alterButtonsForLiveMPCGDGenome()

            _ = infoCyclers[currentGameName]?.cycleToComponentIndex(genScreenIndex)
            infoCyclers[currentGameName]?.handleGeneratorScreenMenuMove()
        }
    }

    func setMenuButtonsUserInteractionEnabled(_ enabled: Bool) {
        for button in [keepGoingButton, startOverButton, quitThisButton, playButton, infoButton, settingsButton] {
            button?.isUserInteractionEnabled = enabled
        }
    }
    
    func createSettingsScreen(){

        settingsNode = SKNode()
        
        let logoNode = SKSpriteNode(imageNamed: "MPCGDLogo")
        logoNode.position = CGPoint(x: size.width/2, y: MPCGDLogoYPos * size.height)
        logoNode.size = logoNode.size * 0.8
        settingsNode.addChild(logoNode)
        
        let sliderSize = CGSize(width: 200, height: 50)
        
        let lowVolume = UIImage(named: "LowVolumeIcon")!
        let highVolume = UIImage(named: "HighVolumeIcon")!

        musicVolumeSlider = HKSlider(size: sliderSize, label: "Music", lhImage: lowVolume, rhImage: highVolume)
        musicVolumeSlider.position = CGPoint(x: size.width/2, y: size.height * 0.675)
        musicVolumeSlider.maximumValue = 1
        musicVolumeSlider.minimumValue = 0
        musicVolumeSlider.value = 1.0
        musicVolumeSlider.touchEndCode = handleMusicVolumeChange
        settingsNode?.addChild(musicVolumeSlider)
        
        sfxSlider = HKSlider(size: sliderSize, label: "Sound effects", lhImage: lowVolume, rhImage: highVolume)
        sfxSlider.position = CGPoint(x: size.width/2, y: size.height * 0.5)
        sfxSlider.maximumValue = 1
        sfxSlider.minimumValue = 0
        sfxSlider.value = 1.0
        sfxSlider.touchEndCode = handleSFXVolumeChange
        settingsNode?.addChild(sfxSlider)
        
        let backButton = HKButton(image: UIImage(named: "BackMenuButton")!)
        backButton.hkImage.size = settingsButton.hkImage.size
        backButton.position = settingsButton.position
        //backButton.userInteractionEnabled = false
        backButton.tapCode = handleBackTap
        settingsNode?.addChild(backButton)
        
        settingsNode?.alpha = 0
        settingsNode.zPosition = 10
        
        let dilate = CGSize(width: 1.5, height: 1.5)
        iPadButton = HKButton(image: UIImage(named: "IPadIconDark")!, dilateTapBy: dilate)
        iPhoneButton = HKButton(image: UIImage(named: "IPhoneIconDark")!, dilateTapBy: dilate)

        // Devices
        
        let deviceLeftX = size.width * 0.25
        let deviceRightX = size.width * 0.75

        deviceTickNode = SKSpriteNode(imageNamed: "BackMenuButton") //DeviceTick")
        deviceTickNode.size = deviceTickNode.size * 0.5
        deviceTickNode.position = DeviceType.isIPhone ? CGPoint(x: deviceLeftX, y: 175) : CGPoint(x: deviceRightX, y: 175)
        settingsNode.addChild(deviceTickNode)
        deviceTickNode.isUserInteractionEnabled = false
        
        iPhoneButton.position = CGPoint(x: deviceLeftX, y: 175)
        iPadButton.position = CGPoint(x: deviceRightX, y: 175)
        settingsNode.addChild(iPadButton)
        settingsNode.addChild(iPhoneButton)
        iPhoneLabel.position = CGPoint(x: deviceLeftX, y: 125)
        iPadLabel.position = CGPoint(x: deviceRightX, y: 125)
        settingsNode.addChild(iPhoneLabel)
        settingsNode.addChild(iPadLabel)
        testGameLabel = SKMultilineLabel(text: "Test\n~game\non", size: CGSize(width: 100, height: 100), pos: CGPoint(x: size.width/2, y: 175), fontName: "Helvetica Neue Thin", altFontName: "Helvetica Neue Bold", fontSize: 17, fontColor: Colours.getColour(.black), leading: 10, alignment: .center, shouldShowBorder: false, spacing: 1.8)
        settingsNode.addChild(testGameLabel)
        
        iPhoneButton.onTapStartCode = {
            self.deviceTickNode.position.x = deviceLeftX
            DeviceType.simulationIs = .iPhone
            self.updateGeneratorScreenIcons()
        }

        iPadButton.onTapStartCode = {
            self.deviceTickNode.position.x = deviceRightX
            DeviceType.simulationIs = .iPad
            self.updateGeneratorScreenIcons()
        }
    
        self.addChild(settingsNode!)
    }
    
    func updateGeneratorScreenIcons(){
        if currentGamePack.gameIDOnShow != nil{
            guard let (genScreen, _) = getGeneratorScreen(currentGameName) else { return }
            genScreen.alterForDeviceSimulation()
        }
    }
    
    func getSelectedBackgroundImages(_ unselectedBackgroundImages: [UIImage]) -> [UIImage]{
        var selectedBackgroundImages: [UIImage] = []
        for image in unselectedBackgroundImages{
            selectedBackgroundImages.append(getSelectedBackgroundImage(image))
        }
        return selectedBackgroundImages
    }
    
    func scaleImage(_ image: UIImage) -> UIImage{
        return ImageUtils.getImageScaledToSize(image, size: size * 0.175 * 3)
    }
    
    func getSelectedBackgroundImage(_ image: UIImage) -> UIImage{
        let bounds = CGRect(origin: CGPoint.zero, size: image.size)
        UIGraphicsBeginImageContextWithOptions(bounds.size, false, 1)
        let context = UIGraphicsGetCurrentContext()!
        ImageUtils.drawImageOntoContext(context, image: image)
        context.setStrokeColor(Colours.getColour(ColourNames.steelBlue).cgColor)
        context.stroke(CGRect(x: 0, y: 0, width: image.size.width, height: image.size.height), width: 16)
        context.setStrokeColor(Colours.getColour(ColourNames.white).cgColor)
        context.stroke(CGRect(x: 4, y: 4, width: image.size.width - 8, height: image.size.height - 8), width: 4)
        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return image
    }
    
    func getScaledImage(_ image: UIImage, size: CGSize) -> UIImage{
        UIGraphicsBeginImageContextWithOptions(size, false, 1)
        let context = UIGraphicsGetCurrentContext()
        context!.translateBy(x: 0, y: size.height)
        context!.scaleBy(x: 1.0, y: -1.0)
        context!.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        let scaledImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return scaledImage!
    }
    
    func getVerticalBarImage(_ length: CGFloat) -> UIImage{
        /*
        var length = CGFloat(100)
        if isIPhone{
            length = CGFloat(110)
        }
 */
        UIGraphicsBeginImageContextWithOptions(CGSize(width: 2, height: length), false, 1)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(UIColor.lightGray.cgColor)
        context.fill(CGRect(origin: CGPoint.zero, size: CGSize(width: 2, height: length)))
        let verticalBarImage = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return verticalBarImage
    }
    
    func getScrollBarImage() -> UIImage{
        UIGraphicsBeginImageContextWithOptions(CGSize(width: 25, height: 2), false, 1)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(UIColor.lightGray.cgColor)
        context.fill(CGRect(origin: CGPoint.zero, size: CGSize(width: 25, height: 2)))
        let scrollBarImage = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return scrollBarImage
    }

    func handleAboutButtonTap(){
        (aboutButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Heavy"
        (creditsButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Light"
        aboutNode?.run(fadeIn, completion: {
            self.state = .about
        })
        creditNode?.run(fadeOut)
    }
    
    func handleCreditsTap(){
        (aboutButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Light"
        (creditsButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Heavy"
        creditNode?.run(fadeIn, completion: {
            self.state = .credits
        })
        aboutNode?.run(fadeOut)
    }
    
    func createInfoScreen(){
        aboutNode?.removeFromParent()
        creditNode?.removeFromParent()
        infoNode?.removeFromParent()
        
        var textColour = Colours.getColour(.black)
        if let wG = self.currentGamePack?.MPCGDGenomeShowingInBackground{
            textColour = getTextColourForMPCGDGenome(wG)
        }
        
        infoNode = SKNode()

        let logoNode = SKSpriteNode(imageNamed: "MPCGDLogo")
        logoNode.size = logoNode.size * 0.8
        logoNode.position = CGPoint(x: size.width/2, y: MPCGDLogoYPos * size.height)
        infoNode.addChild(logoNode)

        createCreditScreen()
        
        let nilImage = ImageUtils.getBlankImage(CGSize(width: 100, height: 50), colour: UIColor.clear)
        aboutNode = SKNode()
        aboutButton = HKButton(image: nilImage)
        let aboutLabel = SKLabelNode(text: "About")
        aboutLabel.fontName = "Dolce Vita Heavy"
        aboutLabel.fontColor = textColour
        aboutLabel.fontSize = 20
        aboutButton.addChild(aboutLabel)
        
        aboutButton.onTapStartCode = handleAboutButtonTap
        aboutButton.position = CGPoint(x: size.width * 0.25, y: subTitleLabelYPos * size.height)
        infoNode.addChild(aboutButton)
        
        creditsButton = HKButton(image: nilImage)
        let creditsLabel = SKLabelNode(text: "Credits")
        creditsLabel.fontName = "Dolce Vita Light"
        creditsLabel.fontColor = textColour
        creditsLabel.fontSize = 20
        creditsButton.addChild(creditsLabel)
        
        creditsButton.onTapStartCode = handleCreditsTap
        creditsButton.position = CGPoint(x: size.width * 0.75, y: subTitleLabelYPos * size.height)
        infoNode.addChild(creditsButton)
        
        let backButton = HKButton(image: UIImage(named: "BackMenuButton")!)
        backButton.hkImage.size = infoButton.hkImage.size
        backButton.position = infoButton.position
        //backButton.userInteractionEnabled = false
        backButton.tapCode = handleBackTap
        infoNode.addChild(backButton)
        
        aboutNode.alpha = 0
        infoNode.alpha = 0
        creditNode.alpha = 0
        
        infoNode.zPosition = 10
        
        if let wG = self.currentGamePack?.MPCGDGenomeShowingInBackground{
            changeInfoColours(wG)
        }
        
        addChild(self.aboutNode)
        addChild(self.creditNode)
        addChild(self.infoNode)
        aboutNode.zPosition = 10
    }
    
    func createCreditScreen(){
        creditNode = SKNode()
        
        var fontSize = CGFloat(14)
        var spacing = CGFloat(1.6)
        var alignment = SKLabelHorizontalAlignmentMode.center
        var xPos = CGFloat(0.67)
        var yPos = CGFloat(0.09)
        if DeviceType.isIPad{
            fontSize = CGFloat(11)
            spacing = CGFloat(1.45)
            alignment = SKLabelHorizontalAlignmentMode.center
            xPos = 0.625
            yPos = 0.176
        }
        
        let audioText = "~Audio\nMusic by Steven Johnson\nThis app uses many sounds from\nfreesound."
        
        let graphicsText = "~Graphics\nDolce Vita font by Muraknockout\nmuraknockout.com"
        
        var textColour = Colours.getColour(.black)
        if let MPCGDGenome = loadedMPCGDGenomes[currentGameName]{
            textColour = getTextColourForMPCGDGenome(MPCGDGenome)
        }

        
        let graphicsDesc = SKMultilineLabel(text: graphicsText, size: CGSize(width: size.width * 0.87, height: size.height), pos: CGPoint(x: size.width/2, y: size.height * 0.69), fontName: "Helvetica Neue Thin" , fontSize: fontSize + 3, fontColor: textColour, alignment: alignment, shouldShowBorder : false, spacing: spacing)
        
        let audioDesc = SKMultilineLabel(text: audioText, size: CGSize(width: size.width * 0.87, height: size.height), pos: CGPoint(x: size.width/2,y: size.height * 0.51), fontName: "Helvetica Neue Thin", altFontName: "Helvetica Neue Bold", fontSize: fontSize + 3, fontColor: textColour, alignment: alignment, shouldShowBorder : false, spacing: spacing)
        

        creditNode.addChild(audioDesc)
        creditNode.addChild(graphicsDesc)


        let image2 = UIImage(named: "EUFlag")
        if image2 != nil {
            let scale = size.width / image2!.size.width
            let logo = SKSpriteNode(texture: SKTexture(image: image2!), size: image2!.size * scale * 0.14)
            creditNode.addChild(logo)
            logo.position = CGPoint(x: size.width * 0.26, y: size.height * 0.23)
        }
        let eraLabel =  SKMultilineLabel(text: "Research funded until 2018\n by the ~ERA ~programme under\nagreement ID: 621403", size: CGSize(width: size.width * 0.8, height: size.height), pos: CGPoint(x: size.width * 0.625, y: size.height * 0.238), fontName: "Helvetica Neue Thin" , fontSize: 13, fontColor: textColour, alignment: .center, shouldShowBorder : false, spacing: 1.6)
        creditNode.addChild(eraLabel)
        
        let mmText = "~current ~development under: \nhttps://github.com/GU-IxD-AI/mpc-gd/"
        
        if DeviceType.isIPad{
            xPos -= 0.05
            yPos -= 0.09
        }
        
        let metamakersLabel = SKMultilineLabel(text: mmText, size: CGSize(width: size.width * 0.7, height: size.height), pos: CGPoint(x: size.width * xPos, y: size.height * yPos), fontName: "Helvetica Neue Thin", altFontName: "Helvetica Neue Bold", fontSize: 12, fontColor: textColour, alignment: .left, shouldShowBorder: false, spacing: 1.33)
        creditNode.addChild(metamakersLabel)
        creditNode.zPosition = 10
    }
    
    func gameOver() {
        debugLog("gameOver start game=\(currentGameName) state=\(state)")
        guard state == .playing && !isShowingEndGameFlow else {
            debugError("duplicate gameOver ignored state=\(state) showing=\(isShowingEndGameFlow)")
            return
        }
        isShowingEndGameFlow = true
        removeEndGameNodes()
        view!.isPaused = false
        playButton.isHidden = false
        menuNode!.isHidden = false
        menuNode!.alpha = 0
        playButton!.alpha = 0
        startOverButton.isHidden = true
        quitThisButton.isHidden = true
        keepGoingButton.isHidden = true
    //    settingsButton.isHidden = false
        settingsButton.run(fadeIn)
        infoButton.isHidden = false
        infoButton.run(SKAction.fadeAlpha(to: infoButtonMinAlpha, duration: 0.4))

        playButton?.run(self.fadeIn)
        logoImageCycler.isHidden = false
        logoImageCycler.pipsNode.isHidden = false
        logoImageCycler.pipsNode.alpha = 0
        logoImageCycler.pipsNode.run(fadeIn)
        logoImageCycler.name = "LogoImageCycler"

        var logoColour = currentGamePack.logoColour
        if loadedMPCGDGenomes[currentGameName]!.dayNightCycle > 0{
            logoColour = getTextColourForMPCGDGenome(loadedMPCGDGenomes[currentGameName]!)
        }
        
        changeLabelColour(logoImageCycler.selectedHKComponent, textColour: logoColour!)
        logoImageCycler.pipsNode.isHidden = true
        logoImageCycler.run(fadeIn)
        logoImageCycler.enabled = false
 
        let okButton = createOKButton()
        okButton.name = "EndGameOKButton"
        okButton.alpha = 0
        okButton.zPosition = 1100
        okButton.enabled = false
        okButton.isUserInteractionEnabled = false
        addChild(okButton)
        okButton.onTapStartCode = {
            okButton.enabled = false
            okButton.isUserInteractionEnabled = false
            self.fadeOutFascinator()
            okButton.isHot = false
            okButton.run(self.fadeOut, completion: {
                okButton.removeFromParent()
            })
        }
        
        
        // Wait for a second to avoid end-game tapping
        self.run(SKAction.wait(forDuration: 1), completion: {
            HKDisableUserInteractions = false
        })
 
        let currentInfoCycler = infoCyclers[currentGameName]

        // Stop the background cycling
        
        hideLetterBox({
            self.run(SKAction.wait(forDuration: 0.1), completion: {
                self.backgroundNode.removeAllActions()
                self.backgroundMaskNode.removeAllActions()
                self.backgroundMaskNode.run(SKAction.fadeOut(withDuration: 0.2))
            })
        })
        
        let gameEndDetails = fascinator.getGameEndDetails()
        saveSession(false, gameEndDetails: gameEndDetails)
        prepareStudyGameRatingPayload(gameEndDetails: gameEndDetails)

        scoreNode = createScoreScreen(logoColour!, gameEndDetails: gameEndDetails, size: scene!.size * 0.9, continueButton: okButton)
        scoreNode.name = "EndGameScoreNode"
        if !isStudyModeActive() {
            okButton.run(fadeIn, completion: {
                okButton.isUserInteractionEnabled = true
                okButton.enabled = true
                okButton.isHot = false
            })
        }
        
        infoGraphicsImageCycler.isHidden = true
        scoreNode.alpha = 0
        scoreNode.run(fadeIn)
        self.addChild(scoreNode)

        currentInfoCycler?.enabled = true
        
        state = .start
        
        fascinator.scoreDisplay.run(fadeOut)
        fascinator.timeDisplay.run(fadeOut)
        fascinator.livesDisplay.run(fadeOut)
        fascinator.fascinatorSKNode.run(fadeOut, completion: {
            if !self.fascinator.isPaused{
                self.fascinator.pauseImmediately()
            }
            self.fascinator.fascinatorSKNode.alpha = 1
            self.fascinator.fascinatorSKNode.isHidden = true
        })
    }
    
    func fadeOutFascinator(){
        if !fascinator.isPaused{
            fascinator.pauseImmediately()
        }
        fascinator.scoreDisplay.run(fadeOut)
        fascinator.timeDisplay.run(fadeOut)
        fascinator.livesDisplay.run(fadeOut)
        fascinator.fascinatorSKNode.run(fadeOut, completion: {
            self.fascinator.fascinatorSKNode.alpha = 1
            self.fascinator.fascinatorSKNode.isHidden = true
        })
        scoreNode?.run(fadeOut, completion: {
            self.scoreNode.removeFromParent()
            self.scoreNode = nil
            self.isShowingEndGameFlow = false
        })
        if infoGraphicsImageCycler.isHidden{
            infoGraphicsImageCycler.alpha = 0
            infoGraphicsImageCycler.isHidden = false
            infoGraphicsImageCycler.run(fadeIn)
        }
        let MPCGDGenome = loadedMPCGDGenomes[currentGameName]!
        changeBackground(MPCGDGenome, forceIt: true)
        menuNode?.run(self.fadeIn, completion: {
            self.logoImageCycler.enabled = true
        })
        
        let logoColour = getTextColourForMPCGDGenome(MPCGDGenome)
        changeLabelColour(logoImageCycler.selectedHKComponent, textColour: logoColour)
        
        //changeLogoPipsColour(logoColour)
        logoImageCycler.pipsNode.isHidden = false
        logoImageCycler.pipsNode.alpha = 0
        logoImageCycler.pipsNode.run(fadeIn)
        showInfoCycler()
    }
    
    func createScoreScreen(_ textColour: UIColor, gameEndDetails: Fascinator.GameEndDetails, size: CGSize, continueButton: HKButton? = nil) -> HKComponent{
        
        let scoreNode = HKComponent()
        let spacing = CGFloat(3)
        let endContentNode = SKNode()
        
        let wG = loadedMPCGDGenomes[currentGameName]!
        
        let (topText, changeBestTo) = EndGameTextGenerator.getEndGameText(MPCGDGenome: wG, fascinator: fascinator, gameEndDetails: gameEndDetails)
        
        let finishedNode = SKMultilineLabel(text: topText, size: size, pos: CGPoint(x: 0, y: 0), fontName: "Helvetica Neue Thin", altFontName: "Helvetica Neue Bold", fontSize: 22, fontColor: textColour, alignment: .center, shouldShowBorder : false, spacing: spacing)
        
        if gameEndDetails.gameIsWon!{
            finishedNode.position.y = 40
            let wIconNode = SKSpriteNode(imageNamed: "WIconDark")
            wIconNode.size = CGSize(width: 90, height: 90)
            wIconNode.position.y = 110
            endContentNode.addChild(wIconNode)
            let action = SKAction.rotate(byAngle: -CGFloat.pi * 18, duration: 7)
            wIconNode.run(action)
        }
        endContentNode.addChild(finishedNode)
        scoreNode.position = CGPoint(x: scene!.size.width/2, y: scene!.size.height/2)
        scoreNode.zPosition = 1000
        
        if changeBestTo != ""{
            let emptyImage = ImageUtils.getBlankImage(CGSize(width: 200, height: 50), colour: UIColor.clear)
            let resetButton = HKButton(image: emptyImage)
            let label = SKLabelNode(text: "Set \(changeBestTo) as best")
            label.fontColor = textColour
            label.fontName = "Helvetica Neue Thin"
            label.fontSize = 17
            resetButton.hkImage.imageNode.addChild(label)
            resetButton.isUserInteractionEnabled = true
            resetButton.zPosition = 1100
            resetButton.position = CGPoint(x: 0, y: -165)
            resetButton.onTapStartCode = {
                SessionHandler.clearSessions(gameID: self.currentGameName)
                self.showAlertNode(text: "Best set to: \(changeBestTo)")
                let fade = SKAction.fadeAlpha(to: 0.2, duration: 0.5)
                resetButton.run(fade, completion: {
                    resetButton.enabled = false
                })
                self.saveSession(false, gameEndDetails: gameEndDetails)
            }
            endContentNode.addChild(resetButton)
        }

        let shouldShowRating = pendingStudyGameRatingPayload != nil && isStudyModeActive()
        endContentNode.alpha = shouldShowRating ? 0 : 1
        endContentNode.name = "EndGameResultPanel"
        scoreNode.addChild(endContentNode)

        if shouldShowRating {
            var ratingPanel: SKNode! = nil
            ratingPanel = createStudyGameRatingPanel(textColour: textColour) { ratings in
                self.submitStudyGameRating(ratings: ratings)
                endContentNode.alpha = 0
                continueButton?.enabled = false
                continueButton?.isUserInteractionEnabled = false
                continueButton?.alpha = 0
                ratingPanel.run(self.fadeOut, completion: {
                    ratingPanel.removeFromParent()
                    endContentNode.run(self.fadeIn)
                    continueButton?.run(self.fadeIn, completion: {
                        continueButton?.isUserInteractionEnabled = true
                        continueButton?.enabled = true
                        continueButton?.isHot = false
                    })
                })
            }
            ratingPanel.name = "EndGameRatingPanel"
            scoreNode.addChild(ratingPanel)
        }
        
        return scoreNode
    }

    func handleGameRenamed(_ gameID: String, gamePackScreen: GamePackScreen, newName: String) {
        let oldDateString = gameID.components(separatedBy: "@")[1]
        let newGameID = newName + "@" + oldDateString
        let isLocked = isLockedHash[gameID]!
        
        
        guard let (genScreen, _) = getGeneratorScreen(currentGameName) else { return }
        genScreen.gameID = newGameID
        
        GameHandler.renameGame(gameID, newGameID: newGameID, genome: loadedMPCGDGenomes[currentGameName]!, packID: gamePackScreen.packID, isLocked: isLocked, userID: getUser().userID)
        //FIXME: Add tracking
        SessionHandler.renameGame(oldGameID: gameID, newGameID: newGameID)
        if let cycler = infoCyclers[currentGameName], cycler.hkComponents.indices.contains(0), let statsScreen = cycler.hkComponents[0] as? StatsScreen {
            statsScreen.reactToGameIDChange(newGameID: newGameID)
        } else {
            debugError("rename missing stats screen for \(currentGameName)")
        }
        let label = getGamePackComponent(newGameID, packID: gamePackScreen.packID)
        loadedMPCGDGenomes[newGameID] = loadedMPCGDGenomes[currentGameName]!
        loadedMPCGDGenomes.removeValue(forKey: currentGameName)
        gamePackScreen.handleRenamingOfGame(gameID, newID: newGameID, button: label)
        isLockedHash[newGameID] = isLocked
        isLockedHash.removeValue(forKey: currentGameName)
        currentGameName = newGameID
        infoCyclers[newGameID] = infoCyclers[gameID]
        infoCyclers.removeValue(forKey: gameID)
    }
    
    func putGamePackBack(_ gamePackScreen: GamePackScreen, genScreen: GeneratorScreen! = nil){
        
        infoGraphicsImageCycler.selectedHKComponent.run(fadeOut, completion: {
            let ind = self.infoGraphicsImageCycler.ids.index(of: self.infoGraphicsImageCycler.selectedID)!
            _ = self.infoGraphicsImageCycler.removeHKComponentWithID(self.infoGraphicsImageCycler.selectedID)
            //self.infoGraphicsImageCycler.addHKComponentAtIndex(gamePackScreen, id: gamePackScreen.packID, index: ind)
            _ = self.infoGraphicsImageCycler.cycleToComponent(gamePackScreen.packID)
            self.infoGraphicsImageCycler.selectedHKComponent.run(SKAction.fadeIn(withDuration: 0.2))
            _ = self.logoImageCycler.cycleToComponent(gamePackScreen.packID)
            gamePackScreen.hideOffscreenGameButtons()
            gamePackScreen.gameIDOnShow = nil
            //self.endGameInBackground()
            self.canPressPlay = false
            self.playButton.enabled = false
            self.playButton.run(SKAction.fadeAlpha(to: 0.2, duration: 0.25))
            //gamePackScreen.fadeIn()
            self.currentGamePack.helpTextNode.text = "Choose a game"
            self.currentGamePack.alpha = 0
            self.currentGamePack.resetTrayState()
            self.currentGamePack.run(self.fadeIn)
            self.fadeInfoButtonIn()
        })
    }

    fileprivate func addGamePacksLogo(){

        guard !allPackIDs.isEmpty else {
            print("No game packs configured")
            return
        }
        
        var logoImages: [HKImage] = []
        var infoGraphicCyclers: [HKImage] = []
        
        //FIXME: inserted session data loading, for lots of sessions this might take some time
        SessionHandler.sessions = SessionHandler.retrieveSessions()
        
        GamePackScreen.mainScene = self
        for pos in 0..<allPackIDs.count{
            let packID = allPackIDs[pos]
            let packAlias = PackAlias.fetch(packID)
            let packLogo = getDilatedLogoComponent(packAlias, colour: blackColour, heavyFirst: true)
            let packImage = HKImage(image: ImageUtils.getBlankImage(CGSize(width: 10, height: 10), colour: UIColor.clear))
            
            let packButton = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: 300, height: 45))
            packButton.isUserInteractionEnabled = false
            packButton.setScaleActionInterval(1...1.05)
            packImage.addChild(packButton)
            packButton.addChild(packLogo)
            
            let gamePack = getGamePackScreen(packID, onGameTapCode: handleGamesPackGameChoice)
            GamePackScreen.allGamePacks.append(gamePack)
            
            gamePack.packLogo = packLogo
            gamePack.MPCGDGenomeShowingInBackground = MPCGDGenome()
            gamePack.backgroundIsDark = false
            gamePack.logoColour = Colours.getColour(.black)
            if !gamePack.gameIDs.isEmpty{
                gamePack.MPCGDGenomeShowingInBackground = loadedMPCGDGenomes[gamePack.gameIDs[0]]!
                updateGamePackTitleColour(gamePack, genome: gamePack.MPCGDGenomeShowingInBackground)
                let choice = gamePack.MPCGDGenomeShowingInBackground.backgroundChoice
                let shade = gamePack.MPCGDGenomeShowingInBackground.dayNightCycle > 0 ? 0 : gamePack.MPCGDGenomeShowingInBackground.backgroundShade
                BackgroundTextureCache.request(choice, shade, completion: { [unowned self, unowned gamePack] texture in
                    DispatchQueue.main.async {
                        let textColour = texture.map { self.getTextColourForTexture($0, fallbackGenome: gamePack.MPCGDGenomeShowingInBackground) } ?? self.getTextColourForMPCGDGenome(gamePack.MPCGDGenomeShowingInBackground)
                        self.updateGamePackTitleColour(gamePack, genome: gamePack.MPCGDGenomeShowingInBackground, textColour: textColour)
                    }
                })
            }
            gamePack.id = packID
            gamePack.alias = packAlias
            gamePack.packButton = packButton
            
            logoImages.append(packImage)
            infoGraphicCyclers.append(gamePack)
            if pos == 0{
                currentGamePack = gamePack
            }
            gamePacks.append(gamePack)
            
            packButton.onTapStartCode = { [unowned self, unowned gamePack] () -> () in
                gamePack.packLogo.run(self.fadeOut)
                self.gameNameTextBox.heavyFirst = true
                self.gameNameTextBox.placeholder = gamePack.alias
                self.gameNameTextBox.alpha = 0
                self.gameNameTextBox.run(self.fadeIn)
                self.gameNameTextBox.reset()
                self.gameNameTextBox.setColour(gamePack.logoColour)
                self.textField.text = ""
                self.textFieldStartText = gamePack.alias
                self.textFieldCompletionHandler = { [unowned self, unowned gamePack] (newPackAlias: String) -> Void in
                    if newPackAlias != gamePack.alias {
                        gamePack.packLogo.removeFromParent()
                        gamePack.packLogo = self.getDilatedLogoComponent(newPackAlias, colour: gamePack.logoColour, heavyFirst: true)
                        gamePack.packButton.addChild(gamePack.packLogo)
                        gamePack.alias = newPackAlias
                        PackAlias.save(gamePack.id, alias: newPackAlias)
                    } else {
                        gamePack.packLogo.run(self.fadeIn)
                    }
                }
                self.textField.becomeFirstResponder()
            }
        }
        
        self.savedGamesStartSlot = loadedMPCGDGenomes.count
        
        guard let firstLogoImage = logoImages.first, let firstInfoGraphicCycler = infoGraphicCyclers.first else {
            print("No game pack UI components created")
            return
        }

        var widerLogoSize = firstLogoImage.size
        widerLogoSize.width = size.width
        widerLogoSize.height *= 16
        logoImageCycler = HKComponentCycler(hkComponents: logoImages, ids: allPackIDs, size: widerLogoSize, tapToCycle: false, waitAtEnd: TimeInterval(0.1))
        logoImageCycler.setZPositionTo(ZPositionConstants.logoNode)
        logoImageCycler.setPositionTo(CGPoint(x: size.width/2, y: size.height * logoYPos))
        logoImageCycler.imageChosenCode = { [unowned self] () -> () in
            self.loadRightGenome()
            guard self.gamePacks.indices.contains(self.logoImageCycler.imagePosition) else {
                self.debugError("logo cycler index invalid \(self.logoImageCycler.imagePosition)/\(self.gamePacks.count)")
                return
            }
            self.currentGamePack = self.gamePacks[self.logoImageCycler.imagePosition]
            
            // Game is showing
            
            if self.currentGamePack.gameIDOnShow != nil{
                self.currentGameName = self.currentGamePack.gameIDOnShow
                self.canPressPlay = true
                self.playButton.enabled = true
            }
            else{
                self.canPressPlay = false
                self.playButton.enabled = true
            }
        }

            logoImageCycler.movementStartedCode = { [unowned self] () -> () in
                self.handleSwipeToGame()
            }
    
        
        addChild(logoImageCycler)
        logoImageCycler.pipsNode.position.y += 51
        
        for p in gamePacks {
            logoImageCycler.liveTapComponents.append((p.packButton, p.packButton.parent! as! HKComponent))
        }

        var widerInfoGraphicsSize = firstInfoGraphicCycler.size
        widerInfoGraphicsSize.width = size.width
        infoGraphicsImageCycler = HKComponentCycler(hkComponents: infoGraphicCyclers, ids: allPackIDs, size: widerInfoGraphicsSize, tapToCycle: false, waitAtEnd: TimeInterval(0.1))
        infoGraphicsImageCycler.setZPositionTo(ZPositionConstants.logoNode)
        
        infoGraphicsImageCycler.pipsNode.isHidden = true
        
        logoImageCycler.twinnedCycler = infoGraphicsImageCycler
        
        infoGraphicsImageCycler.position = CGPoint(x: size.width/2, y: size.height * infoGraphicsY)
        menuNode?.addChild(infoGraphicsImageCycler)
        
        guard let firstPackID = allPackIDs.first else {
            debugError("no pack id available for cyclers")
            return
        }
        logoImageCycler.selectedID = firstPackID
        infoGraphicsImageCycler.selectedID = firstPackID
        infoGraphicsImageCycler.enabled = false
        infoGraphicsImageCycler.name = "dead one"
        
        logoImageCycler.onDragCode = { [unowned self] () -> () in
            self.endGameInBackground()
        }
    
        logoImageCycler.zPosition = 100
        infoGraphicsImageCycler.zPosition = 100
        
        if DeviceType.isIPad{
            logoImageCycler.pipsNode.position.y += 15
        }
    }
    
    func getInfoCycler(_ id: String) -> (HKImage, HKComponentCycler, StatsScreen?){
        let infoGraphic = HKImage(image: UIImage(named: "\(id)InfoGraphic") ?? UIImage(named: "BlankGraphic")!)
        infoGraphic.setScale(0.95)
        infoGraphic.position.y += 10
        let cropNode = SKCropNode()
        cropNode.maskNode = SKSpriteNode(imageNamed: "BlankGraphic")
        let ids = ["stats", "helptext", "infographic"]
        
        let helpText = HKImage(image: UIImage(named: "\(id)Strategy") ?? UIImage(named: "BlankGraphic")!)
        infoGraphic.name = "infographic"
        helpText.name = "helptext"
        let statsScreen = StatsScreen(gameID: id, wG: loadedMPCGDGenomes[currentGameName]!, size: infoGraphic.size)
        let components: [HKComponent] = [statsScreen, helpText, infoGraphic]
        let cycler = HKComponentCycler(hkComponents: components, ids: ids, size: infoGraphic.size,  tapToCycle: false, cropNode: cropNode, name: "\(id) cycler")
      //  cycler.liveSubComponents.append((statsScreen.barChart, statsScreen))
        cycler.pipsNode.position.y += infoPipsAddOn
        cycler.pipsNode.setScale(0.9)
        
        let base = HKImage(image: UIImage(named: "BlankGraphic")!)
        base.addChild(cycler)
        infoCyclers[id] = cycler
        cycler.name = "infoCycler: \(id)"
        _ = cycler.cycleToComponent("infographic")
        cycler.allow360 = false

        return (base, cycler, statsScreen)
    }
    
    func handleSwipeToGame(){
        guard gamePacks.indices.contains(logoImageCycler.nextSelectedIndex) else {
            debugError("next pack index invalid \(logoImageCycler.nextSelectedIndex)/\(gamePacks.count)")
            return
        }
        let nextGamePack = gamePacks[logoImageCycler.nextSelectedIndex]
        changeBackground(nextGamePack.MPCGDGenomeShowingInBackground)
        if nextGamePack.gameIDOnShow != nil{
            MPCGDAudioPlayer.handleGenomeChange(MPCGDGenome: nextGamePack.MPCGDGenomeShowingInBackground)
        }
        changeLogoPipsColour(nextGamePack.logoColour)
        changeSettingsColours(nextGamePack.MPCGDGenomeShowingInBackground)
        if nextGamePack.gameIDOnShow != nil {
            self.playButton.run(fadeIn)
            fadeInfoButtonOut()
        } else {
            playButton.run(SKAction.fadeAlpha(to: 0.2, duration: 0.2))
            fadeInfoButtonIn()
        }
    }
    
    func handleBackgroundChange(_ genScreen: GeneratorScreen, hasMoved: Bool){
        let mpcgdGenome = genScreen.liveMPCGDGenome
        if mpcgdGenome.dayNightCycle != oldDayNightChoice ||
            oldBackgroundChoice != mpcgdGenome.backgroundChoice || oldBackgroundShade != mpcgdGenome.backgroundShade{
            let wG = MPCGDGenome()
            wG.backgroundChoice = mpcgdGenome.backgroundChoice
            wG.backgroundShade = mpcgdGenome.backgroundShade
            changeBackground(mpcgdGenome)
            currentGamePack.MPCGDGenomeShowingInBackground = mpcgdGenome
            updateGamePackTitleColour(currentGamePack, genome: mpcgdGenome)
            changeLogoPipsColour(currentGamePack.logoColour)
            changeSettingsColours(mpcgdGenome)
            changeInfoColours(mpcgdGenome)
            let newButton = getGamePackComponent(currentGameName, packID: currentGamePack.packID, overrideMPCGDGenome: mpcgdGenome)
            currentGamePack.changeShowingGameNameColour(newButton)
        }
    }
    
    func isBackgroundDark(_ MPCGDGenome: MPCGDGenome) -> Bool{
        let shade = MPCGDGenome.dayNightCycle > 0 ? cycleBackgroundShade : MPCGDGenome.backgroundShade
        if MainScene.backgroundIDs.indices.contains(MPCGDGenome.backgroundChoice), (0..<9).contains(shade), let isDark = BackgroundTextureCache.isBackgroundDark(choice: MPCGDGenome.backgroundChoice, shade: shade) {
            return isDark
        }
        return MPCGDGenome.dayNightCycle == 0 && MPCGDGenome.backgroundShade > 4
    }
    
    func setupBackgroundAndMaskNode(){
        backgroundNode.zPosition = -10
        backgroundNode.position = size.centrePoint()
        backgroundNode.size = DeviceType.isIPad ? size : CGSize(width: size.height * 3/4, height: size.height)
        backgroundMaskNode.zPosition = 0
        backgroundMaskNode.position = size.centrePoint()
        backgroundMaskNode.size = backgroundNode.size
        addChild(backgroundMaskNode)
        addChild(backgroundNode)
    }
    
    func getTextColourForMPCGDGenome(_ MPCGDGenome: MPCGDGenome) -> UIColor{
        return isBackgroundDark(MPCGDGenome) ? Colours.getColour(.antiqueWhite) : Colours.getColour(.black)
    }

    func getGameplayTextColour(_ MPCGDGenome: MPCGDGenome) -> UIColor {
        if let texture = backgroundNode.texture {
            return getTextColourForTexture(texture, fallbackGenome: MPCGDGenome)
        }
        return getTextColourForMPCGDGenome(MPCGDGenome)
    }

    func updateGameplayTextColour(_ MPCGDGenome: MPCGDGenome) {
        guard fascinator != nil else { return }
        let textColour = getGameplayTextColour(MPCGDGenome)
        fascinator.scoreColour = textColour
        changeLabelColour(fascinator.timeDisplay, textColour: textColour)
        changeLabelColour(fascinator.scoreDisplay, textColour: textColour)
        changeLabelColour(fascinator.livesDisplay, textColour: textColour)
    }
    
    func changeInfoColours(_ MPCGDGenome: MPCGDGenome){
        let backgroundIsDark = isBackgroundDark(MPCGDGenome)
        if aboutNode.children.count > 0{
            aboutNode.removeAllChildren()
        }
        let aboutImageName = backgroundIsDark ? "AboutLight" : "AboutDark"
        let aboutImage = UIImage(named: aboutImageName)!
        let image = SKSpriteNode(texture: SKTexture(cgImage: aboutImage.cgImage!))
        image.size = self.size
        image.position = CGPoint(x: scene!.size.width/2, y: scene!.size.height * 0.38)
        image.xScale = DeviceType.isIPad ? 3.0 / 4.0 : 1.0
        aboutNode.addChild(image)
        aboutNode.zPosition = 10
        let colour = getTextColourForMPCGDGenome(MPCGDGenome)
        (aboutButton.children[1] as! SKLabelNode).fontColor = colour
        (creditsButton.children[1] as! SKLabelNode).fontColor = colour
        
        for child in creditNode.children{
            changeLabelColour(child, textColour: colour)
        }
    }
    
    func changeSettingsColours(_ MPCGDGenome: MPCGDGenome){
        let colour = getTextColourForMPCGDGenome(MPCGDGenome)
        let backgroundIsDark = isBackgroundDark(MPCGDGenome)
        changeLabelColour(iPadLabel, textColour: colour)
        changeLabelColour(iPhoneLabel, textColour: colour)
        changeLabelColour(testGameLabel, textColour: colour)
        musicVolumeSlider.changeColours(colour)
        sfxSlider.changeColours(colour)
        let lhTextureName = (backgroundIsDark) ? "LowVolumeIconWhite" : "LowVolumeIcon"
        let rhTextureName = (backgroundIsDark) ? "HighVolumeIconWhite" : "HighVolumeIcon"
        musicVolumeSlider.lhImageNode.texture = SKTexture(imageNamed: lhTextureName)
        musicVolumeSlider.rhImageNode.texture = SKTexture(imageNamed: rhTextureName)
        sfxSlider.lhImageNode.texture = SKTexture(imageNamed: lhTextureName)
        sfxSlider.rhImageNode.texture = SKTexture(imageNamed: rhTextureName)
        let iPhoneImageName = (backgroundIsDark) ? "IPhoneIconLight" : "IPhoneIconDark"
        iPhoneButton.hkImage.imageNode.texture = SKTexture(imageNamed: iPhoneImageName)
        let iPadImageName = (backgroundIsDark) ? "IPadIconLight" : "IPadIconDark"
        iPadButton.hkImage.imageNode.texture = SKTexture(imageNamed: iPadImageName)
        let tickImageName = (backgroundIsDark) ? "DeviceTickLight" : "DeviceTickDark"
        deviceTickNode.texture = SKTexture(imageNamed: tickImageName)
    }

    class BackgroundTextureShadeCache {
        static let maxShades = 9
        static var paused = false

        struct Entry {
            let choice: Int
            let texture: SKTexture?
            init(_ choice: Int, _ texture: SKTexture?) {
                self.choice = choice
                self.texture = texture
            }
        }
        
        static var entries: [Entry] = Array<Entry>(repeatElement(Entry(-1, nil), count: maxShades))
        static var pending: [Int] = []
        static var requests: Int = 0

        static func update(MPCGDGenome wg: MPCGDGenome) {
            guard paused == false else { return }
            
            let choice = wg.backgroundChoice
            let cycle = wg.dayNightCycle > 0
            let shade = cycle ? 0 : wg.backgroundShade
            
            pending.removeAll()
            for i in 0..<maxShades {
                if !cycle && i != shade {
                    continue
                }
                if entries[i].choice != choice {
                    pending.insert(i, at: 0)
                }
            }
            
            if pending.count > 0 && requests < 1 {
                //print("Choice #\(choice) needs to fetch background shades: \(pending)")

                let shade = pending.popLast()!
                entries[shade] = Entry(choice, nil)
                requests += 1

                BackgroundTextureCache.request(choice, shade, completion: { (texture: SKTexture?) in
                    DispatchQueue.main.async {
                        //print("Got choice=\(choice), shade=\(shade)")
                        if wg.backgroundChoice == choice {
                            entries[shade] = Entry(choice, texture)
                        }
                        requests -= 1
                    }
                })
            }
        }
    }

    func restartBackgroundCycle(_ gameTimeLeft: CGFloat, nextShadePos: Int, resetBackground: Bool){
        backgroundNode.removeAllActions()
        backgroundMaskNode.removeAllActions()
        let MPCGDGenome = loadedMPCGDGenomes[currentGameName]!

        if resetBackground{
            changeBackground(MPCGDGenome, forceIt: true)
        }
        if MPCGDGenome.dayNightCycle == 0{
            return
        }

        guard MainScene.backgroundIDs.indices.contains(MPCGDGenome.backgroundChoice) else {
            return
        }

        let backgrounds = MPCGDGenome.dayNightCycle == 1 ? [1, 2, 3, 4, 5, 6, 7, 8] : [1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 5, 4, 3, 2, 1, 0]
        let numChanges = CGFloat(backgrounds.count - nextShadePos + 1)
        let durationOfEachBackground = gameTimeLeft/numChanges
        let fadeDuration = min(1, durationOfEachBackground/2)
        let preFadeTime = TimeInterval(durationOfEachBackground - fadeDuration)
        
        let imageStem = "\(MainScene.backgroundIDs[MPCGDGenome.backgroundChoice])"
        currentParticleEmitterBackgroundNum = MPCGDGenome.backgroundChoice
        currentParticleEmitterBackgroundShade = nextShadePos - 1
        if nextShadePos < backgrounds.count{
            cycleBackgroundShade = 0
            cycleBackgroundShadePos = 0
            cycleBackground(backgrounds, imageStem: imageStem, nextShadePos: nextShadePos, preFadeTime: preFadeTime, fadeDuration: TimeInterval(fadeDuration))
        }
    }

    func cycleBackground(_ backgrounds: [Int], imageStem: String, nextShadePos: Int, preFadeTime: TimeInterval, fadeDuration: TimeInterval){
        if nextShadePos < backgrounds.count{
            let nextBackgroundIndex = backgrounds[nextShadePos]
            let f = SKAction.fadeOut(withDuration: fadeDuration)
            let wG = MPCGDGenome()
            wG.backgroundShade = backgrounds[nextShadePos]
            wG.backgroundChoice = loadedMPCGDGenomes[currentGameName]!.backgroundChoice
            if fadeDuration > 0.2{
                backgroundNode.run(SKAction.wait(forDuration: preFadeTime), completion: {
                    self.backgroundMaskNode.texture = self.backgroundNode.texture
                    if let t = BackgroundTextureShadeCache.entries[wG.backgroundShade].texture {
                        self.backgroundNode.texture = t
                    }
                    self.backgroundMaskNode.alpha = 1
                    self.backgroundMaskNode.run(f, completion: {
                        self.cycleBackground(backgrounds, imageStem: imageStem, nextShadePos: nextShadePos + 1, preFadeTime: preFadeTime, fadeDuration: fadeDuration)
                        self.cycleBackgroundShade = backgrounds[nextShadePos]
                        self.cycleBackgroundShadePos = nextShadePos
                    })
                    
                    self.updateGameplayTextColour(wG)
                })
            }
            else{
                backgroundNode.run(SKAction.wait(forDuration: preFadeTime + fadeDuration), completion: {
                    if let t = BackgroundTextureShadeCache.entries[nextBackgroundIndex].texture {
                        self.backgroundNode.texture = t
                    }
                    self.cycleBackgroundShade = backgrounds[nextShadePos]
                    self.cycleBackgroundShadePos = nextShadePos
                    self.updateGameplayTextColour(wG)
                    self.cycleBackground(backgrounds, imageStem: imageStem, nextShadePos: nextShadePos + 1, preFadeTime: preFadeTime, fadeDuration: fadeDuration)
                })
            }
        }
    }

    func loadBackgroundForSplashScreenFade(_ MPCGDGenome: MPCGDGenome) {
        backgroundNode.removeAllActions()
        backgroundMaskNode.removeAllActions()
        oldBackgroundChoice = MPCGDGenome.backgroundChoice
        oldBackgroundShade = MPCGDGenome.backgroundShade
        backgroundMaskNode.texture = backgroundNode.texture
        backgroundMaskNode.alpha = 1
        let choice = MPCGDGenome.backgroundChoice
        let shade = MPCGDGenome.dayNightCycle > 0 ? 0 : MPCGDGenome.backgroundShade
        
        BackgroundTextureCache.request(choice, shade, completion: { (texture: SKTexture?) in
            DispatchQueue.main.async {
                self.backgroundNode.texture = texture
                self.updateBackgroundTintedTextColour()
            }
        })
        let f = SKAction.fadeOut(withDuration: 0.5)
        self.backgroundMaskNode.run(f)
//        self.changeBackgroundParticleEmitter(MPCGDGenome)
    }
    
    func changeBackground(_ MPCGDGenome: MPCGDGenome, forceIt: Bool = false){
        if forceIt || MPCGDGenome.dayNightCycle != oldDayNightChoice || MPCGDGenome.backgroundChoice != oldBackgroundChoice || MPCGDGenome.backgroundShade != oldBackgroundShade{
            backgroundNode.removeAllActions()
            backgroundMaskNode.removeAllActions()
            oldBackgroundChoice = MPCGDGenome.backgroundChoice
            oldBackgroundShade = MPCGDGenome.backgroundShade
            oldDayNightChoice = MPCGDGenome.dayNightCycle
            backgroundMaskNode.texture = backgroundNode.texture
            backgroundMaskNode.alpha = 1

            let choice = MPCGDGenome.backgroundChoice
            let shade = MPCGDGenome.dayNightCycle > 0 ? 0 : MPCGDGenome.backgroundShade
            BackgroundTextureShadeCache.paused = true


            BackgroundTextureCache.request(choice, shade, completion: { (texture: SKTexture?) in
                DispatchQueue.main.async {
                    //print(">>> SWITCHED TO BACKGROUND: choice=\(choice), shade=\(shade), \(debugBackgroundName)")
                    self.backgroundNode.texture = texture
                    self.updateBackgroundTintedTextColour()
                    self.updateGameplayTextColour(MPCGDGenome)
                    if let currentGamePack = self.currentGamePack, self.oldBackgroundChoice == choice && (self.oldDayNightChoice > 0 || self.oldBackgroundShade == shade) {
                        let textColour = texture.map { self.getTextColourForTexture($0, fallbackGenome: MPCGDGenome) } ?? self.getTextColourForMPCGDGenome(MPCGDGenome)
                        currentGamePack.logoColour = textColour
                        if let gameLogo = currentGamePack.gameLogo {
                            self.changeLogoColour(textColour, logo: gameLogo)
                        }
                        if let packLogo = currentGamePack.packLogo {
                            self.changeLogoColour(textColour, logo: packLogo)
                        }
                        if let logoImageCycler = self.logoImageCycler {
                            self.changeLogoPipsColour(textColour)
                            if let selectedHKComponent = logoImageCycler.selectedHKComponent {
                                self.changeLabelColour(selectedHKComponent, textColour: textColour)
                            }
                        }
                    }
                    let f = SKAction.fadeOut(withDuration: 0.5)
                    self.backgroundMaskNode.run(f)
                    BackgroundTextureShadeCache.paused = false
                }
            })
        }
    }
    
    func changeLogoColour(_ newColour: UIColor, logo: HKComponent){
        changeLabelColour(logo, textColour: newColour)
    }

    func updateGamePackTitleColour(_ gamePack: GamePackScreen, genome: MPCGDGenome, textColour: UIColor? = nil) {
        let textColour = textColour ?? getTextColourForMPCGDGenome(genome)
        gamePack.backgroundIsDark = isBackgroundDark(genome)
        gamePack.logoColour = textColour
        if let packLogo = gamePack.packLogo {
            setLabelColour(packLogo, textColour: textColour)
        }
        if let gameLogo = gamePack.gameLogo {
            setLabelColour(gameLogo, textColour: textColour)
        }
    }

    func getTextColourForTexture(_ texture: SKTexture, fallbackGenome: MPCGDGenome) -> UIColor {
        return getTextColourForImage(UIImage(cgImage: texture.cgImage()), fallbackGenome: fallbackGenome)
    }

    func getTextColourForCurrentBackground(fallbackGenome: MPCGDGenome? = nil) -> UIColor {
        if let texture = backgroundNode.texture, let isDark = BackgroundTextureCache.isImageDark(UIImage(cgImage: texture.cgImage())) {
            return isDark ? Colours.getColour(.antiqueWhite) : Colours.getColour(.black)
        }
        if let fallbackGenome = fallbackGenome {
            return getTextColourForMPCGDGenome(fallbackGenome)
        }
        return Colours.getColour(.black)
    }

    func updateBackgroundTintedTextColour() {
        let textColour = getTextColourForCurrentBackground()
        enumerateChildNodes(withName: "//\(backgroundTintedTextNodeName)") { node, _ in
            self.setLabelColour(node, textColour: textColour)
        }
    }

    func updateStudyChoiceTextColour() {
        updateBackgroundTintedTextColour()
    }

    func getTextColourForImage(_ image: UIImage, fallbackGenome: MPCGDGenome) -> UIColor {
        if let isDark = BackgroundTextureCache.isImageDark(image) {
            return isDark ? Colours.getColour(.antiqueWhite) : Colours.getColour(.black)
        }
        return getTextColourForMPCGDGenome(fallbackGenome)
    }

    func setLabelColour(_ node: SKNode, textColour: UIColor) {
        if let labelNode = node as? SKLabelNode {
            labelNode.fontColor = textColour
        }
        for child in node.children {
            setLabelColour(child, textColour: textColour)
        }
    }
    
    func changeLogoPipsColour(_ newColour: UIColor){
        logoImageCycler.animatePipColourChange(newColour.withAlphaComponent(0.8), unselectedColour: newColour.withAlphaComponent(0.2), duration: 0.5)
    }
    func changeInfoGraphicsPipsColour(_ newColour: UIColor, generatorScreenMoved: Bool){
        /*
        let cycler = infoCyclers[currentGameName]!
        cycler.animatePipColourChange(newColour.withAlphaComponent(0.8), unselectedColour: newColour.withAlphaComponent(0.2), duration: 0.5, generatorScreenMoved: generatorScreenMoved)
 */
    }
    
    func changeLabelColour(_ node: SKNode, textColour: UIColor){
        if node is SKLabelNode{
            changeColourForLabelNode(node as! SKLabelNode, toColour: textColour, withDuration: 0.5)
        }
        else{
            for c in node.children{
                changeLabelColour(c, textColour: textColour)
            }
        }
    }
    func changeColourForLabelNode(_ labelNode: SKLabelNode, toColour: UIColor, withDuration: TimeInterval) {
        
        if labelNode.fontColor == toColour{
            return
        }
        
        let (r1, g1, b1, _) = labelNode.fontColor!.getRGBA()
        let (r2, g2, b2, _) = toColour.getRGBA()

        labelNode.run(SKAction.customAction(withDuration: withDuration, actionBlock: {
            node, elapsedTime in
            let frac = CGFloat(elapsedTime / (CGFloat(withDuration)))
            let red = r1 + ((r2 - r1) * frac)
            let green = g1 + ((g2 - g1) * frac)
            let blue = b1 + ((b2 - b1) * frac)
            labelNode.fontColor = UIColor(red: red, green: green, blue: blue, alpha: 1)
        }))
    }
    
    override func touchesBegan(_ touchPoint: CGPoint) {
        if let fascinator = fascinator, fascinator.wantsTouchesFromUser() {
            // Pass the touch to the fascinator
            fascinator.touchesBegan(touchPoint)
        }
    }
    
    override func touchesDragged(_ touchPoint: CGPoint, clampedDragVector: CGVector, dragVector: CGVector) {
        if let fascinator = fascinator, fascinator.wantsTouchesFromUser() {
            // Pass the touch to the fascinator
            fascinator.touchesDragged(touchPoint, clampedDragVector: clampedDragVector, dragVector: dragVector)
        }
    }
    
    override func touchesEnded(_ touchPoint: CGPoint) {
        if let fascinator = fascinator, fascinator.wantsTouchesFromUser() {
            fascinator.touchesEnded(touchPoint)
        }
    }
    
    func handleMusicVolumeChange(){
        let v = clamp(value: Float(musicVolumeSlider.value), lower: 0.0, upper: 1.0)
        MPCGDAudio.setMasterStreamVolume(to: v, duration: 0.2)
    }
    
    func handleSFXVolumeChange(){
        MPCGDAudio.masterSoundVolume = clamp(value: sfxSlider.value, lower: 0.0, upper: 1.0)
        MPCGDAudio.playSound(path: MPCGDSounds.bounce)
    }

    func formatServerDateTime(_ timestamp: TimeInterval) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "ddMMyy HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: timestamp))
    }

    func rememberGenomeSnapshot(gameID: String, genome: MPCGDGenome) {
        if let chromosome = genome.asJSONDictionary() {
            lastGenomeSnapshotByGame[gameID] = chromosome
        }
    }

    func recordDesignGenomeModification(gameID: String, alteredGenome: MPCGDGenome) {
        guard isStudyModeActive(), let newChromosome = alteredGenome.asJSONDictionary() else {
            debugLog("design mod skipped study=\(isStudyModeActive())")
            return
        }
        guard let oldChromosome = lastGenomeSnapshotByGame[gameID] else {
            lastGenomeSnapshotByGame[gameID] = newChromosome
            debugLog("design snapshot initialized \(gameID)")
            return
        }

        for gene in Array(Set(oldChromosome.keys).union(newChromosome.keys)).sorted() {
            guard let oldValue = oldChromosome[gene], let newValue = newChromosome[gene], oldValue != newValue else { continue }
            if pendingDesignModificationStartTimeByGame[gameID] == nil {
                pendingDesignModificationStartTimeByGame[gameID] = Date().timeIntervalSince1970
            }
            var changes = pendingDesignModificationChangesByGame[gameID] ?? [:]
            let firstOldValue = changes[gene]?.oldValue ?? oldValue
            if firstOldValue == newValue {
                changes.removeValue(forKey: gene)
            } else {
                changes[gene] = (oldValue: firstOldValue, newValue: newValue)
            }
            if changes.count > 0 {
                pendingDesignModificationChangesByGame[gameID] = changes
            } else {
                pendingDesignModificationChangesByGame.removeValue(forKey: gameID)
                pendingDesignModificationStartTimeByGame.removeValue(forKey: gameID)
            }
        }

        lastGenomeSnapshotByGame[gameID] = newChromosome
        let changeCount = pendingDesignModificationChangesByGame[gameID]?.count ?? 0
        if changeCount > 0 {
            debugLog("design mods pending \(changeCount) for \(gameID)")
        }
    }

    func sendPendingDesignModificationsForPlay() {
        let gameID = currentGameName
        if let (genScreen, _) = getGeneratorScreen(gameID) {
            recordDesignGenomeModification(gameID: gameID, alteredGenome: genScreen.liveMPCGDGenome)
        }

        guard isStudyModeActive(),
              let modificationStartTime = pendingDesignModificationStartTimeByGame[gameID],
              let pendingChanges = pendingDesignModificationChangesByGame[gameID],
              pendingChanges.count > 0 else {
            debugLog("no design mods to queue for \(gameID)")
            return
        }

        let changes = pendingChanges.keys.sorted().map { gene in
            let change = pendingChanges[gene]!
            return ["gene": gene, "oldValue": change.oldValue, "newValue": change.newValue] as [String : Any]
        }

        var payload: Dictionary<String, Any> = [:]
        payload["interaction"] = "design_modifications"
        payload["gameID"] = gameID
        payload["modificationStartTime"] = formatServerDateTime(modificationStartTime)
        payload["modificationEndTime"] = formatServerDateTime(Date().timeIntervalSince1970)
        payload["changes"] = changes
        db_client?.sendDesignPath(dataDict: payload)
        debugLog("design mods queued changes=\(changes.count) backlog=\(db_client?.pendingBacklogCount() ?? -1)")

        pendingDesignModificationStartTimeByGame.removeValue(forKey: gameID)
        pendingDesignModificationChangesByGame.removeValue(forKey: gameID)
        if let genome = loadedMPCGDGenomes[gameID] {
            rememberGenomeSnapshot(gameID: gameID, genome: genome)
        }
    }
    
    func handlePlayTap(){
        if canPressPlay{
            sendPendingDesignModificationsForPlay()
            restartAfterTutorial(true)
        }
    }
    
    func startOver(){
        saveSession(true, gameEndDetails: fascinator.getGameEndDetails())
        menuNode?.run(self.fadeOut)
        pauseNode.run(fadeOut)
        logoImageCycler.run(self.fadeOut, completion: {
            self.showLetterBox({
                self.startGame(false)
            })
        })
    }
    
    func keepGoing(){
        view!.isPaused = false
        fascinator.artImageNode.run(fadeIn)
        fascinatorNode.run(fadeIn)
        pauseNode.run(fadeOut)
        self.menuNode?.run(self.fadeOut, completion: {
            self.showLetterBox({
                self.fascinator.releaseFromPause()
                self.state = .playing
                self.restartBackgroundCycle(CGFloat(self.fascinator.timeLeft), nextShadePos: self.cycleBackgroundShadePos + 1, resetBackground: false)
            })
            self.menuNode?.isHidden = true
            self.menuNode?.alpha = 1
            self.fascinator.timeDisplay.run(self.fadeIn)
            let wG = self.loadedMPCGDGenomes[self.currentGameName]!
            if self.fascinator.positiveScoresPossible{
                self.fascinator.scoreDisplay.run(self.fadeIn)
            }
            if wG.numLives > 0{
                self.fascinator.livesDisplay.run(self.fadeIn)
            }
        })
        self.logoImageCycler.run(self.fadeOut)
    }

    func saveSession(_ quit: Bool, gameEndDetails: Fascinator.GameEndDetails) {
        debugLog("saveSession quit=\(quit) game=\(currentGameName)")
        let wasWon = (quit == true) ? false : gameEndDetails.gameIsWon
        
        let session = Session(date: Date(), level: currentGameName, user: getUser().userID, elapsedTime: gameEndDetails.currentTimeElapsed, score: fascinator.score, quit: quit, wasWon: wasWon!)
        
        SessionHandler.saveSession(session)
        SessionHandler.sessions.append(session)
        
        if let cycler = infoCyclers[currentGameName],
           cycler.hkComponents.indices.contains(0),
           let statsScreen = cycler.hkComponents[0] as? StatsScreen,
           let genome = loadedMPCGDGenomes[currentGameName] {
            statsScreen.refresh(gameID: currentGameName, wG: genome)
        } else {
            debugError("missing stats screen for \(currentGameName)")
        }
        
        if !quit{
            currentGamePack?.handlePotentialBestChange(gameID: currentGameName)
        }
    }

    func prepareStudyGameRatingPayload(gameEndDetails: Fascinator.GameEndDetails) {
        pendingStudyGameRatingPayload = nil
        guard isStudyModeActive(), let playedGenome = loadedMPCGDGenomes[currentGameName] else {
            debugLog("rating payload skipped study=\(isStudyModeActive()) game=\(currentGameName)")
            return
        }
        guard let chromosome = playedGenome.asJSONDictionary() else {
            print("Could not encode played chromosome for study rating")
            return
        }

        var payload: Dictionary<String, Any> = [:]
        payload["interaction"] = "game_rating"
        payload["gameID"] = currentGameName
        payload["chromosome"] = chromosome
        payload["chromosomeBase64"] = playedGenome.encodeAsBase64() ?? ""
        payload["won"] = gameEndDetails.gameIsWon ?? false
        payload["time"] = gameEndDetails.currentTimeElapsed ?? 0
        payload["score"] = gameEndDetails.currentScore ?? fascinator.score
        pendingStudyGameRatingPayload = payload
        debugLog("rating payload ready game=\(currentGameName)")
    }

    func submitStudyGameRating(ratings: Dictionary<String, Int>) {
        if var payload = pendingStudyGameRatingPayload {
            payload["challenge"] = ratings["Challenge"] ?? 4
            payload["creativity"] = ratings["Creativity"] ?? 4
            payload["enjoyment"] = ratings["Enjoyment"] ?? 4
            payload["visual_appeal"] = ratings["Visual Appeal"] ?? 4
            db_client?.sendDesignPath(dataDict: payload)
            debugLog("rating payload queued backlog=\(db_client?.pendingBacklogCount() ?? -1)")
        } else {
            debugError("rating submit with no payload")
        }
        pendingStudyGameRatingPayload = nil
    }
    
    func handleSettingsTap(){
        self.view!.isPaused = false
        setMenuButtonsUserInteractionEnabled(false)
        //self.infoGraphicsImageCycler.hidden = true
        settingsNode.run(fadeIn)
        self.infoGraphicsImageCycler.run(fadeOut, completion: {
            HKDisableUserInteractions = false
            self.infoGraphicsImageCycler.isHidden = true
            
        })
        logoImageCycler.enabled = false
        logoImageCycler.run(fadeOut)
        settingsButton.run(fadeOut)
        self.state = .settings
    }
    
    func handleBackTap() {
        self.tapAt(CGPoint.zero)
    }
    
    func handleInfoTap(){
        self.view!.isPaused = false
        setMenuButtonsUserInteractionEnabled(false)
        infoNode.alpha = 0
        aboutNode!.alpha = 0
        creditNode!.alpha = 0
        (aboutButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Heavy"
        (creditsButton.children[1] as! SKLabelNode).fontName = "Dolce Vita Light"
        aboutNode.run(fadeIn)
        infoNode.run(fadeIn)
        menuNode?.run(fadeOut, completion: {
            self.infoGraphicsImageCycler.isHidden = true
            HKDisableUserInteractions = false
        })
        settingsNode.run(fadeOut)
        logoImageCycler.enabled = false
        logoImageCycler.run(fadeOut)
        self.state = .about
    }
    
    func handleQuitButtonTapped(){
        endGameInBackground()
    }
    
    func endGameInBackground(){
        autoreleasepool{
        if state == .paused{
            self.view!.isPaused = false
            self.settingsButton.alpha = 0
     //       self.settingsButton.isHidden = false
            self.settingsButton.run(fadeIn)
            self.infoButton.alpha = 0
            self.infoButton.isHidden = false
            self.infoButton.run(SKAction.fadeAlpha(to: self.infoButtonMinAlpha, duration: 0.4))
            self.playButton.alpha = 0
            self.playButton.isHidden = false
            self.playButton.run(fadeIn)
            for button in [keepGoingButton, startOverButton, quitThisButton]{
                button?.run(fadeOut, completion: {
                    button?.alpha = 1
                    button?.isHidden = true
                })
            }
            self.logoImageCycler.enabled = true
            self.logoImageCycler.pipsNode.isHidden = false
            self.logoImageCycler.pipsNode.alpha = 0
            self.logoImageCycler.pipsNode.run(self.fadeIn)
            state = .menu
            saveSession(true, gameEndDetails: fascinator.getGameEndDetails())
            infoCyclers[currentGameName]?.enabled = true
            fascinatorNode.run(fadeOut, completion: {
                self.fascinator.onQuitMemoryCleanup()
            })
            pauseNode.run(fadeOut)
            
            backgroundNode.removeAllActions()
            backgroundMaskNode.removeAllActions()
            

            let MPCGDGenome = loadedMPCGDGenomes[currentGameName]!
            changeBackground(MPCGDGenome, forceIt: true)
            currentGamePack.logoColour = getTextColourForCurrentBackground(fallbackGenome: MPCGDGenome)
            
            changeLogoColour(currentGamePack.logoColour, logo: currentGamePack.gameLogo)
            changeLogoColour(currentGamePack.logoColour, logo: currentGamePack.packLogo)
            changeLogoPipsColour(currentGamePack.logoColour)
            
     //       changeInfoGraphicsPipsColour(currentGamePack.logoColour, generatorScreenMoved: false)
        }
        } // autoreleasepool
    }
    
    func loadRightGenome(){
        autoreleasepool {
            let MPCGDGenome = loadedMPCGDGenomes[currentGameName]
            fascinator.chromosome = GameplayChromosome(stringRepresentation: LISGenomeString)
            MPCGDGenome?.applyModifications(fascinator, screenSize: size)
            // Note mjn 5/2025:
            // Line below used to clear the playtester on new game load.
            // May want to add something here if we want to reinitialize the playtester on new games.
            //fascinator.playtester = nil
        }
    }
    
    func showTutorial(_ tutorialNum: Int){
        if tutorialNode != nil{
            isAnimatingTutorial = true
            tutorialNode.run(flyIn, completion: {
                self.tutorialNode.removeFromParent()
                self.addTutorialNode(tutorialNum)
                self.isAnimatingTutorial = false
            })
        }
        else{
            addTutorialNode(tutorialNum)
        }
    }
    
    func addTutorialNode(_ tutorialNum: Int){
        isAnimatingTutorial = true
        fascinator.artImageNode.alpha = 0
        for ball in fascinator.balls{
            ball.node.alpha = 0
            ball.unstickFromPlace()
        }
        fascinator.timeDisplay.alpha = 0
        fascinator.scoreDisplay.alpha = 0
        fascinator.livesDisplay.alpha = 0
        menuNode?.run(fadeOut)
  //      backGround.runAction(fadeOut)
        if tutorialNode != nil{
            tutorialNode.removeFromParent()
        }
        if hideTutorialNode != nil{
            hideTutorialNode.removeFromParent()
        }
        state = .tutorial
        let yPositions = [100, 3, -80]
        showingTutorial = tutorialNum
        let tutorialInfoNode = HKImage(image: UIImage(named: "\(currentGameName)Strategy") ?? UIImage(named: "BlankGraphic")!)
        let cropNode = SKCropNode()
        let tutSize = CGSize(width: tutorialInfoNode.imageNode.size.width, height: tutorialInfoNode.imageNode.size.height * 0.3)
        cropNode.maskNode = SKSpriteNode(texture: SKTexture(cgImage: ImageUtils.getBlankImage(tutSize, colour: UIColor.red).cgImage!))
        tutorialInfoNode.position = CGPoint(x: 0, y: CGFloat(yPositions[tutorialNum]))
        cropNode.addChild(tutorialInfoNode)
        tutorialNode = SKNode()
        tutorialNode.addChild(cropNode)
        addChild(tutorialNode)
        tutorialNode.alpha = (tutorialNum == 0 ? 0 : 1)
        tutorialNode.position = CGPoint(x: (tutorialNum == 0 ? scene!.size.width/2 : scene!.size.width * 1.5), y: scene!.size.height/2)
        tutorialNode.run(tutorialNum == 0 ? fadeIn : flyIn, completion:{
                self.isAnimatingTutorial = false
            })
        
        if tutorialNum == 2{
            let font = UIFontCache(name: "HelveticaNeue-Thin", size: 25)
            hideTutorialNode = SKLabelNode(font, Colours.getColour(.black), text: "◎ Hide hints forever")
            addChild(hideTutorialNode)
            hideTutorialNode.position = CGPoint(x: scene!.size.width/2, y: 180)
            hideTutorialNode.alpha = 0
            hideTutorialNode.run(SKAction.sequence([SKAction.wait(forDuration: 0.3), fadeIn]))
        }
    }

    func restartAfterTutorial(_ newGame: Bool){
        settingsNode.run(fadeOut)
        isShowingEndGameFlow = false
        scoreNode?.run(fadeOut, completion: {
            self.scoreNode.removeFromParent()
            self.scoreNode = nil
        })
        showLetterBox({
            self.startGame(newGame)
        })
    }
    
    func addLetterBoxNodes(){
        if DeviceType.isIPhone{
            let boxHeight = (size.height - (size.width * (4/3)))/2
            topLetterBoxNode = SKSpriteNode(color: Colours.getColour(.black), size: CGSize(width: size.width, height: boxHeight))
            bottomLetterBoxNode = SKSpriteNode(color: Colours.getColour(.black), size: CGSize(width: size.width, height: boxHeight))
            topLetterBoxNode.position = CGPoint(x: size.width/2, y: size.height + boxHeight/2)
            bottomLetterBoxNode.position = CGPoint(x: size.width/2, y: -boxHeight/2)
            topLetterBoxNode.zPosition = 10000
            bottomLetterBoxNode.zPosition = 10000
            addChild(topLetterBoxNode)
            addChild(bottomLetterBoxNode)
        }
        else{
            
        }
    }
    
    func hideLetterBox(_ completion: @escaping (() -> ())){
        if DeviceType.isIPhone && DeviceType.simulationIs == Device.iPad{
            topLetterBoxNode.run(SKAction.move(by: CGVector(dx: 0, dy: topLetterBoxNode.size.height), duration: 0.3))
            bottomLetterBoxNode.run(SKAction.move(by: CGVector(dx: 0, dy: -topLetterBoxNode.size.height), duration: 0.3))
            backgroundNode.run(SKAction.scale(to: 1, duration: 0.3), completion: completion)
            backgroundMaskNode.setScale(1)
        }
        else if DeviceType.isIPad && DeviceType.simulationIs == Device.iPhone{
            // TO DO
        }
        else{
            completion()
        }

    }
    
    func showLetterBox(_ completion: @escaping () -> ()){
        if DeviceType.isIPhone && DeviceType.simulationIs == .iPad{
            topLetterBoxNode.run(SKAction.move(by: CGVector(dx: 0, dy: -topLetterBoxNode.size.height), duration: 0.3))
            bottomLetterBoxNode.run(SKAction.move(by: CGVector(dx: 0, dy: topLetterBoxNode.size.height), duration: 0.3))
            let scale = size.width/backgroundNode.width
            backgroundNode.run(SKAction.scale(to: scale, duration: 0.3), completion: completion)
            backgroundMaskNode.setScale(scale)
        }
        else if DeviceType.isIPad && DeviceType.simulationIs == Device.iPhone{
            // TO DO
        }
        else{
            completion()
        }
    }
    
    func startGame(_ newGame: Bool){
        if !isRestarting{
            isShowingEndGameFlow = false
            removeEndGameNodes()
            
            isRestarting = true
            loadRightGenome()

            fascinatorNode.alpha = 0
            fascinatorNode.run(fadeIn)
            fascinator.artImageNode.run(fadeIn)
            for ball in fascinator.balls{
                ball.node.alpha = 1
            }
            let wG = loadedMPCGDGenomes[currentGameName]!
            fascinator.timeDisplay.alpha = 1
            if wG.pointsToWin > 0{
                fascinator.scoreDisplay.alpha = 1
            }
            if wG.numLives > 0{
                fascinator.livesDisplay.alpha = 1
            }
            fascinator.fascinatorSKNode.isHidden = false
            
            applyPreDeviceSimulationModifications(fascinator)
            fascinator.restart()
            updateGameplayTextColour(wG)
            applyPostDeviceSimulationModifications(fascinator)
            restartBackgroundCycle(fascinator.chromosome.duration.value, nextShadePos: 0, resetBackground: true)
            
            view!.isPaused = false
            logoImageCycler.run(fadeOut)
            
            if wIconNode != nil{
                wIconNode.removeAllActions()
            }

            menuNode?.run(fadeOut, completion: {
                self.menuNode?.isHidden = true
                self.menuNode?.alpha = 1
                self.playButton.isHidden = true
                self.infoButton.isHidden = true
       //         self.settingsButton.isHidden = true
                self.isRestarting = false
                _ = self.infoCyclers[self.currentGameName]?.removeHKComponentWithID("score")
                self.state = .playing
            })
            fascinator.releaseFromPause()
            
            if numTimesTwoFingersShown < 3{
                showAlertNode(imageName: "Pause", waitForDuration: 1, scale: 0.5)
                numTimesTwoFingersShown += 1
            }
        }
        tapsPerSession = 0
    }
    
    func applyPreDeviceSimulationModifications(_ fascinator: Fascinator){
        if DeviceType.isIPhone && DeviceType.simulationIs == .iPad{
            let boxHeight = (size.height - size.width * (4/3))/2
            fascinator.deviceSimulationYOffset = boxHeight
        }
        else if DeviceType.isIPad && DeviceType.simulationIs == .iPhone{
            let boxWidth = (size.width - size.height * (9/16))/2
            fascinator.deviceSimulationXOffset = boxWidth
        }
        else{
            fascinator.deviceSimulationXOffset = 0
            fascinator.deviceSimulationYOffset = 0
        }
    }
    
    func applyPostDeviceSimulationModifications(_ fascinator: Fascinator){
        if DeviceType.isIPhone && DeviceType.simulationIs == .iPad{
            let boxHeight = (size.height - size.width * (4/3))/2
            fascinator.timeDisplay.position.y = size.height - 75
            fascinator.scoreDisplay.position.y = size.height - 75
            fascinator.livesDisplay.position.y = size.height - 75
            for pos in 0..<fascinator.friendSpawnLocations.count{
                fascinator.friendSpawnLocations[pos].y += boxHeight
            }
            for pos in 0..<fascinator.foeSpawnLocations.count{
                fascinator.foeSpawnLocations[pos].y += boxHeight
            }
        }
        else if DeviceType.isIPad && DeviceType.simulationIs == .iPhone{
            let boxWidth = (size.width - size.height * (9/16))/2
            for pos in 0..<fascinator.friendSpawnLocations.count{
                fascinator.friendSpawnLocations[pos].x += boxWidth
            }
            for pos in 0..<fascinator.foeSpawnLocations.count{
                fascinator.foeSpawnLocations[pos].x += boxWidth
            }
            fascinator.timeDisplay.position.x += boxWidth
            fascinator.scoreDisplay.position.x += boxWidth
            fascinator.livesDisplay.position.x += boxWidth
        }
        else{
            fascinator.deviceSimulationXOffset = 0
            fascinator.deviceSimulationYOffset = 0
            fascinator.timeDisplay.position.y = size.height - 5
            fascinator.scoreDisplay.position.y = size.height - 5
            fascinator.livesDisplay.position.y = size.height - 5
        }
    }
    
    override func tapAt(_ touchPoint: CGPoint) {
        
        if state == .opening{

        }
        else if state == .tutorial && !isAnimatingTutorial{
            if showingTutorial == 2{
                isAnimatingTutorial = true
                if touchPoint.y > 160 && touchPoint.y < 200{
                    hideTutorialNode.text = "◉ Hide hints forever"
                    UserHandler.hideTutorial(currentGameName, userID: self.getUser().userID)
                }
                tutorialNode.run(fadeOut, completion: {
                    self.isAnimatingTutorial = false
                })
                hideTutorialNode.removeAllActions()
                hideTutorialNode.run(fadeOut)
                restartAfterTutorial(false)
                tutorialNode = nil
                hideTutorialNode = nil
            }
            else{
                showTutorial(showingTutorial + 1)
            }
        }
        else if state == .about || state == .credits || state == .settings{
            aboutNode?.run(fadeOut)
            creditNode?.run(fadeOut)
            infoNode.run(fadeOut)
            settingsNode?.run(fadeOut)
            menuNode!.run(fadeIn)
            setMenuButtonsUserInteractionEnabled(true)
            logoImageCycler.run(fadeIn)
            logoImageCycler.enabled = true
            infoGraphicsImageCycler.isHidden = false
            showInfoCycler(false)
            state = .menu
            settingsButton.run(fadeIn)
        }
        else if state == .playing{
            if let fascinator = fascinator, !fascinator.gameIsOver && fascinator.wantsTouchesFromUser() {
               // fascinator.tapAt(touchPoint)
                tapsPerSession += 1
            }
        }
    }

    var audioDeltaTime: CFTimeInterval = 0
    
    override func update(_ currentTime: TimeInterval) {
        let deltaTime = currentTime - (lastUpdateTime ?? currentTime)
        lastUpdateTime = currentTime

        audioDeltaTime = deltaTime
        
        if BaseScene.gyroEnabled && BaseScene.motionManager != nil {
            let gyroData = BaseScene.motionManager.gyroData
            if gyroData != nil {
                handleGyroMotion(gyroData!)
            }
        }

        if let fascinator = fascinator {
            fascinator.tick(currentTime)
        }
    }
    
    override func didFinishUpdate() {
        MPCGDAudio.tick(audioDeltaTime)
        if let currentGamePack = self.currentGamePack, currentGamePack.gameIDOnShow != nil {
            BackgroundTextureShadeCache.update(MPCGDGenome: currentGamePack.MPCGDGenomeShowingInBackground)
        }
    }

    func audioConfigurationChanged() {
        if let fascinator = fascinator {
            fascinator.audioConfigurationChanged()
        }
    }
    
    override func onPauseGesture() {
        // Ignore trying to pause before a game is loaded or not in a valid play state!
        if fascinator == nil || state != .playing {
           return
        }
        if !fascinator.gameIsOver && !fascinator.isPaused && !ignoreUser{
            if !(view?.isPaused)! {
                fascinator.pauseImmediately()
                menuNode?.isHidden = false
                keepGoingButton.isHidden = false
                startOverButton.isHidden = false
                quitThisButton.isHidden = false
                state = .paused
                menuNode?.alpha = 0
                fascinator.scoreDisplay.run(fadeOut)
                fascinator.timeDisplay.run(fadeOut)
                fascinator.livesDisplay.run(fadeOut)
                menuNode?.run(fadeIn)
                
                var logoColour = currentGamePack.logoColour
                if loadedMPCGDGenomes[currentGameName]!.dayNightCycle > 0{
                    logoColour = getTextColourForMPCGDGenome(loadedMPCGDGenomes[currentGameName]!)
                }
                changeLabelColour(logoImageCycler.selectedHKComponent, textColour: logoColour!)
                
      //          changeLogoPipsColour(logoColour!)
                logoImageCycler.pipsNode.isHidden = true
                
      //          changeInfoGraphicsPipsColour(logoColour!, generatorScreenMoved: false)
                
                logoImageCycler.run(fadeIn)
                pauseNode.alpha = 0
                pauseNode.fontColor = logoColour
                pauseNode.run(fadeIn)
                fascinatorNode.run(SKAction.fadeAlpha(to: 0.2, duration: 0.5))
                fascinator.artImageNode.run(fadeOut)
                logoImageCycler.enabled = true
                logoImageCycler.pipsNode.isHidden = false
                showInfoCycler()
                hideLetterBox({
                    self.run(SKAction.wait(forDuration: 0.1), completion: {
                        self.backgroundNode.removeAllActions()
                        self.backgroundMaskNode.removeAllActions()
                        self.backgroundMaskNode.run(SKAction.fadeOut(withDuration: 0.2))
                    })
                })

            } else {
                fascinator.releaseFromPause()
            }
        }
    }

    func addTextFieldAndKeyboard() {
        // Create our textfield
        textField = UITextField(frame: CGRect(x: 20 + size.width, y: 50, width: 280, height: 40))
        textField.placeholder = "Game Name"
        textField.textColor = UIColor.black
        textField.borderStyle = UITextBorderStyle.roundedRect
        textField.autocorrectionType = UITextAutocorrectionType.no
        //textField.keyboardType = UIKeyboardType.NamePhonePad
        textField.keyboardType = UIKeyboardType.alphabet
        textField.font = dolceVitaFont
        textField.autocapitalizationType = UITextAutocapitalizationType.allCharacters
        textField.textAlignment = .center
        
        textField.returnKeyType = UIReturnKeyType.done
        textField.clearButtonMode = UITextFieldViewMode.never
        textField.contentVerticalAlignment = UIControlContentVerticalAlignment.center
        textField.delegate = self
        // To make it invisible, simply set alpha to 0. You should then be able to
        // add the extra UITextFieldDelegate handlers to catch tap events etc, extract
        // and display the string as you see fit.
        textField.alpha = 0.0
        
        // Activate our textField
        self.view!.addSubview(textField)
        // Call 'becomeFirstResponder' to make iOS open keyboard and make textfield active
        
        gameNameTextBox = HKTextBox(size: CGSize(width: 300, height: 50), placeholder: "NAME YOUR GAME", font: dolceVitaLightFont, backgroundColour: Colours.getColour(.steelBlue).withAlphaComponent(0.2))
        gameNameTextBox.position = CGPoint(x: size.width/2, y: size.height * logoYPos)
        gameNameTextBox.alpha = 0
        gameNameTextBox.alternativeLabelGenerator = getLiveNameComponent
        gameNameTextBox.textNode.alpha = 0.3
        gameNameTextBox.zPosition = 100
        addChild(gameNameTextBox)
        
        // HACK: Eat the first-time overhead and cost for spawning the keyboard now while nothings going on
        // Looks to drop showSavingKeyboard's [textFiled becomeFirstResponder] from 140ms to around 68ms
        textField.becomeFirstResponder()
        textField.resignFirstResponder()
    }
    
    // Events we're interested in. See UITextFieldDelegate
    func textFieldDidBeginEditing(_ textField: UITextField) {
 //       print("TextField did begin editing method called")
        HKDisableUserInteractions = true
        let doAction = {
            if self.textField.text?.count == 0 && self.gameNameTextBox.placeholder == "" && self.gameNameTextBox.textNode.text!.count > 0 {
                self.gameNameTextBox.textNode.text = ""
                self.gameNameTextBox.respondToKeyPress("")
            }
        }
        self.run(SKAction.repeatForever(SKAction.sequence([SKAction.run(doAction), SKAction.wait(forDuration: 0.1)])), withKey: "textFieldCrapola")
    }
    
    func textFieldDidEndEditing(_ textField: UITextField) {
 //       print("TextField did end editing method called")
        self.removeAction(forKey: "textFieldCrapola")
        HKDisableUserInteractions = false
        textField.alpha = 0
        textField.resignFirstResponder()
        // Trim any trailing white-space
        var gameName = gameNameTextBox.textNode.text!
        if gameName.last == " " {
            gameName = gameName.trimmingCharacters(in: CharacterSet.whitespaces)
            gameNameTextBox.respondToKeyPress("")
        }

        if textFieldCompletionHandler != nil {
            // Ughh....
            if gameName == "" || gameName == textFieldStartText || gameName == "NAME YOUR GAME" {
                textFieldCompletionHandler(textFieldStartText)
            }
            else {
                textFieldCompletionHandler(gameName)
            }
            textFieldCompletionHandler = nil
        }

        logoImageCycler.hkComponents[logoImageCycler.hkComponents.count - 1].run(fadeIn)
        logoImageCycler.pipsNode.run(fadeIn)
        self.gameNameTextBox.stopCursor()
        self.gameNameTextBox.run(self.fadeOut)
        //showInfoCycler()
    }
    
    func textFieldShouldEndEditing(_ textField: UITextField) -> Bool {
  //      print("TextField should end editing method called")
        return true;
    }
    
    var validKeyboardCharacters: CharacterSet! = nil
    
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
  //      print(self.textField.text)

        if validKeyboardCharacters == nil {
            validKeyboardCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890&! ").inverted
        }
        if string.rangeOfCharacter(from: validKeyboardCharacters) != nil {
            return false
        }
        gameNameTextBox.respondToKeyPress(string)
        return true;
    }
    
    func textFieldShouldClear(_ textField: UITextField) -> Bool {
  //      print("TextField should clear method called")
        return true;
    }
    
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
   //     print("TextField should return method called")
        textField.resignFirstResponder();
        // For this test, we're done with the UITextField so remove/delete from view
        //textField.removeFromSuperview()
        return true;
    }
    
    func handleGamesPackGameChoice(_ gameID: String, gamePackScreen: GamePackScreen){
        autoreleasepool {
            loadUpGame(gameID, gamePackScreen: gamePackScreen, immediate: false)
        }
    }

    func loadUpGame(_ gameID: String, gamePackScreen: GamePackScreen, immediate: Bool){
        fadeInfoButtonOut()
        currentGameName = gameID
        infoGraphicsImageCycler.selectedHKComponent.run(SKAction.fadeOut(withDuration: 0.2))
        let ind = infoGraphicsImageCycler.ids.index(of: self.infoGraphicsImageCycler.selectedID)!
        
        let gameName = gameID.components(separatedBy: "@")[0]
        let MPCGDGenome = loadedMPCGDGenomes[gameID]!
        let isLocked = isLockedHash[gameID]!
        gamePackScreen.MPCGDGenomeShowingInBackground = MPCGDGenome
        gamePackScreen.backgroundIsDark = isBackgroundDark(MPCGDGenome)
        gamePackScreen.logoColour = gamePackScreen.backgroundIsDark ? whiteColour : blackColour
        let gameLogo = getLogoComponent(gameID: gameID, gameName: gameName, colour: gamePackScreen.logoColour, fontSize: 45)
        gamePackScreen.gameLogo = gameLogo
        //gamePackScreen.helpTextNode.fontColor = gamePackScreen.logoColour
        //gamePackScreen.changeSubcomponentsColour(gamePackScreen.downloadText)
        //gamePackScreen.changeSubcomponentsColour(gamePackScreen.cleanSlateText)
        //gamePackScreen.changeSubcomponentsColour(gamePackScreen.inspirationText)

        let packLogo = gamePackScreen.packLogo!
        changeLabelColour(packLogo, textColour: gamePackScreen.logoColour)
        let genScreen = addGameToUI(gameID, MPCGDGenome: MPCGDGenome, index: ind, isLocked: isLocked)
        genScreen.runLoadingAnimation()
        //genScreen.helpTextNode.fontColor = gamePackScreen.logoColour
        
        genScreen.alpha = 0
        genScreen.run(self.fadeIn, completion: { HKDisableUserInteractions = false })
        
        _ = self.infoGraphicsImageCycler.cycleToComponent(gameID)
        let oldGamePackLogo = gamePackScreen.packButton.parent! as! HKImage
        
        let root = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: 400, height: 140))
        // !!!HACK!!! Parent root to oldGameLogo.
        // We can't make oldGameLogo hidden or alpha to 0 as it would hide our new additions.
        // Solve by translating oldGameLogo off the top of the screen and applying the opposite
        // translation to our root to retain the original position.
        //
        // Tapping pack/game logos work as expected, whilst tap and hold allows user to scroll
        // game packs left/right.
        let fudgeOldGameLogoOffsetY: CGFloat = 100
        oldGamePackLogo.position.y += fudgeOldGameLogoOffsetY
        oldGamePackLogo.alpha = 1.0
        oldGamePackLogo.addChild(root)
        
        root.position.y -= fudgeOldGameLogoOffsetY
        root.zPosition = oldGamePackLogo.zPosition + 1.0
        root.isUserInteractionEnabled = false
        
        let packLogoButton = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: 150, height: 30))
        let gameLogoButton = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: 300, height: 45))
        
        root.setScaleActionInterval(1...1)
        packLogoButton.setScaleActionInterval(1...1.075)
        gameLogoButton.setScaleActionInterval(1...1.05)
        
        // Must be released when leaving game design screen
        struct MutableClosureState {
            var gameLogo: HKComponent! = nil
            var gameName: String! = nil
            var tapComponents: [(HKComponent, HKComponent)] = []
        }
        
        var mcs = MutableClosureState()
        mcs.gameLogo = gameLogo
        mcs.gameName = gameName
        mcs.tapComponents = [
            (root as HKComponent, oldGamePackLogo as HKComponent),
            (gameLogoButton as HKComponent, oldGamePackLogo as HKComponent),
            (packLogoButton as HKComponent, oldGamePackLogo as HKComponent)
        ]
        // NOTE: We need to remove these from the cycler when going back or we leak!
        for tc in mcs.tapComponents {
            self.logoImageCycler.liveTapComponents.append(tc)
        }

        packLogoButton.onTapStartCode = {
            self.endGameInBackground()
            //genScreen.run(self.fadeOut)
            oldGamePackLogo.position = packLogoButton.position
            oldGamePackLogo.run(HKEasing.moveBy(x: 0, y: -fudgeOldGameLogoOffsetY + 52, duration: 0.5, easingFunction: BackEaseOut))
            gamePackScreen.packLogo.removeFromParent()
            gamePackScreen.packButton.addChild(gamePackScreen.packLogo)
            gamePackScreen.packLogo.run(SKAction.scale(to: 1.0, duration: 0.5))
            //TODO: revisit if gamescreen loading breaks
            self.putGamePackBack(gamePackScreen, genScreen: nil)
            HKButton.lock = nil

            // TODO: THIS CLEANUP NEEDS TO HAPPEN EVERYWHERE WE CAN EXIT THE DESIGNER SCREEN!!!!
            // Remove tapComponents we added to the logoImageCycler
            for i in (0..<self.logoImageCycler.liveTapComponents.count).reversed() {
                for j in (0..<mcs.tapComponents.count).reversed() {
                    if self.logoImageCycler.liveTapComponents[i] == mcs.tapComponents[j] {
                        self.logoImageCycler.liveTapComponents.remove(at: i)
                        mcs.tapComponents.remove(at: j)
                        break
                    }
                }
            }
            // Ensure we cleanup dangly references
            root.detachAll()
            gamePackScreen.gameLogo = nil
            packLogoButton.onTapStartCode = nil
            gameLogoButton.onTapStartCode = nil
            mcs.gameLogo = nil
            mcs.gameName = nil
            mcs.tapComponents.removeAll()
            self.textFieldCompletionHandler = nil
            self.infoCyclers[gameID] = nil
            // There is no out-of-the-box support for an array of weak/unowned references.
            // Manually remove them ourselves for now. TODO: Revisit.
            genScreen.buttons.removeAll()
            genScreen.detachAll()
        }
    
        gameLogoButton.onTapStartCode = {
            if (self.isLockedHash[self.currentGameName]! == true){
                genScreen.rotateLock()
                return
            }
            self.endGameInBackground()
            mcs.gameLogo.run(self.fadeOut)
            HKDisableUserInteractions = true
            self.gameNameTextBox.heavyFirst = false
            self.gameNameTextBox.placeholder = mcs.gameName
            self.gameNameTextBox.alpha = 0
            self.gameNameTextBox.run(self.fadeIn)
            self.gameNameTextBox.reset()
            self.gameNameTextBox.setColour(self.currentGamePack.logoColour)
            self.textField.text = ""
            self.textFieldStartText = mcs.gameName
            self.textFieldCompletionHandler = { (newGameName: String) -> Void in
                if newGameName != mcs.gameName {
                    self.handleGameRenamed(self.currentGameName, gamePackScreen: gamePackScreen, newName: newGameName)
                    let parent = mcs.gameLogo.parent!
                    mcs.gameLogo.removeFromParent()
                    mcs.gameLogo = self.getLogoComponent(gameID: gameID, gameName: newGameName, colour: self.currentGamePack.logoColour, fontSize: 45)
                    self.currentGamePack.gameLogo = mcs.gameLogo
                    parent.addChild(mcs.gameLogo)
                    mcs.gameName = newGameName
                } else {
                    mcs.gameLogo.run(self.fadeIn)
                }
            }
            self.textField.becomeFirstResponder()
        }
        
        root.addChild(packLogoButton)
        root.addChild(gameLogoButton)
        
        packLogo.removeFromParent()
        packLogoButton.addChild(packLogo)
        gameLogoButton.addChild(gameLogo)
        
        packLogo.run(SKAction.scale(to: 0.5, duration: 0.4))
        packLogoButton.run(HKEasing.moveBy(x: 0, y: 48, duration: 0.4, easingFunction: BackEaseOut))
        
        gameLogo.alpha = 0
        gameLogo.run(SKAction.fadeIn(withDuration: 0.4))

        MPCGDAudioPlayer.handleGenomeChange(MPCGDGenome: MPCGDGenome)
        changeBackground(MPCGDGenome)

        self.playButton.run(SKAction.fadeAlpha(to: 1, duration: 0.2), completion: {
            self.canPressPlay = true
            self.playButton.enabled = true
        })
        
        packLogoButton.isUserInteractionEnabled = false
        packLogoButton.zPosition = root.zPosition + 1.0
        gameLogoButton.isUserInteractionEnabled = false
        gameLogoButton.zPosition = root.zPosition + 1.0
    }
    
    func addGameToUI(_ gameID: String, MPCGDGenome: MPCGDGenome, index: Int, cycle: Bool = false, isLocked: Bool) -> GeneratorScreen{
        let buttonsScreen = HKImage(image: transGraphic)
        
        let labelSize = buttonsScreen.size

            
        let uploadButton = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: labelSize.width, height: 60))
        let shareButton = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: labelSize.width, height: 60))
        
        if !isStudyModeActive(){
        var shareTextArray: [SKNode] = []
        
        do { // UPLOAD
            uploadButton.isUserInteractionEnabled = false
            uploadButton.setScaleActionInterval(1.0...1.05)
            uploadButton.position.y = 50
            uploadButton.onTapStartCode = { [unowned self] in
                self.handleUpload()
            }
            buttonsScreen.addChild(uploadButton)
            
            let uploadImage = HKButton(image: UIImage(named: "UploadButton")!)
            uploadImage.position.x = -88
            uploadImage.isUserInteractionEnabled = false
            uploadButton.addChild(uploadImage)
            
            let uploadText = SKMultilineLabel(
                text: "~Save this game\nto the clipboard",
                size: labelSize,
                pos: CGPoint(x: labelSize.width / 2.0 + 30.0, y: 5.0),
                fontName: "Helvetica Neue Thin",
                altFontName: "Helvetica Neue Bold",
                fontSize: 20.0,
                fontColor: Colours.getColour(.antiqueWhite),
                alignment: .left,
                spacing: 2.5
            )
            shareTextArray.append(uploadText)
            uploadText.isUserInteractionEnabled = false
            uploadImage.addChild(uploadText)
        }
        

        do { // SHARE
            shareButton.isUserInteractionEnabled = false
            shareButton.setScaleActionInterval(1.0...1.05)
            shareButton.position.y = -50
            shareButton.onTapStartCode = { [unowned self] in
                self.shareToSocial()
            }
            buttonsScreen.addChild(shareButton)
            
            let shareImage = HKButton(image: UIImage(named: "ShareButton")!)
            shareImage.position.x = -88
            shareImage.isUserInteractionEnabled = false
            shareButton.addChild(shareImage)
            
            let shareText = SKMultilineLabel(
                text: "~Share this game\nwith the world",
                size: labelSize,
                pos: CGPoint(x: labelSize.width / 2.0 + 30.0, y: 5.0),
                fontName: "Helvetica Neue Thin",
                altFontName: "Helvetica Neue Bold",
                fontSize: 20.0,
                fontColor: Colours.getColour(.antiqueWhite),
                alignment: .left,
                spacing: 2.5
            )
            shareTextArray.append(shareText)
            shareText.isUserInteractionEnabled = false
            shareImage.addChild(shareText)
        }
        
        let hSize = CGSize(width: labelSize.width, height: 1)
        let gray = Colours.getColour(.antiqueWhite).withAlphaComponent(0.2)
        let topLine = SKSpriteNode(color: gray, size: hSize)
        let bottomLine = SKSpriteNode(color: gray, size: hSize)
        topLine.position = CGPoint(x: 0, y: 127)
        bottomLine.position = CGPoint(x: 0, y: -135)
        buttonsScreen.addChild(topLine)
        buttonsScreen.addChild(bottomLine)
        
        let helpTextNode = SKLabelNode(text: "Share")
        helpTextNode.fontName = "Helvetica Neue Thin"
        helpTextNode.fontColor = Colours.getColour(.antiqueWhite)
        helpTextNode.fontSize = 22
        helpTextNode.verticalAlignmentMode = SKLabelVerticalAlignmentMode.top
        helpTextNode.position.y = labelSize.height/2 - 8
        buttonsScreen.addChild(helpTextNode)
        shareTextArray.append(helpTextNode)
        
        let ind = logoImageCycler.imagePosition
        if shareTexts.indices.contains(ind) {
            shareTexts[ind] = shareTextArray
        } else {
            debugError("shareTexts index invalid \(ind)/\(shareTexts.count)")
        }
        }
        let cropNode = SKCropNode()
        let base = HKImage(image: UIImage(named: "BlankGraphic")!)
        cropNode.maskNode = SKSpriteNode(imageNamed: "BlankGraphic")
        let statsScreen = StatsScreen(gameID: gameID, wG: MPCGDGenome, size: base.size)
        
        let designScreen = GeneratorScreen(size: base.size, lineColour: Colours.getColour(.antiqueWhite), isLocked: isLocked, gameID: gameID)
        designScreen.liveMPCGDGenome = loadedMPCGDGenomes[gameID]!
        rememberGenomeSnapshot(gameID: gameID, genome: designScreen.liveMPCGDGenome)
        designScreen.alterButtonsForLiveMPCGDGenome()
        
        let pipsColour = getTextColourForMPCGDGenome(MPCGDGenome)
        
        changeLogoPipsColour(pipsColour)
        
        logoImageCycler.movePip(logoImageCycler.hkComponents.index(of: logoImageCycler.selectedHKComponent)!, numComponents: logoImageCycler.hkComponents.count)
        
        //TODO: CHANGE FOR TEST FLIGHT
        // horrible fix for the below code with hoardcoded number of elements
        let components = isStudyModeActive() ? [statsScreen,designScreen]: [statsScreen, buttonsScreen, designScreen]

        
        let ids = isStudyModeActive() ? ["\(gameID) stats", gameID] : ["\(gameID) stats", "buttons", gameID]

        let cycler = HKComponentCycler(hkComponents: components, ids: ids, size: base.size, tapToCycle: false, cropNode: cropNode, name: "\(gameID) cycler")

        designScreen.cycler = cycler
        designScreen.onGameAlterationCode = handleSavedGameGenomeChange
        designScreen.changeBackgroundCode = { [unowned designScreen] () -> () in
            self.handleBackgroundChange(designScreen, hasMoved: true)
        }
        cycler.generatorScreen = designScreen
        if !isStudyModeActive(){
            cycler.liveTapComponents.append((uploadButton, buttonsScreen))
            cycler.liveTapComponents.append((shareButton, buttonsScreen))
        }
        cycler.liveSubComponents.append((designScreen.bigButton, designScreen))
        cycler.liveTapComponents.append((statsScreen.clearStatsButton, statsScreen))

        for b in designScreen.buttons{
            cycler.liveTapComponents.append((b, designScreen))
            b.hkImage.isUserInteractionEnabled = false
            b.isUserInteractionEnabled = false
            b.onTouchCode = { [unowned self] () -> () in
                self.endGameInBackground()
            }
        }
        cycler.liveTapComponents.append((designScreen.bigButton, designScreen))
        designScreen.bigButton.hkImage.isUserInteractionEnabled = false
        designScreen.bigButton.isUserInteractionEnabled = false
        
        statsScreen.clearStatsButton.onTapStartCode = { [unowned self, unowned statsScreen, unowned designScreen] () -> () in
            SessionHandler.clearSessions(gameID: self.currentGameName)
            self.showAlertNode(text: "Play data reset")
            designScreen.updateBestLabel()
            statsScreen.refresh(gameID: self.currentGameName, wG: self.loadedMPCGDGenomes[self.currentGameName]!)
        }

        cycler.liveTapComponents.append((designScreen.tallButton, designScreen))
        designScreen.tallButton.hkImage.isUserInteractionEnabled = false
        designScreen.tallButton.isUserInteractionEnabled = false

        cycler.pipsNode.position.y += infoPipsAddOn + 2
        cycler.pipsNode.setScale(0.9)
        cycler.setUpPips(cycler.hkComponents.count)
        cycler.movePip(cycler.hkComponents.index(of: cycler.selectedHKComponent)!, numComponents: cycler.hkComponents.count)

        base.addChild(cycler)
        infoCyclers[gameID] = cycler
        cycler.onDragCode = { [unowned self] () -> () in
            self.endGameInBackground()
        }
        cycler.name = "infoCycler: \(gameID)"
        infoGraphicsImageCycler.addHKComponentAtIndex(base, id: gameID, index: index, cycle: cycle)
        
        logoImageCycler.pipsNode.run(fadeIn)
        
        statsScreen.isUserInteractionEnabled = false
        designScreen.isUserInteractionEnabled = false

        _ = cycler.cycleToComponent(gameID)
        cycler.allow360 = false
        cycler.enabled = true
        cycler.isUserInteractionEnabled = true
        
        designScreen.alpha = 0
        designScreen.run(fadeIn)
        
        return designScreen
    }
    
    func handleSavedGameGenomeChange(_ alteredGenome: MPCGDGenome, isLocked: Bool){
        let encoding = alteredGenome.encodeAsBase64()!
        recordDesignGenomeModification(gameID: currentGameName, alteredGenome: alteredGenome)
        loadedMPCGDGenomes[currentGameName] = alteredGenome
        isLockedHash[currentGameName] = isLocked
        loadRightGenome()
        let ind = infoGraphicsImageCycler.indexShowing()
        guard allPackIDs.indices.contains(ind) else {
            debugError("pack index invalid on genome change \(ind)/\(allPackIDs.count)")
            return
        }
        GameHandler.overwriteGenome(currentGameName, userID: getUser().userID, alteredGenome: alteredGenome, packID: allPackIDs[ind], isLocked: isLocked)
        currentGamePack?.handlePotentialBestChange(gameID: currentGameName)
        if let cycler = infoCyclers[currentGameName], cycler.hkComponents.indices.contains(0), let statsScreen = cycler.hkComponents[0] as? StatsScreen {
            statsScreen.reactToGenomeChange(alteredMPCGDGenome: alteredGenome)
        } else {
            debugError("genome change missing stats screen for \(currentGameName)")
        }
    }
    
    static let useBase64 = true
    
    func encodeShareableGame(_ name: String, genome: MPCGDGenome?) -> String? {
        if MainScene.useBase64 {
            return encodeShareableGame64(name, genome: genome)
        }
        guard let encoding = genome?.encodeAsBase62() else { return nil }
        let title = name.components(separatedBy: "@")[0].replacingOccurrences(of: " ", with: "-")
        guard title != "" else { return nil }
        return "\(encoding),\(title)."
    }
    
    func decodeShareableGame(_ game: String) -> (String?, MPCGDGenome?) {
        if MainScene.useBase64 {
            let (title, genome) = decodeShareableGame64(game)
            if title != nil && genome != nil {
                return (title, genome)
            }
            print("*** base64 decode of \(game) failed. Trying old version")
        }

        let encodingRegex = "[A-Za-z0-9]{1,11}(&[A-Za-z0-9]{1,11}){1,6}"
        let titleRegex = "([A-Z0-9]{1,30}((-[A-Z0-9]{1,30}){1,15})?)"
        let validRegex = "\(encodingRegex),\(titleRegex)."
        
        let validMatch = game.range(of: validRegex, options: .regularExpression)
        guard validMatch != nil else { return (nil, nil) }
        
        let input = game[validMatch!] //.substring(with: validMatch!)
        let encoding = input[input.range(of: encodingRegex, options: .regularExpression)!]
        
        let genome = MPCGDGenome()
        guard genome.decodeFromBase62(String(encoding)) else { return (nil, nil) }
        
        let titleStart = encoding.count + 1
        let titleEnd = min(titleStart + 60, input.count)
        
        let titleString = input[input.index(input.startIndex, offsetBy: titleStart)..<input.index(input.startIndex, offsetBy: titleEnd)]
        let title = titleString[titleString.range(of: titleRegex, options: .regularExpression)!].replacingOccurrences(of: "-", with: " ")
        
        return (title, genome)
    }

    func encodeShareableGame64(_ name: String, genome: MPCGDGenome?) -> String? {
        guard let encoding = genome?.encodeAsBase64() else { return nil }
        let title = name.components(separatedBy: "@")[0].replacingOccurrences(of: " ", with: "-")
        guard title != "" else { return nil }
        return "\(title):\(encoding)"
    }
    
    func decodeShareableGame64(_ game: String) -> (String?, MPCGDGenome?) {
        guard game.count < 512 else { return (nil, nil) }

        let titleRegex = "([A-Z0-9&!]{1,30}((-[A-Z0-9&!]{1,30}){1,15})?)"
        let encodingRegex = "[A-Za-z0-9+/]{1,11}(&?[A-Za-z0-9+/]{1,11}){1,6}"
        let validRegex = "\(titleRegex):\(encodingRegex)"
        
        let validMatch = game.range(of: validRegex, options: .regularExpression)
        guard validMatch != nil else { return (nil, nil) }
        
        let input = game[validMatch!] //substring(with: validMatch!)
        let parts = input.components(separatedBy: ":")
        guard parts.count == 2 else { return (nil, nil) }
        let title = parts[0][parts[0].range(of: titleRegex, options: .regularExpression)!]
        let encoding = parts[1][parts[1].range(of: encodingRegex, options: .regularExpression)!]
        
        let genome = MPCGDGenome()
        guard genome.decodeFromBase64(String(encoding)) else { return (nil, nil) }
        
        return (title.replacingOccurrences(of: "-", with: " "), genome)
    }
    
    func handleUpload(){
        let pasteBoard = UIPasteboard.general
        guard let s = encodeShareableGame(currentGameName, genome: loadedMPCGDGenomes[currentGameName]) else {
            showAlertNode(text: "Clipboard encoding failed")
            return
        }
        pasteBoard.string = s
        showAlertNode(text: "Saved to clipboard")
    }

    func shareDialog(_ activityItems : [AnyObject] ) -> UIActivityViewController {
        let activityViewController = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        
        activityViewController.modalPresentationStyle = UIModalPresentationStyle.popover
        activityViewController.popoverPresentationController?.sourceView = scene!.view
        activityViewController.popoverPresentationController?.sourceRect = CGRect(origin: scene!.size.centrePoint(), size: scene!.size)
        activityViewController.excludedActivityTypes = [
            // Restrict sharing to messenger, mail, slack, notes
            UIActivityType.postToFacebook,
            UIActivityType.postToTwitter,
            UIActivityType.postToWeibo,
//            UIActivityType.message,
//            UIActivityType.mail,
            UIActivityType.print,
            UIActivityType.copyToPasteboard,
            UIActivityType.assignToContact,
            UIActivityType.saveToCameraRoll,
            UIActivityType.addToReadingList,
            UIActivityType.postToFlickr,
            UIActivityType.postToVimeo,
            UIActivityType.postToTencentWeibo,
            UIActivityType.airDrop,
            UIActivityType.openInIBooks,
// (ios11)+ UIActivityType.markupAsPDF
        ];
        let _ = activityViewController.view.self
        
        return activityViewController
    }
    
    
    func shareToSocial() {
        guard let game = encodeShareableGame(currentGameName, genome: loadedMPCGDGenomes[currentGameName]) else {
            showAlertNode(text: "Share failed")
            return
        }
        let infoScreen = getSocialImage()
        
        let message = "Made with #MPCGD: \(game)"
        fascinatorNode.run(SKAction.run({
            let activityViewController = self.shareDialog([message as AnyObject, infoScreen])
            self.presentViewController(activityViewController, animated: true, completion: {})
        }))
    }
    
    func getSocialImage() -> UIImage{
        var backing = UIImage(cgImage: (backgroundNode.texture?.cgImage())!)
        let scale = 1.1 * (size.width/backing.size.width)
        backing = ImageUtils.getScaledImage(backing, scale: scale)
        let node = SKSpriteNode(texture: SKTexture(image: backing))
        let base = HKImage(image: UIImage(named: "BlankGraphic")!)
        let genScreen = GeneratorScreen(size: base.size, lineColour: whiteColour, includeLock: false, isLocked: false, includeHelpButton: false, includeBest: false, gameID: "")
        genScreen.liveMPCGDGenome = loadedMPCGDGenomes[currentGameName]!
        genScreen.alterButtonsForLiveMPCGDGenome()
        genScreen.isHidden = false
        genScreen.children[0].isHidden = true
        let baseColour = UIColor(red: 71/255, green: 130/255, blue: 180/255, alpha: 0.6)
        let tintNode = SKSpriteNode(color: baseColour, size: CGSize(width: base.size.width - 6, height: base.size.width + 10))
        genScreen.position.y = -70
        tintNode.position.y = -75
        node.addChild(tintNode)
        node.addChild(genScreen)
        
        let fontColour = getTextColourForMPCGDGenome(genScreen.liveMPCGDGenome)

        let textNode = SKLabelNode(text: "Made with #MPCGD")
        textNode.fontName = "Helvetica Neue Thin"
        textNode.fontSize = 13
        textNode.position = CGPoint(x: 0, y: -225)
        textNode.fontColor = fontColour
        node.addChild(textNode)
        
        let gameName = currentGameName.components(separatedBy: "@")[0]
        let (logoLabels, _) = getWordLabels(gameName, fontSize: 42)
        for l in logoLabels{
            l.fontColor = fontColour
            node.addChild(l)
            l.position = CGPoint(x: l.position.x, y: 86)
        }

        var socialImage = UIImage(cgImage: (view?.texture(from: node)?.cgImage())!)
        let rect = CGRect(x: 0, y: socialImage.size.height - socialImage.size.width, width: socialImage.size.width, height: socialImage.size.width)
        socialImage = ImageUtils.getSubImage(socialImage, rect: rect)
        return socialImage
    }
    
    func showAlertNode(imageName: String, waitForDuration: CGFloat = 0, scale: CGFloat = 1.0){
        let infoNode = SKSpriteNode(imageNamed: imageName)
        infoNode.size = infoNode.size * scale;
        let w = Colours.getColour(.antiqueWhite).withAlphaComponent(0.95)
        let alertNode = SKSpriteNode(color: w, size: CGSize(width: size.width, height: infoNode.height))

        alertNode.addChild(infoNode)
        animateAlert(alertNode: alertNode, waitForDuration: waitForDuration)
    }
    
    func showAlertNode(text: String){
        let h = CGFloat(150)
        let w = Colours.getColour(.antiqueWhite).withAlphaComponent(0.95)
        let alertNode = SKSpriteNode(color: w, size: CGSize(width: size.width, height: h))
        let textNode = SKLabelNode(text: text)
        textNode.fontColor = Colours.getColour(.black)
        textNode.fontName = "Helvetica Neue Bold"
        textNode.fontSize = 27
        textNode.verticalAlignmentMode = .center
        textNode.position.y = -5
        alertNode.addChild(textNode)
        animateAlert(alertNode: alertNode)
    }
    
    private func animateAlert(alertNode: SKSpriteNode, waitForDuration: CGFloat = 0){
        self.addChild(alertNode)
        alertNode.zPosition = ZPositionConstants.fascinatorHeadsUpDisplay + 100
        let h = alertNode.size.height
        alertNode.position = CGPoint(x: size.width/2, y: size.height + h/2)
        if DeviceType.isIPhone && DeviceType.simulationIs == .iPad{
            alertNode.position.y = size.height - topLetterBoxNode.size.height + h/2
        }
//        alertNode.zPosition = topLetterBoxNode.zPosition - 10
        if waitForDuration > 0{
            let sequence = SKAction.sequence([SKAction.wait(forDuration: TimeInterval(waitForDuration)), HKEasing.moveBy(x: 0, y: -h + 10, duration: 0.2, easingFunction: BackEaseOut), SKAction.wait(forDuration: 1.5), SKAction.move(by: CGVector(dx: 0, dy: h), duration: 0.2)])
            alertNode.run(sequence, completion: {
                alertNode.removeFromParent()
            })

        }
        else{
            let sequence = SKAction.sequence([HKEasing.moveBy(x: 0, y: -h + 10, duration: 0.2, easingFunction: BackEaseOut), SKAction.wait(forDuration: 1.5), SKAction.move(by: CGVector(dx: 0, dy: h), duration: 0.2)])
            alertNode.run(sequence, completion: {
                alertNode.removeFromParent()
            })
            
        }
    }
    
    func getLogoComponent(gameID: String, gameName: String, colour: UIColor, fontSize: CGFloat, heavyFirst: Bool = false) -> HKComponent{
        let logo = HKComponent()
        logo.isUserInteractionEnabled = false
        
        let (wordLabels, _) = getWordLabels(gameName, fontSize: fontSize, heavyFirst: heavyFirst)
        for label in wordLabels{
            logo.addChild(label)
            label.fontColor = colour
        }
        return logo
    }

    func getDilatedLogoComponent(_ gameName: String, colour: UIColor, heavyFirst: Bool = false) -> HKComponent{
        let logo = HKButton(image: ImageUtils.getBlankImage(CGSize(width: 1, height: 1), colour: UIColor.clear), dilateTapBy: CGSize(width: 400, height: 140))
        logo.isUserInteractionEnabled = false
        
        let (wordLabels, _) = getWordLabels(gameName, fontSize: 45, heavyFirst: heavyFirst)
        for label in wordLabels{
            logo.addChild(label)
            label.fontColor = colour
        }
        return logo
    }

    func getWordLabels(_ gameName: String, fontSize: CGFloat, heavyFirst: Bool = false) -> ([SKLabelNode], CGFloat){
        
        let words = gameName.components(separatedBy: " ")
        let ceilHalf = Int(ceil(Double(words.count)/2))
        let floorHalf = Int(floor(Double(words.count)/2))
        
        var totalWidth = CGFloat(0)
        var wordLabels: [SKLabelNode] = []
        var wordWidths: [CGFloat] = []
        
        let heavyFont = UIFontCache(name: dolceVitaHeavyFont.familyName, size: fontSize)
        let lightFont = UIFontCache(name: dolceVitaLightFont.familyName, size: fontSize)
        
        for pos in 0..<words.count{
            let word = words[pos]
            var font: UIFont!
            var wordLabel: SKLabelNode!
            
            if heavyFirst{
                font = pos >= floorHalf ? lightFont : heavyFont
            }
            else{
                font = pos >= ceilHalf ? heavyFont : lightFont
            }
            wordLabel = SKLabelNode(font, Colours.getColour(.black))
            wordLabel.horizontalAlignmentMode = SKLabelHorizontalAlignmentMode.left
            wordLabel.verticalAlignmentMode = SKLabelVerticalAlignmentMode.center
            wordLabel.text = word
            wordLabels.append(wordLabel)
            let wordWidth = FontUtils.textSize(word, font: font).width
            wordWidths.append(wordWidth)
            totalWidth += wordWidth
            if pos < words.count - 1{
                totalWidth += 10
            }
        }
        var xPos = -totalWidth/2
        var pos = 0
        for label in wordLabels{
            label.position.x = xPos
            xPos += wordWidths[pos] + 10
            pos += 1
        }
        return (wordLabels, totalWidth)
    }
    
    func getLiveNameComponent(_ gameName: String, heavyFirst: Bool) -> (HKComponent, CGFloat){
        let comp = HKComponent()
        let (labels, totalWidth) = getWordLabels(gameName, fontSize: 45, heavyFirst: heavyFirst)
        for l in labels{
            comp.addChild(l)
            l.fontColor = currentGamePack.logoColour
        }
        return (comp, totalWidth)
    }

    func changeGenome(_ fascinator: Fascinator, genomeName: String, gameID: String, isIPad: Bool){
        guard let genomeJsonString = FileUtils.readFile("\(genomeName)_genome", fileType: "json"),
              let dict = JsonUtils.jsonStringToObject(genomeJsonString) as? NSDictionary else {
            print("Could not load genome JSON for \(genomeName)")
            return
        }
        let genome = FascinatorLoader.convertDictToGenome(fascinator, dict: dict)
        fascinator.genome = genome
        
        let gpc = fascinator.genome[.Gameplay] as! GameplayChromosome
        
        gpc.friend.radius.intValue = gpc.friend.radius.mapValueToInt(15)
        gpc.foe.radius.intValue = gpc.foe.radius.mapValueToInt(15)
        gpc.friend.maxBalls.intValue = gpc.friend.maxBalls.mapValueToInt(20)
        gpc.foe.maxBalls.intValue = gpc.foe.maxBalls.mapValueToInt(20)
        
        // ADDED
        
        gpc.friend.spawnMinDistFromFriends.intValue = gpc.friend.spawnMinDistFromFriends.mapValueToInt(30)
        gpc.friend.spawnMinDistFromFoes.intValue = gpc.friend.spawnMinDistFromFriends.mapValueToInt(30)
        gpc.foe.spawnMinDistFromFriends.intValue = gpc.friend.spawnMinDistFromFriends.mapValueToInt(30)
        gpc.foe.spawnMinDistFromFoes.intValue = gpc.friend.spawnMinDistFromFriends.mapValueToInt(30)

        
        let drawing = FascinatorDrawing()
        
        if isIPad{
            let horizontalPath = DrawingPath()
            horizontalPath.pathPoints = [CGPoint(x: 0, y: 850), CGPoint(x: 762, y: 850)]
            let vPath0 = DrawingPath()
            vPath0.pathPoints = [CGPoint(x: 2, y: 210), CGPoint(x: 2, y: 850)]
            let vPath1 = DrawingPath()
            vPath1.pathPoints = [CGPoint(x: 153, y: 210), CGPoint(x: 153, y: 850)]
            let vPath2 = DrawingPath()
            vPath2.pathPoints = [CGPoint(x: 307, y: 210), CGPoint(x: 307, y: 850)]
            let vPath3 = DrawingPath()
            vPath3.pathPoints = [CGPoint(x: 461, y: 210), CGPoint(x: 461, y: 850)]
            let vPath4 = DrawingPath()
            vPath4.pathPoints = [CGPoint(x: 614, y: 210), CGPoint(x: 614, y: 850)]
            let vPath5 = DrawingPath()
            vPath5.pathPoints = [CGPoint(x: 760, y: 210), CGPoint(x: 760, y: 850)]
            drawing.paths = [vPath0, vPath1, vPath2, vPath3, vPath4, vPath5]
            if gameID != "TIB"{
                drawing.paths.append(horizontalPath)
            }
        }
        else{
            let horizontalPath = DrawingPath()
            horizontalPath.pathPoints = [CGPoint(x: 3, y: 903), CGPoint(x: 636, y: 903)]
            let vPath0 = DrawingPath()
            vPath0.pathPoints = [CGPoint(x: 5, y: 210), CGPoint(x: 5, y: 903)]
            let vPath1 = DrawingPath()
            vPath1.pathPoints = [CGPoint(x: 131, y: 210), CGPoint(x: 131, y: 903)]
            let vPath2 = DrawingPath()
            vPath2.pathPoints = [CGPoint(x: 259, y: 210), CGPoint(x: 259, y: 903)]
            let vPath3 = DrawingPath()
            vPath3.pathPoints = [CGPoint(x: 387, y: 210), CGPoint(x: 387, y: 903)]
            let vPath4 = DrawingPath()
            vPath4.pathPoints = [CGPoint(x: 515, y: 210), CGPoint(x: 515, y: 903)]
            let vPath5 = DrawingPath()
            vPath5.pathPoints = [CGPoint(x: 635, y: 210), CGPoint(x: 635, y: 903)]
            drawing.paths = [vPath0, vPath1, vPath2, vPath3, vPath4, vPath5]
            if gameID != "TIB"{
                drawing.paths.append(horizontalPath)
            }
        }
        
        for path in drawing.paths{
            path.strokeWidth = 3
            path.hue = 0
            path.saturation = 0
            path.brightness = 0.3
        }
        
        fascinator.chromosome = gpc
        fascinator.drawingPaths = drawing.paths
        fascinator.calculateImageLayers()
    }
    
    func handleInspiringGameAdded(){
        
        // HACK to keep buttons working when changing screen :(
        HKButton.lock = nil

        let gameName = "NEW GAME"
        let MPCGDGenome = MPCGDGenomeGenerator.getInspiringGenome()
        let timeStamp = String(Date().timeIntervalSince1970)
        let gameID = "\(gameName)@\(timeStamp)"
        _ = GameHandler.saveGame(MPCGDGenome, gameID: gameID, packID: currentGamePack.packID, isLocked: false, userID: getUser().userID)
        loadedMPCGDGenomes[gameID] = MPCGDGenome
        isLockedHash[gameID] = false
        loadUpGame(gameID, gamePackScreen: currentGamePack, immediate: false)
        currentGamePack.addGameButton(gameID)
        currentGameName = gameID
        currentGamePack.showTrayNode()
        currentGamePack.gameIDOnShow = gameID
        //genScreen.runLoadingAnimation()
    }
    
    func handleNewGameAdded(_ title: String? = nil, _ genome: MPCGDGenome? = nil) {
        
        // HACK to keep buttons working when changing screen :(
        HKButton.lock = nil
        
        let name = title != nil ? title! : "NEW GAME"
        let MPCGDGenome = genome != nil ? genome! : MPCGDGenome.getCleanSlate()
        
        let timeStamp = String(Date().timeIntervalSince1970)
        let gameID = "\(name)@\(timeStamp)"
        _ = GameHandler.saveGame(MPCGDGenome, gameID: gameID, packID: currentGamePack.packID, isLocked: false, userID: getUser().userID)
        loadedMPCGDGenomes[gameID] = MPCGDGenome
        isLockedHash[gameID] = false
        loadUpGame(gameID, gamePackScreen: currentGamePack, immediate: false)
        currentGamePack.addGameButton(gameID)
        currentGamePack.showTrayNode()
        currentGameName = gameID
        currentGamePack.gameIDOnShow = gameID
        //genScreen.runLoadingAnimation()
    }

    #if os(iOS)
        func presentViewController(_ viewControllerToPresent: UIViewController, animated: Bool, completion: (() -> Void)?) {
            viewController.present(viewControllerToPresent, animated: animated, completion: completion)
        }
    #elseif os(OSX)
        func presentViewController(viewControllerToPresent: UIAlertController, animated: Bool, completion: (() -> Void)?) {
            viewControllerToPresent.showModal()
            if completion != nil {
                completion!()
            }
        }
    #endif
    
}
