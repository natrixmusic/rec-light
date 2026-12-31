// Matter: lampen van elk merk, rechtstreeks over je eigen netwerk. Hier staat wat een lamp kan, hoe ze staat, en wat we haar vragen.
import Foundation

/// Een waarde zoals een toestel ze geeft.
public enum MatterWaarde: Equatable, Sendable {
    case getal(Int), tekst(String), lijst([MatterWaarde]), velden([Int: MatterWaarde]), niets
    /// Uit de woordenboeken van Apple: "type", "value", en binnenin "data" en "contextTag".
    public init(_ d: [String: Any]?) {
        switch d?["value"] {
        case let l as [[String: Any]] where d?["type"] as? String == "Structure":
            self = .velden(Dictionary(l.compactMap { v in (v["contextTag"] as? NSNumber).map { ($0.intValue, MatterWaarde(v["data"] as? [String: Any])) } }) { a, _ in a })
        case let l as [[String: Any]]: self = .lijst(l.map { MatterWaarde($0["data"] as? [String: Any]) })
        case let t as String: self = .tekst(t)
        case let n as NSNumber: self = .getal(n.intValue)
        default: self = .niets
        }
    }
    public var getal: Int? { if case let .getal(n) = self { return n }; return nil }
    public var tekst: String? { if case let .tekst(t) = self, !t.trimmingCharacters(in: .whitespaces).isEmpty { return t }; return nil }
    public var lijst: [MatterWaarde] { if case let .lijst(l) = self { return l }; return [] }
    public func veld(_ n: Int) -> MatterWaarde { if case let .velden(v) = self { return v[n] ?? .niets }; return .niets }
}

/// Waar een waarde staat: op welk punt van het toestel (endpoint), in welke groep (cluster), en de hoeveelste (attribute).
public struct MatterPlek: Hashable, Sendable {
    public var punt: Int, groep: Int, wat: Int
    public init(_ punt: Int, _ groep: Int, _ wat: Int) { self.punt = punt; self.groep = groep; self.wat = wat }
}
public typealias MatterStaat = [MatterPlek: MatterWaarde]
public enum Groep { public static let aan = 0x06, sterkte = 0x08, bouw = 0x1D, basis = 0x28, overbrugd = 0x39, kleur = 0x300 }

/// Wat we willen weten: een groep, op één punt van het toestel of overal (nil).
public struct MatterVraag: Equatable, Sendable {
    public var punt: Int?, groep: Int
    public init(_ punt: Int?, _ groep: Int) { self.punt = punt; self.groep = groep }
    /// Alles wat we nodig hebben om de lampen in een toestel te vinden.
    public static let lampen = [Groep.bouw, Groep.basis, Groep.overbrugd, Groep.aan, Groep.sterkte, Groep.kleur].map { MatterVraag(nil, $0) }
    /// Gewoon even kijken of het toestel antwoordt.
    public static let leeft = [MatterVraag(0, Groep.basis)]
}

/// Iets wat we een toestel vragen te doen. De velden zijn altijd getallen, op volgorde.
public struct MatterOpdracht: Equatable, Sendable {
    public var punt: Int, groep: Int, nummer: Int, velden: [Int]
    public init(_ punt: Int, _ groep: Int, _ nummer: Int, _ velden: [Int] = []) { self.punt = punt; self.groep = groep; self.nummer = nummer; self.velden = velden }
}

/// Hoe een lamp staat.
public struct MatterStand: Codable, Equatable, Sendable {
    public var aan: Bool, sterkte: Int?, modus: Int?, tint: Int?, volheid: Int?, x: Int?, y: Int?, wit: Int?, kan: Int?
    private var metXY: Bool { (kan ?? 0) & 8 != 0 }
    var kleur: Bool { (kan ?? 0) & 9 != 0 }

    public init?(_ s: MatterStaat, punt: Int) {
        guard let a = s[MatterPlek(punt, Groep.aan, 0)]?.getal else { return nil }
        func k(_ n: Int) -> Int? { s[MatterPlek(punt, Groep.kleur, n)]?.getal }
        aan = a != 0
        sterkte = s[MatterPlek(punt, Groep.sterkte, 0)]?.getal
        kan = k(0xFFFC); modus = k(8); tint = k(0); volheid = k(1); x = k(3); y = k(4); wit = k(7)
    }
    public var isRood: Bool {
        guard aan, kleur else { return aan }
        if modus == 1, let x, let y { return abs(x - Self.rx) < 4000 && abs(y - Self.ry) < 4000 }
        if modus == 0, let t = tint, let v = volheid { return v > 200 && (t < 12 || t > 242) }
        return false
    }
    private static let rx = 45318, ry = 20205 // het zuiverste rood, in stappen van 1/65536

