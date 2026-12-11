import SwiftUI

public struct SuggestionStrip: View {
    @ObservedObject private var words: WordSuggestions = .shared
    public let theme: KeyboardTheme

    public init(theme: KeyboardTheme) {
        self.theme = theme
    }

    public var body: some View {
        let text = theme.chromeTextColor
        HStack(spacing: 5) {
            if words.suggestions.isEmpty {
                Text(words.currentWord.isEmpty ? "Suggestions appear as you type" : words.currentWord)
                    .font(.system(size: 11))
                    .foregroundStyle(text.opacity(0.45))
                    .lineLimit(1)
            } else {
                ForEach(Array(words.suggestions.enumerated()), id: \.offset) { index, word in
                    Button {
                        words.accept(word)
                    } label: {
                        Text(word)
                            .font(.system(size: 11.5, weight: index == 0 ? .semibold : .medium))
                            .foregroundStyle(text)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .frame(height: 20)
                            .background(text.opacity(0.12), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Suggestion \(word)")
                }
            }
        }
        .frame(maxWidth: 380, alignment: .leading)
        .clipped()
    }
}
