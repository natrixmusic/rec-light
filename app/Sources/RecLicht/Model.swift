import AppKit
import Kern
import ServiceManagement
import SwiftUI

@MainActor final class Model: ObservableObject {
    static let een = Model()

    @Published private(set) var waar = Waar.niets
    @Published private(set) var live = false            // het script in Live leeft
    @Published private(set) var scriptOud = false
    @Published private(set) var scriptKlaar = false     // het script staat op zijn plaats
    @Published private(set) var scriptVers = false      // en het is de nieuwste versie
    @Published private(set) var liveStand = LiveStand.los
    @Published private(set) var plugins = 0
    @Published private(set) var thuis: Bool?            // nil = nog niet geprobeerd
    @Published private(set) var leert = false
    @Published private(set) var regel: MidiRegel? { didSet { bewaarRegel() } }
    @Published private(set) var midiKlaar = false
    @Published private(set) var inst = Instellingen()
    @Published private(set) var startMee = false
    @Published private(set) var netGekoppeld = false
    @Published private(set) var stap = Stap.klaar       // wat er de eerste keer nog moet gebeuren
    @Published private(set) var lampenOpen = false      // de pagina in Home Assistant is geopend
    @Published private(set) var heeftLive = true
    @Published private(set) var zonderLive = false      // werkt met een ander muziekprogramma
    @Published private(set) var vraagOpstarten = false
    @Published var melding: String?

    private var t = Toestand(), v = Verzender(), m = MidiOpname()
    private var lijn: Lijn?, midi: Midi?, klok: Timer?, poorten: [UInt16: Double] = [:]
    private var gelezen: Date?, liveSinds: Double?, gekeken = 0.0
    var paneelOpen = false
    private let bewaarplaats = UserDefaults.standard
    var instellingenBestand = Inrichten.instellingen
    private var nu: Double { ProcessInfo.processInfo.systemUptime }

