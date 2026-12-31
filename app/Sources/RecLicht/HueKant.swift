import AppKit
import Kern

/// Wat het paneel over Philips Hue moet weten.
struct HueBeeld: Equatable {
    enum Fase { case los, zoekt, nietGevonden, knop, gekoppeld }
    enum Pech { case stil, sleutel, oud }
    var fase = Fase.los, pech: Pech?, magOpNetwerk = true, keuze = Keuze()
}

/// Philips Hue zonder Home Assistant: de bridge zoeken, koppelen met haar knop, en haar lampen rood zetten.
@MainActor final class HueKant {
    private(set) var beeld = HueBeeld() { didSet { if beeld != oldValue { anders() } } }
    var anders: @MainActor () -> Void = {}
    private(set) var ploeg: Lampenploeg<HueBridge>?
    private let bestand: URL, stand: URL, zoeker = HueZoeker()
    private var k: HueKoppeling?, lijn: HueTelefoon?, brug: HueBridge?
    private var kandidaten: [(adres: String, lijn: HueTelefoon)] = [], koppelt: Task<Void, Never>?
    private var rood = false, bezig = false, gesproken = -1000.0, zoektNa = -1000.0
    private var nu: Double { ProcessInfo.processInfo.systemUptime }

    init(map: URL) { bestand = map.appendingPathComponent("hue.json"); stand = map.appendingPathComponent("hue-stand.json") }

    func begin() { if let x = HueKoppeling.lees(bestand) { verbind(x) } else { koppel() } }
    func zet(_ r: Bool) { rood = r; ploeg?.zet(r) }
    func rust() { ploeg?.stop(2) }                 // de Mac gaat slapen
    func wakker() { if rood { ploeg?.zet(true) } }
    func stop() { ploeg?.stop() }                  // de app stopt

    // MARK: koppelen

