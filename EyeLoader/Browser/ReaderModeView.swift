import SwiftUI

struct ReaderArticle: Identifiable {
    let id = UUID()
    let title: String
    let paragraphs: [String]
    let sourceURL: URL?
}

/// A clean, text-first reading surface. It does not replace or navigate the original webpage.
struct ReaderModeView: View {
    let article: ReaderArticle

    @Environment(\.dismiss) private var dismiss
    @State private var fontSize: CGFloat = 18
    @State private var colorSchemeOverride: ColorScheme?

    private var readerBackground: Color {
        Color(uiColor: .systemBackground)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(article.title)
                        .font(.system(size: fontSize + 11, weight: .bold, design: .serif))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let host = article.sourceURL?.host {
                        Text(host)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph)
                            .font(.system(size: fontSize, weight: .regular, design: .serif))
                            .foregroundStyle(.primary)
                            .lineSpacing(max(4, fontSize * 0.32))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 24)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
            }
            .background(readerBackground.ignoresSafeArea())
            .navigationTitle("Reader")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    Button {
                        fontSize = max(15, fontSize - 1)
                    } label: {
                        Image(systemName: "textformat.size.smaller")
                    }
                    .disabled(fontSize <= 15)
                    .accessibilityLabel("Decrease text size")

                    Button {
                        fontSize = min(26, fontSize + 1)
                    } label: {
                        Image(systemName: "textformat.size.larger")
                    }
                    .disabled(fontSize >= 26)
                    .accessibilityLabel("Increase text size")
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            colorSchemeOverride = nil
                        } label: {
                            Label("System", systemImage: colorSchemeOverride == nil ? "checkmark" : "circle")
                        }
                        Button {
                            colorSchemeOverride = .light
                        } label: {
                            Label("Light", systemImage: colorSchemeOverride == .light ? "checkmark" : "sun.max")
                        }
                        Button {
                            colorSchemeOverride = .dark
                        } label: {
                            Label("Dark", systemImage: colorSchemeOverride == .dark ? "checkmark" : "moon")
                        }
                    } label: {
                        Image(systemName: "circle.lefthalf.filled")
                    }
                    .accessibilityLabel("Reader appearance")

                    Button("Done") { dismiss() }
                        .foregroundColor(Theme.accent)
                }
            }
        }
        .preferredColorScheme(colorSchemeOverride)
    }
}
