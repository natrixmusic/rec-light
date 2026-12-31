// De rekenregels van Rec-licht, los van macOS, zodat ze apart getest kunnen worden.
import Foundation

public let scriptVersie = "1.4"

/// Na de installatie is alles Engels, ook op een Mac die Nederlands spreekt. In de app en in de plugin kies je zelf een taal, en de andere volgt.
public enum Taal: String, CaseIterable, Sendable {
    case en, nl
    public static let standaard = Taal.en
    public static var nu = standaard
    public var naam: String { self == .nl ? "Nederlands" : "English" }
}
public func nl(_ nederlands: String, en engels: String) -> String { Taal.nu == .nl ? nederlands : engels }

public enum Waar: String, Sendable { case niets = "", arrangement, session, hand, midi, daw }

public enum Poort { public static let script: UInt16 = 47799, app: UInt16 = 47800 } // enkel binnen deze computer

/// Een seintje tussen het script in Live, de plugin en de app.
public struct Seintje: Equatable, Sendable {
    public var van: String, waar: Waar, bron = "", id = "", versie = "", thuis = true, weg = false

    public init?(_ data: Data) {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let v = o["van"] as? String else { return nil }
        van = v
        waar = (o["opname"] as? Bool) == true ? Waar(rawValue: o["waar"] as? String ?? "") ?? .hand : .niets
        if waar == .niets, (o["opname"] as? Bool) == true { waar = .hand }
        bron = o["bron"] as? String ?? ""
        id = o["id"] as? String ?? ""
        versie = o["versie"] as? String ?? ""
        thuis = o["ha"] as? Bool ?? true
        weg = o["weg"] as? Bool ?? false
    }

    /// thuis: false = de app raakt niet bij Home Assistant, dus probeer het zelf. stil: wat er niet antwoordt, om te tonen in de plugin.
    public static func vanApp(_ waar: Waar, thuis: Bool, stil: String? = nil, weg: Bool = false, adres: String = "", antwoord: Bool? = nil) -> Data {
        var o: [String: Any] = ["v": 1, "van": "app", "opname": waar != .niets, "waar": waar.rawValue, "ha": thuis, "weg": weg, "adres": adres]
        if let stil { o["stil"] = stil }
        if let antwoord { o["antwoord"] = antwoord }
        return (try? JSONSerialization.data(withJSONObject: o)) ?? Data()
    }
}

/// Wie zegt er nu dat er opgenomen wordt?
public struct Toestand: Sendable {
    public static let geduld = 3.5
    public var midi = false, hand = false
    private var vanScript: (tijd: Double, s: Seintje)?
    private var vanPlugins: [String: (tijd: Double, s: Seintje)] = [:]
    public init() {}

    public mutating func hoor(_ s: Seintje, nu: Double) {
        if s.van == "script" { vanScript = s.weg ? nil : (nu, s) }
        if s.van == "plugin", !s.id.isEmpty { vanPlugins[s.id] = (nu, s) }
        vanPlugins = vanPlugins.filter { nu - $0.value.tijd < Self.geduld }
    }
    public func script(_ nu: Double) -> Seintje? { vanScript.flatMap { nu - $0.tijd < Self.geduld ? $0.s : nil } }
    public func plugins(_ nu: Double) -> [Seintje] { vanPlugins.values.filter { nu - $0.tijd < Self.geduld }.map(\.s) }

    public func waar(_ nu: Double) -> Waar {
        let s = script(nu)?.waar ?? .niets, p = plugins(nu).map(\.waar)
        if s == .arrangement || s == .session { return s }
        if s == .daw || p.contains(.daw) { return .daw }
        if midi { return .midi }
        return hand || s == .hand || p.contains(.hand) ? .hand : .niets
    }
}

