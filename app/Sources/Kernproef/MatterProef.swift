// Proef van de Matter-kant, tegen nagebootste toestellen: een bridge met vier lampen, en een losse lamp.
import Foundation
import Kern

actor NepMatter: MatterLijn {
    private(set) var staat: [UInt64: MatterStaat] = [:]
    var log: [String] = [], stil: Set<UInt64> = [], doof: Set<Int> = [], traag = 0.002 // doof: luistert niet naar kleur of helderheid als ze uit staat. traag: zo lang wachten we op een toestel zonder stroom
    var gelezen: [Int] = []
    func maakTraag(_ s: Double) { traag = s }
    func zet(_ t: UInt64, _ s: MatterStaat) { staat[t] = s }
    func maakStil(_ t: UInt64, _ s: Bool) { if s { stil.insert(t) } else { stil.remove(t) } }
    func maakDoof(_ p: Int) { doof.insert(p) }
    func pas(_ t: UInt64, _ p: MatterPlek, _ n: Int) { staat[t]![p] = .getal(n) }
    func leeg() { log = [] }
    /// Alles wat je van een lamp ziet. De kleur die niet telt, laten we weg.
    func zie(_ t: UInt64, _ p: Int) -> String {
        let s = staat[t]!, m = s[MatterPlek(p, 0x300, 8)]?.getal, k = m == 1 ? [3, 4] : m == 2 ? [7] : m == 0 ? [0, 1] : []
        return (["aan \(s[MatterPlek(p, 6, 0)]!.getal!)", "sterkte \(s[MatterPlek(p, 8, 0)]?.getal ?? -1)", "modus \(m ?? -1)"] + k.map { "\($0)=\(s[MatterPlek(p, 0x300, $0)]!.getal!)" }).joined(separator: " ")
    }
    func lees(_ t: UInt64, _ wat: [MatterVraag]) async throws -> MatterStaat {
        guard wat.count <= 9 else { throw MatterFout.geweigerd } // meer hoeft een toestel niet aan te kunnen
        try? await Task.sleep(nanoseconds: stil.contains(t) ? UInt64(traag * 1e9) : 2_000_000)
        if stil.contains(t) { throw MatterFout.stil }
        let u = staat[t]!.filter { k in wat.contains { $0.groep == k.key.groep && ($0.punt ?? k.key.punt) == k.key.punt } }
        gelezen.append(u.count)
        return u
    }
    func doe(_ t: UInt64, _ o: MatterOpdracht) async throws {
        try? await Task.sleep(nanoseconds: stil.contains(t) ? UInt64(traag * 1e9) : 2_000_000)
        if stil.contains(t) { throw MatterFout.stil }
        log.append("\(t)/\(o.punt) \(String(o.groep, radix: 16))/\(String(o.nummer, radix: 16)) \(o.velden)")
        func w(_ g: Int, _ n: Int) -> Int? { staat[t]![MatterPlek(o.punt, g, n)]?.getal }
        func z(_ g: Int, _ n: Int, _ v: Int) { staat[t]![MatterPlek(o.punt, g, n)] = .getal(v) }
        let v = o.velden, aan = w(6, 0) == 1
        guard w(o.groep, o.groep == 0x300 ? 8 : 0) != nil else { throw MatterFout.geweigerd }
        switch (o.groep, o.nummer) {
        case (6, 0): z(6, 0, 0)
        case (6, 1): z(6, 0, 1)
        case (8, 0), (8, 4):
            guard v.count == 4, (1...254).contains(v[0]) else { throw MatterFout.geweigerd }
            if o.nummer == 4 { z(6, 0, 1) } else if !aan, v[3] & 1 == 0 || doof.contains(o.punt) { return }
            z(8, 0, v[0])
        case (0x300, 6), (0x300, 7), (0x300, 0x0A):
            let kan = w(0x300, 0xFFFC)!, nodig = o.nummer == 6 ? 1 : o.nummer == 7 ? 8 : 16
            guard kan & nodig != 0, v.count == (o.nummer == 0x0A ? 4 : 5) else { throw MatterFout.geweigerd }
            if !aan, v.last! & 1 == 0 || doof.contains(o.punt) { return }
            if o.nummer == 6 { z(0x300, 0, v[0]); z(0x300, 1, v[1]); z(0x300, 8, 0) } else if o.nummer == 7 { z(0x300, 3, v[0]); z(0x300, 4, v[1]); z(0x300, 8, 1) } else { z(0x300, 7, v[0]); z(0x300, 8, 2) }
        default: throw MatterFout.geweigerd
        }
    }
}

