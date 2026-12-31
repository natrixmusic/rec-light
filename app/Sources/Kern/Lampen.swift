// Lampen die Rec-licht zelf bedient, zonder Home Assistant: rood zetten, en daarna terug zoals ze stonden.
import Foundation

/// Waarlangs gaan de lampen rood? Het mag er ook meer dan één zijn.
public enum Weg: String, Codable, CaseIterable, Sendable {
    case hue, matter, ha
    public var naam: String { self == .hue ? "Philips Hue" : self == .matter ? "Matter" : "Home Assistant" }
    public var toestel: String { self == .hue ? "Hue Bridge" : naam } // wat er moet antwoorden
}

public struct Lamp: Codable, Equatable, Identifiable, Sendable {
    public var id: String, naam: String, kamer: String, kleur: Bool // kleur = kan rood worden, anders gaat ze gewoon aan
    public init(id: String, naam: String, kamer: String, kleur: Bool) { self.id = id; self.naam = naam; self.kamer = kamer; self.kleur = kleur }
}
/// Per kamer, zoals in de app van het merk. Lampen zonder kamer komen achteraan.
public func perKamer(_ l: [Lamp]) -> [(kamer: String, lampen: [Lamp])] {
    let v: (String, String) -> Bool = { $0.localizedStandardCompare($1) == .orderedAscending }
    return Dictionary(grouping: l, by: \.kamer).map { ($0.key, $0.value.sorted { v($0.naam, $1.naam) }) }.sorted { $0.0.isEmpty != $1.0.isEmpty ? $1.0.isEmpty : v($0.0, $1.0) }
}

/// Iets dat lampen kan bedienen.
public protocol Bediening: Sendable {
    associatedtype Stand: Codable, Sendable
    /// Hoe staan deze lampen nu? Een lamp die niet meer bestaat, zit niet in het antwoord.
    func standen(_ lampen: [String]) async throws -> [String: Stand]
    func isRood(_ s: Stand) -> Bool
    func rood(_ lamp: String, was: Stand, sterkte: Int) async throws
    func terug(_ lamp: String, naar: Stand) async throws
    /// In welk toestel zit deze lamp? Achter een Hue Bridge zitten ze allemaal samen, met Matter is elke losse lamp een toestel.
    func deel(_ lamp: String) -> String
}
extension Bediening { public func deel(_ lamp: String) -> String { "" } }
public struct Zinloos: Error { public init() {} } // de lamp bestaat niet meer: opnieuw proberen heeft geen zin