    /// false = er draait al een Rec-licht
    func begin() -> Bool {
        lijn = Lijn(poort: Poort.app) { [weak self] d, p in self?.hoor(d, p) }
        guard lijn != nil else { return false }
        kijkInstellingen()
        if let d = bewaarplaats.data(forKey: "midi"), let r = try? JSONDecoder().decode(MidiRegel.self, from: d) { regel = r; m.regel = r }
        let mi = Midi { [weak self] b, eigen in self?.hoorMidi(b, eigen) }
        mi.begin(); mi.toestellen = regel != nil
        midi = mi; midiKlaar = mi.klaar
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier ?? ""
            if id.hasPrefix("com.ableton.live") { MainActor.assumeIsolated { self?.liveIsDicht() } }
        }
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
            if Inrichten.verouderd { koppel(); bewaarplaats.set(true, forKey: "ooitGekoppeld") } // RecLicht is dan al gekozen in Live
        }
        kijkScript(); tik(); kijkThuis()
        return true
    }

    func stop() {
        klok?.invalidate()
        let nog = t.script(nu)?.waar ?? .niets
        if waar != .niets, nog == .niets { // het rood kwam van ons: nog netjes uitzetten
            let s = DispatchSemaphore(value: 0), i = inst
            Task.detached { _ = await Thuis.meld(i, .niets); s.signal() }
            _ = s.wait(timeout: .now() + 1.5)
        }
        zeg(weg: true)
        midi?.stop()
    }

    private func hoor(_ d: Data, _ poort: UInt16) {
        guard let s = Seintje(d) else { return }
        t.hoor(s, nu: nu)
        if s.van == "plugin" { let nieuw = poorten[poort] == nil; poorten[poort] = nu; if nieuw { lijn?.stuur(seintje(), naar: poort) } }
        herteken()
    }
    private func hoorMidi(_ b: MidiBericht, _ eigen: Bool) {
        if leert { if let r = MidiRegel(leer: b) { leert = false; m.regel = r; m.zet(false); regel = r; melding = nl("Geleerd: ", en: "Learned: ") + r.tekst }; return }
        m.verwerk(b, eigenPoort: eigen)
        t.midi = m.aan
        herteken()
    }
    private func liveIsDicht() { m.zet(false); t.midi = false; herteken() } // een vergeten MIDI-stand mag niet rood blijven

    private func tik() {
        poorten = poorten.filter { nu - $0.value < Toestand.geduld }
        kijkInstellingen()
        herteken()
        kijkLive()
        kijkStap()
        if paneelOpen, thuis == false, nu - gekeken > 4 { kijkThuis() } // net toegelaten op het netwerk, of Home Assistant start nog op
        zeg()
    }
    private func kijkStap() {
        let d = bewaarplaats
        if thuis == true, !d.bool(forKey: "ooitThuis") { d.set(true, forKey: "ooitThuis") }
        let z = d.bool(forKey: "zonderLive")
        if zonderLive != z { zonderLive = z }
        let s = Stap(ooitThuis: d.bool(forKey: "ooitThuis"), lampen: d.bool(forKey: "lampen"), live: live || z || d.bool(forKey: "ooitGekoppeld"))
        if stap != s { stap = s }
        let v = s == .klaar && !startMee && d.object(forKey: "startMee") == nil && !Inrichten.nogNietGeinstalleerd
        if vraagOpstarten != v { vraagOpstarten = v }
    }
    private func kijkLive() {
        let open = NSWorkspace.shared.runningApplications.contains { ($0.bundleIdentifier ?? "").hasPrefix("com.ableton.live") }
        if !open { liveSinds = nil } else if liveSinds == nil { liveSinds = nu }
        if live, !bewaarplaats.bool(forKey: "ooitGekoppeld") { bewaarplaats.set(true, forKey: "ooitGekoppeld") }
        let s = LiveStand(leeft: live, ooit: bewaarplaats.bool(forKey: "ooitGekoppeld"), scriptKlaar: scriptKlaar, open: liveSinds.map { nu - $0 })
        if liveStand != s { liveStand = s }
    }
    /// De plugin kan het adres ook wijzigen, achter haar tandwieltje.
    private func kijkInstellingen() {
        let d = (try? FileManager.default.attributesOfItem(atPath: instellingenBestand.path))?[.modificationDate] as? Date
        guard d != gelezen else { return }
        gelezen = d
        let nieuw = Instellingen.lees(instellingenBestand), ander = nieuw.haak != inst.haak
        if nieuw != inst { inst = nieuw }
        if ander, klok != nil { thuis = nil; kijkThuis() }
    }
    private func herteken() {
        let n = nu, w = t.waar(n), s = t.script(n), p = t.plugins(n).count, was = waar
        if live != (s != nil) { live = s != nil; if live { netGekoppeld = false }; kijkLive() }
        let oud = s != nil && ouder(s!.versie, scriptVersie)
        if scriptOud != oud { scriptOud = oud }
        if plugins != p { plugins = p }
        if waar != w { waar = w }
        if was != w { zeg() }
        if v.nodig(w != .niets, nu: n) { stuur(w) }
    }
    private func seintje(weg: Bool = false) -> Data { Seintje.vanApp(waar, thuis: thuis ?? true, weg: weg, adres: inst.adres, antwoord: thuis) }
    private func zeg(weg: Bool = false) {
        let d = seintje(weg: weg)
        lijn?.stuur(d, naar: Poort.script)
        for p in poorten.keys { lijn?.stuur(d, naar: p) }
    }
    private func stuur(_ w: Waar) {
        let i = inst
        Task {
            let ok = await Thuis.meld(i, w)
            thuis = ok
            if !ok { v.mislukt(w != .niets, nu: nu) }
        }
    }

    // MARK: knoppen in het paneel

    func kijkThuis() {
        if Vensterproef.aan { return }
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
        heeftLive = Inrichten.heeftLive
    }
    func wissel() {
        if waar == .niets { t.hand = true } else { t.hand = false; t.midi = false; m.zet(false) }
        herteken()
    }
    func koppel() {
        do {
            let metLive = try Inrichten.zetKlaar()
            melding = nil; netGekoppeld = metLive
            bewaarplaats.set(!metLive, forKey: "zonderLive")
        } catch { melding = error.localizedDescription }
        kijkScript(); kijkStap()
    }
    func geenLive() { bewaarplaats.set(true, forKey: "zonderLive"); kijkStap() }
    func kiesLampen() { if let u = inst.blueprint { NSWorkspace.shared.open(u); lampenOpen = true } }
    func lampenKlaar() { bewaarplaats.set(true, forKey: "lampen"); lampenOpen = false; kijkStap() }
    func leer() { leert.toggle(); midi?.toestellen = leert || regel != nil }
    func vergeet() { regel = nil; m.regel = nil; m.zet(false); t.midi = false; midi?.toestellen = false; herteken() }
    func zetWissel(_ w: Bool) { regel?.wissel = w; m.regel = regel }
    private func bewaarRegel() { bewaarplaats.set(regel.flatMap { try? JSONEncoder().encode($0) }, forKey: "midi") }
    func zetAdres(_ s: String) {
        var i = inst
        guard i.zetAdres(s) else { melding = nl("Dat adres begrijp ik niet. Typ bijvoorbeeld 192.168.1.20.", en: "That is not an address I understand. Type something like 192.168.1.20."); return }
        melding = nil; inst = i; thuis = nil
        do { try i.bewaar(instellingenBestand) } catch { melding = nl("Bewaren lukte niet: ", en: "Could not save: ") + error.localizedDescription }
        kijkThuis()
    }
    func zetStartMee(_ aan: Bool, stil: Bool = false) {
        bewaarplaats.set(aan, forKey: "startMee")
        do { if aan { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { if !stil { melding = nl("Dat lukte niet: ", en: "That did not work: ") + error.localizedDescription } }
        startMee = SMAppService.mainApp.status == .enabled
        kijkStap()
        if aan, SMAppService.mainApp.status == .requiresApproval, !stil { SMAppService.openSystemSettingsLoginItems() }
    }

    /// Alleen voor de foto's en de proef.
    func toon(waar: Waar, live: Bool, oud: Bool = false, vers: Bool = false, stand: LiveStand? = nil, klaar: Bool, thuis: Bool?, plugins: Int = 0, regel: MidiRegel? = nil, netGekoppeld: Bool = false, stap: Stap = .klaar, lampenOpen: Bool = false, vraag: Bool = false, zonderLive: Bool = false, heeftLive: Bool = true, adres: String? = nil) {
        self.waar = waar; self.live = live; scriptOud = oud; scriptVers = vers; liveStand = stand ?? (live ? .gekoppeld : .los); scriptKlaar = klaar; self.thuis = thuis; self.plugins = plugins; self.regel = regel; midiKlaar = true; startMee = stap == .klaar && !vraag; self.netGekoppeld = netGekoppeld
        self.stap = stap; self.lampenOpen = lampenOpen; vraagOpstarten = vraag; self.zonderLive = zonderLive; self.heeftLive = heeftLive; if let adres { _ = inst.zetAdres(adres) }
    }
}
