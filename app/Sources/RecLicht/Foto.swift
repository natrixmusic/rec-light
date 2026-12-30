import AppKit
import Kern
import SwiftUI

/// Tekent het paneel in elke stand naar een bestand, in beide talen: om het na te kijken zonder scherm, en voor de handleiding.
@MainActor enum Foto {
    /// Doet alsof het scherm dubbel zo scherp is, dan is de foto dat ook.
    private final class Scherp: NSWindow { override var backingScaleFactor: CGFloat { 2 } }

    static func maak(in map: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let u = URL(filePath: map)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        let m = Model.een, ip = "192.168.1.20"
        func rij(_ naam: String, _ s: DawStand, ooit: Bool = false) -> DawRij { DawRij(daw: Daw.alle.first { $0.naam == naam }!, stand: s, ooit: ooit) }
        let live = [rij("Ableton Live", .gekoppeld)], los = [rij("Ableton Live", .los)]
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
        ]
        for taal in Taal.allCases {
            Taal.nu = taal
            for donker in [false, true] {
                for (naam, zet) in standen {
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
