import MUKICore
import SwiftUI

extension Season {
    /// Jahreszeit für die Optik heute (Winter ab dem ersten Advent).
    static var currentLook: Season { look(.now, calendar: .current) }

    /// Hintergrund des Guten-Morgen-Grußes (immer dunkel genug für weiße Schrift).
    var gradient: LinearGradient {
        let colors: [Color] = switch self {
        case .winter: [Color(red: 0.05, green: 0.13, blue: 0.29), Color(red: 0.16, green: 0.36, blue: 0.56)]
        case .spring: [Color(red: 0.07, green: 0.36, blue: 0.25), Color(red: 0.55, green: 0.30, blue: 0.45)]
        case .summer: [Color(red: 0.06, green: 0.33, blue: 0.55), Color(red: 0.78, green: 0.42, blue: 0.12)]
        case .autumn: [Color(red: 0.30, green: 0.14, blue: 0.06), Color(red: 0.62, green: 0.33, blue: 0.10)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    var symbol: String {
        switch self {
        case .winter: "snowflake"
        case .spring: "camera.macro"
        case .summer: "sun.max.fill"
        case .autumn: "leaf.fill"
        }
    }
}

/// Fallender Schnee (Winter), Blätter (Herbst) oder Blüten (Frühling). Im Sommer nichts.
/// Bei „Bewegung reduzieren“ oder Stromsparmodus steht das Bild still.
struct SeasonalParticles: View {
    let season: Season
    /// Anzahl der Teilchen.
    var count = 40
    /// Deckkraft insgesamt (für den App-weiten Schnee sehr dezent).
    var opacity = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private struct Particle {
        let x: Double, phase: Double, speed: Double, size: Double, sway: Double, spin: Double, tone: Double
    }

    private var particles: [Particle] {
        var generator = SeededGenerator(seed: UInt64(count) &* 7919 &+ UInt64(Season.allCases.firstIndex(of: season) ?? 0) &* 104_729)
        return (0..<count).map { _ in
            Particle(
                x: .random(in: 0...1, using: &generator),
                phase: .random(in: 0...1, using: &generator),
                speed: .random(in: 0.025...0.07, using: &generator),
                size: .random(in: 0.6...1.4, using: &generator),
                sway: .random(in: 6...22, using: &generator),
                spin: .random(in: -1...1, using: &generator),
                tone: .random(in: 0...1, using: &generator)
            )
        }
    }

    var body: some View {
        if season == .summer {
            Color.clear
        } else {
            let particles = particles
            let paused = reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                Canvas { context, size in
                    let time = paused ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    for particle in particles {
                        draw(particle, time: time, in: &context, size: size)
                    }
                }
            }
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Weiß auf Dunkel, zartes Eisblau auf Hell (weißer Schnee wäre dort unsichtbar).
    private var snowColor: Color {
        colorScheme == .dark ? .white : Color(red: 0.55, green: 0.72, blue: 0.9)
    }

    private func draw(_ particle: Particle, time: TimeInterval, in context: inout GraphicsContext, size: CGSize) {
        let progress = (particle.phase + time * particle.speed).truncatingRemainder(dividingBy: 1)
        let y = -20 + progress * (size.height + 40)
        let x = particle.x * size.width + sin(time * 0.6 + particle.phase * 6.28) * particle.sway
        var local = context
        local.translateBy(x: x, y: y)
        switch season {
        case .winter:
            let radius = 1.6 + particle.size * 1.8
            local.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                       with: .color(snowColor.opacity(0.55 + particle.tone * 0.35)))
        case .autumn:
            local.rotate(by: .radians(time * particle.spin + particle.phase * 6.28))
            let width = 7 * particle.size, height = 12 * particle.size
            let leaf = Path(ellipseIn: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
            let tone = Color(hue: 0.05 + particle.tone * 0.07, saturation: 0.8, brightness: 0.75)
            local.fill(leaf, with: .color(tone.opacity(0.8)))
        case .spring:
            local.rotate(by: .radians(time * particle.spin * 0.7 + particle.phase * 6.28))
            let width = 5 * particle.size, height = 8 * particle.size
            let petal = Path(ellipseIn: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
            let tone = Color(hue: 0.92 + particle.tone * 0.05, saturation: 0.35, brightness: 1)
            local.fill(petal, with: .color(tone.opacity(0.75)))
        case .summer:
            break
        }
    }
}

/// Reproduzierbare Zufallszahlen, damit die Teilchen nicht bei jedem Neuaufbau springen.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Dezente Jahreszeiten-Deko über der ganzen App (abschaltbar).
struct SeasonalOverlay: ViewModifier {
    @AppStorage(MorningSettings.seasonalLookKey) private var enabled = true

    func body(content: Content) -> some View {
        content.overlay {
            if enabled {
                SeasonalParticles(season: Season.currentLook, count: 28, opacity: 0.55)
                    .ignoresSafeArea()
            }
        }
    }
}

extension View {
    func seasonalOverlay() -> some View { modifier(SeasonalOverlay()) }
}

/// Wechselt im Advent auf das App-Symbol mit Weihnachtsmütze und danach zurück.
/// iOS zeigt bei jedem Wechsel einmal einen kurzen Hinweis – also höchstens zweimal im Jahr.
enum SeasonalAppIcon {
    static let christmasIconName = "AppIcon-Winter"

    @MainActor
    static func apply(now: Date = .now) async {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let wanted: String? = UserDefaults.standard.bool(forKey: MorningSettings.seasonalIconKey)
            && Season.isChristmasTime(now, calendar: .current) ? christmasIconName : nil
        guard UIApplication.shared.alternateIconName != wanted else { return }
        try? await UIApplication.shared.setAlternateIconName(wanted)
    }
}