final class Tel: @unchecked Sendable {
    private let slot = NSLock(); private var l: Set<String> = []
    func zeg(_ s: String) { slot.lock(); l.insert(s); slot.unlock() }
    var alles: Set<String> { slot.lock(); defer { slot.unlock() }; return l }
}

func matterProef() async {
    func soort(_ n: Int) -> MatterWaarde { .lijst([.velden([0: .getal(n), 1: .getal(1)])]) }
    func lamp(_ p: Int, _ s: Int, naam: String?, aan: Bool, sterkte: Int?, kan: Int? = nil, modus: Int = 2, tint: Int = 30, volheid: Int = 90, x: Int = 20000, y: Int = 21000, wit: Int = 366) -> MatterStaat {
        var u: MatterStaat = [MatterPlek(p, 0x1D, 0): soort(s), MatterPlek(p, 6, 0): .getal(aan ? 1 : 0)]
        if let naam { u[MatterPlek(p, 0x39, 5)] = .tekst(naam) }
        if let sterkte { u[MatterPlek(p, 8, 0)] = .getal(sterkte) }
        if let kan { for (n, v) in [(0, tint), (1, volheid), (3, x), (4, y), (7, wit), (8, modus), (0xFFFC, kan)] { u[MatterPlek(p, 0x300, n)] = .getal(v) } }
        return u
    }
    let n = NepMatter(), h = MatterThuis(n), bridge: UInt64 = 77, los: UInt64 = 88
    var b: MatterStaat = [MatterPlek(0, 0x28, 3): .tekst("Proefbridge"), MatterPlek(0, 0x28, 5): .tekst(" "), MatterPlek(0, 0x1D, 0): soort(0x16), MatterPlek(1, 0x1D, 0): soort(0x0E), MatterPlek(9, 0x1D, 0): soort(0x103)]
    for l in [lamp(2, 0x10D, naam: "Links", aan: true, sterkte: 100, kan: 25), lamp(3, 0x10D, naam: "Rechts", aan: false, sterkte: 200, kan: 24, modus: 1), lamp(4, 0x101, naam: "Gang", aan: false, sterkte: 80), lamp(5, 0x10A, naam: "REC-bord", aan: false, sterkte: nil), lamp(7, 0x10D, naam: nil, aan: true, sterkte: 60, kan: 1, modus: 0)] { b.merge(l) { a, _ in a } }
    b[MatterPlek(6, 0x1D, 3)] = .lijst([.getal(7)]); b[MatterPlek(6, 0x39, 5)] = .tekst("Trapje hoger") // een lamp waarvan de naam een trapje hoger staat
    await n.zet(bridge, b)
    var e: MatterStaat = [MatterPlek(0, 0x28, 1): .tekst("Merk"), MatterPlek(0, 0x28, 3): .tekst("Losse lamp")]; e.merge(lamp(1, 0x10C, naam: nil, aan: true, sterkte: 150, kan: 16)) { a, _ in a }
    await n.zet(los, e)
    // tijdelijk: stap voor stap
    do {
        let s = try await h.standen(["77/2", "88/1"]); print("kijk standen", s)
        await n.leeg(); try await h.rood("77/2", was: s["77/2"]!, sterkte: 50); print("kijk rechtstreeks rood", await n.log)
        try await h.terug("77/2", naar: s["77/2"]!); await n.leeg()
        func algemeen<B: Bediening>(_ b: B, _ l: String) async throws { let s = try await b.standen([l]); print("kijk algemeen", s.count, s[l].map { b.isRood($0) } as Any); try await b.rood(l, was: s[l]!, sterkte: 50) }
        try await algemeen(h, "77/2"); print("kijk algemeen rood", await n.log); try await h.terug("77/2", naar: s["77/2"]!); await n.leeg()
        let u = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("kijk-\(getpid()).json")
        let r = Roodzetter(h, onthoud: u, opnieuw: 0.1, herhaal: 5) { print("kijk hoe", $0 as Any) }
        await r.zet(true, ["77/2"], sterkte: 50); print("kijk rond", await r.rond(), await n.log, (try? String(contentsOf: u, encoding: .utf8)) ?? "geen blad")
        await r.zet(false, []); _ = await r.rond(); print("kijk terug", await n.log); await n.leeg()
    } catch { print("kijk fout", error) }

    // de waarden van Apple
    let appel: [String: Any] = ["type": "Array", "value": [["data": ["type": "Structure", "value": [["contextTag": 0, "data": ["type": "UnsignedInteger", "value": 269]], ["contextTag": 1, "data": ["type": "UnsignedInteger", "value": 4]]]]]]]
    t("Matter: een lijst met soorten lezen", MatterWaarde(appel) == .lijst([.velden([0: .getal(269), 1: .getal(4)])]) && MatterWaarde(["type": "UTF8String", "value": "Links"]) == .tekst("Links") && MatterWaarde(["type": "Null"]) == .niets && MatterWaarde(["type": "Boolean", "value": true]).getal == 1)
    t("Matter: de naam van een toestel", matterNaam(b) == "Proefbridge" && matterNaam(e) == "Losse lamp" && matterNaam([:]) == "Matter")
    let bl = matterLampen(b, MatterToestel(id: bridge, naam: "Proefbridge")), ll = matterLampen(e, MatterToestel(id: los, naam: "Losse lamp"))
    t("Matter: welke lampen zitten er in een bridge?", bl.map(\.naam) == ["Links", "Rechts", "Gang", "REC-bord", "Trapje hoger"] && bl.map(\.kleur) == [true, true, false, false, true] && bl[0].id == "77/2" && bl[0].kamer == "Proefbridge", "\(bl)")
    t("Matter: een losse lamp heet zoals het toestel", ll == [Lamp(id: "88/1", naam: "Losse lamp", kamer: "", kleur: false)], "\(ll)")

    // rood en terug
    let blad = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("rec-matter-\(getpid())/stand.json"), ids = (bl + ll).map(\.id)
    func alles() async -> [String] { var u: [String] = []; for (t, p) in [(bridge, 2), (bridge, 3), (bridge, 4), (bridge, 5), (bridge, 7), (los, 1)] { u.append(await n.zie(t, p)) }; return u }
    func rood() async -> Bool { guard let s = try? await h.standen(ids) else { return false }; return s.count == ids.count && s.values.allSatisfy(\.isRood) }
    let voor = await alles(), r = Roodzetter(h, onthoud: blad, opnieuw: 0.1, herhaal: 0.3)
    await n.maakDoof(3) // deze luistert niet als ze uit staat
    await r.zet(true, ids, sterkte: 100); let ok = await r.rond(), nu = await rood()
    t("Matter: alle soorten lampen worden rood", ok && nu, "\(await alles())")
    await r.zet(false, ids); let ook = await r.rond(), na = await alles()
    t("Matter: en ze gaan terug zoals ze stonden", ook && na == voor, "\n   \(voor)\n   \(na)")
    await n.leeg(); let eerder = await n.gelezen.count; await r.zet(true, ["77/2"], sterkte: 50); _ = await r.rond(); let l = await n.log, gelezen = await n.gelezen.dropFirst(eerder); await r.zet(false, []); _ = await r.rond()
    t("Matter: in een bridge kijken we enkel naar de lampen die je koos", gelezen.first == 9, "\(gelezen)")
    t("Matter: de juiste opdrachten", l == ["77/2 300/7 [45318, 20205, 0, 1, 1]", "77/2 8/4 [127, 0, 0, 0]"], "\(l)")
    // een toestel zonder stroom houdt de andere niet tegen
    await n.maakStil(los, true); await r.zet(true, ids); let zonder = await r.rond(), zie2 = await n.zie(bridge, 2); await n.maakStil(los, false)
    var later = false; for _ in 0..<100 where !later { try? await Task.sleep(nanoseconds: 20_000_000); later = await rood() }
    t("Matter: een lamp zonder stroom houdt de rest niet tegen, en doet mee zodra ze er weer is", zonder && zie2.contains("aan 1 sterkte 254 modus 1") && later, zie2)
    await n.maakStil(bridge, true); await r.zet(false, ids); let mis = await r.rond(); await n.maakStil(bridge, false)
    var weer = false; for _ in 0..<100 where !weer { try? await Task.sleep(nanoseconds: 20_000_000); weer = await alles() == voor }
    t("Matter: valt de bridge weg, dan gaan haar lampen later nog terug", !mis && weer, "\(await alles())")
    // een toestel zonder stroom: het kader wacht dan seconden op een antwoord
    let hoort = Tel(), pl = Roodploeg(h, onthoud: blad, lampen: ids, opnieuw: 0.1, herhaal: 0.3) { d, f in hoort.zeg("\(d) \(f == nil)") }
    await n.maakTraag(1.5); await n.maakStil(los, true)
    let begin = Date(); await pl.zet(true, ids)
    var snel = false; for _ in 0..<50 where !snel { try? await Task.sleep(nanoseconds: 10_000_000); snel = (try? await h.standen(bl.map(\.id)))?.values.allSatisfy(\.isRood) == true }
    let naRood = Date().timeIntervalSince(begin); await pl.zet(false, ids)
    var vlug = false; for _ in 0..<50 where !vlug { try? await Task.sleep(nanoseconds: 10_000_000); vlug = await alles() == voor }
    let naUit = Date().timeIntervalSince(begin)
    t("Matter: de andere lampen wachten niet op een lamp zonder stroom", snel && vlug && naUit < 1.4, "rood na \(naRood), terug na \(naUit)")
    await pl.zet(true, ids); for _ in 0..<250 where !hoort.alles.contains("88 false") { try? await Task.sleep(nanoseconds: 20_000_000) }; await n.maakStil(los, false); await n.maakTraag(0.002)
    later = false; for _ in 0..<200 where !later { try? await Task.sleep(nanoseconds: 20_000_000); later = await rood() }
    let gezegd = hoort.alles; t("Matter: en we weten welk toestel niet antwoordt", later && gezegd.contains("88 false") && gezegd.contains("77 true") && !gezegd.contains("77 false"), "\(gezegd)")
    // de app stopte plots: een nieuwe ploeg zet elk toestel terug
    let pl2 = Roodploeg(h, onthoud: blad, lampen: ids, opnieuw: 0.1, herhaal: 0.3); await pl.zet(true, []); await pl2.zet(false, []); let hersteld = await pl2.rond(), dan = await alles()
    t("Matter: na een plotse stop gaat elk toestel terug", hersteld && dan == voor, "\(dan)")
    await pl2.zet(true, ids); _ = await pl2.rond(); await pl2.vergeet("88"); let l1 = await n.zie(los, 1); await n.leeg(); try? await Task.sleep(nanoseconds: 400_000_000); let stilte = await n.log.filter { $0.hasPrefix("88") }; await pl2.zet(false, []); _ = await pl2.rond()
    let over = (try? FileManager.default.contentsOfDirectory(atPath: blad.deletingLastPathComponent().path)) ?? []
    t("Matter: een toestel dat je weghaalt, gaat eerst terug", l1 == voor[5] && stilte.isEmpty && over.isEmpty, "\(l1) \(stilte) \(over)")
    t("koppelcode", matterCode(" 3497-011-2332 ") == "34970112332" && matterCode("MT:Y.K90AFN00KA0648G00") == "MT:Y.K90AFN00KA0648G00" && matterCode("1234") == nil && matterCode("3497-011-233a") == nil && matterCode("") == nil)
    try? FileManager.default.removeItem(at: blad.deletingLastPathComponent())
}
