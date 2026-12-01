import Foundation
import Testing
@testable import MUKICore

@Suite("Polar AccessLink")
struct PolarAccessLinkTests {
    let calendar = TestCalendar.utc

    @Test("Anmeldeadresse: Standard ohne Rücksprung (Polar nimmt die hinterlegte), auf Wunsch mit")
    func authorizationURL() {
        let plain = PolarAccessLink.authorizationRequest(clientID: "abc", state: "xyz")
        let plainItems = URLComponents(url: plain, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(plainItems.map(\.name) == ["response_type", "client_id", "state"])
        let url = PolarAccessLink.authorizationRequest(clientID: "abc", state: "xyz", sendRedirectURI: true)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        #expect(url.host() == "flow.polar.com")
        #expect(value("response_type") == "code")
        #expect(value("client_id") == "abc")
        #expect(value("redirect_uri") == "muki://polar-callback")
        #expect(value("scope") == "accesslink.read_all")
        #expect(value("state") == "xyz")
    }

    @Test("Rücksprung: Code, falscher State, Abbruch")
    func callback() throws {
        let ok = URL(string: "muki://polar-callback?code=C0DE&state=s1")!
        #expect(try PolarAccessLink.code(fromCallback: ok, expectedState: "s1") == "C0DE")
        #expect(throws: PolarAccessLink.CallbackError.stateMismatch) {
            try PolarAccessLink.code(fromCallback: ok, expectedState: "other")
        }
        let denied = URL(string: "muki://polar-callback?error=access_denied&state=s1")!
        #expect(throws: PolarAccessLink.CallbackError.denied("access_denied")) {
            try PolarAccessLink.code(fromCallback: denied, expectedState: "s1")
        }
        let empty = URL(string: "muki://polar-callback?state=s1")!
        #expect(throws: PolarAccessLink.CallbackError.missingCode) {
            try PolarAccessLink.code(fromCallback: empty, expectedState: "s1")
        }
    }

    @Test("Basic-Auth und Formular für den Schlüsseltausch")
    func tokenRequest() throws {
        #expect(PolarAccessLink.basicAuthorization(clientID: "id", clientSecret: "secret") == "Basic aWQ6c2VjcmV0")
        let body = String(decoding: PolarAccessLink.tokenRequestBody(code: "a b"), as: UTF8.self)
        #expect(body == "grant_type=authorization_code&code=a%20b")
        let withRedirect = String(decoding: PolarAccessLink.tokenRequestBody(code: "c", sendRedirectURI: true), as: UTF8.self)
        #expect(withRedirect.contains("redirect_uri=muki://polar-callback"))
        let json = Data(#"{"access_token":"T","token_type":"bearer","expires_in":31535999,"x_user_id":42}"#.utf8)
        let token = try JSONDecoder().decode(PolarAccessLink.Token.self, from: json)
        #expect(token == .init(accessToken: "T", userID: 42, expiresIn: 31535999))
    }

    @Test("Durchgehender Puls: Uhrzeiten werden zu Zeitpunkten, ungültige verworfen")
    func continuousHeartRate() throws {
        let json = Data("""
        {"polar_user":"https://www.polaraccesslink.com/v3/users/1","date":"2026-11-01",
         "heart_rate_samples":[{"heart_rate":63,"sample_time":"00:02:08"},{"heart_rate":0,"sample_time":"00:07:08"},
                               {"heart_rate":97,"sample_time":"16:30"},{"heart_rate":70,"sample_time":"kaputt"}]}
        """.utf8)
        let response = try JSONDecoder().decode(PolarAccessLink.ContinuousHeartRate.self, from: json)
        let samples = PolarAccessLink.heartRateSamples(response, calendar: calendar)
        #expect(samples.count == 2)
        #expect(samples[0] == MeasuredValue(date: DayKey.at(0).date(hour: 0, minute: 2).addingTimeInterval(8), value: 63))
        #expect(samples[1] == MeasuredValue(date: DayKey.at(0).date(hour: 16, minute: 30), value: 97))
        let noSamples = try JSONDecoder().decode(PolarAccessLink.ContinuousHeartRate.self, from: Data(#"{"date":"2026-11-01"}"#.utf8))
        #expect(noSamples.samples.isEmpty)
    }

    @Test("Zusammenführen: Apple Health hat im 5-Minuten-Fenster Vorrang, Lücken füllt Polar")
    func merge() {
        let day = DayKey.at(0)
        let health = [MeasuredValue(date: day.date(hour: 10, minute: 1), value: 140), MeasuredValue(date: day.date(hour: 10, minute: 2), value: 145)]
        let polar = [
            MeasuredValue(date: day.date(hour: 9, minute: 55), value: 70),   // 9:55–10:00: frei → bleibt
            MeasuredValue(date: day.date(hour: 10, minute: 0), value: 120),  // 10:00–10:05: Apple Health → raus
            MeasuredValue(date: day.date(hour: 10, minute: 5), value: 90),   // frei → bleibt
        ]
        let merged = PolarAccessLink.merge(health: health, polar: polar)
        #expect(merged.map(\.value) == [70, 140, 145, 90])
        #expect(PolarAccessLink.merge(health: health, polar: []) == health)
        #expect(PolarAccessLink.merge(health: [], polar: polar) == polar)
    }

    @Test("Nightly Recharge: Tageswerte, Apple Health hat Vorrang")
    func nightly() throws {
        let json = Data("""
        {"recharges":[{"polar_user":"x","date":"2026-11-01","heart_rate_avg":58,"beat_to_beat_avg":1030,
                       "heart_rate_variability_avg":41,"breathing_rate_avg":14.2,"nightly_recharge_status":4},
                      {"date":"2026-11-02","heart_rate_avg":0}]}
        """.utf8)
        let nights = try JSONDecoder().decode(PolarAccessLink.NightlyRechargeList.self, from: json).recharges
        #expect(nights.count == 2)
        let hrv = PolarAccessLink.nightlyByDay(nights, \.hrvAverage)
        #expect(hrv == [.at(0): 41])
        let resting = PolarAccessLink.nightlyByDay(nights, \.heartRateAverage)
        #expect(resting == [.at(0): 58])
        #expect(PolarAccessLink.fill([.at(0): 55], with: [.at(0): 58, .at(1): 60]) == [.at(0): 55, .at(1): 60])
    }

    @Test("Stundenwerte aus dem Verlauf")
    func hourly() {
        let day = DayKey.at(0)
        let samples = [70.0, 80, 120].enumerated().map { MeasuredValue(date: day.date(hour: 8, minute: $0.offset * 10), value: $0.element) }
            + [MeasuredValue(date: day.date(hour: 9), value: 60)]
        let hours = PolarAccessLink.hourly(samples, calendar: calendar)
        #expect(hours.count == 2)
        #expect(hours[0] == HourlyHeartRate(hour: day.date(hour: 8), average: 90, max: 120))
        #expect(hours[1].max == 60)
    }
}
