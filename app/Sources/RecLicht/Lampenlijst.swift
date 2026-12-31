import Kern
import SwiftUI

/// De lampen om aan te vinken, per kamer, met de helderheid en een proef.
struct Lampenlijst<B: Bediening>: View {
    let ploeg: Lampenploeg<B>, keuze: Keuze, ontkoppel: () -> Void
    var verwijder: ((Lamp) -> Void)? // een lamp die niet meer antwoordt
    var los = nl("Zonder kamer", en: "Without a room") // wat er boven de lampen zonder kamer staat

    private func lijst(_ groepen: [(kamer: String, lampen: [Lamp])]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(groepen, id: \.kamer) { g in
                if groepen.count > 1 || !g.kamer.isEmpty { Text(g.kamer.isEmpty ? los : g.kamer).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                ForEach(g.lampen) { l in
                    let stil = keuze.stil.contains(l.id)
                    HStack(spacing: 5) {
                        Toggle(isOn: Binding(get: { keuze.gekozen.contains(l.id) }, set: { ploeg.kies(l, $0) })) {
                            HStack(spacing: 5) {
                                Text(l.naam).lineLimit(1).truncationMode(.middle)
                                if stil { Text(nl("antwoordt niet", en: "no answer")).foregroundStyle(.orange) } else if !l.kleur { Text(nl("gaat gewoon aan", en: "just turns on")).foregroundStyle(.secondary) }
                            }
                        }.toggleStyle(.checkbox)
                        if stil, let verwijder { Spacer(minLength: 4); Button(nl("Verwijder", en: "Remove")) { verwijder(l) }.buttonStyle(.link).font(.callout).accessibilityLabel(nl("Verwijder \(l.naam)", en: "Remove \(l.naam)")) }
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        let groepen = perKamer(keuze.alle)
        if keuze.alle.isEmpty { Text(nl("Lampen ophalen…", en: "Getting your lights…")).font(.callout).foregroundStyle(.secondary) }
        else if keuze.alle.count + groepen.count > 10 { ScrollView { lijst(groepen) }.frame(height: 230) } else { lijst(groepen) }
        HStack {
            Text(nl("Helderheid", en: "Brightness")).font(.callout)
            Slider(value: Binding(get: { Double(keuze.sterkte) }, set: { ploeg.zetSterkte(Int($0.rounded()), klaar: false) }), in: 5...100, onEditingChanged: { if !$0 { ploeg.zetSterkte(ploeg.keuze.sterkte, klaar: true) } })
                .controlSize(.small).accessibilityLabel(nl("Helderheid van het rood", en: "Brightness of the red"))
            Text("\(keuze.sterkte)%").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 38, alignment: .trailing)
        }
        HStack(spacing: 8) {
            Button(nl("Klaar", en: "Done")) { ploeg.open(false) }.buttonStyle(.borderedProminent).disabled(keuze.gekozen.isEmpty)
            Button(keuze.proef ? nl("Even rood…", en: "Red for a moment…") : "Test") { ploeg.probeer() }.disabled(keuze.gekozen.isEmpty || keuze.proef)
            Spacer()
            if keuze.klaar { Button(nl("Ontkoppel", en: "Disconnect"), action: ontkoppel).buttonStyle(.link) }
        }
    }
}
/// "2 lampen", of wat er scheelt.
func stand(_ k: Keuze) -> String {
    let n = k.gekozen.count, stil = k.gekozen.intersection(k.stil).count
    if k.leeft == true, stil > 0 { return stil == 1 ? nl("1 lamp antwoordt niet", en: "1 light: no answer") : nl("\(stil) lampen antwoorden niet", en: "\(stil) lights: no answer") }
    return k.leeft == false ? nl("Antwoordt niet", en: "No answer") : n == 0 ? nl("Nog geen lampen", en: "No lights yet") : n == 1 ? nl("1 lamp", en: "1 light") : nl("\(n) lampen", en: "\(n) lights")
}
