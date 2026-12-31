import Kern
import SwiftUI

/// Philips Hue in het paneel: zoeken, op de knop drukken, lampen kiezen.
extension Paneel {
    @ViewBuilder var hue: some View {
        let h = model.hue, q = h.keuze, kant = model.hueKant
        Regel(kleur: q.leeft == false ? .red : h.fase == .gekoppeld && q.leeft == true ? .green : .gray, naam: "Philips Hue", stand: hueStand) {
            if h.fase == .gekoppeld, q.klaar, !q.open, q.leeft != false { Button(nl("Kies", en: "Choose")) { kant.ploeg?.open(true); kant.kijk() }.controlSize(.small).accessibilityLabel(nl("Kies je Hue-lampen", en: "Choose your Hue lights")) }
        }
        switch h.fase {
        case .los:
            stap(nl("Rec-licht zoekt je Hue Bridge op je eigen netwerk.", en: "Rec-licht looks for your Hue Bridge on your own network.")) {
                Button(nl("Zoek mijn bridge", en: "Find my bridge")) { kant.koppel() }.buttonStyle(.borderedProminent)
                weg(.hue)
            }
        case .zoekt:
            if h.pech == .oud { hueOud } else {
                stap(nl("Ik zoek je Hue Bridge…", en: "Looking for your Hue Bridge…"), nl("Vraagt je Mac of Rec-licht apparaten op je netwerk mag zoeken? Kies dan Sta toe.", en: "Does your Mac ask if Rec-licht may find devices on your network? Choose Allow.")) { hueTerug }
            }
        case .knop:
            stap(nl("Druk nu op de ronde knop op je Hue Bridge.", en: "Now press the round button on your Hue Bridge."), nl("Rec-licht wacht erop. Je mag dit paneel gerust sluiten.", en: "Rec-licht is waiting for it. You can close this panel.")) { hueTerug }
        case .nietGevonden:
            if h.pech == .oud { hueOud } else {
                stap(h.magOpNetwerk ? nl("Ik vind je Hue Bridge niet. Typ haar IP-adres en druk op Enter. Je vindt het in de Hue-app, bij de instellingen van je bridge.", en: "I cannot find your Hue Bridge. Type its IP address and press Return. You find it in the Hue app, in the settings of your bridge.")
                                    : nl("Je Mac laat Rec-licht niet op je netwerk. Zet Rec-licht aan bij Systeeminstellingen, Privacy en beveiliging, Lokaal netwerk.", en: "Your Mac keeps Rec-licht off your network. Turn on Rec-licht in System Settings, Privacy & Security, Local Network."), nil) {
                    HueAdres { kant.koppel($0) }
                    hueTerug
                }
            }
        case .gekoppeld:
            switch h.pech {
            case .sleutel:
                kader(nl("Je Hue Bridge laat Rec-licht niet meer toe. Koppel opnieuw.", en: "Your Hue Bridge no longer lets Rec-licht in. Connect again.")) { Button(nl("Koppel opnieuw", en: "Connect again")) { kant.koppel() }.buttonStyle(.borderedProminent); hueWeg }
            case .stil:
                kader(nl("Zit de stekker in je Hue Bridge? Staat Rec-licht aan bij Privacy en beveiliging, Lokaal netwerk?", en: "Is your Hue Bridge plugged in? Is Rec-licht turned on under Privacy & Security, Local Network?")) { Button(nl("Probeer opnieuw", en: "Try again")) { kant.kijk() }; hueWeg }
            default: EmptyView()
            }
            if q.open, let p = kant.ploeg { stap(nl("Welke lampen worden rood als je opneemt?", en: "Which lights turn red when you record?"), nil) { Lampenlijst(ploeg: p, keuze: q, ontkoppel: { model.verwijder(.hue) }) } }
        }
    }
    private var hueStand: String {
        let h = model.hue
        if h.pech == .oud { return nl("Te oud", en: "Too old") }
        switch h.fase {
        case .los: return nl("Nog niet gekoppeld", en: "Not connected yet")
        case .zoekt: return nl("Zoeken…", en: "Looking…")
        case .knop: return nl("Bridge gevonden", en: "Bridge found")
        case .nietGevonden: return nl("Niet gevonden", en: "Not found")
        case .gekoppeld: return h.pech == .sleutel ? nl("Niet meer gekoppeld", en: "No longer connected") : stand(h.keuze)
        }
    }
    private var hueWeg: some View { Button(nl("Ontkoppel", en: "Disconnect")) { model.verwijder(.hue) }.buttonStyle(.link) }
    private var hueTerug: some View { Button(nl("Terug", en: "Back")) { if model.hue.keuze.klaar { model.hueKant.stopMetKoppelen() } else { model.verwijder(.hue) } } }
    private var hueOud: some View {
        kader(nl("Je Hue Bridge is te oud, of heeft eerst een update nodig in de Hue-app. De eerste, ronde bridge werkt enkel via Home Assistant.", en: "Your Hue Bridge is too old, or needs an update in the Hue app first. The first, round bridge only works through Home Assistant.")) { hueTerug }
    }
}

/// Het adres van de bridge, voor als ze niet vanzelf gevonden wordt.
private struct HueAdres: View {
    let zoek: (String) -> Void
    @State private var tekst = ""
    @State private var fout = false
    var body: some View {
        TextField("192.168.1.30", text: $tekst).textFieldStyle(.roundedBorder).accessibilityLabel(nl("IP-adres van je Hue Bridge", en: "IP address of your Hue Bridge"))
            .onSubmit { if let a = hueAdres(tekst) { fout = false; zoek(a) } else { fout = true } }
        if fout { Text(nl("Dat adres begrijp ik niet. Typ bijvoorbeeld 192.168.1.30.", en: "That is not an address I understand. Type something like 192.168.1.30.")).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
    }
}
