import AppKit
import Kern

/// Welke lampen je koos op één plaats, zoals een Hue Bridge, en hoe het ermee gaat.
struct Keuze: Equatable {
    var alle: [Lamp] = [], gekozen: Set<String> = [], sterkte = 100
    var klaar = false, open = false, proef = false // klaar = je koos je lampen, open = de lijst staat open, proef = even rood
    var leeft: Bool?                               // antwoorden ze? nil = nog niet geprobeerd
    var stil: Set<String> = []                     // deze lampen antwoorden niet
    var lampen: [Lamp] { alle.filter { gekozen.contains($0.id) } }
}

/// Bedient de lampen die je koos op een plaats waar Rec-licht dat zelf doet: kiezen, proberen, rood en weer terug.
@MainActor final class Lampenploeg<B: Bediening> {
    private(set) var keuze: Keuze { didSet { if keuze != oldValue { anders(keuze) } } }
    private let b: B, zetters: Roodploeg<B>, anders: @MainActor (Keuze) -> Void, bewaar: @MainActor (Keuze) -> Void
    private var nr = 0, rood = false

    /// hoe: na elke poging, per toestel. nil = alles staat zoals gevraagd
    init(_ b: B, _ k: Keuze, onthoud: URL, bewaar: @escaping @MainActor (Keuze) -> Void, anders: @escaping @MainActor (Keuze) -> Void, hoe: @escaping @MainActor (String, Error?) -> Void) {
        keuze = k; self.b = b; self.bewaar = bewaar; self.anders = anders
        zetters = Roodploeg(b, onthoud: onthoud, lampen: k.alle.map(\.id)) { d, f in Task { @MainActor in hoe(d, f) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if let self, !self.rood, !self.keuze.proef { self.pas() } } // stond er nog iets rood toen de app de vorige keer stopte?
    }

    // MARK: kiezen

    func open(_ o: Bool) {
        keuze.open = o
        if !o, !keuze.klaar { keuze.klaar = true; bewaar(keuze) }
    }
    func kies(_ l: Lamp, _ aan: Bool) {
        if aan { keuze.gekozen.insert(l.id) } else { keuze.gekozen.remove(l.id) }
        gewijzigd()
    }
    func zetSterkte(_ s: Int, klaar: Bool) {
        keuze.sterkte = s
        if klaar { gewijzigd() }
    }
    /// De lijst van nu. Wat er niet meer is, was gewist in de app van het merk.
    func ververs(_ l: [Lamp]) {
        guard l != keuze.alle else { return }
        var k = keuze
        k.alle = l
        k.gekozen.formIntersection(l.map(\.id)); k.stil.formIntersection(l.map(\.id))
        keuze = k
        gewijzigd()
    }
    /// Antwoordt dit toestel? Zolang er ergens een lamp antwoordt, werkt het nog.
    func zie(_ antwoordt: Bool, _ deel: String = "") {
        let van = keuze.alle.map(\.id).filter { b.deel($0) == deel }
        var k = keuze
        if antwoordt { k.stil.subtract(van) } else { k.stil.formUnion(van) }
        k.leeft = antwoordt || k.alle.contains { !k.stil.contains($0.id) }
        keuze = k
    }
    /// Dit toestel hoort er niet meer bij: zijn lampen gaan eerst nog terug.
    func verwijder(_ deel: String) {
        ververs(keuze.alle.filter { b.deel($0.id) != deel })
        Task { [zetters] in await zetters.vergeet(deel) }
    }
    private func gewijzigd() {
        bewaar(keuze)
        if rood || keuze.proef { pas() }
    }

    // MARK: rood en terug

    func zet(_ r: Bool) { if r != rood { rood = r; pas() } }
    /// Drie seconden rood, om te zien of het de juiste lampen zijn.
    func probeer() {
        guard !keuze.proef else { return }
        keuze.proef = true; pas()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in keuze.proef = false; pas() }
    }
    /// Alles terug, en wacht daar even op: de Mac gaat slapen of de app stopt.
    func stop(_ geduld: Double = 3) {
        rood = false; keuze.proef = false; nr += 1
        let s = DispatchSemaphore(value: 0), n = nr, z = zetters
        Task.detached { await z.zet(false, [], nr: n); _ = await z.rond(); s.signal() }
        _ = s.wait(timeout: .now() + geduld)
    }
    private func pas() {
        nr += 1
        let n = nr, aan = rood || keuze.proef, l = keuze.lampen.map(\.id), s = keuze.sterkte, z = zetters
        Task { await z.zet(aan, l, sterkte: s, nr: n) }
    }
}