/// Wanneer moet er iets naar Home Assistant? Bij elke verandering, en zolang het rood is om de 15 seconden.
public struct Verzender: Sendable {
    public static let herhaal = 15.0, opnieuw = 2.0
    private var gezegd = false, tijd = -1000.0
    public init() {}
    public mutating func nodig(_ aan: Bool, nu: Double) -> Bool {
        guard aan != gezegd || (aan && nu - tijd >= Self.herhaal) else { return false }
        gezegd = aan; tijd = nu
        return true
    }
    public mutating func mislukt(_ aan: Bool, nu: Double) { // over 2 seconden nog eens
        guard aan == gezegd else { return }
        if aan { tijd = nu - Self.herhaal + Self.opnieuw }
    }
}

// MARK: - MIDI

public enum MidiBericht: Equatable, Sendable { case noot(kanaal: Int, nummer: Int, kracht: Int), los(kanaal: Int, nummer: Int), regelaar(kanaal: Int, nummer: Int, waarde: Int), mmc(Int), sysex([UInt8]) }

/// Leest MIDI 1.0, ook met doorlopende status, klokbytes ertussen en SysEx over meerdere pakketjes.
public struct MidiLezer: Sendable {
    private var status: UInt8 = 0, data: [UInt8] = [], sysex: [UInt8]?
    public init() {}
    public mutating func voer(_ bytes: some Sequence<UInt8>) -> [MidiBericht] {
        var uit: [MidiBericht] = []
        for b in bytes {
            if b >= 0xF8 { continue }
            if b == 0xF0 { sysex = []; status = 0; data = []; continue }
            if b == 0xF7 {
                if let s = sysex { uit.append(s.count >= 4 && s[0] == 0x7F && s[2] == 0x06 ? .mmc(Int(s[3])) : .sysex(s)) }
                sysex = nil
                continue
            }
            if b & 0x80 != 0 { sysex = nil; data = []; status = b < 0xF0 ? b : 0; continue }
            if sysex != nil { if sysex!.count < 256 { sysex!.append(b) }; continue }
            guard status != 0 else { continue }
            data.append(b)
            let soort = status & 0xF0, kanaal = Int(status & 0x0F)
            guard data.count == (soort == 0xC0 || soort == 0xD0 ? 1 : 2) else { continue }
            if soort == 0x90 { uit.append(.noot(kanaal: kanaal, nummer: Int(data[0]), kracht: Int(data[1]))) }
            if soort == 0x80 { uit.append(.los(kanaal: kanaal, nummer: Int(data[0]))) }
            if soort == 0xB0 { uit.append(.regelaar(kanaal: kanaal, nummer: Int(data[0]), waarde: Int(data[1]))) }
            data = []
        }
        return uit
    }
}

/// Een zelf aangeleerd commando: een noot of een regelaar. Met wissel zet elke druk hem om, zonder volgt hij aan en uit.
public struct MidiRegel: Codable, Equatable, Sendable {
    public var noot: Bool, kanaal: Int, nummer: Int, wissel: Bool
    public init(noot: Bool, kanaal: Int, nummer: Int, wissel: Bool = false) { self.noot = noot; self.kanaal = kanaal; self.nummer = nummer; self.wissel = wissel }
    public init?(leer b: MidiBericht) {
        switch b {
        case let .noot(k, n, v) where v > 0: self.init(noot: true, kanaal: k, nummer: n)
        case let .regelaar(k, n, v) where v >= 64: self.init(noot: false, kanaal: k, nummer: n)
        default: return nil
        }
    }
    public var tekst: String { (noot ? nl("Noot", en: "Note") : "CC") + " \(nummer), " + nl("kanaal", en: "channel") + " \(kanaal + 1)" }
    /// true = ingedrukt, false = losgelaten, nil = gaat over iets anders
    func druk(_ b: MidiBericht) -> Bool? {
        switch b {
        case let .noot(k, n, v): return noot && k == kanaal && n == nummer ? v > 0 : nil
        case let .los(k, n): return noot && k == kanaal && n == nummer ? false : nil
        case let .regelaar(k, n, v): return !noot && k == kanaal && n == nummer ? v >= 64 : nil
        case .mmc, .sysex: return nil
        }
    }
}

