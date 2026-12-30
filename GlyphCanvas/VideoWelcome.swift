import PhotosUI
import SwiftUI

/// The picker and its short example work independently. No Photos or speech access is needed to preview.
struct VideoWelcome<Actions: View>: View {
    enum Mode { case transition, captions }
    let mode: Mode
    let title: LocalizedStringKey
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 42

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                GlyphWelcomeLayout(allowsColumns: !dynamicTypeSize.isAccessibilitySize) {
                    VideoPostcard(captions: mode == .captions)
                    VStack(alignment: .leading, spacing: 20) {
                        Text(title)
                            .font(.system(size: geometry.size.width >= 760 ? titleSize * 1.24 : titleSize, design: .serif))
                            .tracking(-1)
                            .foregroundStyle(GalleryTheme.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        actions
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(22)
                .frame(maxWidth: 1120, minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
            .glyphScrollEdges()
        }
    }
}

struct VideoSourceButton: View {
    let title: LocalizedStringKey
    let symbol: String
    @Binding var selection: PhotosPickerItem?
    let loading: Bool
    var loaded = false
    var prominent = true
    var thumbnail: CGImage?

    var body: some View {
        PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
            HStack(spacing: 10) {
                if loading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: loaded ? "checkmark.circle.fill" : symbol)
                        .font(.title3)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable().scaledToFill()
                        .frame(width: 44, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .font(.headline)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(GlyphButtonStyle(surface: prominent ? .filled : .tinted))
        .accessibilityValue(loaded ? "Ready, tap to replace" : "")
        .help(Text(loaded ? "Ready, tap to replace" : "Choose from Photos"))
    }
}

private struct VideoPostcard: View {
    let captions: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started: Date?
    private var playing: Bool { started != nil }
    private var action: LocalizedStringKey { playing ? "Stop playback" : "Play" }
    private var description: LocalizedStringKey {
        captions
            ? "Pick a video with someone talking. What they say becomes a pile of words along the bottom of the frame, changing line by line, so the captions are part of the video."
            : "Pick a background clip and an incoming clip. The incoming clip's first frame builds itself out of glyphs on top of the background, then starts playing."
    }

    var body: some View {
        Button { started = playing ? nil : .now } label: {
            TimelineView(.animation(minimumInterval: 1 / 24, paused: !playing || reduceMotion)) { clock in
                let elapsed = started.map { clock.date.timeIntervalSince($0) } ?? 0
                let progress = reduceMotion ? 1 : min(1, max(0, (elapsed - 0.5) / 1.5))
                scene(progress: progress)
            }
            .aspectRatio(1.5, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .topLeading) {
                Image(systemName: playing ? "stop.fill" : "play.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.65), in: Circle())
                    .padding(12)
            }
        }
        .buttonStyle(GlyphButtonStyle())
        .accessibilityLabel(Text(action))
        .accessibilityHint(Text(playing ? "" : description))
        .help(Text(action))
        .task(id: started) {
            guard playing else { return }
            do {
                try await Task.sleep(for: .seconds(3))
                withAnimation(GlyphMotion.fade) { started = nil }
            } catch {}
        }
        .onDisappear { started = nil }
    }

    @ViewBuilder
    private func scene(progress: Double) -> some View {
        if captions {
            // Use the same line placement and type treatment as the exported video.
            SunsetPrint(night: false)
                .overlay(alignment: .bottom) {
                    if playing {
                        caption(Self.sunset)
                    } else {
                        Text("Sunset")
                            .font(.system(.title, design: .monospaced, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(color: .black, radius: 3, y: 1)
                            .padding(18)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                    }
                }
                .overlay {
                    if playing {
                        SunsetPrint(night: true)
                            .overlay { caption(Self.aurora) }
                            .opacity(progress)
                    }
                }
        } else {
            SunsetPrint(night: false)
                .overlay {
                    SunsetPrint(night: true)
                        .mask { glyphCurtain(progress: playing ? progress : 0.5) }
                }
        }
    }

    private static let sunset = makeCaption(String(localized: "Sunset"))
    private static let aurora = makeCaption(String(localized: "Aurora"))

    private static func makeCaption(_ text: String) -> CGImage? {
        let size = CGSize(width: 1080, height: 720)
        let words = CaptionLayout.placements(text: text, size: size, seed: 3)
        return CaptionLayout.render(words, size: size)
    }

    @ViewBuilder
    private func caption(_ image: CGImage?) -> some View {
        if let image { Image(decorative: image, scale: 2).resizable() }
    }

    private func glyphCurtain(progress: Double) -> some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 540, y: size.height / 360)
            let symbols = ["%", "#", "+", "*", "8", "&", ":", "@"].map {
                context.resolve(Text(verbatim: $0).font(.system(size: 18, weight: .heavy, design: .monospaced)))
            }
            for row in 0..<24 {
                let y = CGFloat(row) * 15
                let edge = CGFloat(760 - progress * 980) + (180 - y) * 0.32
                let solid = min(540, max(0, edge + 78 + CGFloat(row * 41 % 25)))
                context.fill(Path(CGRect(x: solid, y: y, width: 540 - solid, height: 15.5)), with: .color(.black))
                for column in 0..<45 {
                    let x = CGFloat(column * 12 + 6)
                    let jitter = (column * 73 + row * 19 + row * column * 31) % 100
                    guard x < solid + 3, x > edge - CGFloat(jitter) else { continue }
                    context.draw(symbols[jitter % symbols.count], at: CGPoint(x: x, y: y + 7))
                }
            }
        }
    }
}

/// Two frames from a hand-drawn coastal scene, in a common 540 × 360 coordinate space.
private struct SunsetPrint: View {
    let night: Bool

    var body: some View {
        Canvas(opaque: true) { context, size in
            context.scaleBy(x: size.width / 540, y: size.height / 360)
            let sky = night ? [Color(0x161539), Color(0x704EB2), Color(0xF08CC1)]
                            : [Color(0xEE5566), Color(0xFF9063), Color(0xFFDD8F)]
            let light = night ? Color(0xD5F8FF) : Color(0xFFF6B7)
            let x: CGFloat = night ? 385 : 155
            context.fill(Path(CGRect(x: 0, y: 0, width: 540, height: 226)),
                         with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: 226)))
            if night {
                for i in 0..<80 {
                    let center = CGPoint(x: i * 71 % 540, y: (i * i * 31 + 3 * i) % 175)
                    let radius: CGFloat = i.isMultiple(of: 9) ? 2 : 0.85
                    context.fill(Path(ellipseIn: CGRect(origin: center, size: .zero).insetBy(dx: -radius, dy: -radius)), with: .color(light))
                }
            }
            for radius: CGFloat in [124, 99, 80, 65] {
                let disc = CGRect(x: x - radius, y: 128 - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: disc), with: .color(light.opacity(radius == 65 ? 1 : 0.09)))
            }
            let near = night ? Color(0x241D56) : Color(0x76366D)
            let far = night ? Color(0x6853A0) : Color(0xDC6563)
            func ridge(_ heights: [CGFloat], ink: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: 360))
                for (index, height) in heights.enumerated() {
                    path.addLine(to: CGPoint(x: 540 * CGFloat(index) / CGFloat(heights.count - 1), y: height))
                }
                path.addLine(to: CGPoint(x: 540, y: 360))
                context.fill(path, with: .color(ink))
            }
            ridge([129, 119, 146, 167, 157, 180, 161, 136, 153, 117, 82, 123, 162, 174, 144, 153, 134], ink: far)
            ridge([116, 144, 149, 196, 206, 191, 189, 159, 144, 162, 204, 190, 175, 146, 107], ink: near)
            let lake = night ? [Color(0xAC87FF), Color(0x261F69)] : [Color(0xFFB377), Color(0x94306E)]
            context.fill(Path(CGRect(x: 0, y: 214, width: 540, height: 146)),
                         with: .linearGradient(Gradient(colors: lake), startPoint: CGPoint(x: 0, y: 214), endPoint: CGPoint(x: 0, y: 360)))
            for i in 0..<32 {
                let width = CGFloat(128 - i * 3 - (i * i % 26))
                let dx = CGFloat(i * 7 % 17 - 8)
                let rect = CGRect(x: x + dx - width / 2, y: 216 + CGFloat(i * 4), width: width, height: 2)
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(light.opacity(0.9 - Double(i) / 45)))
            }
            ridge([179, 204, 231, 249, 266, 304, 342, 356, 336, 297, 245, 232, 199, 157],
                  ink: night ? Color(0x151833) : Color(0x3B244D))
        }
    }
}

private extension Color {
    init(_ rgb: UInt32) {
        self.init(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
