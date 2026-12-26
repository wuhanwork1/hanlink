import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var streamChannel: FlutterMethodChannel?

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // Intentionally do not call super.applicationDidFinishLaunching to avoid
    // superclass selector override issues; register channel on main runloop.
    self.registerStreamChannelIfNeeded(attempt: 0)
  }

  private func registerStreamChannelIfNeeded(attempt: Int) {
    guard streamChannel == nil else { return }

    let controller = NSApplication.shared.windows.compactMap {
      $0.contentViewController as? FlutterViewController
    }.first

    guard let flutterController = controller else {
      if attempt < 30 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
          self?.registerStreamChannelIfNeeded(attempt: attempt + 1)
        }
      }
      return
    }

    let channel = FlutterMethodChannel(
      name: "io.hanlink.app/stream",
      binaryMessenger: flutterController.engine.binaryMessenger
    )
    self.streamChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handleStreamMethod(call, result: result)
    }
  }

  // MARK: - Method channel dispatch

  private func handleStreamMethod(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isCaptureSupported":
      result(true)

    case "requestScreenPermission":
      var granted = CGPreflightScreenCaptureAccess()
      if !granted {
        _ = CGRequestScreenCaptureAccess()
        granted = CGPreflightScreenCaptureAccess()
      }
      let dict: [String: Any] = [
        "granted": granted,
        "message": granted ? "ok" : "Screen Recording permission not granted yet"
      ]
      result(dict)

    case "startCapture":
      result(CGPreflightScreenCaptureAccess())

    case "captureFrame":
      let args = call.arguments as? [String: Any]
      let q = min(max(intArg(args, key: "quality", defaultValue: 60), 10), 98)
      captureFrameJPEG(quality: q, result: result)

    case "stopCapture":
      result(true)

    case "mouseMove":
      let args = call.arguments as? [String: Any]
      let nx = doubleArg(args, key: "nx", defaultValue: 0.0)
      let ny = doubleArg(args, key: "ny", defaultValue: 0.0)
      let point = screenPoint(nx: nx, ny: ny)
      CGEvent(
        mouseEventSource: nil,
        mouseType: .mouseMoved,
        mouseCursorPosition: point,
        mouseButton: .left
      )?.post(tap: .cghidEventTap)
      result(true)

    case "mouseButton":
      handleMouseButton(call.arguments as? [String: Any], result: result)

    case "mouseScroll":
      handleMouseScroll(call.arguments as? [String: Any], result: result)

    case "keyEvent":
      handleKeyEvent(call.arguments as? [String: Any], result: result)

    case "textInput":
      handleTextInput(call.arguments as? [String: Any], result: result)

    case "openScreenSettings":
      openSettingsPane(
        "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
        result: result
      )

    case "openAccessibilitySettings":
      openSettingsPane(
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        result: result
      )

    case "isAccessibilityEnabled":
      result(AXIsProcessTrusted())

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Argument helpers

  private func intArg(_ args: [String: Any]?, key: String, defaultValue: Int) -> Int {
    if let num = args?[key] as? NSNumber { return num.intValue }
    if let val = args?[key] as? Int { return val }
    return defaultValue
  }

  private func doubleArg(_ args: [String: Any]?, key: String, defaultValue: Double) -> Double {
    if let num = args?[key] as? NSNumber { return num.doubleValue }
    if let val = args?[key] as? Double { return val }
    if let val = args?[key] as? Int { return Double(val) }
    return defaultValue
  }

  private func boolArg(_ args: [String: Any]?, key: String, defaultValue: Bool) -> Bool {
    if let num = args?[key] as? NSNumber { return num.boolValue }
    if let val = args?[key] as? Bool { return val }
    return defaultValue
  }

  // MARK: - Screen capture

  private func captureFrameJPEG(quality: Int, result: @escaping FlutterResult) {
    // Uses CoreGraphics screen capture of the main display at best resolution.
    guard let cgImage = CGWindowListCreateImage(
      .infinite,
      .optionOnScreenOnly,
      kCGNullWindowID,
      [.bestResolution]
    ) else {
      result(FlutterError(
        code: "CAPTURE_FAILED",
        message: "Screen capture failed; check Screen Recording permission",
        details: nil
      ))
      return
    }

    let rep = NSBitmapImageRep(cgImage: cgImage)
    let jpegData = rep.representation(
      using: .jpeg,
      properties: [.compressionFactor: NSNumber(value: Double(quality) / 100.0)]
    )

    guard let data = jpegData else {
      result(FlutterError(
        code: "CAPTURE_FAILED",
        message: "Screen capture JPEG encoding failed",
        details: nil
      ))
      return
    }

    let dict: [String: Any] = [
      "width": Int32(cgImage.width),
      "height": Int32(cgImage.height),
      "jpeg": FlutterStandardTypedData(bytes: data)
    ]
    result(dict)
  }

  // MARK: - Pointer input

  // CoreGraphics uses top-left global display coordinates (points).
  private func screenPoint(nx: Double, ny: Double) -> CGPoint {
    let cx = min(max(nx, 0.0), 1.0)
    let cy = min(max(ny, 0.0), 1.0)
    let bounds = CGDisplayBounds(CGMainDisplayID())
    return CGPoint(
      x: bounds.origin.x + CGFloat(cx) * bounds.width,
      y: bounds.origin.y + CGFloat(cy) * bounds.height
    )
  }

  private func handleMouseButton(_ args: [String: Any]?, result: @escaping FlutterResult) {
    let buttonNum = intArg(args, key: "button", defaultValue: 0)
    let down = boolArg(args, key: "down", defaultValue: true)

    let eventType: CGEventType
    let mouseButton: CGMouseButton
    switch buttonNum {
    case 1:
      eventType = down ? .rightMouseDown : .rightMouseUp
      mouseButton = .right
    case 2:
      eventType = down ? .otherMouseDown : .otherMouseUp
      mouseButton = .center
    default:
      // 0 (and unknown buttons) map to left button.
      eventType = down ? .leftMouseDown : .leftMouseUp
      mouseButton = .left
    }

    let pos = CGEvent(source: nil)?.location ?? screenPoint(nx: 0.5, ny: 0.5)
    CGEvent(
      mouseEventSource: nil,
      mouseType: eventType,
      mouseCursorPosition: pos,
      mouseButton: mouseButton
    )?.post(tap: .cghidEventTap)
    result(true)
  }

  private func handleMouseScroll(_ args: [String: Any]?, result: @escaping FlutterResult) {
    let dx = doubleArg(args, key: "dx", defaultValue: 0.0)
    let dy = doubleArg(args, key: "dy", defaultValue: 0.0)

    // HanLink convention: dy > 0 means scroll down.
    // macOS convention: positive wheel1 scrolls up, negative wheel1 scrolls down.
    // Therefore wheel1 = -dy * 120 makes dy > 0 produce negative wheel1 (scroll down).
    // Clamp to Int32-safe range to prevent overflow traps on extreme deltas.
    let wheel1 = Int32(min(max(-dy * 120.0, -32768.0), 32767.0))
    let wheel2 = Int32(min(max(-dx * 120.0, -32768.0), 32767.0))

    if let ev = CGEvent(
      scrollWheelEvent2Source: nil,
      units: .pixel,
      wheelCount: 1,
      wheel1: wheel1,
      wheel2: wheel2,
      wheel3: 0
    ) {
      if wheel2 != 0 {
        ev.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Int64(wheel2))
      }
      ev.post(tap: .cghidEventTap)
    }
    result(true)
  }

  // MARK: - Keyboard input

  private let specialKeyCodes: [String: CGKeyCode] = [
    "Enter": 36,        // kVK_Return
    "Backspace": 51,    // kVK_Delete
    "Tab": 48,          // kVK_Tab
    "Escape": 53,       // kVK_Escape
    "Space": 49,        // kVK_Space
    "ArrowUp": 126,     // kVK_UpArrow
    "ArrowDown": 125,   // kVK_DownArrow
    "ArrowLeft": 123,   // kVK_LeftArrow
    "ArrowRight": 124,  // kVK_RightArrow
    "Delete": 117,      // kVK_ForwardDelete
    "Home": 115,        // kVK_Home
    "End": 119,         // kVK_End
    "PageUp": 116,      // kVK_PageUp
    "PageDown": 121,    // kVK_PageDown
    "F1": 122,
    "F2": 120,
    "F3": 99,
    "F4": 118,
    "F5": 96,
    "F6": 97,
    "F7": 98,
    "F8": 100,
    "F9": 101,
    "F10": 109,
    "F11": 103,
    "F12": 111
  ]

  // ANSI US keyboard layout virtual keycodes (letters, digits, common punctuation).
  private let ansiKeyCodes: [String: CGKeyCode] = [
    "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5,
    "h": 4, "i": 34, "j": 38, "k": 40, "l": 37, "m": 46, "n": 45,
    "o": 31, "p": 35, "q": 12, "r": 15, "s": 1, "t": 17, "u": 32,
    "v": 9, "w": 13, "x": 7, "y": 16, "z": 6,
    "0": 29, "1": 18, "2": 19, "3": 20, "4": 21,
    "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
    "=": 24, "-": 27, "]": 30, "[": 33, "'": 39, ";": 41,
    "\\": 42, ",": 43, "/": 44, ".": 47, "`": 50, " ": 49
  ]

  private func handleKeyEvent(_ args: [String: Any]?, result: @escaping FlutterResult) {
    let key = (args?["key"] as? String) ?? ""
    let down = boolArg(args, key: "down", defaultValue: true)
    let ctrl = boolArg(args, key: "ctrl", defaultValue: false)
    let alt = boolArg(args, key: "alt", defaultValue: false)
    var shift = boolArg(args, key: "shift", defaultValue: false)
    let meta = boolArg(args, key: "meta", defaultValue: false)

    var vk: CGKeyCode? = specialKeyCodes[key]
    if vk == nil, key.count == 1, let firstChar = key.first {
      if firstChar.isUppercase {
        shift = true
      }
      let lower = String(firstChar).lowercased()
      vk = ansiKeyCodes[lower]
    }

    guard let virtualKey = vk else {
      result(false)
      return
    }

    var flags = CGEventFlags()
    if ctrl { flags.insert(.maskControl) }
    if alt { flags.insert(.maskAlternate) }
    if shift { flags.insert(.maskShift) }
    if meta { flags.insert(.maskCommand) }

    guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: virtualKey, keyDown: down) else {
      result(false)
      return
    }
    ev.flags = flags
    ev.post(tap: .cghidEventTap)
    result(true)
  }

  private func handleTextInput(_ args: [String: Any]?, result: @escaping FlutterResult) {
    let text = (args?["text"] as? String) ?? ""
    let utf16: [UniChar] = Array(text.utf16)
    guard !utf16.isEmpty else {
      result(false)
      return
    }

    for isDown in [true, false] {
      guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown) else {
        continue
      }
      utf16.withUnsafeBufferPointer { buf in
        ev.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: buf.baseAddress)
      }
      ev.post(tap: .cghidEventTap)
    }
    result(true)
  }

  // MARK: - System settings helpers

  private func openSettingsPane(_ urlString: String, result: @escaping FlutterResult) {
    guard let url = URL(string: urlString) else {
      result(false)
      return
    }
    _ = NSWorkspace.shared.open(url)
    result(true)
  }
}