public struct MidiOpname: Sendable {
    public var regel: MidiRegel?
    private var commando = false          // een aangeleerd commando of MMC
    private var rec = false, stil = false // de lampjes Record en Stop van Mackie Control
    public init() {}
    /// Sommige DAW's laten Record ook branden als ze stilstaan en enkel klaar zijn. Dan brandt Stop mee.
    public var paneel: Bool { rec && !stil }
    public var aan: Bool { commando || paneel }
    public mutating func zet(_ a: Bool) { commando = a; if !a { rec = false } }
    /// De gewone commando's (Mackie Control en MMC) gelden enkel op onze eigen poort, een aangeleerd commando overal.
    public mutating func verwerk(_ b: MidiBericht, eigenPoort: Bool) {
        if let d = regel?.druk(b) { if regel!.wissel { if d { commando.toggle() } } else { commando = d }; return }
        guard eigenPoort else { return }
        switch b {
        case let .noot(kanaal: 0, nummer: 95, kracht: v): rec = v == 127  // 127 = brandt, 1 = knippert: klaar, maar nog niet bezig
        case let .noot(kanaal: 0, nummer: 93, kracht: v): stil = v == 127
        case .mmc(0x06): commando = true                                  // Record Strobe
        case .mmc(0x07), .mmc(0x01), .mmc(0x09): commando = false         // Record Exit, Stop, Pauze
        default: break
        }
    }
}

// MARK: - Instellingen en plaatsen

public struct Instellingen: Codable, Equatable, Sendable {
    public var home_assistant = "homeassistant.local", poort = 8123, webhook = "rec-licht", midi_overdub = true, aftellen = true
    public var ip = "", ip_van = "" // het laatst gevonden IP-adres bij die naam: het script in Live mag nooit op opzoeken wachten
    public var taal = Taal.standaard.rawValue
    public var wegen: [Weg]? // langs waar gaan de lampen? nil = nog niet gekozen. Het script en de plugin lezen dit ook.
    public init() {}
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        home_assistant = try c.decodeIfPresent(String.self, forKey: .home_assistant) ?? home_assistant
        poort = try c.decodeIfPresent(Int.self, forKey: .poort) ?? poort
        webhook = try c.decodeIfPresent(String.self, forKey: .webhook) ?? webhook
        midi_overdub = try c.decodeIfPresent(Bool.self, forKey: .midi_overdub) ?? midi_overdub
        aftellen = try c.decodeIfPresent(Bool.self, forKey: .aftellen) ?? aftellen
        ip = try c.decodeIfPresent(String.self, forKey: .ip) ?? ip
        ip_van = try c.decodeIfPresent(String.self, forKey: .ip_van) ?? ip_van
        taal = try c.decodeIfPresent(String.self, forKey: .taal) ?? taal
        wegen = try c.decodeIfPresent([String].self, forKey: .wegen)?.compactMap(Weg.init(rawValue:))
    }
    public static func lees(_ u: URL) -> Instellingen { (try? JSONDecoder().decode(Instellingen.self, from: Data(contentsOf: u))) ?? Instellingen() }
    public func bewaar(_ u: URL) throws {
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(self).write(to: u, options: .atomic)
    }
    /// "192.168.1.10", "192.168.1.10:8123" of "http://homeassistant.local:8123/" mag allemaal.
    public mutating func zetAdres(_ t: String) -> Bool {
        var s = t.trimmingCharacters(in: .whitespacesAndNewlines)
        for p in ["http://", "https://"] where s.lowercased().hasPrefix(p) { s.removeFirst(p.count) }
        s = String(s.prefix { $0 != "/" })
        let d = s.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let h = d.first, !h.isEmpty, h.range(of: "^[A-Za-z0-9.-]+$", options: .regularExpression) != nil, d.count <= 2 else { return false }
        if d.count == 2 { guard let p = Int(d[1]), (1...65535).contains(p) else { return false }; poort = p } else { poort = 8123 }
        home_assistant = h
        return true
    }
    /// true = er is iets nieuws om te bewaren
    public mutating func onthoud(ip nieuw: String, van naam: String) -> Bool {
        guard naam == home_assistant, !isNummer, !nieuw.isEmpty, ip != nieuw || ip_van != naam else { return false }
        ip = nieuw; ip_van = naam
        return true
    }
    public var spreekt: Taal { Taal(rawValue: taal) ?? .standaard }
    public var isNummer: Bool { home_assistant.range(of: "^[0-9.]+$", options: .regularExpression) != nil }
    public var adres: String { poort == 8123 ? home_assistant : "\(home_assistant):\(poort)" }
    public var haak: URL? { URL(string: "http://\(home_assistant):\(poort)/api/webhook/\(webhook)") }
    /// Opent in Home Assistant zelf het venster om de blueprint toe te voegen, met de link al ingevuld.
    public var blueprint: URL? {
        var u = URLComponents(string: "http://\(home_assistant):\(poort)/_my_redirect/blueprint_import")
        u?.queryItems = [URLQueryItem(name: "blueprint_url", value: "\(thuishaven)/blob/main/home-assistant/rec-licht\(nl("-nl", en: "")).yaml")]
        return u?.url
    }
    public var levensteken: URL? { URL(string: "http://\(home_assistant):\(poort)/manifest.json") }
}

