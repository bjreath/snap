import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum Log {
  static let fileURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/Snap.log")

  static func write(_ message: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
    guard let data = line.data(using: .utf8) else { return }
    if let handle = try? FileHandle(forWritingTo: fileURL) {
      handle.seekToEndOfFile()
      handle.write(data)
      try? handle.close()
    } else {
      try? data.write(to: fileURL)
    }
  }
}

struct Layout {
  let key: String
  let x: CGFloat
  let y: CGFloat
  let width: CGFloat
  let height: CGFloat
}

enum Layouts {
  static let fileURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/snap/layouts.json")

  static let defaults: [String: [Double]] = [
    "0": [0, 0, 1, 1],
    "1": [0, 0, 0.5, 1],
    "2": [0.5, 0, 0.5, 1],
    "3": [0, 0, 0.25, 1],
    "4": [0.25, 0, 0.75, 1],
  ]

  static func writeDefaultsIfMissing() {
    guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }
    try? FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try? JSONSerialization.data(
      withJSONObject: defaults, options: [.prettyPrinted, .sortedKeys])
    try? data?.write(to: fileURL)
  }

  static func load() -> [Layout] {
    let raw: [String: [Double]]
    if let data = try? Data(contentsOf: fileURL),
      let parsed = try? JSONDecoder().decode([String: [Double]].self, from: data)
    {
      raw = parsed
    } else {
      Log.write("could not read \(fileURL.path), using default layouts")
      raw = defaults
    }

    return raw.keys.sorted().compactMap { key in
      let values = raw[key]!
      guard values.count == 4 else {
        Log.write("layout \"\(key)\" needs [x, y, width, height]")
        return nil
      }
      return Layout(key: key, x: values[0], y: values[1], width: values[2], height: values[3])
    }
  }
}

final class HotKeys {
  private var refs: [UInt32: EventHotKeyRef] = [:]
  private var handlers: [UInt32: () -> Void] = [:]
  private var nextID: UInt32 = 1

  init() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, userData in
        var hotKeyID = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
          nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
        let hotKeys = Unmanaged<HotKeys>.fromOpaque(userData!).takeUnretainedValue()
        hotKeys.handlers[hotKeyID.id]?()
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
  }

  func register(keyCode: Int, modifiers: Int, handler: @escaping () -> Void) -> UInt32? {
    let id = nextID
    nextID += 1
    var ref: EventHotKeyRef?
    let status = RegisterEventHotKey(
      UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x534E_4150, id: id),
      GetApplicationEventTarget(), 0, &ref)
    guard status == noErr, let ref else { return nil }
    refs[id] = ref
    handlers[id] = handler
    return id
  }

  func unregister(_ id: UInt32) {
    if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
    handlers[id] = nil
  }
}

enum WindowMover {
  static func focusedWindow() -> AXUIElement? {
    guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
    let appElement = AXUIElementCreateApplication(app.processIdentifier)
    var windowValue: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(
        appElement, kAXFocusedWindowAttribute as CFString, &windowValue) == .success,
      let windowValue
    else { return nil }
    return (windowValue as! AXUIElement)
  }

  static func screen(of window: AXUIElement?) -> NSScreen? {
    guard let window, let primary = NSScreen.screens.first else { return NSScreen.main }
    let axFrame = frame(of: window)
    let cocoaFrame = CGRect(
      x: axFrame.minX, y: primary.frame.height - axFrame.maxY,
      width: axFrame.width, height: axFrame.height)
    return NSScreen.screens.max { a, b in
      area(a.frame.intersection(cocoaFrame)) < area(b.frame.intersection(cocoaFrame))
    }
  }

  static func move(_ window: AXUIElement, to layout: Layout) {
    guard let primary = NSScreen.screens.first,
      let screen = screen(of: window)
    else { return }
    let visible = screen.visibleFrame
    let top = primary.frame.height - visible.maxY
    let target = CGRect(
      x: (visible.minX + visible.width * layout.x).rounded(),
      y: (top + visible.height * layout.y).rounded(),
      width: (visible.width * layout.width).rounded(),
      height: (visible.height * layout.height).rounded())

    // Setting size before and after position keeps windows that cross displays,
    // or that refuse a size larger than the space left at their old position, in bounds.
    withoutEnhancedUserInterface(for: window) {
      setSize(target.size, of: window)
      setPosition(target.origin, of: window)
      setSize(target.size, of: window)
    }

    let actual = frame(of: window)
    if abs(actual.minX - target.minX) > 1 || abs(actual.minY - target.minY) > 1
      || abs(actual.width - target.width) > 1 || abs(actual.height - target.height) > 1
    {
      Log.write("layout \(layout.key) wanted \(target) but the window is at \(actual)")
    }
  }