/// Zet lampen rood en onthoudt hoe ze stonden, ook op schijf. Valt de stroom uit of stopt de app plots, dan gaan ze bij de volgende start nog terug.
public actor Roodzetter<B: Bediening> {
    private struct Blad: Codable { var tijd: Double, lampen: [String: B.Stand] }
    private let b: B, bestand: URL, opnieuw: Double, herhaal: Double, hoe: @Sendable (Error?) -> Void
    private var vroeger: [String: B.Stand] = [:], sinds = 0.0
    private var net: [String: (stand: B.Stand, tijd: Double)] = [:] // net teruggezet: een bridge vertelt soms nog even de oude stand
    private var aan = false, lampen: [String] = [], sterkte = 100, beurt = 0, laatste = 0
    private var werker: Task<Void, Never>?, slaap: Task<Void, Error>?, wachters: [CheckedContinuation<Bool, Never>] = []

    /// hoe: na elke poging, nil = alles staat zoals gevraagd
    public init(_ b: B, onthoud: URL, opnieuw: Double = 2, herhaal: Double = 15, hoe: @escaping @Sendable (Error?) -> Void = { _ in }) {
        self.b = b; bestand = onthoud; self.opnieuw = opnieuw; self.herhaal = herhaal; self.hoe = hoe
        guard let d = try? Data(contentsOf: onthoud), let x = try? JSONDecoder().decode(Blad.self, from: d) else { return }
        if abs(Date().timeIntervalSince1970 - x.tijd) < 86400 { vroeger = x.lampen; sinds = x.tijd } // na een dag heeft dat geen zin meer
    }
    public var moetNogTerug: Bool { !vroeger.isEmpty }

    /// Begint er meteen aan en komt direct terug. Lukt het niet, dan blijft hij het proberen.
    /// nr: een volgnummer, zodat een oudere vraag die later toekomt niets meer verandert.
    public func zet(_ aan: Bool, _ lampen: [String], sterkte: Int = 100, nr: Int? = nil) {
        if let nr { guard nr > laatste else { return }; laatste = nr }
        self.aan = aan; self.lampen = lampen; self.sterkte = min(100, max(1, sterkte)); beurt += 1
        slaap?.cancel()
        if werker == nil { werker = Task { await self.werk() } }
    }
    /// Probeert het niet meer.
    func stop() { vroeger = [:]; aan = false; lampen = []; beurt += 1; slaap?.cancel() }
    /// Wacht tot het laatst gevraagde geprobeerd is. true = gelukt
    public func rond() async -> Bool {
        guard werker != nil else { return true }
        return await withCheckedContinuation { wachters.append($0) }
    }

    private func werk() async {
        var keer = 0.0
        while true {
            let mijn = beurt, iets = aan ? !lampen.isEmpty : !vroeger.isEmpty, fout = aan ? await maakRood(mijn) : await zetTerug(Array(vroeger.keys))
            if mijn != beurt { keer = 0; continue } // intussen is er iets anders gevraagd
            if iets { hoe(fout) }
            wachters.forEach { $0.resume(returning: fout == nil) }; wachters = []
            if fout == nil, !aan { break }
            let s = fout == nil ? herhaal : min(30, opnieuw * pow(1.5, keer))
            keer = fout == nil ? 0 : keer + 1
            let t = Task { try await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
            slaap = t
            _ = try? await t.value
        }
        werker = nil
    }

    /// De eerste keer alle lampen, daarna enkel wat niet meer rood is: een lamp die iemand omzette of die net weer stroom kreeg.
    private func maakRood(_ mijn: Int) async -> Error? {
        let mee = lampen, kracht = sterkte, over = vroeger.keys.filter { !mee.contains($0) }
        let rest = await zetTerug(over) // intussen uitgevinkt
        guard !mee.isEmpty else { return rest }
        let nu: [String: B.Stand]
        do { nu = try await b.standen(mee) } catch { return error }
        guard mijn == beurt else { return nil } // de opname is alweer gestopt
        let t = Date().timeIntervalSince1970, nieuw = nu.filter { vroeger[$0.key] == nil }
        if !nieuw.isEmpty {
            if vroeger.isEmpty { sinds = t }
            for (l, s) in nieuw { vroeger[l] = net[l].flatMap { t - $0.tijd < 3 ? $0.stand : nil } ?? s }
            bewaar() // eerst onthouden, dan pas rood zetten
        }
        return await samen(mee.filter { l in nu[l].map { nieuw[l] != nil || !b.isRood($0) } ?? false }) { [b] l in try await b.rood(l, was: nu[l]!, sterkte: kracht) }.fout ?? rest
    }
    private func zetTerug(_ wie: [String]) async -> Error? {
        guard !wie.isEmpty else { return nil }
        let toen = vroeger, r = await samen(wie) { [b] l in if let s = toen[l] { try await b.terug(l, naar: s) } }
        let t = Date().timeIntervalSince1970
        for l in r.klaar { if let s = vroeger.removeValue(forKey: l) { net[l] = (s, t) } }
        net = net.filter { t - $0.value.tijd < 3 }
        bewaar()
        return r.fout
    }
    /// Alle lampen tegelijk. Een lamp die niet meer bestaat, telt als klaar.
    private func samen(_ wie: [String], _ doe: @escaping @Sendable (String) async throws -> Void) async -> (klaar: [String], fout: Error?) {
        var klaar: [String] = [], fout: Error?
        await withTaskGroup(of: (String, Error?).self) { g in
            for l in wie { g.addTask { do { try await doe(l); return (l, nil) } catch { return (l, error) } } }
            for await (l, f) in g { if let f, !(f is Zinloos) { fout = f } else { klaar.append(l) } }
        }
        return (klaar, fout)
    }
    private func bewaar() {
        if vroeger.isEmpty { try? FileManager.default.removeItem(at: bestand); return }
        try? FileManager.default.createDirectory(at: bestand.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(Blad(tijd: sinds, lampen: vroeger)).write(to: bestand, options: .atomic)
    }
}

/// Eén Roodzetter per toestel. Zit er een lamp zonder stroom, dan wachten de andere daar niet op.
public actor Roodploeg<B: Bediening> {
    private let b: B, maak: @Sendable (String) -> Roodzetter<B>, bestand: @Sendable (String) -> URL
    private var zetters: [String: Roodzetter<B>] = [:]

    /// lampen: alle lampen die we kennen. Stond er nog een rood toen de app stopte, dan weten we dat zo weer.
    /// hoe: na elke poging, met het toestel erbij
    public init(_ b: B, onthoud: URL, lampen: [String] = [], opnieuw: Double = 2, herhaal: Double = 15, hoe: @escaping @Sendable (String, Error?) -> Void = { _, _ in }) {
        let u: @Sendable (String) -> URL = { $0.isEmpty ? onthoud : onthoud.deletingLastPathComponent().appendingPathComponent(onthoud.deletingPathExtension().lastPathComponent + "-\($0)." + onthoud.pathExtension) }
        self.b = b; bestand = u
        maak = { d in Roodzetter(b, onthoud: u(d), opnieuw: opnieuw, herhaal: herhaal) { hoe(d, $0) } }
        for d in Set(lampen.map(b.deel)) { zetters[d] = maak(d) }
    }
    public func zet(_ aan: Bool, _ lampen: [String], sterkte: Int = 100, nr: Int? = nil) async {
        let per = Dictionary(grouping: lampen, by: b.deel)
        for d in per.keys where zetters[d] == nil { zetters[d] = maak(d) }
        for (d, z) in zetters { await z.zet(aan, per[d] ?? [], sterkte: sterkte, nr: nr) }
    }
    /// Wacht tot het laatst gevraagde overal geprobeerd is. true = overal gelukt
    public func rond() async -> Bool {
        let l = Array(zetters.values)
        return await withTaskGroup(of: Bool.self) { g in
            for z in l { g.addTask { await z.rond() } }
            return await g.reduce(true) { $0 && $1 }
        }
    }
    /// Dit toestel hoort er niet meer bij.
    public func vergeet(_ d: String) async {
        guard let z = zetters.removeValue(forKey: d) else { return }
        await z.zet(false, []); _ = await z.rond(); await z.stop()
        try? FileManager.default.removeItem(at: bestand(d))
    }
}

// MARK: - geheimen

/// Voor een bestand met een sleutel erin: die geeft toegang tot je lampen, dus enkel jij mag het lezen.
public func bewaarGeheim(_ x: some Encodable, _ u: URL) throws {
    let fm = FileManager.default, nieuw = u.deletingLastPathComponent().appendingPathComponent("." + u.lastPathComponent + ".nieuw")
    try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? fm.removeItem(at: nieuw)
    guard fm.createFile(atPath: nieuw.path, contents: try JSONEncoder().encode(x), attributes: [.posixPermissions: 0o600]), rename(nieuw.path, u.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
}
public func leesGeheim<T: Decodable>(_ u: URL) -> T? { (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
