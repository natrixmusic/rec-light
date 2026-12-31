import AppKit
import CryptoKit
import Kern

/// Wat het paneel over Matter moet weten.
struct MatterBeeld: Equatable {
    enum Pech { case code, mislukt, geenLampen, start }
    var koppelt = false, nieuw = false, pech: Pech?, magOpNetwerk = true // nieuw = je kan een code typen
    var toestellen: [MatterToestel] = [], keuze = Keuze()
}

/// Lampen van elk merk, met Matter: koppelen met een code uit een andere app, en rood zetten.
@MainActor final class MatterKant {
    private(set) var beeld = MatterBeeld() { didSet { if beeld != oldValue { anders() } } }
    var anders: @MainActor () -> Void = {}
    private(set) var ploeg: Lampenploeg<MatterThuis>?
    private let bestand: URL, stand: URL, opslag: URL
    private lazy var zoeker = MatterZoeker { [weak self] in self?.beeld.magOpNetwerk = $0 }
    private var k: MatterKoppeling?, bediener: MatterBediener?, start: Task<MatterBediener?, Never>?, ruim: Task<Void, Never>?
    private var rood = false, bezig = false, stopt = false, gesproken = -1000.0
    private var nu: Double { ProcessInfo.processInfo.systemUptime }

    init(map: URL) { bestand = map.appendingPathComponent("matter.json"); stand = map.appendingPathComponent("matter-stand.json"); opslag = map.appendingPathComponent("matter-net.json") }

    func begin() {
        guard let x: MatterKoppeling = leesGeheim(bestand), !x.toestellen.isEmpty else { vraagCode(true); return }
        k = x
        beeld = MatterBeeld(toestellen: x.toestellen, keuze: Keuze(alle: x.lampen, gekozen: Set(x.lampen.map(\.id)), sterkte: x.sterkte, klaar: x.klaar, open: !x.klaar))
        Task { if await wek() != nil { kijk() } }
    }
    func zet(_ r: Bool) { rood = r; ploeg?.zet(r) }
    func rust() { ploeg?.stop(2) }
    func wakker() { if rood { ploeg?.zet(true) } }
    func stop() { ploeg?.stop() }

