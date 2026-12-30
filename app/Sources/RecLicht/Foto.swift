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
        let standen: [(String, () -> Void)] = [
            ("01-schijf", { m.toon(waar: .niets, live: false, klaar: false, thuis: nil, stap: .adres, adres: "homeassistant.local") }),
            ("02-adres", { m.toon(waar: .niets, live: false, klaar: false, thuis: false, stap: .adres, adres: "homeassistant.local") }),
            ("03-lampen", { m.toon(waar: .niets, live: false, klaar: false, thuis: true, stap: .lampen, adres: ip) }),
            ("04-lampen-open", { m.toon(waar: .niets, live: false, klaar: false, thuis: true, stap: .lampen, lampenOpen: true, adres: ip) }),
            ("05-live", { m.toon(waar: .niets, live: false, klaar: false, thuis: true, stap: .live, adres: ip) }),
            ("06-live-herstart", { m.toon(waar: .niets, live: false, klaar: true, thuis: true, netGekoppeld: true, stap: .live, adres: ip) }),
            ("07-geen-live", { m.toon(waar: .niets, live: false, klaar: false, thuis: true, stap: .live, heeftLive: false, adres: ip) }),
            ("08-opstarten", { m.toon(waar: .niets, live: true, klaar: true, thuis: true, vraag: true, adres: ip) }),
            ("09-klaar", { m.toon(waar: .niets, live: true, klaar: true, thuis: true, plugins: 1, adres: ip) }),
            ("10-opname", { m.toon(waar: .arrangement, live: true, klaar: true, thuis: true, plugins: 1, adres: ip) }),
            ("11-hand", { m.toon(waar: .hand, live: true, klaar: true, thuis: true, regel: MidiRegel(noot: false, kanaal: 0, nummer: 64), adres: ip) }),
            ("12-geen-verbinding", { m.toon(waar: .session, live: true, oud: true, klaar: true, thuis: false, adres: ip) }),
            ("13-na-update", { m.toon(waar: .niets, live: true, oud: true, vers: true, klaar: true, thuis: true, adres: ip) }),
            ("14-live-dicht", { m.toon(waar: .niets, live: false, stand: .dicht, klaar: true, thuis: true, adres: ip) }),
            ("15-zonder-live", { m.toon(waar: .midi, live: false, klaar: false, thuis: true, zonderLive: true, adres: ip) }),
        ]
        for taal in ["nl", "en"] {
            Taal.nederlands = taal == "nl"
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
                    try? b.representation(using: .png, properties: [:])?.write(to: u.appending(path: "app-\(taal)-\(naam)-\(donker ? "donker" : "licht").png"))
                    w.close()
                }
            }
        }
        for (n, i) in [("rust", Icoon.rust), ("rood", Icoon.rood)] { if let t = i.tiffRepresentation, let b = NSBitmapImageRep(data: t) { try? b.representation(using: .png, properties: [:])?.write(to: u.appending(path: "icoon-\(n).png")) } }
        print("foto's klaar in \(map)")
    }
}
