import SwiftUI

/// Sprocket holes along one edge.
struct Holes: View {
    var hole = CGSize(width: 11, height: 7)
    var color = Theme.hole

    var body: some View {
        Canvas { context, size in
            let step = hole.width + 7, count = Int((size.width + 7) / step), start = (size.width - CGFloat(count) * step + 7) / 2
            for index in 0 ..< max(count, 0) {
                let rect = CGRect(x: start + CGFloat(index) * step, y: 0, width: hole.width, height: hole.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
            }
        }
        .frame(height: hole.height)
        .accessibilityHidden(true)
    }
}

/// A piece of film with whatever is exposed on it.
struct FilmStrip<Frames: View>: View {
    @ViewBuilder let frames: Frames

    var body: some View {
        VStack(spacing: 5) {
            Holes()
            frames
            Holes()
        }
        .padding(.vertical, 5)
        .background(Theme.film)
    }
}

/// Before and after with a handle to drag. Starts in the middle.
struct Compare<Before: View, After: View>: View {
    let name: String
    var tagsTop: CGFloat = 12
    /// Room for a button in the top right corner.
    var tagsEnd: CGFloat = 10
    @ViewBuilder let before: Before
    @ViewBuilder let after: After
    @State private var share = 0.42

    var body: some View {
        GeometryReader { space in
            let x = space.size.width * share
            ZStack(alignment: .topLeading) {
                after.frame(width: space.size.width, height: space.size.height)
                before.frame(width: space.size.width, height: space.size.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                Rectangle().fill(.white).frame(width: 2).offset(x: x - 1)
                Circle().fill(.white).frame(width: 34, height: 34)
                    .overlay {
                        HStack(spacing: 0) {
                            Glyph("back", 15)
                            Glyph("go", 15)
                        }
                        .foregroundStyle(Color(hex: 0x1C1A19))
                    }
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                    .position(x: x, y: space.size.height * 0.5)
                HStack {
                    tag(say("compare.before")).opacity(share > 0.25 ? 1 : 0)
                    Spacer()
                    tag(name).opacity(share < 0.75 ? 1 : 0)
                }
                .padding(.leading, 10).padding(.trailing, tagsEnd).padding(.top, tagsTop)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4).onChanged { drag in
                share = min(max(drag.location.x / max(space.size.width, 1), 0.02), 0.98)
            })
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel(Text(say("compare.label", name)))
        .accessibilityValue(Text(verbatim: "\(Int(share * 100))%"))
        .accessibilityAdjustableAction { share = min(max(share + ($0 == .increment ? 0.2 : -0.2), 0.02), 0.98) }
    }

    private func tag(_ text: String) -> some View {
        Text(text).letters(.smallStrong, size: 13, .white)
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Theme.veil, in: Capsule())
    }
}

/// A saved frame, small.
struct FrameThumbnail: View {
    let shot: Shot
    let imageStore: ImageStore
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Theme.film.overlay {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed {
                Glyph("warn", 20).foregroundStyle(Theme.red).accessibilityLabel(Text(say("frame.unreadable")))
            }
        }
        .clipped()
        .task(id: shot.thumbnailFilename) {
            let url = imageStore.thumbnailURL(shot.thumbnailFilename)
            image = await Self.load(url)
            failed = image == nil && !Task.isCancelled
        }
    }

    @concurrent private nonisolated static func load(_ url: URL) async -> UIImage? {
        guard let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }
}