  // Assistive tools turn on AXEnhancedUserInterface. While it's on, apps such as Safari
  // report success for back-to-back moves and resizes but undo or ignore some of them.
  private static func withoutEnhancedUserInterface(for window: AXUIElement, _ body: () -> Void) {
    let attribute = "AXEnhancedUserInterface" as CFString
    var pid: pid_t = 0
    guard AXUIElementGetPid(window, &pid) == .success else { return body() }
    let app = AXUIElementCreateApplication(pid)
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, attribute, &value) == .success,
      (value as? Bool) == true
    else { return body() }

    AXUIElementSetAttributeValue(app, attribute, kCFBooleanFalse)
    defer { AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue) }
    body()
  }

  private static func frame(of window: AXUIElement) -> CGRect {
    var position = CGPoint.zero
    var size = CGSize.zero
    var value: CFTypeRef?
    if AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success,
      let value
    {
      AXValueGetValue(value as! AXValue, .cgPoint, &position)
    }
    if AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &value) == .success,
      let value
    {
      AXValueGetValue(value as! AXValue, .cgSize, &size)
    }
    return CGRect(origin: position, size: size)
  }

  private static func area(_ rect: CGRect) -> CGFloat {
    rect.isNull ? 0 : rect.width * rect.height
  }

  private static func setPosition(_ point: CGPoint, of window: AXUIElement) {
    var point = point
    if let value = AXValueCreate(.cgPoint, &point) {
      AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }
  }

  private static func setSize(_ size: CGSize, of window: AXUIElement) {
    var size = size
    if let value = AXValueCreate(.cgSize, &size) {
      AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }
  }
}

func hex(_ value: UInt32, alpha: CGFloat = 1) -> NSColor {
  NSColor(
    srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
    blue: CGFloat(value & 0xFF) / 255, alpha: alpha)
}

/// The colors of one tile: its layout region, outline and label.
struct Accent {
  let fill: NSColor
  let deep: NSColor
  let highlight: NSColor
  let line: NSColor
}

struct Theme {
  let name: String
  let panelTop: NSColor
  let panelBottom: NSColor
  let sheen: NSColor
  let border: [NSColor]
  let outerGlow: NSColor
  let hint: NSColor
  let screenFill: NSColor
  /// Follows the system: light or dark appearance, untinted glass, SF Pro text and a hairline
  /// border, instead of a dark, glowing, monospaced panel.
  var native = false
  var borderWidth: CGFloat = 3.5
  var glowOpacity: Float = 0.6
  /// Tints the Liquid Glass background on macOS 26 and later.
  var glassTint: NSColor? { native ? nil : panelTop.withAlphaComponent(0.7) }
  /// Draws mortar lines over each layout region, so it reads as a wall of bricks.
  var bricks = false
  /// The accent for tile `index` of `count`.
  let accent: (_ index: Int, _ count: Int) -> Accent

  static let tokyoNight: Theme = {
    let accent = Accent(
      fill: hex(0xDB809E), deep: hex(0x7B4A92), highlight: hex(0xF2D2D6), line: hex(0xCD7A99))
    return Theme(
      name: "tokyo-night",
      panelTop: hex(0x2A2033, alpha: 0.82), panelBottom: hex(0x1A1420, alpha: 0.88),
      sheen: hex(0xDB809E, alpha: 0.10),
      border: [hex(0xDB809E), hex(0x9B5DB5, alpha: 0.85), hex(0xDB809E)],
      outerGlow: hex(0xDB809E), hint: hex(0xF2D2D6, alpha: 0.7),
      screenFill: hex(0x311E4C, alpha: 0.55),
      accent: { _, _ in accent })
  }()

  static let matrix: Theme = {
    let accent = Accent(
      fill: hex(0x00FF41), deep: hex(0x005F16), highlight: hex(0xD2FFDC), line: hex(0x00FF41))
    return Theme(
      name: "matrix",
      panelTop: hex(0x03120A, alpha: 0.93), panelBottom: hex(0x000000, alpha: 0.96),
      sheen: hex(0x00FF41, alpha: 0.06),
      border: [hex(0x00FF41), hex(0x00A82B, alpha: 0.9), hex(0x00FF41)],
      outerGlow: hex(0x00FF41), hint: hex(0x00FF41, alpha: 0.75),
      screenFill: hex(0x002A0E, alpha: 0.6),
      accent: { _, _ in accent })
  }()

