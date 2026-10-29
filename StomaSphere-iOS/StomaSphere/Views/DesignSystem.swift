import SwiftUI

enum Theme {
    // Supplied palette: navy, deep blue, teal, pale aqua and cool gray.
    static let navy = Color(hex: 0x082C40)
    static let deepBlue = Color(hex: 0x074B6C)
    static let teal = Color(hex: 0x5596A8)
    static let aqua = Color(hex: 0x9BCEDB)
    static let coolGray = Color(hex: 0xCDD8DF)
    static let forest = deepBlue
    static let sage = aqua.opacity(0.32)
    static let paper = Color(hex: 0xF3F7F9)
    static let ink = navy
    static let muted = Color(hex: 0x3E6273)
    static let blue = deepBlue
    static let apricot = deepBlue

}
struct CareCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.forest.opacity(0.07)))
    }
}
struct BrandMark: View {
    var body: some View {
        Image("BrandLogo").resizable().scaledToFit().frame(width: 125, height: 121)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("StomaSphere")
    }
}
struct CareButtonStyle: ButtonStyle {
    var secondary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.body, design: .rounded, weight: .semibold))
            .frame(maxWidth: .infinity).padding(.vertical, 15).padding(.horizontal, 12)
            .foregroundStyle(secondary ? Theme.forest : .white)
            .background(secondary ? Theme.sage : Theme.forest, in: RoundedRectangle(cornerRadius: 15))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
struct SourceLabel: View {
    let source: ContentSource
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let value = source.url, let url = URL(string: value) {
                Link(destination: url) { Label(source.title, systemImage: "arrow.up.right").font(.caption) }.padding(.vertical, 6)
            } else { Text(source.title).font(.caption).foregroundStyle(Theme.muted) }
            Text(source.review).font(.caption2).foregroundStyle(Theme.muted)
        }
    }
}
struct ConcernBanner: View {
    let flag: CareFlag
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(flag.content.title, systemImage: flag.severity == .urgent ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .font(.subheadline.weight(.semibold))
            Text(flag.content.detail).font(.subheadline)
            SourceLabel(source: flag.content.source)
        }.foregroundStyle(flag.severity == .urgent ? Color(red: 0.57, green: 0.22, blue: 0.17) : Color(red: 0.52, green: 0.38, blue: 0.19))
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(flag.severity == .urgent ? Color.red.opacity(0.07) : Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
            .accessibilityElement(children: .combine)
    }
}
struct LocalOnlyFooter: View {
    var body: some View {
        Label("On this device. No accounts. No cloud sync.", systemImage: "lock.shield")
            .font(.caption2).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 8)
    }
}
extension Double {
    var careFormatted: String { formatted(.number.precision(.fractionLength(0...1))) }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}
