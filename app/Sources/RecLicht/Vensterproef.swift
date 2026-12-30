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
    private static func vraag(_ s: String) async { print(s); _ = await Task.detached { readLine() }.value }
    private static func muis(_ x: CGFloat, _ y: CGFloat) async { await vraag("KLIK \(Int(x)) \(Int(NSScreen.screens[0].frame.maxY - y))") }

    private static func hoog(_ thuis: Bool = false) { m.toon([DawRij(daw: .live, stand: .los)], klaar: false, thuis: thuis) }
    private static func gekoppeld() { m.toon([DawRij(daw: .live, stand: .los)], netGekoppeld: true) }
    private static func kort(_ w: Waar = .niets) { m.toon(waar: w, [DawRij(daw: .live, stand: .gekoppeld)]) }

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
        func veld(_ v: NSView) -> NSTextField? { (v as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? v.subviews.lazy.compactMap(veld).first }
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
        t("Live zou nog altijd vooraan staan", !NSApp.isActive && NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
    }
}
