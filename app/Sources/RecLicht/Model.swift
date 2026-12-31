import AppKit
import Kern
import ServiceManagement
import SwiftUI

/// Een muziekprogramma in het paneel.
struct DawRij: Identifiable, Equatable {
    let daw: Daw, stand: DawStand
    var ooit = false // was al eens gekoppeld
    var id: String { daw.naam }
}

@MainActor final class Model: ObservableObject {
    static let een = Model()

    @Published private(set) var waar = Waar.niets
    @Published private(set) var wie: String?            // welk programma neemt er op?
    @Published private(set) var rijen: [DawRij] = []
    @Published private(set) var scriptOud = false       // Live draait nog een oude versie van het script
    @Published private(set) var scriptKlaar = false     // het script staat op zijn plaats
    @Published private(set) var scriptVers = false      // en het is de nieuwste versie
    @Published private(set) var pluginKlaar = false     // de plugin staat op haar plaats
    @Published private(set) var thuis: Bool?            // nil = nog niet geprobeerd
    @Published private(set) var leert = false
    @Published private(set) var regel: MidiRegel? { didSet { bewaarRegel() } }
    @Published private(set) var midiKlaar = false
    @Published private(set) var inst = Instellingen() { didSet { Taal.nu = inst.spreekt } }
    @Published private(set) var startMee = false
    @Published private(set) var netGekoppeld = false
    @Published private(set) var stap = Stap.klaar       // wat er de eerste keer nog moet gebeuren
    @Published private(set) var lampenOpen = false      // de pagina in Home Assistant is geopend
    @Published private(set) var heeftLive = true
    @Published private(set) var vraagOpstarten = false
    @Published private(set) var hue = HueBeeld()
    @Published private(set) var matter = MatterBeeld()
    @Published private(set) var haStap = Stap.adres     // hoe ver staat Home Assistant?
    @Published var melding: String?

    private var t = Toestand(), v = Verzender(), m = MidiOpname(), hui = Hui()
    private var lijn: Lijn?, midi: Midi?, klok: Timer?, poorten: [UInt16: Double] = [:]
    private var gelezen: Date?, gekeken = 0.0, live = false
    private var open: [Daw] = [], sinds: [String: Double] = [:], gehoord: [String: Double] = [:], gegroet: Set<String> = [], dawsGekeken = 0.0
    private var paneelVan: Daw? // het programma dat het opnamelampje op ons bedieningspaneel aanzette
    var paneelOpen = false
    private let bewaarplaats = UserDefaults.standard
    private var ooit: Set<String> = [] { didSet { if ooit != oldValue { bewaarplaats.set(ooit.sorted(), forKey: "gekoppeld") } } }
    var instellingenBestand = Inrichten.instellingen
    let hueKant = HueKant(map: Inrichten.instellingen.deletingLastPathComponent()), matterKant = MatterKant(map: Inrichten.instellingen.deletingLastPathComponent())
    var wegen: [Weg] { inst.wegen ?? [] } // langs waar gaan de lampen rood?
    private var nu: Double { ProcessInfo.processInfo.systemUptime }

    private init() {
        hueKant.anders = { [weak self] in if let self { self.hue = self.hueKant.beeld; self.kijkStap() } }
        matterKant.anders = { [weak self] in if let self { self.matter = self.matterKant.beeld; self.kijkStap() } }
    }