  static let rainbow: Theme = {
    func hue(_ h: CGFloat, alpha: CGFloat = 1) -> NSColor {
      NSColor(hue: h, saturation: 0.72, brightness: 1, alpha: alpha)
    }
    let black = NSColor.black
    let white = NSColor.white
    return Theme(
      name: "rainbow",
      panelTop: hex(0x0B0B10, alpha: 0.93), panelBottom: hex(0x000000, alpha: 0.96),
      sheen: hex(0xFFFFFF, alpha: 0.05),
      border: stride(from: 0, through: 6, by: 1).map { hue(CGFloat($0) / 6) },
      outerGlow: hue(0.80), hint: hex(0xFFFFFF, alpha: 0.7),
      screenFill: hex(0x16161E, alpha: 0.7),
      accent: { index, count in
        // Red through violet across the row, whatever the number of tiles.
        let color = hue(count > 1 ? 0.80 * CGFloat(index) / CGFloat(count - 1) : 0)
        return Accent(
          fill: color, deep: color.blended(withFraction: 0.55, of: black)!,
          highlight: color.blended(withFraction: 0.65, of: white)!, line: color)
      })
  }()

  static let mrRobot: Theme = {
    let accent = Accent(
      fill: hex(0xE3211B), deep: hex(0x6E0B0B), highlight: hex(0xFF8F86), line: hex(0xE3211B))
    return Theme(
      name: "mr-robot",
      panelTop: hex(0x0A0303, alpha: 0.94), panelBottom: hex(0x000000, alpha: 0.97),
      sheen: hex(0xE3211B, alpha: 0.05),
      border: [hex(0xE3211B), hex(0x9A1410, alpha: 0.9), hex(0xE3211B)],
      outerGlow: hex(0xE3211B), hint: hex(0xE3211B, alpha: 0.85),
      screenFill: hex(0x1A0505, alpha: 0.65),
      bricks: true,
      accent: { _, _ in accent })
  }()

  /// Matches macOS: the accent color from System Settings, in light or dark mode.
  static let system: Theme = {
    var theme = Theme(
      name: "system",
      panelTop: NSColor.windowBackgroundColor.withAlphaComponent(0.85),
      panelBottom: NSColor.windowBackgroundColor.withAlphaComponent(0.92),
      sheen: .clear,
      border: [.separatorColor, .separatorColor],
      outerGlow: .black, hint: .secondaryLabelColor,
      screenFill: .quaternaryLabelColor,
      accent: { _, _ in
        // Read on every show, so a new accent color applies the next time the panel opens.
        let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? hex(0x0A84FF)
        return Accent(
          fill: color, deep: color.blended(withFraction: 0.25, of: .black)!,
          highlight: color.blended(withFraction: 0.35, of: .white)!, line: color)
      })
    theme.native = true
    theme.borderWidth = 1
    theme.glowOpacity = 0.3
    return theme
  }()

  static let all = [tokyoNight, matrix, rainbow, mrRobot, system]
  static let fallback = tokyoNight

  static func named(_ name: String) -> Theme? {
    let normalized = name.lowercased()
      .replacingOccurrences(of: " ", with: "-")
      .replacingOccurrences(of: "_", with: "-")
    return all.first { $0.name == normalized }
  }
}

enum Settings {
  static let fileURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/snap/settings.json")

  static let defaults: [String: String] = ["theme": Theme.fallback.name]

  static func writeDefaultsIfMissing() {
    guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }
    try? FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try? JSONSerialization.data(
      withJSONObject: defaults, options: [.prettyPrinted, .sortedKeys])
    try? data?.write(to: fileURL)
  }

  static func theme() -> Theme {
    guard let data = try? Data(contentsOf: fileURL),
      let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
      Log.write("could not read \(fileURL.path), using the \(Theme.fallback.name) theme")
      return Theme.fallback
    }
    guard let name = settings["theme"] as? String else { return Theme.fallback }
    guard let theme = Theme.named(name) else {
      let names = Theme.all.map(\.name).joined(separator: ", ")
      Log.write("unknown theme \"\(name)\", expected one of: \(names)")
      return Theme.fallback
    }
    return theme
  }
}

final class LayoutTileView: NSView {
  static let labelHeight: CGFloat = 48

  private let layout: Layout
  private let theme: Theme
  private let accent: Accent
  var isSelected = false {
    didSet { needsDisplay = true }
  }

