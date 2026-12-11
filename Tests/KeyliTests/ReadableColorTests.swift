import Testing
import Foundation
@testable import Keyli

@Suite("Readable Color")
struct ReadableColorTests {
    @Test func themeColorsStayReadableOnTheirActualSurfaces() {
        for theme in KeyboardTheme.builtInThemes + [.appleNativeLight] {
            for background in [theme.backgroundColorHex, theme.keycapBaseColorHex] {
                for preferred in [theme.keycapTextColorHex, theme.accentColorHex] {
                    let resolved = ReadableColor.resolve(preferred, on: background)
                    #expect(ReadableColor.contrast(resolved, on: background) >= 4.5,
                            "\(theme.name): \(resolved) on \(background)")
                }
            }
        }
        #expect(ReadableColor.resolve("#FFFFFF", on: "#FFFFFF") == "#000000")
        #expect(ReadableColor.resolve("#000000", on: "#000000") == "#FFFFFF")
    }

    @Test func shortcutKeysMapToModifiers() throws {
        let state = try #require(ShortcutManager.modifierState(for: ["⌘", "⇧", "T"]))
        #expect(state.isCommandActive && state.isShiftActive)
        #expect(!state.isOptionActive && !state.isControlActive)
        #expect(ShortcutManager.modifierState(for: ["⌘"]) == nil)
        #expect(ShortcutManager.keysToCarbon(keys: ["⌘", "⇧", "T"])?.keyCode == 17)
    }

    @Test func oldConfigsWithSnippetsStillDecode() throws {
        let old = #"{"snippetBarEnabled": true, "snippets": [{"id": "s1", "title": "Sig", "kind": "text", "text": "Hi", "keys": []}], "keyRemaps": [{"keyId": "k_0", "action": {"snippet": {"_0": "s1"}}}, {"keyId": "k_1", "action": {"key": {"_0": 53}}}]}"#
        let decoded = try JSONDecoder().decode(KeyliConfig.self, from: Data(old.utf8))
        #expect(decoded.keyRemaps == [KeyRemap(keyId: "k_1", action: .key(53))])
        #expect(!ShortcutAction.allCases.map(\.rawValue).contains("toggleSnippets"))
    }
}
