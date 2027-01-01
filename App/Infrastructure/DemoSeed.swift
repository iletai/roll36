#if DEBUG
    import os
    import SwiftData
    import SwiftUI
    import UIKit

    /// Debug-only demo data for the App Store screenshots (scripts/screenshots.sh).
    /// Launch with `-demoSeed`.
    /// Compiled out of Release builds, so shipping builds never look at launch arguments for this.
    enum DemoSeed {
        nonisolated static let isEnabled = CommandLine.arguments.contains("-demoSeed")

        private static let hour: TimeInterval = 3600

        /// The scenes of the film shelf stand in for photos someone took.
        private static let scenes = ["gold200", "portra400", "fuji400h", "provia100", "ultramax400", "portra800", "velvia50", "ektar100", "hp5", "cinestill800t"]

        static func photoData(_ number: Int) -> Data? {
            Art.picture(.plain, scenes[number % scenes.count])?.jpegData(compressionQuality: 0.9)
        }

        /// Stand-in for the live picture in the simulator.
        static var previewImage: UIImage? { Art.picture(.plain, "cinestill800t") }

        /// `-seedImport`: the import screen opens with a photo, as if it had been picked.
        static var importPhoto: Data? { CommandLine.arguments.contains("-seedImport") ? photoData(1) : nil }

        /// Seeds five rolls, one per state, when asked to and the store is empty (so relaunching is a no-op).
        static func seedIfNeeded(_ env: AppEnvironment) async {
            guard isEnabled, (try? env.repository.rolls().isEmpty) == true else { return }
            let variants = makeVariants()
            guard !variants.isEmpty else {
                Log.app.error("Demo seed: no scenes")
                return
            }
            let now = Date.now
            do {
                // Order in the Darkroom list is createdAt descending.
                let developing = try await shoot(
                    env,
                    variants,
                    RollSpec(stockID: "expiredGold", capacity: 24, frames: 24, created: now - 3 * hour)
                )
                developing.developStartedAt = now - 0.4 * RollRepository.developDuration
                _ = try await shoot(env, variants, RollSpec(stockID: "ultramax400", frames: 22, created: now - 4 * hour))
                let portra = try await shoot(
                    env,
                    variants,
                    RollSpec(stockID: "portra400", frames: 15, processed: true, created: now - 26 * hour)
                )
                portra.developStartedAt = now - 2 * hour
                // What the roll of the sheet screen shows: a full roll.
                let gold = try await shoot(env, variants, RollSpec(stockID: "gold200", frames: 36, processed: true, created: now - 30 * hour))
                gold.developStartedAt = now - 2 * hour
                let trix = try await shoot(
                    env,
                    variants,
                    RollSpec(stockID: "trix400", frames: 12, processed: true, created: now - 50 * hour, offset: 7)
                )
                trix.developStartedAt = now - 2 * hour
                _ = try await shoot(env, variants, RollSpec(stockID: "cinestill800t", frames: 12, isInCamera: true, created: now - 70 * hour))
                try env.modelContainer.mainContext.save()
            } catch {
                Log.app.error("Demo seed failed: \(error)")
            }
        }

        private struct RollSpec {
            var stockID: String
            var capacity = 36
            var frames: Int
            /// Only developed rolls show their frames, so only those go through the film engine.
            var processed = false
            var isInCamera = false
            var created: Date
            /// First sample frame; also shifts the capture times so both developed rolls interleave in the "recent frames" strip.
            var offset = 0
        }

        private static func shoot(_ env: AppEnvironment, _ variants: [Data], _ spec: RollSpec) async throws -> Roll {
            let roll = try env.repository.startRoll(stockID: spec.stockID, capacity: spec.capacity)
            roll.createdAt = spec.created
            let profile = FilmCatalog.profile(id: spec.stockID) ?? FilmCatalog.free
            for index in 0 ..< spec.frames {
                let source = variants[(spec.offset + index) % variants.count]
                let jpeg = spec.processed ? try await env.filmEngine.process(source, profile: profile) : source
                let shot = try await env.repository.appendShot(jpeg: jpeg, to: roll)
                shot.capturedAt = spec.created.addingTimeInterval(TimeInterval(index) * 120 + (spec.offset == 0 ? 0 : 60))
            }
            // Short of the capacity means the roll was finished early, i.e. it is no longer in the camera.
            if spec.frames < spec.capacity, !spec.isInCamera { try env.repository.finishEarly(roll) }
            return roll
        }

        private static func makeVariants() -> [Data] {
            scenes.indices.compactMap(photoData)
        }
    }

    /// Holds the UI back (plain ground) until the demo store is seeded, so no screen ever reads half-seeded data.
    struct DemoSeedGate<Content: View>: View {
        let env: AppEnvironment
        @ViewBuilder let content: () -> Content
        @State private var isReady = !DemoSeed.isEnabled

        var body: some View {
            if isReady {
                content()
            } else {
                Theme.ground.ignoresSafeArea()
                    .task {
                        await DemoSeed.seedIfNeeded(env)
                        isReady = true
                    }
            }
        }
    }
#endif
