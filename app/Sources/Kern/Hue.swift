// Philips Hue: wat de bridge over een lamp vertelt, en wat wij haar vragen. Volgens versie 2 van de Hue API, dus voor de vierkante bridge en de Bridge Pro.
import Foundation

/// Hoe een Hue-lamp staat. De namen zijn die van de bridge zelf.
public struct HueLicht: Codable, Equatable, Sendable {
    public struct Verwijzing: Codable, Equatable, Sendable { public var rid: String }
    public struct Aan: Codable, Equatable, Sendable { public var on: Bool }
    public struct Sterkte: Codable, Equatable, Sendable { public var brightness: Double }
    public struct Punt: Codable, Equatable, Sendable { public var x: Double, y: Double }
    public struct Bereik: Codable, Equatable, Sendable { public var red: Punt }
    public struct Kleur: Codable, Equatable, Sendable { public var xy: Punt, gamut: Bereik? }
    public struct Wit: Codable, Equatable, Sendable { public var mirek: Int?, mirek_valid: Bool? }
    public struct Stukje: Codable, Equatable, Sendable { public var color: Kleur }
    public struct Verloop: Codable, Equatable, Sendable { public var points: [Stukje], mode: String? }
    public struct Effect: Codable, Equatable, Sendable { public var status: String? }
    public struct Regeling: Codable, Equatable, Sendable { public var color: Kleur?, color_temperature: Wit?, speed: Double? }
    public struct Effect2: Codable, Equatable, Sendable {
        public struct Staat: Codable, Equatable, Sendable { public var effect: String, parameters: Regeling? }
        public var status: Staat?
    }
    public struct Beweging: Codable, Equatable, Sendable { public var status: String? }
    public struct Naam: Codable, Equatable, Sendable { public var name: String? }

    public var id: String, on: Aan
    public var owner: Verwijzing?, metadata: Naam?, dimming: Sterkte?, color: Kleur?, color_temperature: Wit?, gradient: Verloop?, effects: Effect?, effects_v2: Effect2?, dynamics: Beweging?
    public var tafereel: String? // van ons: de bewegende scène waar deze lamp in meespeelt

    private static let ditRood = Punt(x: 0.675, y: 0.322)
    private var effect: String? { [effects_v2?.status?.effect, effects?.status].compactMap { $0 }.first { $0 != "no_effect" } }
    var beweegt: Bool { on.on && dynamics?.status == "dynamic_palette" }
    public var isRood: Bool {
        guard on.on, effect == nil, let c = color else { return on.on && color == nil }
        let r = c.gamut?.red ?? Self.ditRood
        return abs(c.xy.x - r.x) < 0.04 && abs(c.xy.y - r.y) < 0.04
    }

    /// Wat we na elkaar naar de bridge sturen om de lamp rood te zetten.
    public func rood(_ sterkte: Int) -> [[String: Any]] {
        var b: [String: Any] = ["on": ["on": true]]
        if dynamics != nil { b["dynamics"] = ["duration": 0] } // meteen, zonder overgang
        if dimming != nil { b["dimming"] = ["brightness": sterkte] }
        if let c = color { b["color"] = Self.xy(c.gamut?.red ?? Self.ditRood) } // het zuiverste rood van deze lamp
        guard effect != nil else { return [b] }
        return [effects_v2 != nil ? ["effects_v2": ["action": ["effect": "no_effect"]]] : ["effects": ["effect": "no_effect"]], b]
    }
    /// En om haar terug te zetten. Was ze uit, dan krijgt ze eerst haar eigen kleur terug: anders brandt ze rood als iemand haar weer aanzet.
    public var terug: [[String: Any]] {
        var b: [String: Any] = ["on": ["on": true]]
        if let d = dimming, d.brightness > 0 { b["dimming"] = ["brightness": d.brightness] }
        if let g = gradient, g.points.count > 1 {
            var v: [String: Any] = ["points": g.points.map { ["color": Self.xy($0.color.xy)] }]
            if let m = g.mode { v["mode"] = m }
            b["gradient"] = v
        } else if let m = color_temperature?.mirek, color_temperature?.mirek_valid != false {
            b["color_temperature"] = ["mirek": m]
        } else if let c = color { b["color"] = Self.xy(c.xy) }
        if dynamics != nil, !on.on || effect != nil { b["dynamics"] = ["duration": 0] }
        var uit = [b]
        if let e = effect {
            if let s = effects_v2?.status, s.effect == e {
                var p: [String: Any] = [:]
                if let m = s.parameters?.color_temperature?.mirek { p["color_temperature"] = ["mirek": m] } else if let c = s.parameters?.color { p["color"] = Self.xy(c.xy) }
                if let v = s.parameters?.speed { p["speed"] = v }
                uit.append(["effects_v2": ["action": p.isEmpty ? ["effect": e] : ["effect": e, "parameters": p]]])
            } else { uit.append(["effects": ["effect": e]]) }
        }
        return on.on ? uit : uit + [["on": ["on": false]]]
    }
    private static func xy(_ p: Punt) -> [String: Any] { ["xy": ["x": p.x, "y": p.y]] }
}

