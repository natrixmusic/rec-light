import AppKit
import Kern

@main enum Start {
    @MainActor static func main() {
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--foto"), a.count > i + 1 { Foto.maak(in: a[i + 1], enkel: Array(a.dropFirst(i + 2))); return }
        if a.contains("--proef") { Zelftest.start(); return }
        let app = NSApplication.shared, w = Wacht()
        app.setActivationPolicy(.accessory)
        app.mainMenu = Bewerkmenu.maak()
        app.delegate = w
        withExtendedLifetime(w) { app.run() } // met --venster meet de app haar eigen paneel na
    }
}

@MainActor final class Wacht: NSObject, NSApplicationDelegate {
    private(set) var balk: Balk?
    private var signalen: [DispatchSourceSignal] = []
    func applicationDidFinishLaunching(_ n: Notification) {
        if Vensterproef.aan { balk = Balk(model: .een); Task { await Vensterproef.loop() }; return }
        guard Model.een.begin() else { NSApp.terminate(nil); return } // er draait er al een
        for s in [SIGTERM, SIGINT] { // ook als macOS de app zo stopt, moeten je lampen eerst nog terug
            signal(s, SIG_IGN)
            let b = DispatchSource.makeSignalSource(signal: s, queue: .main)
            b.setEventHandler { NSApp.terminate(nil) }
            b.resume()
            signalen.append(b)
        }
        balk = Balk(model: .een)
        let d = UserDefaults.standard, versie = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        if d.string(forKey: "versie") != versie { // de eerste keer, en na elke update: laat zien waar hij zit en wat er nog moet gebeuren
            d.set(versie, forKey: "versie")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.balk?.open() }
        }
    }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { balk?.open(); return false } // nog eens op het icoon geklikt
    func applicationWillTerminate(_ n: Notification) { Model.een.stop() }
}

enum Icoon {
    /// In rust een kleine ring, die vanzelf de kleur van de menubalk volgt.
    static let rust: NSImage = {
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
            NSColor.black.setStroke(); NSColor.black.setFill()
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: 2.5, dy: 2.5)); ring.lineWidth = 1.5; ring.stroke()
            NSBezierPath(ovalIn: r.insetBy(dx: 6.5, dy: 6.5)).fill()
            return true
        }
        i.isTemplate = true
        return i
    }()
    /// Tijdens een opname een rood bordje met REC.
    static let rood: NSImage = {
        let i = NSImage(size: NSSize(width: 34, height: 18), flipped: false) { r in
            NSColor(srgbRed: 0.91, green: 0.16, blue: 0.12, alpha: 1).setFill()
            NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 1.5), xRadius: 4, yRadius: 4).fill()
            let t = NSAttributedString(string: "REC", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.white])
            let m = t.size()
            t.draw(at: NSPoint(x: r.midX - m.width / 2, y: r.midY - m.height / 2 + 0.5))
            return true
        }
        i.isTemplate = false
        return i
    }()
}