    /// De 1 en 1 achteraan betekenen: ook als de lamp uit staat. Niet elke lamp luistert daarnaar, dus stond ze uit, dan vragen we de kleur daarna nog eens.
    func rood(_ kracht: Int, punt p: Int) -> [MatterOpdracht] {
        let k = !kleur ? nil : metXY ? MatterOpdracht(p, Groep.kleur, 7, [Self.rx, Self.ry, 0, 1, 1]) : MatterOpdracht(p, Groep.kleur, 6, [0, 254, 0, 1, 1])
        let licht = sterkte == nil ? MatterOpdracht(p, Groep.aan, 1) : MatterOpdracht(p, Groep.sterkte, 4, [max(1, kracht * 254 / 100), 0, 0, 0])
        return [k, licht, aan ? nil : k].compactMap { $0 }
    }
    /// Eerst de kleur en de helderheid, dan pas uit: anders brandt ze rood als iemand haar weer aanzet.
    func terug(punt p: Int) -> [MatterOpdracht] {
        var u: [MatterOpdracht] = []
        if modus == 1, let x, let y { u.append(MatterOpdracht(p, Groep.kleur, 7, [x, y, 0, 1, 1])) }
        else if modus == 2, let w = wit, w > 0 { u.append(MatterOpdracht(p, Groep.kleur, 0x0A, [w, 0, 1, 1])) }
        else if let t = tint, let v = volheid { u.append(MatterOpdracht(p, Groep.kleur, 6, [t, v, 0, 1, 1])) }
        if let s = sterkte, s > 0 { u.append(aan ? MatterOpdracht(p, Groep.sterkte, 4, [s, 0, 0, 0]) : MatterOpdracht(p, Groep.sterkte, 0, [s, 0, 1, 1])) }
        else if aan { u.append(MatterOpdracht(p, Groep.aan, 1)) }
        return aan ? u : u + [MatterOpdracht(p, Groep.aan, 0)]
    }
}

/// Een toestel dat we koppelden: een lamp, of een bridge met veel lampen.
public struct MatterToestel: Codable, Equatable, Identifiable, Sendable {
    public var id: UInt64, naam: String
    public init(id: UInt64, naam: String) { self.id = id; self.naam = naam }
}
/// Hoe heet dit toestel zelf?
public func matterNaam(_ s: MatterStaat) -> String { [5, 3, 1].lazy.compactMap { s[MatterPlek(0, Groep.basis, $0)]?.tekst }.first ?? "Matter" }
/// Welke lampen en stekkers zitten erin? In een bridge heeft elke lamp een eigen naam, soms een trapje hoger.
public func matterLampen(_ s: MatterStaat, _ t: MatterToestel) -> [Lamp] {
    let soorten: Set<Int> = [0x100, 0x101, 0x10C, 0x10D, 0x10A, 0x10B, 0x10F, 0x110]
    var ouder: [Int: Int] = [:]
    for (p, w) in s where p.groep == Groep.bouw && p.wat == 3 && p.punt != 0 { for k in w.lijst { if let k = k.getal { ouder[k] = p.punt } } }
    let punten = Set(s.keys.map(\.punt)).sorted().filter { p in
        s[MatterPlek(p, Groep.aan, 0)] != nil && s[MatterPlek(p, Groep.bouw, 0)]?.lijst.contains { soorten.contains($0.veld(0).getal ?? 0) } == true
    }
    func naam(_ p: Int) -> String? { [5, 3].lazy.compactMap { s[MatterPlek(p, Groep.overbrugd, $0)]?.tekst }.first }
    return punten.map { p in
        let n = naam(p) ?? ouder[p].flatMap(naam) ?? (punten.count == 1 ? t.naam : "\(t.naam) \(p)")
        return Lamp(id: "\(t.id)/\(p)", naam: n, kamer: punten.count == 1 ? "" : t.naam, kleur: MatterStand(s, punt: p)?.kleur == true)
    }
}

/// stil = geen antwoord, geweigerd = dat kan deze lamp niet
public enum MatterFout: Error, Equatable, Sendable { case stil, geweigerd }

/// Het gesprek zelf. In de app doet het Matter-kader van Apple dat, in de proef is het nagebootst.
public protocol MatterLijn: Sendable {
    func lees(_ toestel: UInt64, _ wat: [MatterVraag]) async throws -> MatterStaat
    func doe(_ toestel: UInt64, _ o: MatterOpdracht) async throws
}

