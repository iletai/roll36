import ImageIO
import os
import SwiftUI

/// One frame at a time: swipe, zoom, keep, share (DECISIONS D6 for the mark).
struct ShotDetailView: View {
    let shots: [Shot]
    @State private var index: Int

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var ask: Ask?
    @State private var notice: String?
    @State private var isSaving = false

    init(shots: [Shot], startIndex: Int) {
        self.shots = shots
        _index = State(initialValue: startIndex)
    }

    private var current: Shot? { shots.indices.contains(index) ? shots[index] : nil }

    var body: some View {
        VStack(spacing: 12) {
            header
            TabView(selection: $index) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { offset, shot in
                    FullFrame(shot: shot, imageStore: env.imageStore).padding(.horizontal, 12).tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            strip
            if let current { footer(current) }
        }
        .background(Theme.ground.ignoresSafeArea())
        .notice($notice)
        .ask($ask)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("frame")
    }

    private var header: some View {
        HStack(spacing: 8) {
            RoundButton(icon: "back", label: say("back")) { dismiss() }.accessibilityIdentifier("frame.back")
            VStack(spacing: 1) {
                Text(say("frame.of", index + 1, shots.count)).letters(.strong, size: 17)
                if let current { Text(verbatim: subtitle(current)).letters(.small, Theme.soft) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            if let current {
                let isLoved = env.favourites.ids.contains(current.id)
                RoundButton(icon: "heart", label: say(isLoved ? "frame.unlove" : "frame.love"), isOn: isLoved) {
                    Haptics.selection()
                    env.favourites.toggle(current.id)
                }
            }
        }
        .padding(.horizontal, Theme.pad).padding(.top, 8)
    }

    private func subtitle(_ shot: Shot) -> String {
        let film = FilmCatalog.profile(id: shot.stockID ?? shot.roll?.stockID ?? "")?.displayName ?? ""
        let day = shot.capturedAt.formatted(.dateTime.day().month(.defaultDigits).year().hour().minute().locale(Look.shared.locale))
        return film.isEmpty ? day : "\(film), \(day)"
    }

    private var strip: some View {
        FilmStrip {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 4) {
                        ForEach(Array(shots.enumerated()), id: \.element.id) { offset, shot in
                            Button { withAnimation(.snappy) { index = offset } } label: {
                                FrameThumbnail(shot: shot, imageStore: env.imageStore).frame(width: 45, height: 60)
                                    .overlay { if offset == index { Rectangle().strokeBorder(Theme.accent, lineWidth: 2.5) } }
                            }
                            .buttonStyle(.plain)
                            .id(offset)
                            .accessibilityLabel(Text(say("frame", shot.index + 1)))
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .onAppear { scroll.scrollTo(index, anchor: .center) }
                .onChange(of: index) { withAnimation(.snappy) { scroll.scrollTo(index, anchor: .center) } }
            }
            .frame(height: 60)
        }
    }

    private func footer(_ shot: Shot) -> some View {
        HStack(spacing: 10) {
            BigButton(title: say("frame.save"), icon: "dn", isBusy: isSaving) { save(shot) }.accessibilityIdentifier("frame.save")
            ShareLink(item: env.exportable(shot), preview: SharePreview(say("frame", shot.index + 1))) {
                HStack(spacing: 8) {
                    Glyph("share")
                    Text(say("frame.share")).letters(.button).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
        }
        .padding(.horizontal, Theme.pad).padding(.bottom, 10)
    }

    private func save(_ shot: Shot) {
        isSaving = true
        Task {
            switch await PhotoSaver.save([env.exportable(shot)]) {
            case .saved: notice = say("frame.saved")
            case .refused: ask = .photosOff
            case .failed: ask = Ask(title: say("wrong.title"), text: say("frame.notKept"))
            }
            isSaving = false
        }
    }
}

/// One page: loads the full-size JPEG, downsampled for the screen.
private struct FullFrame: View {
    let shot: Shot
    let imageStore: ImageStore
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                ZoomingPicture(image: image).accessibilityElement().accessibilityLabel(Text(say("frame", shot.index + 1))).accessibilityAddTraits(.isImage)
            } else if failed {
                VStack(spacing: 14) {
                    Glyph("warn", 34).foregroundStyle(Theme.red)
                    Text(say("frame.unreadable")).letters(.body, Theme.soft)
                }
            } else {
                Spinner(size: 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: shot.id) {
            guard let data = await imageStore.data(shot.imageFilename), let picture = await ImportViewModel.downscaled(data, maxDimension: 2400) else {
                Log.storage.error("frame does not open: \(shot.imageFilename)")
                failed = true
                return
            }
            image = picture
        }
    }
}

/// Pinch, drag, and a double tap that zooms in where it was tapped (1.0 only ever zoomed out).
private struct ZoomingPicture: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context _: Context) -> Board { Board() }
    func updateUIView(_ board: Board, context _: Context) { board.show(image) }

    final class Board: UIScrollView, UIScrollViewDelegate {
        private let picture = UIImageView()
        private var fitted = CGSize.zero

        init() {
            super.init(frame: .zero)
            delegate = self
            (maximumZoomScale, showsVerticalScrollIndicator, showsHorizontalScrollIndicator) = (5, false, false)
            contentInsetAdjustmentBehavior = .never
            picture.contentMode = .scaleAspectFit
            picture.layer.cornerRadius = 4
            picture.clipsToBounds = true
            addSubview(picture)
            let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
            twice.numberOfTapsRequired = 2
            addGestureRecognizer(twice)
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        func show(_ image: UIImage) {
            guard picture.image !== image else { return }
            picture.image = image
            fitted = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if fitted != bounds.size, let size = picture.image?.size, bounds.width > 0, size.width > 0 {
                fitted = bounds.size
                zoomScale = 1
                let scale = min(bounds.width / size.width, bounds.height / size.height)
                picture.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
                contentSize = picture.frame.size
            }
            centre()
        }

        func viewForZooming(in _: UIScrollView) -> UIView? { picture }
        func scrollViewDidZoom(_: UIScrollView) { centre() }

        private func centre() {
            let x = max(0, (bounds.width - contentSize.width) / 2), y = max(0, (bounds.height - contentSize.height) / 2)
            contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        }

        @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
            if zoomScale > 1.05 {
                setZoomScale(1, animated: true)
            } else {
                let point = tap.location(in: picture), size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
                zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
