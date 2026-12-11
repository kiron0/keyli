import Carbon
import Foundation
import CoreGraphics
import AppKit

public final class PhysicalKeyboardMonitor: ObservableObject {
    public static let shared = PhysicalKeyboardMonitor()

    @Published public private(set) var isRunning: Bool = false

    public var hasVisibleKeyboard: Bool = false {
        didSet {
            if oldValue != hasVisibleKeyboard {
                refresh()
            }
        }
    }

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private var wakeObservers: [NSObjectProtocol] = []

    private init() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        wakeObservers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.rearm()
            }
        }
    }

    public var needsSoundFallback: Bool {
        let config = ConfigStore.shared.config
        return config.playKeyClickSound && config.keySoundsForPhysicalTyping
    }

    public func rearm() {
        if isRunning {
            stop()
        }
        refresh()
    }

    public var needsEventTap: Bool {
        let config = ConfigStore.shared.config
        return (config.isPhysicalMonitoringEnabled && hasVisibleKeyboard)
            || (config.playKeyClickSound && config.keySoundsForPhysicalTyping)
            || config.keystrokeOverlayEnabled
            || (config.wordSuggestionsEnabled && config.learnWordsFromTyping)
    }

    public func refresh() {
        let oldIsRunningForRefresh = isRunning
        let shouldRun = needsEventTap

        if shouldRun {
            start()
        } else {
            stop()
        }
        if isRunning && needsSoundFallback {
            SecureInputKeySoundFallback.shared.start()
        } else {
            SecureInputKeySoundFallback.shared.stop()
        }
        if oldIsRunningForRefresh != isRunning {
            DispatchQueue.main.async {
                PermissionsManager.shared.checkPermissions()
            }
        }
    }

    public func start() {
        guard !isRunning else { return }

        let eventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << PhysicalKeyMap.systemDefinedEventType)

        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        let eventCallback: CGEventTapCallBack = { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
            guard let refcon = refcon else {
                return Unmanaged.passUnretained(event)
            }
            let monitor = Unmanaged<PhysicalKeyboardMonitor>.fromOpaque(refcon).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = monitor.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                monitor.clearPressedKeys()
                KeySoundEngine.shared.releaseAll(source: .physical)
                return Unmanaged.passUnretained(event)
            }

            monitor.handleCGEvent(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(eventMask),
            callback: eventCallback,
            userInfo: selfPointer
        )

        guard let tap = tap else { return }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.isRunning = true
    }

    public func stop() {
        guard isRunning else { return }

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
        }

        self.eventTap = nil
        self.runLoopSource = nil
        self.isRunning = false
        SecureInputKeySoundFallback.shared.stop()
        clearPressedKeys()
        KeySoundEngine.shared.releaseAll(source: .physical)
    }

    public func clearPressedKeys() {
        if !KeyboardState.shared.pressedPhysicalKeyCodes.isEmpty {
            KeyboardState.shared.pressedPhysicalKeyCodes.removeAll()
        }
    }

    func handleCGEvent(type: CGEventType, event: CGEvent, state: KeyboardState = .shared) {
        if event.getIntegerValueField(.eventSourceUserData) == KeyliConstants.syntheticEventUserData {
            return
        }
        if isRunning && PhysicalKeyboardLockService.shared.isLocked {
            return
        }

        let available = state.availableKeyCodes
        let config = ConfigStore.shared.config
        let highlightsKeys = hasVisibleKeyboard && config.isPhysicalMonitoringEnabled

        if type.rawValue == PhysicalKeyMap.systemDefinedEventType {
            if isRunning && !highlightsKeys {
                return
            }
            guard let nsEvent = NSEvent(cgEvent: event),
                  nsEvent.subtype.rawValue == PhysicalKeyMap.auxControlButtonsSubtype,
                  let media = PhysicalKeyMap.mediaKeyCode(forData1: nsEvent.data1),
                  available.contains(media.keyCode) else {
                return
            }
            setPressed(media.keyCode, media.isDown, state: state)
            return
        }

        let rawKeyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))

        if isRunning && config.keySoundsForPhysicalTyping {
            playSound(type: type, event: event, keyCode: rawKeyCode)
            if type == .keyDown,
               event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
               SecureInputKeySoundFallback.shared.isRunning {
                SecureInputKeySoundFallback.shared.noteTapKeyDown(rawKeyCode)
            }
        }

        if isRunning && type == .keyDown && config.keystrokeOverlayEnabled
            && (!IsSecureEventInputEnabled() || !event.flags.intersection([.maskCommand, .maskControl]).isEmpty) {
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
            let character = length > 0 ? String(utf16CodeUnits: chars, count: length) : nil
            let flags = event.flags
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let printable = character.flatMap { $0.unicodeScalars.allSatisfy { $0.value >= 32 } ? $0 : nil }
            DispatchQueue.main.async {
                KeystrokeOverlay.shared.handleKeyDown(keyCode: rawKeyCode, flags: flags, character: printable, isRepeat: isRepeat)
            }
        }

        if isRunning && type == .keyDown && config.wordSuggestionsEnabled && config.learnWordsFromTyping && !IsSecureEventInputEnabled() {
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
            let flags = event.flags
            let input = WordSuggestions.classifyPhysical(
                keyCode: rawKeyCode,
                characters: length > 0 ? String(utf16CodeUnits: chars, count: length) : nil,
                command: flags.contains(.maskCommand),
                control: flags.contains(.maskControl)
            )
            if input != .ignore {
                DispatchQueue.main.async {
                    WordSuggestions.shared.didTypePhysically(input)
                }
            }
        }

        if isRunning && !highlightsKeys {
            return
        }

        switch type {
        case .keyDown, .keyUp:
            guard let keyCode = PhysicalKeyMap.displayKeyCode(for: rawKeyCode, availableKeyCodes: available) else { return }
            setPressed(keyCode, type == .keyDown, state: state)
        case .flagsChanged:
            let flags = event.flags
            state.setModifiers(
                shift: flags.contains(.maskShift),
                option: flags.contains(.maskAlternate),
                control: flags.contains(.maskControl),
                command: flags.contains(.maskCommand),
                capsLock: flags.contains(.maskAlphaShift)
            )
            guard let isDown = PhysicalKeyMap.isModifierDown(keyCode: rawKeyCode, flags: flags),
                  let keyCode = PhysicalKeyMap.displayKeyCode(for: rawKeyCode, availableKeyCodes: available) else { return }
            setPressed(keyCode, isDown, state: state)
        default:
            break
        }
    }

    private func playSound(type: CGEventType, event: CGEvent, keyCode: UInt16) {
        let sounds = KeySoundEngine.shared
        switch type {
        case .keyDown:
            sounds.keyDown(keyCode, source: .physical, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        case .keyUp:
            sounds.keyUp(keyCode, source: .physical)
        case .flagsChanged:
            if keyCode == 57 {
                sounds.tap(keyCode, source: .physical)
            } else if let isDown = PhysicalKeyMap.isModifierDown(keyCode: keyCode, flags: event.flags) {
                if isDown {
                    sounds.keyDown(keyCode, source: .physical)
                } else {
                    sounds.keyUp(keyCode, source: .physical)
                }
            }
        default:
            break
        }
    }

    private func setPressed(_ keyCode: UInt16, _ isDown: Bool, state: KeyboardState) {
        let contains = state.pressedPhysicalKeyCodes.contains(keyCode)
        if isDown && !contains {
            state.pressedPhysicalKeyCodes.insert(keyCode)
        } else if !isDown && contains {
            state.pressedPhysicalKeyCodes.remove(keyCode)
        }
    }
}
