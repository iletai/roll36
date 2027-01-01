import CoreTransferable
import os
import Photos
import UIKit
import UniformTypeIdentifiers

/// What leaves the app: single frames, whole rolls and the contact print. Frames carry the day they were shot, also those of 1.0,
/// which had lost it; the "ROLL 36" mark is added for people who have not bought anything (DECISIONS D6).
nonisolated struct ExportableFrame: Transferable {
    let filename: String
    let takenAt: Date
    let imageStore: ImageStore
    let filmEngine: FilmEngine
    let watermark: Bool

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { try await $0.jpeg() }
    }

    func jpeg() async throws -> Data {
        guard let data = await imageStore.data(filename) else { throw ImageStore.StoreError.readFailed }
        return watermark ? try await filmEngine.watermarked(data) : data
    }
}

enum PhotoSaver {
    enum Outcome: Equatable {
        case saved(Int), refused, failed(saved: Int)
    }

    /// Add-only permission: the app never reads the library. `progress` counts saved frames.
    static func save(_ frames: [ExportableFrame], progress: (Int) -> Void = { _ in }) async -> Outcome {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .refused }
        var saved = 0
        for frame in frames {
            do {
                try await add(frame.jpeg(), takenAt: frame.takenAt)
                saved += 1
                progress(saved)
            } catch {
                Log.app.error("save to Photos failed: \(error)")
                return .failed(saved: saved)
            }
        }
        return .saved(saved)
    }

    /// `performChanges` calls back on its own queue, so nothing in here may belong to the main actor.
    private nonisolated static func add(_ data: Data, takenAt: Date) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: data, options: nil)
            request.creationDate = takenAt
        }
    }
}

/// The whole roll on one sheet of photo paper, strip by strip.
nonisolated struct ContactPrint: Transferable {
    let title: String
    let day: String
    let thumbnails: [URL]
    let mark: String?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { print in
            guard let data = print.render() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
    }

    static let perStrip = 6

    func render(width: CGFloat = 2400) -> Data? {
        let strips = max(1, (thumbnails.count + Self.perStrip - 1) / Self.perStrip)
        let margin = width * 0.045, usable = width - margin * 2, gap = width * 0.012
        let frame = (usable - gap * CGFloat(Self.perStrip + 1)) / CGFloat(Self.perStrip), picture = frame * 4 / 3
        let edge = width * 0.03, strip = picture + edge * 2, head = width * 0.1
        let size = CGSize(width: width, height: head + CGFloat(strips) * (strip + gap * 1.6) + margin)
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { context in
            UIColor(white: 0.98, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            write(title, at: CGPoint(x: margin, y: margin * 0.8), size: width * 0.032, color: UIColor(hex: 0x1C1A19), weight: .semibold)
            write(day, at: CGPoint(x: width - margin, y: margin), size: width * 0.02, color: UIColor(hex: 0x565C5E), weight: .regular, fromRight: true)
            for row in 0 ..< strips {
                let y = head + CGFloat(row) * (strip + gap * 1.6)
                UIColor(hex: 0x17110E).setFill()
                context.fill(CGRect(x: margin, y: y, width: usable, height: strip))
                holes(y: y, strip: strip, edge: edge, from: margin, to: margin + usable)
                for column in 0 ..< Self.perStrip {
                    let index = row * Self.perStrip + column
                    guard thumbnails.indices.contains(index) else { break }
                    let box = CGRect(x: margin + gap + CGFloat(column) * (frame + gap), y: y + edge, width: frame, height: picture)
                    draw(thumbnails[index], in: box, context: context.cgContext)
                    write("\(index + 1)", at: CGPoint(x: box.minX, y: box.maxY + edge * 0.05), size: edge * 0.34, color: UIColor(hex: 0xFFB35C), weight: .semibold)
                }
            }
            if let mark {
                write(mark, at: CGPoint(x: width - margin, y: size.height - margin * 0.75), size: width * 0.015, color: UIColor(hex: 0x8A8F91), weight: .regular, fromRight: true)
            }
        }
    }

    private func holes(y: CGFloat, strip: CGFloat, edge: CGFloat, from left: CGFloat, to right: CGFloat) {
        UIColor(white: 0.98, alpha: 1).setFill()
        let hole = CGSize(width: edge * 0.42, height: edge * 0.3)
        var x = left + edge * 0.3
        while x + hole.width < right {
            for top in [y + edge * 0.28, y + strip - edge * 0.42] {
                UIBezierPath(roundedRect: CGRect(origin: CGPoint(x: x, y: top), size: hole), cornerRadius: hole.height * 0.25).fill()
            }
            x += edge * 0.95
        }
    }

    private func draw(_ url: URL, in box: CGRect, context: CGContext) {
        guard let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return }
        let scale = max(box.width / image.size.width, box.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        context.saveGState()
        context.clip(to: box)
        image.draw(in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height))
        context.restoreGState()
    }

    private func write(_ text: String, at point: CGPoint, size: CGFloat, color: UIColor, weight: UIFont.Weight, fromRight: Bool = false) {
        let line = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
        line.draw(at: fromRight ? CGPoint(x: point.x - line.size().width, y: point.y) : point)
    }
}
