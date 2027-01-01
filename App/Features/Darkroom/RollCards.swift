import SwiftUI

/// The roll in the tank, under the red lamp.
struct DevelopingCard: View {
    let roll: Roll
    let now: Date
    @AppStorage(DevelopReminder.key) private var reminds = true

    var body: some View {
        if case let .developing(progress, readyAt) = roll.state(now: now) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Canister(film: roll.stockID, kind: .stand, width: 138)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(say("darkroom.developing", roll.title)).letters(.small, Theme.lampSoft).lineLimit(2)
                        Text(verbatim: DevelopingTicker.remainingText(until: readyAt, now: now))
                            .letters(.huge, size: 42, Theme.lampText).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        Text(say("darkroom.readyAt", readyAt.formatted(.dateTime.hour().minute().locale(Look.shared.locale))))
                            .letters(.small, Theme.lampSoft)
                        if reminds {
                            HStack(spacing: 6) {
                                Glyph("bell", 18)
                                Text(say("darkroom.bell")).letters(.smallStrong, size: 13, Theme.lampText)
                            }
                            .foregroundStyle(Theme.lampText)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.22), in: Capsule())
                            .padding(.top, 4)
                        }
                    }
                }
                stages(progress)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RadialGradient(colors: [Theme.lamp, Theme.lampDeep, Theme.lampEdge], center: UnitPoint(x: 0.22, y: 0.4), startRadius: 0, endRadius: 320)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("darkroom.developing")
        }
    }

    private func stages(_ progress: Double) -> some View {
        VStack(spacing: 8) {
            GeometryReader { space in
                Capsule().fill(.black.opacity(0.32))
                Capsule().fill(Color(hex: 0xFFD0B8)).frame(width: max(6, space.size.width * progress))
            }
            .frame(height: 6)
            HStack {
                ForEach(1 ... DevelopingTicker.stageCount, id: \.self) { stage in
                    let isReached = stage <= DevelopingTicker.stage(progress: progress)
                    Text(say("stage.\(stage)")).letters(isReached ? .smallStrong : .small, size: 13, isReached ? Theme.lampText : Color(hex: 0xFFAB94))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if stage < DevelopingTicker.stageCount { Spacer(minLength: 2) }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// A finished roll that still has to go into the tank.
struct WaitingCard: View {
    let roll: Roll
    let action: DevelopingTicker.DevelopAction
    let readyAt: Date?
    let now: Date
    let develop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Canister(film: roll.stockID, width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(roll.title).letters(.strong)
                    Text(count("frames.waiting", roll.shots.count)).letters(.small, Theme.soft)
                    if action == .waitForPrevious, let readyAt {
                        Text(say("roll.waits", DevelopingTicker.remainingText(until: readyAt, now: now))).letters(.small, Theme.soft)
                    }
                }
                Spacer(minLength: 0)
            }
            if action == .develop {
                BigButton(title: say("roll.develop"), icon: "tank", action: develop).accessibilityIdentifier("darkroom.develop")
            } else {
                BigButton(title: say("roll.parallel"), icon: "tank", kind: .second, action: develop).accessibilityIdentifier("darkroom.parallel")
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// The roll that is still in the camera.
struct LoadedRow: View {
    let roll: Roll
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                Canister(film: roll.stockID, width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(roll.title).letters(.strong)
                    Text(say("darkroom.loaded", roll.shots.count, roll.capacity)).letters(.small, Theme.soft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Glyph("go", 20).foregroundStyle(Theme.soft)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
    }
}

/// A developed roll with the start of its film.
struct RollCard: View {
    let roll: Roll
    let now: Date
    let open: () -> Void
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(roll.title).letters(.strong, size: 17)
                        Text(verbatim: roll.isImportRoll ? count("frames", roll.shots.count) : "\(roll.day), \(count("frames", roll.shots.count))")
                            .letters(.small, Theme.soft)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Glyph("go", 20).foregroundStyle(Theme.soft)
                }
                .padding(.horizontal, 16)
                FilmStrip {
                    Color.clear.frame(height: 80).overlay(alignment: .leading) {
                        HStack(spacing: 4) {
                            ForEach(DevelopingTicker.strip(of: roll, now: now)) { shot in
                                FrameThumbnail(shot: shot, imageStore: env.imageStore)
                                    .frame(width: 60, height: 80).clipShape(RoundedRectangle(cornerRadius: 2))
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                }
                .clipped()
            }
            .padding(.vertical, 14)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("darkroom.roll")
    }
}
