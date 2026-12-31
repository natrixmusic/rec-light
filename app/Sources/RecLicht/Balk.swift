import AppKit
import Combine
import Kern
import SwiftUI

/// Het lampje in de menubalk, met het paneel eronder.
/// Versie 1.0.0 gebruikte daarvoor MenuBarExtra van SwiftUI. Op een echte Mac bleef dat venster op zijn grootste maat staan, met een lege rand rond de inhoud.
/// Op de bouwserver (macOS 15.8 en 26.7) deed het dat niet, maar daar knipte het wel de tweede regel tekst af.
/// Hier zetten we het venster zelf op maat: altijd precies zo hoog als de inhoud, met de bovenkant vast onder de menubalk.
@MainActor final class Balk: NSObject, NSWindowDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let venster: Venster
    private let model: Model
    private var abo: AnyCancellable?, buiten: Any?, dichtOm = 0.0
    private var nu: Double { ProcessInfo.processInfo.systemUptime }

    init(model: Model) {
        self.model = model
        venster = Venster(Paneel(model: model))
        super.init()
        venster.delegate = self
        item.button?.target = self
        item.button?.action = #selector(klik)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        abo = model.$waar.map { $0 != .niets }.removeDuplicates().sink { [weak self] rood in
            self?.item.button?.image = rood ? Icoon.rood : Icoon.rust
            self?.item.button?.setAccessibilityLabel(rood ? nl("Rec-licht: opname bezig", en: "Rec-licht: recording") : "Rec-licht")
        }
    }

    @objc private func klik() {
        if venster.isVisible { sluit() } else if nu - dichtOm > 0.3 { open() } // dezelfde klik kan het paneel net gesloten hebben
    }
    func open() {
        guard !venster.isVisible, let w = item.button?.window else { return }
        var plek = w.frame, scherm = w.screen ?? NSScreen.main
        let m = NSEvent.mouseLocation
        if [.leftMouseDown, .rightMouseDown].contains(NSApp.currentEvent?.type), !plek.insetBy(dx: -6, dy: -6).contains(m), let s = NSScreen.screens.first(where: { NSMouseInRect(m, $0.frame, false) }) {
            plek = NSRect(x: m.x - plek.width / 2, y: s.visibleFrame.maxY, width: plek.width, height: s.frame.maxY - s.visibleFrame.maxY) // geklikt in de menubalk van een ander scherm
            scherm = s
        }
        model.paneelOpen = true
        venster.toon(onder: plek, op: scherm)
        licht(true)
        buiten = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.ernaast() } }
    }
    func sluit() {
        guard venster.isVisible else { return }
        dichtOm = nu
        model.paneelOpen = false
        venster.makeFirstResponder(nil) // een adres dat je aan het typen was, wordt zo nog bewaard
        venster.orderOut(nil)
        licht(false)
        if let m = buiten { NSEvent.removeMonitor(m); buiten = nil }
    }
    private func licht(_ aan: Bool) { // de knop dooft zelf bij het loslaten van de muis, dus daarna nog eens
        item.button?.highlight(aan)
        for s in [0.05, 0.2] { DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in guard let self else { return }; self.item.button?.highlight(self.venster.isVisible) } }
    }
    /// Terwijl je iets koppelt blijft het paneel staan: macOS kan vragen of Rec-licht je netwerk op mag, of je zoekt een adres op in je browser. Een klik op het icoon sluit het wel.
    private func ernaast() { if model.stap != .adres, ![.zoekt, .knop].contains(model.hue.fase), !model.matter.nieuw { sluit() } }
    func windowDidResignKey(_ n: Notification) { ernaast() }
}

/// Een paneel dat Live niet naar achter duwt en altijd even groot is als zijn inhoud.
@MainActor final class Venster: NSPanel {
    private let glas = NSVisualEffectView()
    private var gast: NSHostingView<AnyView>!

    init(_ inhoud: some View) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 330, height: 380), styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: true)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        for k in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(k)?.isHidden = true }
        isMovable = false
        isFloatingPanel = true
        level = .statusBar
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .ignoresCycle]
        glas.material = .popover
        glas.blendingMode = .behindWindow
        glas.state = .active
        contentView = glas
        gast = NSHostingView(rootView: AnyView(inhoud
            .fixedSize()
            .background(GeometryReader { g in Color.clear.onAppear { [weak self] in self?.straks(g.size) }.onChange(of: g.size) { [weak self] _, m in self?.straks(m) } })
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)))
        gast.sizingOptions = .intrinsicContentSize // en geen eisen aan het venster: de maat zetten we zelf
        gast.safeAreaRegions = []
        gast.frame = glas.bounds
        gast.autoresizingMask = [.width, .height]
        glas.addSubview(gast)
    }

    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ f: NSRect, to s: NSScreen?) -> NSRect { f }
    override func cancelOperation(_ sender: Any?) { (delegate as? Balk)?.sluit() } // Escape

    func toon(onder knop: NSRect, op scherm: NSScreen?) {
        let s = scherm?.visibleFrame ?? knop
        setFrameTopLeftPoint(NSPoint(x: max(s.minX + 8, min(knop.minX, s.maxX - frame.width - 8)), y: knop.minY - 2))
        gast.layoutSubtreeIfNeeded()
        pas(gast.intrinsicContentSize)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nil) // niet meteen in het adresveld staan
    }
    private func straks(_ m: CGSize) { DispatchQueue.main.async { [weak self] in self?.pas(m) } } // na de opmaak, niet erin
    private func pas(_ m: CGSize) {
        guard m.width > 1, m.height > 1, abs(m.height - frame.height) > 0.5 || abs(m.width - frame.width) > 0.5 else { return }
        setFrame(NSRect(x: frame.minX, y: frame.maxY - m.height, width: m.width, height: m.height), display: true)
    }
}

/// Zonder menu werken knippen, kopiëren en plakken niet in het adresveld.
enum Bewerkmenu {
    @MainActor static func maak() -> NSMenu {
        let m = NSMenu(title: nl("Bewerk", en: "Edit")), balk = NSMenu(), i = NSMenuItem()
        m.addItem(withTitle: nl("Herstel", en: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        m.addItem(withTitle: nl("Knip", en: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        m.addItem(withTitle: nl("Kopieer", en: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        m.addItem(withTitle: nl("Plak", en: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        m.addItem(withTitle: nl("Selecteer alles", en: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        i.submenu = m
        balk.addItem(NSMenuItem())
        balk.addItem(i)
        return balk
    }
}