// MARK: - antwoorden van de bridge

/// Een antwoord is altijd een lijst. Iets wat we niet begrijpen, slaan we over.
private struct HueStuk<T: Decodable>: Decodable { let w: T?; init(from d: Decoder) { w = try? T(from: d) } }
private struct HueLijst<T: Decodable>: Decodable { let data: [HueStuk<T>] }
private func hueLijst<T: Decodable>(_ d: Data, _ soort: T.Type) throws -> [T] { try JSONDecoder().decode(HueLijst<T>.self, from: d).data.compactMap(\.w) }
private struct HueKamer: Decodable { var children: [HueLicht.Verwijzing], metadata: HueLicht.Naam? }
private struct HueToestel: Decodable { var id: String, metadata: HueLicht.Naam? }
private struct HueScene: Decodable {
    struct Staat: Decodable { var active: String? }
    struct Doet: Decodable { var on: HueLicht.Aan? }
    struct Actie: Decodable { var target: HueLicht.Verwijzing, action: Doet? }
    var id: String, status: Staat?, actions: [Actie]?
}

/// Wat de bridge antwoordt als we ons aanmelden.
public enum HueAanmelding: Equatable, Sendable {
    case sleutel(String), knop, anders(String) // knop = er is nog niet op de knop gedrukt
    public init(_ d: Data) {
        let o = ((try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]])?.first
        if let s = (o?["success"] as? [String: Any])?["username"] as? String, !s.isEmpty { self = .sleutel(s); return }
        let f = o?["error"] as? [String: Any]
        self = f?["type"] as? Int == 101 ? .knop : .anders(f?["description"] as? String ?? "")
    }
}

/// Het nummer van de bridge, uit /api/config. Dat mag ook zonder sleutel.
public func hueNummer(_ d: Data) -> String? { ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["bridgeid"] as? String }

/// geweigerd = de bridge begrijpt ons niet, stil = geen antwoord, slot = op dit adres zit een andere bridge, sleutel = we mogen er niet meer bij
public enum HueFout: Error, Equatable, Sendable { case stil, slot, sleutel, geweigerd(Int) }

/// Het gesprek zelf. In de app loopt dat over HTTPS, in de proef is het nagebootst.
public protocol HueLijn: Sendable { func vraag(_ methode: String, _ pad: String, _ lijf: Data?) async throws -> (Int, Data) }