    func koppel(_ adres: String? = nil) {
        stopKoppelen()
        beeld.fase = .zoekt; beeld.pech = nil
        if let adres { kandidaat(adres, "") }
        zoeker.begin { [weak self] v in self?.kandidaat(v.adres, v.model) }
        let begin = nu
        koppelt = Task { [weak self] in
            while !Task.isCancelled, let self, self.nu - begin < 300 {
                await self.vraagSleutel(begin)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            if !Task.isCancelled { self?.stopMetKoppelen() }
        }
    }
    func stopMetKoppelen() { stopKoppelen(); beeld.fase = k == nil ? .los : .gekoppeld }
    private func stopKoppelen() {
        koppelt?.cancel(); koppelt = nil
        zoeker.stop()
        kandidaten.forEach { $0.lijn.stop() }; kandidaten = []
    }
    private func kandidaat(_ adres: String, _ model: String) {
        if model == "BSB001" { beeld.pech = .oud } // de eerste, ronde bridge
        else if !kandidaten.contains(where: { $0.adres == adres }) { kandidaten.append((adres, HueTelefoon(adres))) }
    }
    /// Staan er meer bridges in huis, dan vragen we het aan allemaal: het is die waar je op de knop drukt.
    private func vraagSleutel(_ begin: Double) async {
        beeld.magOpNetwerk = zoeker.mag
        var hoort = false
        for (adres, l) in kandidaten {
            guard let (code, _) = try? await l.vraag("GET", "/clip/v2/resource/light", nil) else { continue }
            guard code == 403 || code == 401 else { if code == 404 { beeld.pech = .oud }; continue } // zonder sleutel moet ze weigeren. Kent ze dit niet, dan heeft ze een update nodig.
            guard let (_, d) = try? await l.vraag("POST", "/api", Data(#"{"devicetype":"rec_licht#mac"}"#.utf8)), !Task.isCancelled else { continue }
            hoort = true
            guard case let .sleutel(s) = HueAanmelding(d) else { continue }
            let id = (try? await l.vraag("GET", "/api/config", nil)).flatMap { hueNummer($0.1) } ?? ""
            var x = HueKoppeling(adres: adres, id: id, sleutel: s, vinger: l.vinger)
            if let oud = k, oud.id == x.id { x.lampen = oud.lampen; x.sterkte = oud.sterkte; x.klaar = oud.klaar } // opnieuw gekoppeld
            stopKoppelen()
            bewaar(x); verbind(x)
            return
        }
        guard !Task.isCancelled else { return }
        if hoort { beeld.fase = .knop; beeld.pech = nil } else if nu - begin > 8 { beeld.fase = .nietGevonden }
    }
    private func verbind(_ x: HueKoppeling) {
        ploeg?.stop(1); lijn?.stop()
        let l = HueTelefoon(x.adres, sleutel: x.sleutel, vinger: x.vinger), b = HueBridge(l)
        let begin = Keuze(alle: x.lampen, gekozen: Set(x.lampen.map(\.id)), sterkte: x.sterkte, klaar: x.klaar, open: !x.klaar)
        k = x; lijn = l; brug = b
        ploeg = Lampenploeg(b, begin, onthoud: stand, bewaar: { [weak self] q in self?.wijzig { $0.lampen = q.lampen; $0.sterkte = q.sterkte; $0.klaar = q.klaar } },
                            anders: { [weak self] q in self?.beeld.keuze = q }, hoe: { [weak self] _, f in self?.hoorde(f) })
        beeld = HueBeeld(fase: .gekoppeld, keuze: begin)
        if rood { ploeg?.zet(true) }
        kijk()
    }
    func vergeet() {
        stopKoppelen(); ploeg?.stop(2); lijn?.stop()
        k = nil; lijn = nil; brug = nil; ploeg = nil
        try? FileManager.default.removeItem(at: bestand)
        beeld = HueBeeld()
    }
    private func wijzig(_ doe: (inout HueKoppeling) -> Void) {
        guard var x = k else { return }
        doe(&x)
        if x != k { k = x; bewaar(x) }
    }
    private func bewaar(_ x: HueKoppeling) { do { try bewaarGeheim(x, bestand) } catch { NSLog("Rec-licht: %@", error.localizedDescription) } }

    // MARK: is de bridge er nog?

    /// Elke seconde. Staat het paneel open, dan kijken we snel opnieuw. Staat je muziekprogramma open, dan houden we de verbinding warm: zo gaat het rood meteen aan.
    func tik(paneel: Bool, muziek: Bool) {
        guard beeld.fase == .gekoppeld else { return }
        let stil = nu - gesproken
        if paneel, beeld.keuze.leeft != true, stil > 4 { kijk() } else if muziek, stil > 45 { kijk(alles: false) }
    }
    func kijk(alles: Bool = true) {
        guard let brug, !bezig else { return }
        bezig = true; gesproken = nu
        Task { [weak self] in
            var l: [Lamp]?, f: Error?
            do { if alles { l = try await brug.lampen() } else { try await brug.leeft() } } catch { f = error }
            guard let self else { return }
            self.bezig = false
            guard self.brug === brug else { return } // intussen opnieuw gekoppeld
            self.hoorde(f)
            if let l, !l.isEmpty { self.ploeg?.ververs(l) }
        }
    }
    private func hoorde(_ f: Error?) {
        gesproken = nu
        switch f as? HueFout {
        case nil, .geweigerd?: ploeg?.zie(true); beeld.pech = nil // ze antwoordt
        case .sleutel?: ploeg?.zie(false); beeld.pech = .sleutel
        case .stil?, .slot?: ploeg?.zie(false); beeld.pech = .stil; zoekHaar()
        }
    }
    /// De bridge antwoordt niet. Misschien gaf je router haar een ander adres: dan herkennen we haar aan haar nummer en haar vingerafdruk.
    private func zoekHaar() {
        guard koppelt == nil, let k, !k.id.isEmpty, nu - zoektNa > 60 else { return }
        zoektNa = nu
        zoeker.begin { [weak self] v in
            guard let self, self.koppelt == nil, v.id == self.k?.id, v.adres != self.k?.adres else { return }
            self.zoeker.stop()
            self.lijn?.adres = v.adres
            self.wijzig { $0.adres = v.adres }
            self.kijk()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in if let self, self.koppelt == nil { self.zoeker.stop() } }
    }

    /// Alleen voor de foto's en de proef: doet alsof.
    func toon(_ b: HueBeeld) {
        struct Niemand: HueLijn { func vraag(_ methode: String, _ pad: String, _ lijf: Data?) async throws -> (Int, Data) { throw HueFout.stil } }
        ploeg = b.fase == .gekoppeld ? Lampenploeg(HueBridge(Niemand()), b.keuze, onthoud: stand.appendingPathExtension("proef"), bewaar: { _ in }, anders: { [weak self] q in self?.beeld.keuze = q }, hoe: { _, _ in }) : nil
        beeld = b
    }
}
