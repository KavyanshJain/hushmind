import SwiftUI

struct SourceQuote: View {
    let text: String
    let palette: JournalPalette

    var body: some View {
        Text(text)
            .font(.system(size: 15, design: .serif))
            .foregroundStyle(palette.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 10)
            .overlay(alignment: .leading) { Rectangle().fill(palette.rule).frame(width: 2) }
    }
}
