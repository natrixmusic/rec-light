import AppKit
import Kern
import SwiftUI

/// Opent het echte paneel uit de menubalk en meet in elke stand of het venster even hoog is als zijn inhoud.
/// Voor de proef op de bouwserver: Rec-licht --venster. Schermfoto's en echte muisklikken doet hulp/proef_venster.py.
@MainActor enum Vensterproef {
    static let aan = CommandLine.arguments.contains("--venster")
    private static let soort = ProcessInfo.processInfo.environment["REC_SOORT"] ?? "gewoon"
    private static var fouten = 0, boven: CGFloat?
    private static let m = Model.een

    private static var knop: NSStatusBarButton? {
        (NSApp.delegate as? Wacht)?.balk?.item.button
    }
    private static var paneel: NSWindow? { NSApp.windows.first { $0.isVisible && $0 is Venster } }
    private static func wacht(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    private static func r(_ f: NSRect) -> String { "\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))" }
    private static func t(_ n: String, _ ok: Bool, _ x: String = "") { print("\(ok ? "goed " : "FOUT ") \(n) \(ok ? "" : x)"); if !ok { fouten += 1 } }
    @discardableResult private static func vraag(_ s: String) async -> String { print(s); return await Task.detached { readLine() ?? "" }.value }
    private static func muis(_ x: CGFloat, _ y: CGFloat) async { await vraag("KLIK \(Int(x)) \(Int(NSScreen.screens[0].frame.maxY - y))") }

    private static func hoog(_ thuis: Bool = false) { m.toon([DawRij(daw: .live, stand: .los)], klaar: false, thuis: thuis) }
    private static func gekoppeld() { m.toon([DawRij(daw: .live, stand: .los)], netGekoppeld: true) }
    private static func kort(_ w: Waar = .niets) { m.toon(waar: w, [DawRij(daw: .live, stand: .gekoppeld)]) }

    private static func hue(_ n: Int, open: Bool) {
        let l = (0..<n).map { Lamp(id: "\($0)", naam: "Lamp \($0)", kamer: $0 % 2 == 0 ? "Studio" : "Gang", kleur: $0 != 1) }
        m.toon([DawRij(daw: .live, stand: .gekoppeld)], wegen: [.hue], hue: HueBeeld(fase: .gekoppeld, keuze: Keuze(alle: l, gekozen: ["0"], klaar: true, open: open, leeft: true)))
    }

    private static func meet(_ naam: String) async {
        guard let w = paneel else { t(naam, false, "geen paneel. Vensters: \(NSApp.windows.map { "\($0.className) \(r($0.frame)) \($0.isVisible)" })"); return }
        let h = NSHostingView(rootView: Paneel(model: m, losVanSchijf: false)).fittingSize.height, v = w.frame
        t("\(naam): venster \(r(v)), bovenkant \(Int(v.maxY)), inhoud \(Int(h)) hoog", abs(v.height - h) <= 1 && abs(v.maxY - (boven ?? v.maxY)) <= 1, "<<<")
        boven = boven ?? v.maxY
        let s = NSScreen.screens[0].frame, u = v.insetBy(dx: -30, dy: -40)
        await vraag("FOTO \(soort)-\(naam) \(Int(max(0, u.minX))) \(Int(max(0, s.maxY - u.maxY))) \(Int(u.width)) \(Int(u.height))")
    }

    static func loop() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        print("=== \(ProcessInfo.processInfo.operatingSystemVersionString), \(soort)")
        await wacht(1.5)
        guard let k = knop else { print("FOUT  geen knop in de menubalk: \(NSApp.windows.map(\.className))"); exit(2) }
        switch soort {
        case "gewoon": await gewoon(k)
        case "muis": await metMuis(k)
        case "matter", "matterweg", "mattertijd": await metMatter(k)
        default: await race(k, Double(soort) ?? -1)
        }
        print(fouten == 0 ? "ALLES GOED" : "\(fouten) FOUTEN")
        exit(fouten == 0 ? 0 : 1)
    }

    private static func gewoon(_ k: NSStatusBarButton) async {
        hoog(); await wacht(0.3); k.performClick(nil); await wacht(1.2); await meet("1-hoog")
        kort(); await wacht(1.0); await meet("2-kort-terwijl-open")
        hoog(); await wacht(1.0); await meet("3-weer-hoog")
        k.performClick(nil); await wacht(0.8); t("dicht", paneel == nil)
        kort(); await wacht(0.5); k.performClick(nil); await wacht(1.2); await meet("4-kort-na-heropenen")
        kort(.arrangement); await wacht(1.0); await meet("5-opname")
        kort(); await wacht(1.0); await meet("6-weer-klaar")
        hue(4, open: true); await wacht(1.0); await meet("7-hue-lampen")
        hue(24, open: true); await wacht(1.0); await meet("8-hue-veel-lampen")
        hue(4, open: false); await wacht(1.0); await meet("9-hue-dicht")
    }