/// Een bridge waar we al aan gekoppeld zijn.
public actor HueBridge: Bediening {
    public static let tussen = 0.1 // seconden: meer dan tien commando's per seconde kan het netwerk van de lampen niet aan
    private let lijn: HueLijn, tussen: Double
    private var vrij = 0.0, roodSinds: [String: Double] = [:], herstart: [String: Double] = [:]
    public init(_ lijn: HueLijn, tussen: Double = HueBridge.tussen) { self.lijn = lijn; self.tussen = tussen }

    public func leeft() async throws { _ = try await haal("bridge") }
    public func lampen() async throws -> [Lamp] {
        async let l = haal("light"), k = haal("room"), t = haal("device")
        var kamer: [String: String] = [:], naam: [String: String] = [:]
        for r in try hueLijst(try await k, HueKamer.self) { for c in r.children { kamer[c.rid] = r.metadata?.name } }
        for d in try hueLijst(try await t, HueToestel.self) { naam[d.id] = d.metadata?.name }
        return try hueLijst(try await l, HueLicht.self).map { x in
            let o = x.owner?.rid ?? ""
            return Lamp(id: x.id, naam: x.metadata?.name ?? naam[o] ?? "Hue", kamer: kamer[o] ?? "", kleur: x.color != nil)
        }
    }

    public func standen(_ lampen: [String]) async throws -> [String: HueLicht] {
        let alle = Dictionary(try hueLijst(try await haal("light"), HueLicht.self).map { ($0.id, $0) }) { a, _ in a }
        var uit = alle.filter { lampen.contains($0.key) }
        guard uit.values.contains(where: \.beweegt), let s = try? hueLijst(try await haal("scene"), HueScene.self) else { return uit }
        for sc in s where sc.status?.active == "dynamic_palette" {
            let a = sc.actions ?? []
            guard a.allSatisfy({ $0.action?.on?.on == false || alle[$0.target.rid]?.on.on != false }) else { continue } // iemand deed er een lamp van uit: de scène opnieuw starten zou die aansteken
            for x in a where uit[x.target.rid]?.beweegt == true { uit[x.target.rid]!.tafereel = sc.id }
        }
        return uit
    }
    public nonisolated func isRood(_ s: HueLicht) -> Bool { s.isRood }
    public func rood(_ lamp: String, was: HueLicht, sterkte: Int) async throws {
        for b in was.rood(sterkte) { try await zetLamp(lamp, b) }
        roodSinds[lamp] = ProcessInfo.processInfo.systemUptime
    }
    public func terug(_ lamp: String, naar s: HueLicht) async throws {
        if let t = s.tafereel {
            if let h = herstart[t], h > roodSinds[lamp] ?? 0 { return } // de scène nam al haar lampen in één keer mee
            herstart[t] = ProcessInfo.processInfo.systemUptime
            do { return try await zet("scene/" + t, ["recall": ["action": "dynamic_palette"]]) } catch { herstart[t] = nil; if !(error is Zinloos) { throw error } } // de scène is intussen gewist: dan enkel de kleur
        }
        for b in s.terug { try await zetLamp(lamp, b) }
    }

    private func haal(_ soort: String) async throws -> Data { try await vraag("GET", soort, nil) }
    /// Weigert de bridge het geheel, dan stukje voor stukje: zo krijgt een lamp die iets niet kan, toch al de rest.
    private func zetLamp(_ lamp: String, _ b: [String: Any]) async throws {
        do { try await zet("light/" + lamp, b) } catch let f as HueFout {
            guard case .geweigerd(400) = f else { throw f }
            for k in ["on", "dimming", "gradient", "color_temperature", "color", "effects", "effects_v2"] where b[k] != nil && b.count > 1 {
                do { try await zet("light/" + lamp, [k: b[k]!]) } catch let g as HueFout { guard case .geweigerd(400) = g else { throw g } }
            }
        }
    }
    private func zet(_ pad: String, _ b: [String: Any]) async throws {
        let d = try JSONSerialization.data(withJSONObject: b), nu = ProcessInfo.processInfo.systemUptime, mijn = max(nu, vrij)
        vrij = mijn + tussen
        if mijn > nu { try await Task.sleep(nanoseconds: UInt64((mijn - nu) * 1e9)) }
        _ = try await vraag("PUT", pad, d)
    }
    private func vraag(_ methode: String, _ pad: String, _ lijf: Data?) async throws -> Data {
        for keer in 1... {
            let (code, d) = try await lijn.vraag(methode, "/clip/v2/resource/" + pad, lijf)
            switch code {
            case 200..<300: return d // ook 207: de bridge waarschuwt dan enkel dat een lamp misschien geen stroom heeft
            case 401, 403: throw HueFout.sleutel
            case 404: throw Zinloos()
            case 429, 503: guard keer < 8 else { throw HueFout.geweigerd(code) } // te druk, even geduld
            default: throw HueFout.geweigerd(code)
            }
            try await Task.sleep(nanoseconds: UInt64(Double(keer) * 0.25e9))
        }
        throw HueFout.stil
    }
}

/// Bij welke bridge horen we, en welke lampen koos je daar?
public struct HueKoppeling: Codable, Equatable, Sendable {
    public var adres: String, id: String, sleutel: String, vinger: String // vinger = de vingerafdruk van het certificaat: zo praten we nooit met een andere bridge
    public var lampen: [Lamp] = [], sterkte = 100, klaar = false
    public init(adres: String, id: String, sleutel: String, vinger: String) { self.adres = adres; self.id = id.lowercased(); self.sleutel = sleutel; self.vinger = vinger }
    public static func lees(_ u: URL) -> HueKoppeling? { leesGeheim(u) }
}
/// Wat je typt als de bridge niet vanzelf gevonden wordt: "192.168.1.30", eventueel met een poort.
public func hueAdres(_ t: String) -> String? {
    var i = Instellingen()
    guard i.zetAdres(t), i.isNummer || i.home_assistant.contains(".") || i.home_assistant == "localhost" else { return nil }
    return t.range(of: #":[0-9]+(/.*)?\s*$"#, options: .regularExpression) != nil && i.poort != 443 ? "\(i.home_assistant):\(i.poort)" : i.home_assistant
}