  init(layout: Layout, theme: Theme, accent: Accent, frame: NSRect) {
    self.layout = layout
    self.theme = theme
    self.accent = accent
    super.init(frame: frame)
  }

  required init?(coder: NSCoder) { nil }

  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    let screenRect = NSRect(
      x: 0, y: 0, width: bounds.width, height: bounds.height - Self.labelHeight
    ).insetBy(dx: 10, dy: 10)
    let screenPath = NSBezierPath(roundedRect: screenRect, xRadius: 9, yRadius: 9)
    theme.screenFill.setFill()
    screenPath.fill()
    accent.line.withAlphaComponent(isSelected ? 0.9 : 0.3).setStroke()
    screenPath.lineWidth = isSelected ? 3 : 2
    screenPath.stroke()

    let inner = screenRect.insetBy(dx: 6, dy: 6)
    let region = NSRect(
      x: inner.minX + inner.width * layout.x,
      y: inner.minY + inner.height * layout.y,
      width: inner.width * layout.width,
      height: inner.height * layout.height
    ).insetBy(dx: 1.5, dy: 1.5)
    let regionPath = NSBezierPath(roundedRect: region, xRadius: 5, yRadius: 5)

    NSGraphicsContext.saveGraphicsState()
    let glow = NSShadow()
    if theme.native {
      glow.shadowColor = accent.fill.withAlphaComponent(isSelected ? 0.7 : 0)
      glow.shadowBlurRadius = 8
    } else {
      glow.shadowColor = accent.fill.withAlphaComponent(isSelected ? 0.95 : 0.6)
      glow.shadowBlurRadius = isSelected ? 18 : 10
    }
    glow.shadowOffset = .zero
    glow.set()
    accent.fill.setFill()
    regionPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(
      starting: isSelected ? accent.highlight : accent.fill,
      ending: accent.deep
    )!.draw(in: regionPath, angle: 90)
    if theme.bricks { drawBricks(in: region, clippedTo: regionPath) }

    let label = NSAttributedString(
      string: layout.key,
      attributes: [
        .font: theme.native
          ? NSFont.systemFont(ofSize: 20, weight: .semibold)
          : NSFont.monospacedSystemFont(ofSize: 22, weight: .semibold),
        .foregroundColor: theme.native
          ? (isSelected ? accent.fill : NSColor.secondaryLabelColor)
          : (isSelected ? accent.highlight : accent.line.withAlphaComponent(0.85)),
      ])
    let labelSize = label.size()
    label.draw(
      at: NSPoint(
        x: (bounds.width - labelSize.width) / 2,
        y: screenRect.maxY + 10 + (Self.labelHeight - 10 - labelSize.height) / 2))
  }

  private func drawBricks(in rect: NSRect, clippedTo clip: NSBezierPath) {
    let rowHeight: CGFloat = 9
    let brickWidth: CGFloat = 19
    let mortar = NSBezierPath()
    var row = 0
    var y = rect.minY + rowHeight
    while y < rect.maxY {
      mortar.move(to: NSPoint(x: rect.minX, y: y))
      mortar.line(to: NSPoint(x: rect.maxX, y: y))
      y += rowHeight
    }
    y = rect.minY
    while y < rect.maxY {
      var x = rect.minX + (row.isMultiple(of: 2) ? brickWidth : brickWidth / 2)
      while x < rect.maxX {
        mortar.move(to: NSPoint(x: x, y: y))
        mortar.line(to: NSPoint(x: x, y: min(y + rowHeight, rect.maxY)))
        x += brickWidth
      }
      y += rowHeight
      row += 1
    }
    NSGraphicsContext.saveGraphicsState()
    clip.setClip()
    NSColor.black.withAlphaComponent(0.6).setStroke()
    mortar.lineWidth = 1.5
    mortar.stroke()
    NSGraphicsContext.restoreGraphicsState()
  }
}

final class HUDFrameView: NSView {
  static let cornerRadius: CGFloat = 30

  private let theme: Theme
  /// When the card sits on Liquid Glass, the glass is the background: draw only the border.
  private let onGlass: Bool

  init(theme: Theme, onGlass: Bool, frame: NSRect) {
    self.theme = theme
    self.onGlass = onGlass
    super.init(frame: frame)
  }

  required init?(coder: NSCoder) { nil }

  override func draw(_ dirtyRect: NSRect) {
    if !onGlass { drawBackground() }
    drawBorder()
  }