    /// Start onze eigen Matter-bediener. Dat duurt even, dus enkel als je Matter gebruikt en niet op de hoofddraad.
    private func wek() async -> MatterBediener? {
        if let bediener { return bediener }
        let t = start ?? Task { await maak() }
        start = t
        let b = await t.value
        start = nil
        return b
    }
    private func maak() async -> MatterBediener? {
        await ruim?.value // er kan er maar één tegelijk zijn
        let x = k ?? MatterKoppeling(sleutel: P256.Signing.PrivateKey().rawRepresentation, ipk: SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }, net: .random(in: 1...(.max - 1))), u = opslag
        if k == nil { k = x; bewaar(x) }
        guard let b = await Task.detached(operation: { try? MatterBediener(x, opslag: u) }).value else { beeld.pech = .start; return nil }
        guard k?.net == x.net else { b.vergeet(); b.stop(); return nil } // intussen weer ontkoppeld
        let p = Lampenploeg(MatterThuis(b), beeld.keuze, onthoud: stand, bewaar: { [weak self] q in self?.wijzig { $0.lampen = q.lampen; $0.sterkte = q.sterkte; $0.klaar = q.klaar } },
                            anders: { [weak self] q in self?.beeld.keuze = q }, hoe: { [weak self] d, f in self?.gesproken = self?.nu ?? 0; self?.ploeg?.zie(f == nil || f as? MatterFout == .geweigerd, d) })
        bediener = b; ploeg = p
        if rood { p.zet(true) }
        return b
    }

    // MARK: koppelen

    /// Klaar om een code te typen? Dan zoeken we al op het netwerk: zo vraagt je Mac meteen of dat mag.
    func vraagCode(_ aan: Bool) {
        beeld.nieuw = aan; beeld.pech = nil
        if aan { zoeker.begin() } else { zoeker.stop() }
    }
    func koppel(_ getypt: String) {
        guard !beeld.koppelt else { return }
        guard let code = matterCode(getypt), let l = MatterLading(code) else { beeld.pech = .code; return }
        beeld.koppelt = true; beeld.pech = nil; stopt = false
        Task {
            defer { beeld.koppelt = false }
            guard let b = await wek(), let ploeg else { return }
            let begin = nu
            @MainActor func nog() -> Bool { bediener === b && !stopt } // je klikte niet op Stop, en ontkoppelde niet alles
            while nog(), nu - begin < 20, !zoeker.nummers.contains(where: l.past) { try? await Task.sleep(nanoseconds: 200_000_000) }
            var nieuw: (id: UInt64, staat: MatterStaat)?
            for n in zoeker.nummers.filter(l.past) where nieuw == nil && nog() { // zelden meer dan één
                if let id = try? await b.koppel(l.pin, n), let s = try? await b.lees(id, MatterVraag.lampen) { nieuw = (id, s) } else { try? await Task.sleep(nanoseconds: 500_000_000) }
            }
            guard nog() else { return }
            guard let (id, s) = nieuw else { beeld.pech = .mislukt; return }
            var t = MatterToestel(id: id, naam: matterNaam(s)), n = 1
            while beeld.toestellen.contains(where: { $0.naam == t.naam }) { n += 1; t.naam = matterNaam(s) + " \(n)" }
            let lampen = matterLampen(s, t)
            guard !lampen.isEmpty else { beeld.pech = .geenLampen; await b.ontkoppel(id); return }
            wijzig { $0.toestellen.append(t) }
            beeld.toestellen.append(t); vraagCode(false)
            ploeg.ververs(ploeg.keuze.alle + lampen)
            if lampen.count == 1 { ploeg.kies(lampen[0], true) } // een losse lamp koppel je niet voor niets
            ploeg.zie(true, "\(id)"); ploeg.open(true)
        }
    }
    func stopMetKoppelen() { stopt = true; bediener?.breekAf() }
    func vergeet() {
        ploeg?.stop(2); zoeker.stop(); stopMetKoppelen()
        let b = bediener, t = k?.toestellen ?? [], vorige = ruim, begon = start
        start = nil
        b?.vergeet() // vanaf nu schrijft hij niets meer op
        k = nil; bediener = nil; ploeg = nil; beeld = MatterBeeld()
        for u in [bestand, opslag] { try? FileManager.default.removeItem(at: u) }
        ruim = Task.detached { // de toestellen zelf mogen ons ook vergeten
            await vorige?.value; _ = await begon?.value
            guard let b else { return }
            await withTaskGroup(of: Void.self) { g in for x in t { g.addTask { await b.ontkoppel(x.id) } } }
            b.stop()
        }
    }
    /// Eén lamp of bridge weg, bijvoorbeeld omdat ze stuk is. De andere blijven.
    func verwijder(_ l: Lamp) {
        guard let ploeg, let b = bediener, let t = beeld.toestellen.first(where: { l.id.hasPrefix("\($0.id)/") }) else { return }
        beeld.toestellen.removeAll { $0 == t }
        wijzig { $0.toestellen.removeAll { $0 == t } }
        ploeg.verwijder("\(t.id)")
        Task { await b.ontkoppel(t.id) }
    }
    private func wijzig(_ doe: (inout MatterKoppeling) -> Void) {
        guard var x = k else { return }
        doe(&x)
        if x != k { k = x; bewaar(x) }
    }
    private func bewaar(_ x: MatterKoppeling) { do { try bewaarGeheim(x, bestand) } catch { NSLog("Rec-licht: %@", error.localizedDescription) } }

    // MARK: zijn de lampen er nog?

    func tik(paneel: Bool, muziek: Bool) {
        guard ploeg != nil, !beeld.toestellen.isEmpty else { return }
        let stil = nu - gesproken
        if paneel && (beeld.keuze.leeft != true || !beeld.keuze.stil.isEmpty) ? stil > 6 : muziek && stil > 45 { kijk(alles: false) }
    }
    /// Vraagt elk toestel naar haar lampen, of enkel of het nog antwoordt. Wie niet antwoordt, houdt de lampen die we al kenden.
    func kijk(alles: Bool = true) {
        guard let b = bediener, let ploeg, !bezig, !beeld.koppelt, !beeld.toestellen.isEmpty else { return }
        bezig = true; gesproken = nu
        let toestellen = beeld.toestellen
        Task {
            await withTaskGroup(of: (MatterToestel, [Lamp]?).self) { g in
                for t in toestellen { g.addTask { (t, (try? await b.lees(t.id, alles ? MatterVraag.lampen : MatterVraag.leeft)).map { alles ? matterLampen($0, t) : [] }) } }
                for await (t, l) in g where bediener === b && beeld.toestellen.contains(t) {
                    if let l, !l.isEmpty { ploeg.ververs(beeld.toestellen.flatMap { x in x == t ? l : ploeg.keuze.alle.filter { $0.id.hasPrefix("\(x.id)/") } }) }
                    ploeg.zie(l != nil, "\(t.id)")
                }
            }
            bezig = false; gesproken = nu
        }
    }

    /// Alleen voor de foto's en de proef: doet alsof.
    func toon(_ b: MatterBeeld) {
        struct Niemand: MatterLijn { func lees(_ t: UInt64, _ wat: [MatterVraag]) async throws -> MatterStaat { throw MatterFout.stil }; func doe(_ t: UInt64, _ o: MatterOpdracht) async throws { throw MatterFout.stil } }
        ploeg = b.toestellen.isEmpty ? nil : Lampenploeg(MatterThuis(Niemand()), b.keuze, onthoud: stand.appendingPathExtension("proef"), bewaar: { _ in }, anders: { [weak self] q in self?.beeld.keuze = q }, hoe: { _, _ in })
        beeld = b
    }
}