/// Alle lampen van alle gekoppelde toestellen.
public actor MatterThuis: Bediening {
    private let lijn: MatterLijn
    private var rij: [UInt64: Task<Error?, Never>] = [:]
    public init(_ lijn: MatterLijn) { self.lijn = lijn }

    private static func waar(_ lamp: String) -> (toestel: UInt64, punt: Int)? {
        let d = lamp.split(separator: "/")
        guard d.count == 2, let t = UInt64(d[0]), let p = Int(d[1]) else { return nil }
        return (t, p)
    }
    public nonisolated func deel(_ lamp: String) -> String { String(lamp.prefix { $0 != "/" }) }
    public func standen(_ lampen: [String]) async throws -> [String: MatterStand] {
        let per = Dictionary(grouping: lampen.compactMap { l in Self.waar(l).map { (lamp: l, toestel: $0.toestel, punt: $0.punt) } }, by: \.toestel)
        var uit: [String: MatterStand] = [:], fout: Error?
        await withTaskGroup(of: (UInt64, Result<MatterStaat, Error>).self) { g in
            for (t, l) in per {
                let punten = l.map(\.punt)
                g.addTask { [lijn] in do { return (t, .success(try await Self.staat(lijn, t, punten))) } catch { return (t, .failure(error)) } }
            }
            for await (t, r) in g {
                switch r {
                case let .success(s): for l in per[t] ?? [] { uit[l.lamp] = MatterStand(s, punt: l.punt) }
                case let .failure(f): fout = f
                }
            }
        }
        if uit.isEmpty, let fout { throw fout }
        return uit
    }
    /// Enkel de lampen die je koos: in een bridge kunnen er tientallen zitten. Een toestel moet negen vragen tegelijk aankunnen, dus drie lampen per keer.
    private static func staat(_ lijn: MatterLijn, _ t: UInt64, _ punten: [Int]) async throws -> MatterStaat {
        var s: MatterStaat = [:]
        for i in stride(from: 0, to: punten.count, by: 3) {
            let vraag = punten[i..<min(i + 3, punten.count)].flatMap { p in [Groep.aan, Groep.sterkte, Groep.kleur].map { MatterVraag(p, $0) } }
            s.merge(try await lijn.lees(t, vraag)) { $1 }
        }
        return s
    }
    public nonisolated func isRood(_ s: MatterStand) -> Bool { s.isRood }
    public func rood(_ lamp: String, was: MatterStand, sterkte: Int) async throws { try await stuur(lamp) { was.rood(sterkte, punt: $0) } }
    public func terug(_ lamp: String, naar: MatterStand) async throws { try await stuur(lamp) { naar.terug(punt: $0) } }

    /// Per toestel een voor een: een bridge geeft elke opdracht door aan haar lampen, en die hebben tijd nodig.
    private func stuur(_ lamp: String, _ wat: (Int) -> [MatterOpdracht]) async throws {
        guard let w = Self.waar(lamp) else { throw Zinloos() }
        let o = wat(w.punt), vorige = rij[w.toestel], l = lijn
        let t = Task<Error?, Never> {
            _ = await vorige?.value
            for x in o { do { try await l.doe(w.toestel, x) } catch { if error as? MatterFout != .geweigerd { return error } } } // kan ze iets niet, dan krijgt ze toch de rest
            return nil
        }
        rij[w.toestel] = t
        if let f = await t.value { throw f }
    }
}

/// Alles wat we bewaren: ons eigen Matter-net, met de sleutel, de gekoppelde toestellen en de lampen die je koos.
public struct MatterKoppeling: Codable, Equatable, Sendable {
    public var sleutel: Data, ipk: Data, net: UInt64
    public var toestellen: [MatterToestel] = [], lampen: [Lamp] = [], sterkte = 100, klaar = false
    public init(sleutel: Data, ipk: Data, net: UInt64) { self.sleutel = sleutel; self.ipk = ipk; self.net = net }
}

/// De koppelcode die een andere app maakt: elf cijfers, met of zonder streepjes, of de tekst uit een QR-code.
public func matterCode(_ t: String) -> String? {
    let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.uppercased().hasPrefix("MT:") { return s.count > 10 ? s : nil }
    let c = s.filter(\.isNumber)
    return (c.count == 11 || c.count == 21) && s.allSatisfy { ($0.isASCII && $0.isNumber) || " -.".contains($0) } ? c : nil
}
