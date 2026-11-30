import MUKICore
import SwiftUI

/// Alles, was im Guten-Morgen-Gruß steht.
struct MorningContent: Equatable, Identifiable {
    let day: DayKey
    var nickname: String?
    var tip: DailyTips.Tip?
    let season: Season
    let isChristmasTime: Bool
    let lastNight: SleepNight?
    let weather: DailyWeather?
    let calorieTargetKcal: Double?
    let trainingToday: String?

    var id: String { day.description }
}

/// Lockere, freundliche Texte – ohne Zeigefinger.
enum MorningTexts {
    static func title(_ nickname: String?) -> String {
        if let nickname { return String(localized: "Guten Morgen, \(nickname)!") }
        return String(localized: "Guten Morgen!")
    }

    static func subtitle(_ content: MorningContent) -> String {
        if content.isChristmasTime { return String(localized: "Schöne Adventszeit!") }
        switch content.season {
        case .winter: return String(localized: "Ein frischer Wintertag wartet auf dich.")
        case .spring: return String(localized: "Der Frühling ist da – raus mit dir!")
        case .summer: return String(localized: "Ein Sommertag wartet auf dich.")
        case .autumn: return String(localized: "Herbstzeit – mach es dir schön.")
        }
    }

    static func sleepHeadline(_ night: SleepNight?) -> String {
        guard let night else { return String(localized: "Für letzte Nacht hat MUKI noch keine Schlafdaten.") }
        return String(localized: "Du hast \(Fmt.duration(night.asleep)) geschlafen.")
    }

    static func sleepComment(_ night: SleepNight?) -> String? {
        guard let night else { return nil }
        switch MorningGreeting.nightRating(asleep: night.asleep) {
        case .good: return String(localized: "Richtig erholsam – stark!")
        case .okay: return String(localized: "Solide Nacht. Ein Kaffee, und los geht's.")
        case .low: return String(localized: "Etwas knapp – heute darf es ruhig entspannter sein.")
        }
    }

    static func condition(_ condition: DailyWeather.Condition) -> String {
        switch condition {
        case .clear: String(localized: "sonnig")
        case .partlyCloudy: String(localized: "teils bewölkt")
        case .cloudy: String(localized: "bewölkt")
        case .fog: String(localized: "neblig")
        case .drizzle: String(localized: "Nieselregen")
        case .rain: String(localized: "Regen")
        case .snow: String(localized: "Schnee")
        case .thunderstorm: String(localized: "Gewitter")
        }
    }