    /// false = er draait al een Rec-licht
    func begin() -> Bool {
        lijn = Lijn(poort: Poort.app) { [weak self] d, p in self?.hoor(d, p) }
        guard lijn != nil else { return false }
        kijkInstellingen()
        ooit = Set(bewaarplaats.stringArray(forKey: "gekoppeld") ?? [])
        if bewaarplaats.bool(forKey: "ooitGekoppeld") { ooit.insert(Daw.live.naam) } // zo heette het tot en met versie 1.2
        if let d = bewaarplaats.data(forKey: "midi"), let r = try? JSONDecoder().decode(MidiRegel.self, from: d) { regel = r; m.regel = r }
        let mi = Midi { [weak self] b, van in self?.hoorMidi(b, van) }
        mi.begin(); mi.toestellen = regel != nil
        midi = mi; midiKlaar = mi.klaar
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.kijkDaws() } }
        c.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let d = Daw.herken(id: a?.bundleIdentifier, naam: a?.localizedName)
            MainActor.assumeIsolated { if let d { self?.isDicht(d) } }
        }
        c.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.hueKant.rust(); self?.matterKant.rust() } }
        c.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.hueKant.wakker(); self?.matterKant.wakker() } }
        let k = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tik() } }
        k.tolerance = 0.15
        RunLoop.main.add(k, forMode: .common)
        klok = k
        startMee = SMAppService.mainApp.status == .enabled
        if !Inrichten.nogNietGeinstalleerd {
            let d = bewaarplaats, vorige = d.string(forKey: "versie") ?? (d.bool(forKey: "eersteKeer") ? "1.0.0" : nil)
            if let vorige, ouder(vorige, "1.2.0") { // wie al een oudere versie had, koos zijn lampen al en startte vanzelf mee op
                for s in ["lampen", "startMee"] where d.object(forKey: s) == nil { d.set(true, forKey: s) }
            }
            if !startMee, SMAppService.mainApp.status != .requiresApproval, bewaarplaats.bool(forKey: "startMee") { zetStartMee(true, stil: true) } // na een update kan macOS het vergeten zijn
            if Inrichten.verouderd {
                if Inrichten.scriptStaat != nil { ooit.insert(Daw.live.naam) } // RecLicht is dan al gekozen in Live
                koppel()
            }
        }
        if inst.wegen == nil, bewaarplaats.bool(forKey: "ooitThuis") || bewaarplaats.bool(forKey: "lampen") || inst.home_assistant != Instellingen().home_assistant { zetWegen([.ha]) } // tot en met versie 1.3 was er enkel Home Assistant
        if wegen.contains(.hue) { hueKant.begin() }
        if wegen.contains(.matter) { matterKant.begin() }
        kijkScript(); tik(); kijkThuis()
        return true
    }

    func stop() {
        klok?.invalidate()
        let nog = t.script(nu)?.waar ?? .niets, s = DispatchSemaphore(value: 0), i = inst
        let thuisUit = waar != .niets && nog == .niets && wegen.contains(.ha) // het rood kwam van ons: nog netjes uitzetten
        if thuisUit { Task.detached { _ = await Thuis.meld(i, .niets); s.signal() } }
        hueKant.stop(); matterKant.stop() // die lampen kan enkel de app zelf bedienen
        if thuisUit { _ = s.wait(timeout: .now() + 1.5) }
        zeg(weg: true)
        midi?.stop()
    }

    private func hoor(_ d: Data, _ poort: UInt16) {
        guard let s = Seintje(d) else { return }
        t.hoor(s, nu: nu)
        if s.van == "plugin" { let nieuw = poorten[poort] == nil; poorten[poort] = nu; if nieuw { lijn?.stuur(seintje(), naar: poort); kijkDaws() } }
        herteken()
    }

    // MARK: MIDI

    private func hoorMidi(_ b: MidiBericht, _ van: Midi.Van) {
        switch van {
        case .hui:
            if let a = hui.verwerk(b, nu: nu) { midi?.stuur(a, van); hoorDaw(.hui) } // enkel de ping bewijst dat het programma er is
            if hui.wacht(nu) { DispatchQueue.main.asyncAfter(deadline: .now() + Hui.vast + 0.02) { [weak self] in self?.kijkPaneel() } } // knippert het, of brandt het?
        case .mackie:
            hoorDaw(.mackie)
            m.verwerk(b, eigenPoort: true)
        case .toestel:
            if leert { if let r = MidiRegel(leer: b) { leert = false; m.regel = r; m.zet(false); regel = r; melding = nl("Geleerd: ", en: "Learned: ") + r.tekst }; return }
            m.verwerk(b, eigenPoort: false)
        }
        kijkPaneel()
    }
    private func kijkPaneel() {
        let aan = m.aan || hui.opname(nu)
        guard aan != t.midi else { return }
        paneelVan = !aan ? nil : m.paneel ? afzender(.mackie) : m.aan ? nil : afzender(.hui)
        t.midi = aan
        herteken()
    }
    private func hoorDaw(_ via: Daw.Via) {
        if afzender(via) == nil, nu - dawsGekeken > 0.5 { kijkDaws() } // net opgestart
        guard let d = afzender(via) else { return }
        let nieuw = gehoord[d.naam] == nil
        gehoord[d.naam] = nu
        if nieuw { kijkDaws() }
    }
    /// Welk programma stuurt er naar ons paneel? MIDI vertelt dat niet. Staat er maar een open, dan is het dat. Anders wat vooraan staat, of wat het laatst opende.
    private func afzender(_ via: Daw.Via) -> Daw? {
        let k = open.filter { $0.via == via }
        if k.count > 1, let a = NSWorkspace.shared.frontmostApplication, let d = Daw.herken(id: a.bundleIdentifier, naam: a.localizedName), k.contains(d) { return d }
        return k.max { sinds[$0.naam] ?? 0 < sinds[$1.naam] ?? 0 }
    }
    private func isDicht(_ d: Daw) {
        if paneelVan == d || (paneelVan == nil && !open.contains { $0 != d }) { m.zet(false); hui.leeg(); kijkPaneel() } // een vergeten lampje mag niet rood blijven
        kijkDaws()
    }

    // MARK: welke programma's staan er open?

    private func kijkDaws() {
        let n = nu
        dawsGekeken = n
        let vensters = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let draait = vensters.compactMap { Daw.herken(id: $0.bundleIdentifier, naam: $0.localizedName) }
        let gasten = draait.filter { $0.via == .mackie || $0.via == .plugin } // programma's die onze plugin kunnen openen
        let plug = t.plugins(n).compactMap { p in Daw.herken(id: nil, naam: p.bron) ?? (gasten.count == 1 ? gasten[0] : nil) }
        var lijst: [Daw] = live ? [.live] : []
        for d in plug + draait where !lijst.contains(d) { lijst.append(d) }
        open = lijst
        sinds = Dictionary(uniqueKeysWithValues: lijst.map { ($0.naam, sinds[$0.naam] ?? n) })
        gehoord = gehoord.filter { sinds[$0.key] != nil }
        gegroet.formIntersection(sinds.keys)
        func leeft(_ d: Daw) -> Bool {
            switch d.via {
            case .script: return live
            case .hui: return gehoord[d.naam].map { n - $0 < 5 } ?? false
            case .mackie: return gehoord[d.naam] != nil || plug.contains(d)
            case .plugin: return plug.contains(d)
            }
        }
        let levend = lijst.filter(leeft)
        ooit.formUnion(levend.map(\.naam))
        for d in lijst where d.via == .mackie && !levend.contains(d) && n - sinds[d.naam]! > 20 && gegroet.insert(d.naam).inserted { midi?.stuur(Mackie.hallo, .mackie) } // stond het programma al open voor ons? Dan melden we ons nog eens
        let bekend = Daw.alle.filter { ooit.contains($0.naam) }
        let tonen = !lijst.isEmpty ? lijst : !bekend.isEmpty ? bekend : heeftLive ? [.live] : []
        let r = tonen.map { d -> DawRij in
            let o = ooit.contains(d.naam)
            return DawRij(daw: d, stand: DawStand(leeft: levend.contains(d), ooit: o, klaar: d.via != .script || scriptKlaar, open: sinds[d.naam].map { n - $0 }), ooit: o)
        }
        if rijen != r { rijen = r }
    }

    // MARK: elke seconde

    private func tik() {
        poorten = poorten.filter { nu - $0.value < Toestand.geduld }
        kijkInstellingen()
        herteken()
        kijkDaws()
        kijkStap()
        if paneelOpen, thuis == false, nu - gekeken > 4 { kijkThuis() } // net toegelaten op het netwerk, of Home Assistant start nog op
        let muziek = rijen.contains { $0.stand == .gekoppeld }
        hueKant.tik(paneel: paneelOpen, muziek: muziek); matterKant.tik(paneel: paneelOpen, muziek: muziek)
        zeg()
    }
    private func kijkStap() {
        let d = bewaarplaats
        if thuis == true, !d.bool(forKey: "ooitThuis") { d.set(true, forKey: "ooitThuis") }
        let ha = Stap(gevonden: d.bool(forKey: "ooitThuis"), lampen: d.bool(forKey: "lampen"))
        if haStap != ha { haStap = ha }
        let s = Stap(wegen.map { w in
            switch w {
            case .ha: ha
            case .hue: Stap(gevonden: hue.fase == .gekoppeld || hue.keuze.klaar, lampen: hue.keuze.klaar)
            case .matter: Stap(gevonden: !matter.toestellen.isEmpty, lampen: matter.keuze.klaar)
            }
        }, daw: !ooit.isEmpty || d.bool(forKey: "zonderLive"))
        if stap != s { stap = s }
        let v = s == .klaar && !startMee && d.object(forKey: "startMee") == nil && !Inrichten.nogNietGeinstalleerd
        if vraagOpstarten != v { vraagOpstarten = v }
    }
    /// De plugin kan het adres en de taal ook wijzigen, achter haar tandwieltje.
    private func kijkInstellingen() {
        let d = (try? FileManager.default.attributesOfItem(atPath: instellingenBestand.path))?[.modificationDate] as? Date
        guard d != gelezen else { return }
        gelezen = d
        var nieuw = Instellingen.lees(instellingenBestand)
        if nieuw.wegen == nil { nieuw.wegen = inst.wegen }
        let ander = nieuw.haak != inst.haak
        if nieuw != inst { if nieuw.taal != inst.taal { melding = nil }; inst = nieuw }
        if ander, klok != nil { thuis = nil; kijkThuis() }
    }
    private func herteken() {
        let n = nu, w = t.waar(n), s = t.script(n), was = waar
        if live != (s != nil) { live = s != nil; if live { netGekoppeld = false }; kijkDaws() }
        let oud = s != nil && ouder(s!.versie, scriptVersie)
        if scriptOud != oud { scriptOud = oud }
        let naam = w == .midi ? paneelVan?.naam : w == .daw ? t.plugins(n).first { $0.waar == .daw }.flatMap { Daw.herken(id: nil, naam: $0.bron)?.naam } : nil
        if wie != naam { wie = naam }
        if waar != w { waar = w; hueKant.zet(w != .niets); matterKant.zet(w != .niets) }
        if was != w { zeg() }
        if v.nodig(w != .niets, nu: n) { stuur(w) }
    }
    /// Ben je net lampen aan het koppelen of aan het kiezen?
    var kiest: Bool { hue.keuze.open || matter.keuze.open || matter.nieuw || [.zoekt, .knop, .nietGevonden].contains(hue.fase) }
    /// De weg naar de lampen die niet antwoordt.
    var stil: Weg? { wegen.first { $0 == .hue ? hue.keuze.leeft == false : $0 == .matter ? matter.keuze.leeft == false : thuis == false } }
    private func seintje(weg: Bool = false) -> Data { Seintje.vanApp(waar, thuis: !wegen.contains(.ha) || thuis != false, stil: stil?.toestel, weg: weg, adres: inst.adres, antwoord: thuis) }
    private func zeg(weg: Bool = false) {
        let d = seintje(weg: weg)
        lijn?.stuur(d, naar: Poort.script)
        for p in poorten.keys { lijn?.stuur(d, naar: p) }
    }
    private func stuur(_ w: Waar) {
        guard wegen.contains(.ha) else { return }
        let i = inst
        Task {
            let ok = await Thuis.meld(i, w)
            thuis = ok
            if !ok { v.mislukt(w != .niets, nu: nu) }
        }
    }

    // MARK: knoppen in het paneel

    func kijkLampen() { if !Vensterproef.aan { kijkThuis(); hueKant.kijk(); matterKant.kijk() } } // telkens je het paneel opent
    func kijkThuis() {
        if Vensterproef.aan || !wegen.contains(.ha) { return }
        let i = inst
        gekeken = nu
        Task {
            let ok = await Thuis.leeft(i)
            guard i.haak == inst.haak else { return } // intussen gewijzigd
            thuis = ok
            kijkStap()
            zeg()
            guard ok, !i.isNummer, let ip = await Thuis.nummer(i.home_assistant), inst.onthoud(ip: ip, van: i.home_assistant) else { return }
            try? inst.bewaar(instellingenBestand)
        }
    }
    func kijkScript() {
        if Vensterproef.aan { return }
        let v = Inrichten.scriptStaat
        scriptKlaar = v != nil
        scriptVers = v.map { !ouder($0, scriptVersie) } ?? false
        pluginKlaar = Inrichten.pluginStaat
        heeftLive = Inrichten.heeftLive
    }
    func wissel() {
        if waar == .niets { t.hand = true } else { t.hand = false; t.midi = false; m.zet(false); hui.leeg() }
        herteken()
    }
    func koppel() {
        do { netGekoppeld = try Inrichten.zetKlaar(); melding = nil } catch { melding = error.localizedDescription }
        kijkScript()
        if klok != nil { kijkDaws(); kijkStap() }
    }
    func zonderDaw() { bewaarplaats.set(true, forKey: "zonderLive"); kijkStap() } // zo heette het in versie 1.2
    func vergeet(_ d: Daw) { ooit.remove(d.naam); kijkDaws() }
    func voegToe(_ w: Weg) {
        if !wegen.contains(w) { zetWegen(wegen + [w]) }
        switch w { case .hue: hueKant.koppel(); case .matter: matterKant.vraagCode(true); case .ha: kijkThuis() }
        kijkStap()
    }
    func verwijder(_ w: Weg) {
        switch w { case .hue: hueKant.vergeet(); case .matter: matterKant.vergeet(); case .ha: if waar != .niets { stuur(.niets) } }
        zetWegen(wegen.filter { $0 != w })
        if w == .ha { thuis = nil; lampenOpen = false }
        kijkStap()
    }
    private func zetWegen(_ w: [Weg]) {
        var i = inst
        i.wegen = w
        bewaar(i)
    }
    func kiesLampen() { if let u = inst.blueprint { NSWorkspace.shared.open(u); lampenOpen = true } }
    func lampenKlaar() { bewaarplaats.set(true, forKey: "lampen"); lampenOpen = false; kijkStap() }
    func leer() { leert.toggle(); midi?.toestellen = leert || regel != nil }
    func vergeetMidi() { regel = nil; m.regel = nil; m.zet(false); midi?.toestellen = false; kijkPaneel() }
    func zetWissel(_ w: Bool) { regel?.wissel = w; m.regel = regel }
    private func bewaarRegel() { bewaarplaats.set(regel.flatMap { try? JSONEncoder().encode($0) }, forKey: "midi") }
    func zetAdres(_ s: String) {
        var i = inst
        guard i.zetAdres(s) else { melding = nl("Dat adres begrijp ik niet. Typ bijvoorbeeld 192.168.1.20.", en: "That is not an address I understand. Type something like 192.168.1.20."); return }
        thuis = nil
        bewaar(i)
        kijkThuis()
    }
    func zetTaal(_ t: Taal) {
        var i = inst
        i.taal = t.rawValue
        bewaar(i)
    }
    private func bewaar(_ i: Instellingen) {
        inst = i; melding = nil
        do { try i.bewaar(instellingenBestand) } catch { melding = nl("Bewaren lukte niet: ", en: "Could not save: ") + error.localizedDescription }
    }
    func zetStartMee(_ aan: Bool, stil: Bool = false) {
        bewaarplaats.set(aan, forKey: "startMee")
        do { if aan { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { if !stil { melding = nl("Dat lukte niet: ", en: "That did not work: ") + error.localizedDescription } }
        startMee = SMAppService.mainApp.status == .enabled
        kijkStap()
        if aan, SMAppService.mainApp.status == .requiresApproval, !stil { SMAppService.openSystemSettingsLoginItems() }
    }

    /// Alleen voor de foto's en de proef.
    func toon(waar: Waar = .niets, wie: String? = nil, _ rijen: [DawRij] = [], klaar: Bool = true, plugin: Bool = true, oud: Bool = false, vers: Bool = false, thuis: Bool? = true, regel: MidiRegel? = nil, netGekoppeld: Bool = false, stap: Stap = .klaar, lampenOpen: Bool = false, vraag: Bool = false, wegen: [Weg] = [.ha], hue: HueBeeld = HueBeeld(), matter: MatterBeeld = MatterBeeld(), heeftLive: Bool = true, adres: String? = nil, taal: Taal = Taal.nu) {
        hueKant.toon(hue); matterKant.toon(matter); self.hue = hue; self.matter = matter
        self.waar = waar; self.wie = wie; self.rijen = rijen; scriptKlaar = klaar; pluginKlaar = plugin; scriptOud = oud; scriptVers = vers; self.thuis = thuis; self.regel = regel; midiKlaar = true
        startMee = stap == .klaar && !vraag; self.netGekoppeld = netGekoppeld; self.stap = stap; self.lampenOpen = lampenOpen; vraagOpstarten = vraag; self.heeftLive = heeftLive
        haStap = stap == .adres || stap == .lampen ? stap : .klaar
        var i = inst; i.wegen = wegen; i.taal = taal.rawValue; if let adres { _ = i.zetAdres(adres) }; inst = i
    }
}
