import AppKit
import Kern
import SwiftUI

/// Tekent het paneel in elke stand naar een bestand, in beide talen: om het na te kijken zonder scherm, en voor de handleiding.
@MainActor enum Foto {
    /// Doet alsof het scherm dubbel zo scherp is, dan is de foto dat ook.
    private final class Scherp: NSWindow { override var backingScaleFactor: CGFloat { 2 } }

    static func maak(in map: String, enkel: [String] = []) { // enkel: alleen de foto's waar een van deze stukjes in voorkomt
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let u = URL(filePath: map)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        let m = Model.een, ip = "192.168.1.20"
        func rij(_ naam: String, _ s: DawStand, ooit: Bool = false) -> DawRij { DawRij(daw: Daw.alle.first { $0.naam == naam }!, stand: s, ooit: ooit) }
        let live = [rij("Ableton Live", .gekoppeld)], los = [rij("Ableton Live", .los)]
        func lamp(_ n: String, _ k: String, _ kleur: Bool = true) -> Lamp { Lamp(id: k + n, naam: n, kamer: k, kleur: kleur) }
        let studio = nl("Studio", en: "Studio"), thuis = [lamp("Play links", studio), lamp("Play rechts", studio), lamp("Plafond", studio), lamp("REC-bord", studio, false), lamp("Lamp bij de deur", "Gang"), lamp("Spots", "Gang", false)]
        let home = [lamp("Play left", studio), lamp("Play right", studio), lamp("Ceiling", studio), lamp("REC sign", studio, false), lamp("Lamp by the door", "Hallway"), lamp("Spots", "Hallway", false)]
        func hue(_ f: HueBeeld.Fase, _ gekozen: Int = 0, pech: HueBeeld.Pech? = nil, leeft: Bool? = true, klaar: Bool = true, open: Bool = false, veel: Bool = false) -> HueBeeld {
            let l = (Taal.nu == .nl ? thuis : home) + (veel ? (1...9).map { lamp("Spot \($0)", nl("Woonkamer", en: "Living room")) } : [])
            return HueBeeld(fase: f, pech: pech, keuze: f == .gekoppeld ? Keuze(alle: l, gekozen: Set([0, 1, 3].prefix(gekozen).map { l[$0].id }), klaar: klaar, open: open, leeft: leeft) : Keuze())
        }
        func matter(_ gekozen: Int = 0, klaar: Bool = true, open: Bool = false, koppelt: Bool = false, nieuw: Bool = false, pech: MatterBeeld.Pech? = nil, leeg: Bool = false, stil: Int = 0) -> MatterBeeld {
            let l = (Taal.nu == .nl ? thuis : home).map { Lamp(id: $0.id, naam: $0.naam, kamer: "Aqara Hub", kleur: $0.kleur) }.prefix(4) + [lamp(nl("Bureaulamp", en: "Desk lamp"), "")]
            return MatterBeeld(koppelt: koppelt, nieuw: nieuw, pech: pech, toestellen: leeg ? [] : [MatterToestel(id: 1, naam: "Aqara Hub"), MatterToestel(id: 2, naam: "Bureaulamp")],
                               keuze: leeg ? Keuze() : Keuze(alle: Array(l), gekozen: Set([0, 1, 4].prefix(gekozen).map { l[$0].id }), klaar: klaar, open: open, leeft: stil < l.count, stil: Set(l.suffix(stil).map(\.id))))
        }
        let standen: [(String, () -> Void)] = [
            ("01-schijf", { m.toon(los, klaar: false, plugin: false, thuis: nil, stap: .adres, adres: "homeassistant.local") }),
            ("02-adres", { m.toon(los, klaar: false, plugin: false, thuis: false, stap: .adres, adres: "homeassistant.local") }),
            ("03-lampen", { m.toon(los, klaar: false, plugin: false, stap: .lampen, adres: ip) }),
            ("04-lampen-open", { m.toon(los, klaar: false, plugin: false, stap: .lampen, lampenOpen: true, adres: ip) }),
            ("05-live", { m.toon(los, klaar: false, plugin: false, stap: .daw, adres: ip) }),
            ("06-live-herstart", { m.toon(los, netGekoppeld: true, stap: .daw, adres: ip) }),
            ("07-geen-live", { m.toon(klaar: false, plugin: false, stap: .daw, heeftLive: false, adres: ip) }),
            ("08-opstarten", { m.toon(live, vraag: true, adres: ip) }),
            ("09-klaar", { m.toon(live, adres: ip) }),
            ("10-opname", { m.toon(waar: .arrangement, live, adres: ip) }),
            ("11-hand", { m.toon(waar: .hand, live, regel: MidiRegel(noot: false, kanaal: 0, nummer: 64), adres: ip) }),
            ("12-geen-verbinding", { m.toon(waar: .session, live, oud: true, thuis: false, adres: ip) }),
            ("13-na-update", { m.toon(live, oud: true, vers: true, adres: ip) }),
            ("14-live-dicht", { m.toon([rij("Ableton Live", .dicht, ooit: true)], adres: ip) }),
            ("15-open-je-daw", { m.toon(klaar: false, stap: .daw, heeftLive: false, adres: ip) }),
            ("16-logic", { m.toon([rij("Logic Pro", .los)], klaar: false, stap: .daw, heeftLive: false, adres: ip) }),
            ("17-pro-tools", { m.toon([rij("Pro Tools", .los)], klaar: false, heeftLive: false, adres: ip) }),
            ("18-pro-tools-opname", { m.toon(waar: .midi, wie: "Pro Tools", [rij("Pro Tools", .gekoppeld), rij("Ableton Live", .start, ooit: true)], adres: ip) }),
            ("19-cubase-weg", { m.toon([rij("Cubase", .los, ooit: true)], klaar: false, heeftLive: false, adres: ip) }),
            ("20-langs-waar", { m.toon(los, klaar: false, plugin: false, stap: .weg, wegen: []) }),
            ("21-hue-zoekt", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.hue], hue: hue(.zoekt)) }),
            ("22-hue-knop", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.hue], hue: hue(.knop)) }),
            ("23-hue-niet-gevonden", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.hue], hue: hue(.nietGevonden)) }),
            ("24-hue-te-oud", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.hue], hue: hue(.zoekt, pech: .oud)) }),
            ("25-hue-lampen", { m.toon(los, klaar: false, plugin: false, stap: .lampen, wegen: [.hue], hue: hue(.gekoppeld, 3, klaar: false, open: true)) }),
            ("26-hue-klaar", { m.toon(live, wegen: [.hue], hue: hue(.gekoppeld, 3)) }),
            ("27-hue-opname", { m.toon(waar: .arrangement, live, wegen: [.hue], hue: hue(.gekoppeld, 3)) }),
            ("28-hue-veel-lampen", { m.toon(live, wegen: [.hue], hue: hue(.gekoppeld, 2, open: true, veel: true)) }),
            ("29-hue-stil", { m.toon(waar: .session, live, wegen: [.hue], hue: hue(.gekoppeld, 3, pech: .stil, leeft: false)) }),
            ("30-hue-opnieuw", { m.toon(live, wegen: [.hue], hue: hue(.gekoppeld, 3, pech: .sleutel, leeft: false)) }),
            ("40-matter-code", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.matter], matter: matter(nieuw: true, leeg: true)) }),
            ("41-matter-fout", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.matter], matter: matter(nieuw: true, pech: .mislukt, leeg: true)) }),
            ("42-matter-koppelt", { m.toon(los, klaar: false, plugin: false, stap: .adres, wegen: [.matter], matter: matter(koppelt: true, nieuw: true, leeg: true)) }),
            ("43-matter-lampen", { m.toon(los, klaar: false, plugin: false, stap: .lampen, wegen: [.matter], matter: matter(3, klaar: false, open: true)) }),
            ("44-matter-klaar", { m.toon(live, wegen: [.matter], matter: matter(3)) }),
            ("45-matter-een-stil", { m.toon(live, wegen: [.matter], matter: matter(3, open: true, stil: 1)) }),
            ("46-matter-stil", { m.toon(live, wegen: [.matter], matter: matter(3, stil: 5)) }),
            ("31-allebei", { m.toon(live, wegen: [.ha, .hue], hue: hue(.gekoppeld, 1), adres: ip) }),
        ]
        for taal in Taal.allCases {
            Taal.nu = taal
            for donker in [false, true] {
                for (naam, zet) in standen where enkel.isEmpty || enkel.contains(where: naam.contains) {
                    zet()
                    let v = NSHostingView(rootView: Paneel(model: m, losVanSchijf: naam.hasSuffix("schijf")).background(Color(nsColor: .windowBackgroundColor)).environment(\.controlActiveState, .key))
                    v.appearance = NSAppearance(named: donker ? .darkAqua : .aqua)
                    v.frame = NSRect(origin: .zero, size: v.fittingSize)
                    let w = Scherp(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false)
                    w.isReleasedWhenClosed = false
                    w.appearance = v.appearance
                    w.contentView = v
                    w.setFrameOrigin(NSPoint(x: -4000, y: -4000)); w.orderFrontRegardless()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.45))
                    let r = v.bounds
                    guard let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(r.width * 2), pixelsHigh: Int(r.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                    b.size = r.size
                    v.cacheDisplay(in: r, to: b)
                    try? b.representation(using: .png, properties: [:])?.write(to: u.appending(path: "app-\(taal.rawValue)-\(naam)-\(donker ? "donker" : "licht").png"))
                    w.close()
                }
            }
        }
        for (n, i) in [("rust", Icoon.rust), ("rood", Icoon.rood)] { if let t = i.tiffRepresentation, let b = NSBitmapImageRep(data: t) { try? b.representation(using: .png, properties: [:])?.write(to: u.appending(path: "icoon-\(n).png")) } }
        print("foto's klaar in \(map)")
    }
}