  private func drawBackground() {
    let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
    let path = NSBezierPath(
      roundedRect: rect, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
    NSGradient(starting: theme.panelTop, ending: theme.panelBottom)!.draw(in: path, angle: -90)

    NSGradient(
      starting: theme.sheen, ending: .clear
    )!.draw(
      in: NSBezierPath(
        roundedRect: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2),
        xRadius: Self.cornerRadius, yRadius: Self.cornerRadius),
      angle: 90)
  }

  private func drawBorder() {
    let borderGradient = NSGradient(colors: theme.border)!
    let strokeImage = NSImage(size: bounds.size, flipped: false) { imageRect in
      borderGradient.draw(in: imageRect, angle: -35)
      return true
    }
    NSGraphicsContext.saveGraphicsState()
    let outline = NSBezierPath(
      roundedRect: bounds, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
    outline.append(
      NSBezierPath(
        roundedRect: bounds.insetBy(dx: theme.borderWidth, dy: theme.borderWidth),
        xRadius: Self.cornerRadius - theme.borderWidth,
        yRadius: Self.cornerRadius - theme.borderWidth
      ).reversed)
    outline.setClip()
    strokeImage.draw(in: bounds)
    NSGraphicsContext.restoreGraphicsState()

  }

}

final class Overlay {
  private static let glowMargin: CGFloat = 64
  private static let padding: CGFloat = 42
  private static let maxTileWidth: CGFloat = 204
  private static let tileSpacing: CGFloat = 18
  private static let hintHeight: CGFloat = 24
  private static let hintGap: CGFloat = 24

  private var panel: NSPanel?
  private var tiles: [String: LayoutTileView] = [:]
  private var generation = 0

  func show(_ layouts: [Layout], theme: Theme, on screen: NSScreen) {
    panel?.orderOut(nil)
    generation += 1

    let visible = screen.visibleFrame
    let aspect = screen.frame.height / screen.frame.width
    let count = CGFloat(max(layouts.count, 1))
    // Shrink the tiles when a full row of them would not fit on the screen.
    let roomForTiles =
      visible.width * 0.94 - (Self.glowMargin + Self.padding) * 2 - (count - 1) * Self.tileSpacing
    let tileWidth = min(Self.maxTileWidth, (roomForTiles / count).rounded(.down))
    let tileHeight = (tileWidth * aspect).rounded() + LayoutTileView.labelHeight
    let tilesWidth = count * tileWidth + (count - 1) * Self.tileSpacing
    let cardWidth = max(tilesWidth, 480) + Self.padding * 2
    let cardHeight = Self.padding * 2 + Self.hintHeight + Self.hintGap + tileHeight
    let cardFrame = NSRect(
      x: Self.glowMargin, y: Self.glowMargin, width: cardWidth, height: cardHeight)

    let panelSize = NSSize(
      width: cardWidth + Self.glowMargin * 2, height: cardHeight + Self.glowMargin * 2)
    let frame = NSRect(
      x: (visible.midX - panelSize.width / 2).rounded(),
      y: (visible.midY - panelSize.height / 2).rounded(),
      width: panelSize.width, height: panelSize.height)

    let panel = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    // nil follows the system's light or dark mode.
    panel.appearance = theme.native ? nil : NSAppearance(named: .vibrantDark)

    let root = NSView(frame: NSRect(origin: .zero, size: panelSize))
    root.wantsLayer = true
    panel.contentView = root

    let glow = NSView(frame: cardFrame)
    glow.wantsLayer = true
    if let layer = glow.layer {
      layer.shadowPath = CGPath(
        roundedRect: glow.bounds, cornerWidth: HUDFrameView.cornerRadius,
        cornerHeight: HUDFrameView.cornerRadius, transform: nil)
      layer.shadowColor = theme.outerGlow.cgColor
      layer.shadowOpacity = theme.glowOpacity
      layer.shadowRadius = 40
      layer.shadowOffset = .zero
    }
    root.addSubview(glow)

    let onGlass: Bool
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView(frame: cardFrame)
      glass.style = .regular
      glass.cornerRadius = HUDFrameView.cornerRadius
      glass.tintColor = theme.glassTint
      glass.appearance = theme.native ? nil : NSAppearance(named: .darkAqua)
      root.addSubview(glass)
      onGlass = true
    } else {
      let blur = NSVisualEffectView(frame: cardFrame)
      blur.material = .hudWindow
      blur.blendingMode = .behindWindow
      blur.state = .active
      blur.maskImage = Self.roundedMask(radius: HUDFrameView.cornerRadius)
      root.addSubview(blur)
      onGlass = false
    }