    /// Zoals het echt gaat: bij het openen kijkt het paneel alles na, en even later antwoordt Home Assistant en wordt de inhoud korter.
    private static func race(_ k: NSStatusBarButton, _ ms: Double) async {
        var eerste = true
        let o = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated {
                guard eerste else { return }
                eerste = false
                if ms < 0 { hoog(true) } else { DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000) { MainActor.assumeIsolated { hoog(true) } } }
            }
        }
        hoog(); await wacht(0.3); k.performClick(nil); await wacht(1.3); await meet("1-korter-bij-openen")
        NotificationCenter.default.removeObserver(o)
        gekoppeld(); await wacht(0.9); await meet("2-gekoppeld")
        k.performClick(nil); await wacht(0.6); kort(); await wacht(0.3); k.performClick(nil); await wacht(1.0); await meet("3-heropend")
        hoog(); await wacht(0.8); k.performClick(nil)
        if ms > 0 { await wacht(ms / 1000) }
        kort(); await wacht(0.7); k.performClick(nil); await wacht(1.0); await meet("4-korter-bij-sluiten")
    }

    private static func metMuis(_ k: NSStatusBarButton) async {
        guard let w = k.window else { print("FOUT  geen venster rond de knop"); fouten += 1; return }
        let p = CGPoint(x: w.frame.midX, y: w.frame.midY)
        print("info  knop op \(r(w.frame)), scherm \(r(NSScreen.screens[0].frame))")
        await vraag("ANDER"); await wacht(1.5); t("een ander programma staat vooraan", !NSApp.isActive)
        hoog(); await wacht(0.3); await muis(p.x, p.y); await wacht(1.0)
        guard let v = paneel else { print("info  een echte klik opent niets op deze bouwserver"); fouten += 1; return }
        let voor = NSWorkspace.shared.frontmostApplication
        t("krijgt het toetsenbord, en \(voor?.localizedName ?? "?") blijft vooraan staan (actief: \(NSApp.isActive))", v.isKeyWindow && voor?.processIdentifier != ProcessInfo.processInfo.processIdentifier, "key \(v.isKeyWindow)")
        await meet("1-open-met-klik")
        kort(); await wacht(1.0); await meet("2-korter")
        await muis(v.frame.midX, v.frame.maxY - 60); await wacht(0.6); t("klik in het paneel laat het open", paneel != nil)
        await muis(120, 200); await wacht(0.8); t("klik ernaast sluit", paneel == nil)
        await muis(p.x, p.y); await wacht(1.0); t("klik opent weer", paneel != nil); await meet("3-heropend")
        await muis(p.x, p.y); await wacht(0.8); t("tweede klik sluit", paneel == nil)
        await muis(p.x, p.y); await wacht(0.8); t("en opent weer", paneel != nil)
        func keuze(_ v: NSView) -> NSSegmentedControl? { v as? NSSegmentedControl ?? v.subviews.lazy.compactMap(keuze).first }
        if let w = paneel, let f = w.contentView.flatMap(veld) {
            let q = w.convertToScreen(f.convert(f.bounds, to: nil))
            await muis(q.midX, q.midY); await wacht(0.5); await vraag("TYP 10.0.0.9 enter"); await wacht(0.8)
            t("adres typen en Enter bewaart", m.inst.adres == "10.0.0.9", m.inst.adres)
            await vraag("TYP 10.0.0.8"); await wacht(0.5); await muis(120, 200); await wacht(0.8)
            t("ernaast klikken bewaart het adres ook", paneel == nil && m.inst.adres == "10.0.0.8" && Instellingen.lees(m.instellingenBestand).adres == "10.0.0.8", m.inst.adres)
            await muis(p.x, p.y); await wacht(0.8)
        } else { t("adresveld gevonden", false) }
        t("na de installatie is alles Engels", m.inst.spreekt == .en && Taal.nu == .en)
        for taal in [Taal.nl, .en] {
            guard let w = paneel, let k = w.contentView.flatMap(keuze) else { t("taalkeuze gevonden", false); break }
            let q = w.convertToScreen(k.convert(k.bounds, to: nil))
            await muis(q.midX + (taal == .nl ? 1 : -1) * q.width / 4, q.midY); await wacht(0.8)
            t("\(taal.naam) kiezen met de muis", m.inst.spreekt == taal && Taal.nu == taal && Instellingen.lees(m.instellingenBestand).spreekt == taal && m.inst.adres == "10.0.0.8", m.inst.taal)
            await meet("taal-\(taal.rawValue)")
        }
        await vraag("ESC"); await wacht(0.6); t("Escape sluit", paneel == nil)
        if ProcessInfo.processInfo.environment["REC_HUE"] != nil { await metHue(p) }
        t("Live zou nog altijd vooraan staan", !NSApp.isActive && NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
    }

    // MARK: Philips Hue, met de muis en een nagebootste bridge

    /// De knoppen of de vinkjes van boven naar onder. SwiftUI zet er geen tekst bij, dus we tellen.
    private static func op(_ soort: String) -> [CGPoint] {
        guard let w = paneel, let v = w.contentView else { return [] }
        func zoek(_ v: NSView) -> [NSView] { v.isHidden ? [] : (v.className.contains(soort) && v is NSControl ? [v] : v.subviews.flatMap(zoek)) }
        return zoek(v).map { let r = w.convertToScreen($0.convert($0.bounds, to: nil)); return CGPoint(x: r.midX, y: r.midY) }.sorted { abs($0.y - $1.y) > 4 ? $0.y > $1.y : $0.x < $1.x }
    }
    private static func klik(_ n: Int, _ soort: String = "AppKitButton") async -> Bool {
        let k = op(soort)
        guard k.indices.contains(n) else { print("info  geen \(soort) \(n): \(k)"); return false }
        await muis(k[n].x, k[n].y); await wacht(0.6)
        return true
    }
    /// Vanaf macOS 26 tekent SwiftUI de knoppen zelf. Dan vinden we ze niet, en doen we wat de knop doet.
    private static let zonderKnoppen: Bool = { if #available(macOS 26, *) { return true } else { return false } }()
    private static func druk(_ n: Int, _ soort: String = "AppKitButton", _ doe: () -> Void) async -> Bool {
        guard zonderKnoppen else { return await klik(n, soort) }
        doe(); await wacht(0.6); return true
    }
    private static func veld(_ v: NSView) -> NSTextField? { (v as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? v.subviews.lazy.compactMap(veld).first }
    /// Klikt in het veld, typt en drukt op Enter. false = er staat geen veld
    private static func typ(_ t: String) async -> Bool {
        guard let w = paneel, let f = w.contentView.flatMap(veld) else { return false }
        let q = w.convertToScreen(f.convert(f.bounds, to: nil)); await muis(q.midX, q.midY); await wacht(0.5); await vraag("TYP \(t) enter"); await wacht(0.8)
        return true
    }
    private static func tot(_ s: Double, _ f: () -> Bool) async -> Bool { for _ in 0..<Int(s * 10) { if f() { return true }; await wacht(0.1) }; return f() }

    private static func metHue(_ p: CGPoint) async {
        m.toon([DawRij(daw: .live, stand: .gekoppeld)], stap: .weg, wegen: []); await wacht(0.3); await muis(p.x, p.y); await wacht(1.0); await meet("hue-1-langs-waar")
        if zonderKnoppen { print("info  op deze macOS klikken we niet op de knoppen") }
        let kant = m.hueKant, gekozen = await druk(1) { m.voegToe(.hue) }; t("Philips Hue kiezen met de muis", gekozen && m.wegen == [.hue], "\(m.wegen)")
        var gevonden = await tot(12) { m.hue.fase == .knop || m.hue.fase == .nietGevonden }
        print("info  vanzelf gevonden op het netwerk: \(m.hue.fase == .knop ? "ja" : "nee")")
        if m.hue.fase == .nietGevonden {
            await wacht(0.5); await meet("hue-2-niet-gevonden")
            let getypt = await typ(ProcessInfo.processInfo.environment["REC_HUE"]!); t("het adres van de bridge typen", getypt)
            gevonden = await tot(8) { m.hue.fase == .knop }
        }
        t("de bridge is gevonden", gevonden && m.hue.fase == .knop, "\(m.hue)"); await wacht(0.6); await meet("hue-3-knop")
        await vraag("KNOP"); let gekoppeld = await tot(8) { m.hue.fase == .gekoppeld && m.hue.keuze.alle.count == 5 }
        t("op de knop gedrukt: gekoppeld, met vijf lampen", gekoppeld && m.hue.keuze.open && !m.hue.keuze.klaar, "\(m.hue)"); await wacht(0.8); await meet("hue-4-lampen")
        let lampen = perKamer(m.hue.keuze.alle).flatMap(\.lampen), vink = "FocusRingNSButton"; var links = false, rec = false
        if let l = lampen.firstIndex(where: { $0.naam == "Links" }), let r = lampen.firstIndex(where: { $0.naam == "REC-bord" }) { links = await druk(l, vink) { kant.ploeg?.kies(lampen[l], true) }; rec = await druk(r, vink) { kant.ploeg?.kies(lampen[r], true) } }
        let bewaard = HueKoppeling.lees(Inrichten.instellingen.deletingLastPathComponent().appending(path: "hue.json"))?.lampen.map(\.naam).sorted() ?? []
        t("lampen aanvinken met de muis, en ze zijn bewaard", links && rec && bewaard == ["Links", "REC-bord"], "\(m.hue.keuze.gekozen) \(bewaard)")
        let test = await druk(2) { kant.ploeg?.probeer() }; await wacht(0.8); let rood = await vraag("ROOD"); await wacht(3.2); let daarna = await vraag("ROOD")
        t("Test: drie seconden rood, en dan terug", test && rood == "Links REC-bord" && daarna.isEmpty, "\(rood) | \(daarna)")
        let klaar = await druk(1) { kant.ploeg?.open(false) }; await wacht(0.8); t("Klaar: de lijst gaat dicht", klaar && m.hue.keuze.klaar && !m.hue.keuze.open, "\(m.hue)"); await meet("hue-5-klaar")
        let weer = await druk(1) { kant.ploeg?.open(true) }; await wacht(0.8); t("en weer open", weer && m.hue.keuze.open); await meet("hue-6-weer-open")
        let los = await druk(3) { m.verwijder(.hue) }; await wacht(0.8); t("Ontkoppelen: terug naar de keuze", los && m.wegen.isEmpty && m.stap == .weg && HueKoppeling.lees(Inrichten.instellingen.deletingLastPathComponent().appending(path: "hue.json")) == nil, "\(m.wegen)"); await meet("hue-7-ontkoppeld")
        await vraag("ESC")
    }

    // MARK: Matter, met de muis en nagebootste toestellen

    private static func matterMap(_ f: String) -> URL { Inrichten.instellingen.deletingLastPathComponent().appending(path: f) }

    private static func metMatter(_ k: NSStatusBarButton) async {
        guard let f = k.window?.frame else { t("knop in de menubalk", false); return }
        let kant = m.matterKant, code = ProcessInfo.processInfo.environment, vink = "FocusRingNSButton"
        m.toon([DawRij(daw: .live, stand: .gekoppeld)], stap: soort == "matterweg" ? .klaar : .weg, wegen: soort == "matterweg" ? [.matter] : [])
        if soort == "matterweg" { kant.begin() }
        await wacht(0.3); await muis(f.midX, f.midY); await wacht(1.0)
        if zonderKnoppen { print("info  op deze macOS klikken we niet op de knoppen") }
        func geef(_ c: String) async { if await !typ(c) { t("er staat een veld om de code in te typen", false) } }
        if soort == "matterweg" {
            let er = await tot(25) { m.matter.keuze.leeft == true && !m.matter.keuze.stil.isEmpty }
            t("na een herstart kent hij alles nog, en hij zegt welke lamp niet antwoordt", er && m.matter.toestellen.map(\.naam) == ["Proefbridge", "Proeflamp"] && m.matter.keuze.gekozen.count == 4 && m.matter.keuze.alle.filter { m.matter.keuze.stil.contains($0.id) }.map(\.naam) == ["Proeflamp"], "\(m.matter)")
            await wacht(0.5); await meet("matter-7-herstart")
            let open = await druk(1) { kant.ploeg?.open(true) }; await wacht(1.0); await meet("matter-8-open")
            let weg = await druk(1) { kant.verwijder(m.matter.keuze.alle.first { $0.naam == "Proeflamp" }!) }; await wacht(0.6)
            t("die ene lamp verwijderen, de rest blijft", open && weg && m.matter.toestellen.map(\.naam) == ["Proefbridge"] && m.matter.keuze.alle.count == 4 && m.matter.keuze.gekozen.count == 3, "\(m.matter)"); await meet("matter-9-verwijderd")
            let los = await druk(3) { m.verwijder(.matter) }; await wacht(1.0)
            t("ontkoppelen: terug naar de keuze, en er blijft geen sleutel achter", los && m.wegen.isEmpty && m.stap == .weg && !FileManager.default.fileExists(atPath: matterMap("matter.json").path) && !FileManager.default.fileExists(atPath: matterMap("matter-net.json").path), "\(m.wegen)")
            // meteen opnieuw: de vorige bediener moet eerst netjes stoppen
            let weer = await druk(2) { m.voegToe(.matter) }; await wacht(0.5); await meet("matter-10-opnieuw"); await geef(code["REC_CODE_WEG"] ?? ""); let begon = await tot(5) { m.matter.koppelt }; await meet("matter-11-zoekt"); await wacht(6)
            t("meteen daarna opnieuw beginnen mag", weer && begon && m.matter.pech != .start, "\(m.matter), in het veld: \(paneel?.contentView.flatMap(veld)?.stringValue ?? "geen veld"), toetsenbord: \(paneel?.isKeyWindow == true) \(paneel?.firstResponder.map { $0.className } ?? "niets")")
            kant.stopMetKoppelen(); await wacht(1); await vraag("ESC"); return
        }
        let gekozen = await druk(2) { m.voegToe(.matter) }; t("Matter kiezen met de muis", gekozen && m.wegen == [.matter] && m.matter.nieuw, "\(m.wegen)"); await wacht(0.5); await meet("matter-1-code")
        if soort == "mattertijd" {
            let b = Date(); await geef(code["REC_CODE_WEG"] ?? ""); let op = await tot(170) { m.matter.pech != nil }
            t("een code die nergens bij hoort: hij zegt dat het niet lukte", op && m.matter.pech == .mislukt && !m.matter.koppelt, "\(m.matter)"); print("info  dat duurde \(Int(Date().timeIntervalSince(b))) seconden"); await meet("matter-fout"); await vraag("ESC"); return
        }
        await geef("1234-567"); t("een halve code: hij zegt wat er scheelt", m.matter.pech == .code && !m.matter.koppelt, "\(m.matter)"); await meet("matter-2-halve-code")
        await geef(code["REC_CODE_WEG"] ?? ""); let zoekt = await tot(5) { m.matter.koppelt }; await wacht(3); await meet("matter-3-koppelt")
        let stopte = await druk(1) { kant.stopMetKoppelen() }; let gestopt = await tot(3) { !m.matter.koppelt }; t("een code die nergens bij hoort: je kan stoppen met zoeken", zoekt && stopte && gestopt && m.matter.pech == nil, "\(m.matter)")
        await geef(code["REC_CODE"] ?? ""); let gekoppeld = await tot(90) { m.matter.toestellen.count == 1 && m.matter.keuze.alle.count == 4 }
        t("de echte code: gekoppeld, met vier lampen", gekoppeld && m.matter.keuze.open && m.matter.toestellen[0].naam == "Proefbridge", "\(m.matter)"); await wacht(0.8); await meet("matter-4-lampen")
        let namen = perKamer(m.matter.keuze.alle).flatMap(\.lampen); var klikte = true
        for n in ["Links", "Rechts", "REC-bord"] { let i = namen.firstIndex { $0.naam == n } ?? 99, ok = await druk(i, vink) { kant.ploeg?.kies(namen[i], true) }; klikte = klikte && ok }
        let q: MatterKoppeling? = leesGeheim(matterMap("matter.json"))
        t("lampen aanvinken met de muis, en ze zijn bewaard", klikte && q?.lampen.map(\.naam).sorted() == ["Links", "REC-bord", "Rechts"], "\(namen.map(\.naam)) \(m.matter.keuze.gekozen)")
        let test = await druk(2) { kant.ploeg?.probeer() }; await wacht(1.2); let rood = await vraag("ROOD"); await wacht(3.5); let daarna = await vraag("ROOD")
        t("Test: drie seconden rood, en dan terug", test && rood == "Links REC-bord Rechts" && daarna.isEmpty, "\(rood) | \(daarna)")
        let nog = await druk(3) { kant.vraagCode(true) }; await geef(code["REC_CODE2"] ?? ""); let twee = await tot(90) { m.matter.toestellen.count == 2 }
        t("nog een losse lamp erbij: die is meteen gekozen", nog && twee && m.matter.toestellen.last?.naam == "Proeflamp" && m.matter.keuze.alle.count == 5 && m.matter.keuze.lampen.contains { $0.naam == "Proeflamp" && $0.kleur }, "\(m.matter)"); await wacht(0.8); await meet("matter-5-twee-toestellen")
        let klaar = await druk(1) { kant.ploeg?.open(false) }; await wacht(0.8); t("Klaar: de lijst gaat dicht", klaar && m.matter.keuze.klaar && !m.matter.keuze.open, "\(m.matter)"); await meet("matter-6-klaar")
        await vraag("ESC"); kant.stop()
    }
}