public let thuishaven = "https://github.com/natrixmusic/rec-light"
public var handleiding: URL { URL(string: thuishaven + nl("/blob/main/LEESMIJ.md", en: "#readme"))! }
public func handleiding(_ stuk: String) -> URL { URL(string: thuishaven + nl("/blob/main/LEESMIJ.md", en: "") + "#" + stuk)! }

/// Wat de lampen van Home Assistant moeten weten. "opname" is de naam van voor versie 1.2, die blijft meegaan.
public func bericht(_ waar: Waar) -> [String: Any] { ["recording": waar != .niets, "opname": waar != .niets, "source": waar.rawValue, "from": "app"] }

/// Wat er de eerste keer nog moet gebeuren, een voor een.
public enum Stap: Int, Sendable {
    case weg, adres, lampen, daw, klaar
    /// Hoe ver staat een weg naar je lampen?
    public init(gevonden: Bool, lampen: Bool) { self = !gevonden ? .adres : !lampen ? .lampen : .klaar }
    /// En alles samen. Eén weg die werkt, is genoeg.
    public init(_ wegen: [Stap], daw: Bool) { self = wegen.contains(.klaar) ? (daw ? .klaar : .daw) : wegen.first ?? .weg }
    public var nummer: Int { max(1, rawValue) } // langs waar en het adres zijn samen stap 1
}

/// Is versie a ouder dan b?
public func ouder(_ a: String, _ b: String) -> Bool { a.compare(b, options: .numeric) == .orderedAscending }

/// Waar staat de User Library? Live schrijft dat in Library.cfg.
public func gebruikersBibliotheek(uitCfg t: String) -> String? {
    guard let a = t.range(of: "<UserLibrary>"), let z = t.range(of: "</UserLibrary>", range: a.upperBound..<t.endIndex) else { return nil }
    let deel = String(t[a.upperBound..<z.lowerBound])
    func waarde(_ n: String) -> String? {
        guard let r = deel.range(of: "<\(n) Value=\"[^\"]*\"", options: .regularExpression) else { return nil }
        let s = deel[r]; let v = s[s.index(after: s.firstIndex(of: "\"")!)..<s.index(before: s.endIndex)]
        return [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")].reduce(String(v)) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
    guard let pad = waarde("ProjectPath"), let naam = waarde("ProjectName"), pad.hasPrefix("/"), !naam.isEmpty else { return nil }
    return (pad as NSString).appendingPathComponent(naam)
}
