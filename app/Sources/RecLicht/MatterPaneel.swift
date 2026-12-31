import Kern
import SwiftUI

/// Matter in het paneel: een code typen, en lampen kiezen.
extension Paneel {
    @ViewBuilder var matter: some View {
        let m = model.matter, q = m.keuze, kant = model.matterKant, leeg = m.toestellen.isEmpty
        Regel(kleur: leeg || q.leeft == nil ? .gray : !q.leeft! ? .red : q.gekozen.isDisjoint(with: q.stil) ? .green : .orange, naam: "Matter", stand: leeg ? nl("Nog niet gekoppeld", en: "Not connected yet") : stand(q)) {
            if !leeg, q.klaar, !q.open, q.leeft != false { Button(nl("Kies", en: "Choose")) { kant.ploeg?.open(true); kant.kijk() }.controlSize(.small).accessibilityLabel(nl("Kies je Matter-lampen", en: "Choose your Matter lights")) }
        }
        if m.koppelt {
            stap(nl("Ik koppel je lamp… Dat kan een minuut duren.", en: "Connecting your light… This can take a minute."), nl("Vraagt je Mac of Rec-licht apparaten op je netwerk mag zoeken? Kies dan Sta toe.", en: "Does your Mac ask if Rec-licht may find devices on your network? Choose Allow.")) {
                Button("Stop") { kant.stopMetKoppelen() }
            }
        } else if leeg || m.nieuw {
            stap(nl("Laat de app waar je lamp al in zit een koppelcode maken, en typ die hier. In Apple Woning, Google Home en de meeste andere apps staat dat bij de instellingen van de lamp.", en: "Let the app that already has your light make a pairing code, and type it here. In Apple Home, Google Home and most other apps you find that in the settings of the light."), nil) {
                MatterCode { kant.koppel($0) }
                if let p = m.pech { Text(uitleg(p)).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 8) {
                    Button(nl("Terug", en: "Back")) { if leeg { model.verwijder(.matter) } else { kant.vraagCode(false) } }
                    Spacer()
                    Link(nl("Waar vind ik die code?", en: "Where do I find that code?"), destination: handleiding(nl("met-matter", en: "with-matter"))).font(.callout)
                }
            }
        }
        if !leeg, q.leeft == false {
            kader(nl("Je Matter-lampen antwoorden niet. Hebben ze stroom? Staat Rec-licht aan bij Privacy en beveiliging, Lokaal netwerk?", en: "Your Matter lights do not answer. Do they have power? Is Rec-licht turned on under Privacy & Security, Local Network?")) {
                Button(nl("Probeer opnieuw", en: "Try again")) { kant.kijk() }
                Button(nl("Ontkoppel", en: "Disconnect")) { model.verwijder(.matter) }.buttonStyle(.link)
            }
        }
        if !leeg, !m.koppelt, !m.nieuw, q.open, let p = kant.ploeg {
            stap(nl("Welke lampen worden rood als je opneemt?", en: "Which lights turn red when you record?"), nil) {
                Lampenlijst(ploeg: p, keuze: q, ontkoppel: { model.verwijder(.matter) }, verwijder: { kant.verwijder($0) }, los: nl("Losse lampen", en: "Single lights"))
                Button(nl("Koppel nog een lamp of bridge", en: "Connect another light or bridge")) { kant.vraagCode(true) }.buttonStyle(.link).font(.callout)
            }
        }
    }
    private func uitleg(_ p: MatterBeeld.Pech) -> String {
        switch p {
        case .mislukt where !model.matter.magOpNetwerk: nl("Je Mac laat Rec-licht niet op je netwerk. Zet Rec-licht aan bij Systeeminstellingen, Privacy en beveiliging, Lokaal netwerk.", en: "Your Mac keeps Rec-licht off your network. Turn on Rec-licht in System Settings, Privacy & Security, Local Network.")
        case .code: nl("Die code klopt niet. Kijk de cijfers nog eens na: het zijn er 11.", en: "That code is not right. Check the digits: there are 11.")
        case .mislukt: nl("Dat lukte niet. Maak een nieuwe code in de app waar je lamp al in zit en typ die meteen, want ze werkt maar even. De code op de lamp zelf werkt hier niet.", en: "That did not work. Make a new code in the app that already has your light and type it right away, because it only works for a few minutes. The code on the light itself does not work here.")
        case .geenLampen: nl("In dat toestel zitten geen lampen.", en: "That device has no lights in it.")
        case .start: nl("Matter wil niet starten op deze Mac.", en: "Matter does not start on this Mac.")
        }
    }
}

private struct MatterCode: View {
    let koppel: (String) -> Void
    @State private var code = ""
    var body: some View {
        HStack(spacing: 8) {
            TextField("3497-011-2332", text: $code).textFieldStyle(.roundedBorder).onSubmit { koppel(code) }.accessibilityLabel(nl("Koppelcode", en: "Pairing code"))
            Button(nl("Koppel", en: "Connect")) { koppel(code) }.buttonStyle(.borderedProminent).disabled(code.isEmpty)
        }
    }
}