    static func symbol(_ condition: DailyWeather.Condition) -> String {
        switch condition {
        case .clear: "sun.max.fill"
        case .partlyCloudy: "cloud.sun.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        }
    }

    static func temperature(_ value: Double) -> String {
        Measurement(value: value, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))).locale(Fmt.locale))
    }

    static func weatherHeadline(_ weather: DailyWeather) -> String {
        let range = "\(temperature(weather.minC)) – \(temperature(weather.maxC))"
        if weather.precipitationProbability >= 30 && ![.rain, .drizzle, .snow, .thunderstorm].contains(weather.condition) {
            return String(localized: "Heute \(range), \(condition(weather.condition)), Regenrisiko \(Fmt.number(weather.precipitationProbability)) %.")
        }
        return String(localized: "Heute \(range), \(condition(weather.condition)).")
    }

    static func advice(_ advice: WeatherAdvice) -> (text: String, symbol: String) {
        switch advice {
        case .icy: return (String(localized: "Es kann glatt werden – gute Schuhe an und lieber ein paar Minuten früher los."), "exclamationmark.triangle")
        case .freezing: return (String(localized: "Frostig heute – Mütze und Handschuhe einpacken."), "thermometer.snowflake")
        case .dressWarm: return (String(localized: "Zieh dich warm an, das wird ein kühler Tag."), "thermometer.low")
        case .umbrella: return (String(localized: "Denk an den Regenschirm."), "umbrella.fill")
        case .snow: return (String(localized: "Schnee in Sicht – vielleicht reicht es für einen Spaziergang im Weißen."), "snowflake")
        case .windy: return (String(localized: "Ganz schön windig – Jacke gut zumachen."), "wind")
        case .sunscreen: return (String(localized: "Kräftige Sonne – Sonnencreme lohnt sich."), "sun.max.trianglebadge.exclamationmark")
        case .hot: return (String(localized: "Heiß heute – trink über den Tag verteilt genug."), "drop.fill")
        case .niceDay: return (String(localized: "Schönes Wetter – perfekt für ein paar Schritte draußen."), "figure.walk")
        }
    }

    static func closing(_ content: MorningContent) -> String {
        var lines = [
            String(localized: "Mach dir den Tag schön."),
            String(localized: "Du machst das gut – Schritt für Schritt."),
            String(localized: "Kleine Schritte zählen auch."),
            String(localized: "Gönn dir heute etwas, worauf du dich freust."),
            String(localized: "Heute wird dein Tag."),
            String(localized: "Ein gutes Frühstück, und der Rest ergibt sich."),
        ]
        if content.isChristmasTime {
            lines.append(String(localized: "Plätzchen? Gern – sie zählen einfach mit."))
            lines.append(String(localized: "Ein Kakao, eine Kerze, ein guter Tag."))
        } else {
            switch content.season {
            case .winter: lines.append(String(localized: "Ein heißer Tee, und los geht's."))
            case .spring: lines.append(String(localized: "Frische Luft tut heute besonders gut."))
            case .summer: lines.append(String(localized: "Genieß die Sonne."))
            case .autumn: lines.append(String(localized: "Ein Spaziergang durchs Laub? Klingt gut."))
            }
        }
        return lines[MorningGreeting.rotatingIndex(day: content.day, count: lines.count, calendar: .current)]
    }

    /// Kurzfassung für die Mitteilung.
    static func notificationBody(night: SleepNight?, weather: DailyWeather?) -> String {
        var parts = [sleepHeadline(night)]
        if let weather {
            parts.append(weatherHeadline(weather))
            if let first = WeatherAdvice.advice(for: weather).first { parts.append(advice(first).text) }
        }
        return parts.joined(separator: " ")
    }
}

/// Der Gruß – im Look der Jahreszeit, mit Schnee, Blättern oder Blüten.
struct MorningGreetingView: View {
    let content: MorningContent
    var onDismiss: () -> Void
    @AppStorage(MorningSettings.notifyKey) private var notify = false
    @AppStorage(MorningSettings.weatherKey) private var weatherEnabled = false
    @State private var appeared = false