    let card = HUDFrameView(theme: theme, onGlass: onGlass, frame: cardFrame)
    root.addSubview(card)

    let hint = NSTextField(labelWithAttributedString: NSAttributedString(
      string: theme.native ? "Select a layout  ·  Esc to cancel" : "SELECT LAYOUT  ·  ESC TO CANCEL",
      attributes: [
        .font: theme.native
          ? NSFont.systemFont(ofSize: 17, weight: .medium)
          : NSFont.monospacedSystemFont(ofSize: 18, weight: .medium),
        .foregroundColor: theme.hint,
        .kern: theme.native ? 0 : 3.3,
      ]))
    hint.alignment = .center
    hint.frame = NSRect(
      x: Self.padding, y: cardHeight - Self.padding - Self.hintHeight,
      width: cardWidth - Self.padding * 2, height: Self.hintHeight)
    card.addSubview(hint)

    tiles = [:]
    var x = ((cardWidth - tilesWidth) / 2).rounded()
    for (index, layout) in layouts.enumerated() {
      let tile = LayoutTileView(
        layout: layout, theme: theme, accent: theme.accent(index, layouts.count),
        frame: NSRect(x: x, y: Self.padding, width: tileWidth, height: tileHeight))
      card.addSubview(tile)
      tiles[layout.key] = tile
      x += tileWidth + Self.tileSpacing
    }

    panel.alphaValue = 0
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.14
      panel.animator().alphaValue = 1
    }
    self.panel = panel
  }

  func hide(selecting key: String? = nil) {
    guard let panel else { return }
    self.panel = nil
    let shownGeneration = generation
    if let key { tiles[key]?.isSelected = true }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = key == nil ? 0.12 : 0.28
      panel.animator().alphaValue = 0
    } completionHandler: { [weak self] in
      panel.orderOut(nil)
      if self?.generation == shownGeneration { self?.tiles = [:] }
    }
  }

  private static func roundedMask(radius: CGFloat) -> NSImage {
    let edge = radius * 2 + 1
    let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
      return true
    }
    image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
    image.resizingMode = .stretch
    return image
  }
}

final class Snap {
  static let keyCodes: [String: Int] = [
    "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
    "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
  ]
  static let modeTimeout: TimeInterval = 4

  private let hotKeys = HotKeys()
  private let overlay = Overlay()
  private var modeHotKeyIDs: [UInt32] = []
  private var modeTimer: Timer?

  func start() {
    Layouts.writeDefaultsIfMissing()
    Settings.writeDefaultsIfMissing()

    let trusted = AXIsProcessTrustedWithOptions(
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    Log.write("started, accessibility trusted: \(trusted)")

    let registered = hotKeys.register(
      keyCode: kVK_Space, modifiers: cmdKey | shiftKey
    ) { [weak self] in
      self?.enterMode()
    }
    if registered == nil {
      Log.write("Cmd+Shift+Space is already taken by another app")
    }
  }

  private func enterMode() {
    guard modeHotKeyIDs.isEmpty else { return }

    let window = WindowMover.focusedWindow()
    let layouts = Layouts.load().filter { layout in
      guard Self.keyCodes[layout.key] != nil else {
        Log.write("layout key \"\(layout.key)\" must be a single digit")
        return false
      }
      return true
    }

    for layout in layouts {
      if let id = hotKeys.register(keyCode: Self.keyCodes[layout.key]!, modifiers: 0, handler: {
        [weak self] in
        self?.exitMode(selecting: layout.key)
        if let window {
          WindowMover.move(window, to: layout)
        } else {
          Log.write("no focused window to move")
        }
      }) {
        modeHotKeyIDs.append(id)
      }
    }

    if let id = hotKeys.register(keyCode: kVK_Escape, modifiers: 0, handler: { [weak self] in
      self?.exitMode()
    }) {
      modeHotKeyIDs.append(id)
    }

    if let screen = WindowMover.screen(of: window) {
      overlay.show(layouts, theme: Settings.theme(), on: screen)
    }

    modeTimer = Timer.scheduledTimer(withTimeInterval: Self.modeTimeout, repeats: false) {
      [weak self] _ in
      self?.exitMode()
    }
  }

  private func exitMode(selecting key: String? = nil) {
    modeTimer?.invalidate()
    modeTimer = nil
    modeHotKeyIDs.forEach(hotKeys.unregister)
    modeHotKeyIDs.removeAll()
    overlay.hide(selecting: key)
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let snap = Snap()
snap.start()
app.run()