    var body: some View {
        ZStack {
            content.season.gradient.ignoresSafeArea()
            SeasonalParticles(season: content.season, count: 60)
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    sleepCard
                    weatherCard
                    dayCard
                    if let tip = content.tip {
                        GreetingCard(systemImage: "lightbulb.fill") {
                            Text("Tipp des Tages").font(.headline)
                            Text(TipTexts.text(tip.id)).foregroundStyle(.white.opacity(0.9))
                            Text(tip.source).font(.caption2).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    Text(MorningTexts.closing(content))
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                    Button {
                        onDismiss()
                    } label: {
                        Text("Los geht's").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(.black)
                    if !notify {
                        Button("Morgens auch als Mitteilung") { enableNotification() }
                            .font(.footnote)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(24)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { withAnimation(.spring(duration: 0.8)) { appeared = true } }
        .sensoryFeedback(.success, trigger: appeared)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: content.season.symbol)
                    .font(.system(size: 44))
                    .symbolEffect(.bounce, value: appeared)
                if content.isChristmasTime {
                    Image(systemName: "gift.fill")
                        .font(.title3)
                        .foregroundStyle(.red, .white)
                        .offset(x: 22, y: -8)
                }
            }
            .accessibilityHidden(true)
            Text(MorningTexts.title(content.nickname))
                .font(.largeTitle.weight(.bold))
            Text(MorningTexts.subtitle(content))
                .font(.title3)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.top, 24)
    }

    private var sleepCard: some View {
        GreetingCard(systemImage: "moon.zzz.fill") {
            Text(MorningTexts.sleepHeadline(content.lastNight)).font(.headline)
            if let comment = MorningTexts.sleepComment(content.lastNight) {
                Text(comment).foregroundStyle(.white.opacity(0.85))
            }
            if let night = content.lastNight {
                Text("\(Fmt.time(night.start)) – \(Fmt.time(night.end))")
                    .font(.footnote).monospacedDigit().foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    @ViewBuilder
    private var weatherCard: some View {
        if let weather = content.weather {
            GreetingCard(systemImage: MorningTexts.symbol(weather.condition)) {
                Text(MorningTexts.weatherHeadline(weather)).font(.headline)
                ForEach(Array(WeatherAdvice.advice(for: weather).enumerated()), id: \.offset) { _, advice in
                    let item = MorningTexts.advice(advice)
                    Label(item.text, systemImage: item.symbol)
                        .foregroundStyle(.white.opacity(0.9))
                }
                Text("Wetter: Open-Meteo").font(.caption2).foregroundStyle(.white.opacity(0.6))
            }
        } else if !weatherEnabled {
            GreetingCard(systemImage: "cloud.sun") {
                Text("Magst du morgens auch das Wetter sehen?").font(.headline)
                Text("MUKI nutzt dafür deinen ungefähren Ort (auf ca. 10 km gerundet) und fragt Open-Meteo – kostenlos, ohne Konto.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8))
                Button("Wetter einschalten") { weatherEnabled = true }
                    .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var dayCard: some View {
        if content.calorieTargetKcal != nil || content.trainingToday != nil {
            GreetingCard(systemImage: "sun.horizon.fill") {
                if let target = content.calorieTargetKcal {
                    Text("Dein Ziel heute: \(Fmt.kcal(target))").font(.headline).monospacedDigit()
                }
                if let training = content.trainingToday {
                    Label("Heute ist Trainingstag: \(training)", systemImage: "dumbbell.fill")
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
    }

    private func enableNotification() {
        Task {
            if await ScaleReminderNotifier.requestPermission() { notify = true }
        }
    }
}

/// Glas-Karte im Gruß.
private struct GreetingCard<Content: View>: View {
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
                .symbolRenderingMode(.multicolor)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: Theme.cardCornerRadius))
        .accessibilityElement(children: .combine)
    }
}

#Preview("Winter") {
    MorningGreetingView(content: MorningContent(
        day: DayKey(year: 2026, month: 12, day: 3), season: .winter, isChristmasTime: true,
        lastNight: SleepNight.preview,
        weather: DailyWeather(date: "2026-12-03", minC: -2, maxC: 3, precipitationProbability: 70, windMaxKmh: 18, uvIndexMax: 0.5, condition: .snow),
        calorieTargetKcal: 2150, trainingToday: "Ganzkörper A"
    ), onDismiss: {})
}

#Preview("Sommer") {
    MorningGreetingView(content: MorningContent(
        day: DayKey(year: 2026, month: 7, day: 3), season: .summer, isChristmasTime: false,
        lastNight: nil,
        weather: DailyWeather(date: "2026-07-03", minC: 17, maxC: 30, precipitationProbability: 10, windMaxKmh: 12, uvIndexMax: 7, condition: .clear),
        calorieTargetKcal: nil, trainingToday: nil
    ), onDismiss: {})
}

private extension SleepNight {
    /// 23:10 – 6:55, für Vorschauen.
    static var preview: SleepNight? {
        let calendar = Calendar.current
        let morning = calendar.date(bySettingHour: 6, minute: 55, second: 0, of: .now) ?? .now
        let segment = SleepSegment(start: morning.addingTimeInterval(-7.75 * 3600), end: morning, stage: .core)
        return SleepAnalysis.nights(from: [segment], calendar: calendar).last
    }
}
