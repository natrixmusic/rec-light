import AppKit
import Kern
import SwiftUI

extension Color {
    init(_ h: UInt32) { self.init(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
}

/// Het bord dat in een studio boven de deur hangt.
struct RecBord: View {
    let aan: Bool, zegt: String
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LinearGradient(colors: [Color(0x4A5058), Color(0x2A2E34)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(RadialGradient(colors: aan ? [Color(0xFF6A55), Color(0xE3291D)] : [Color(0x47130F), Color(0x330C0A)], center: .center, startRadius: 0, endRadius: 150))
                .overlay(alignment: .top) { LinearGradient(colors: [.white.opacity(aan ? 0.18 : 0.10), .clear], startPoint: .top, endPoint: .bottom).frame(height: 40).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)) }
                .padding(8)
            Text("REC").font(.system(size: 54, weight: .bold)).foregroundStyle(aan ? .white : Color(0x8A3A34))
        }
        .frame(height: 104)
        .shadow(color: Color(0xFF2A1F).opacity(aan ? 0.6 : 0), radius: 16)
        .animation(.easeOut(duration: 0.25), value: aan)
        .accessibilityElement()
        .accessibilityLabel(zegt)
    }
}

struct Regel<Rechts: View>: View {
    let kleur: Color, naam: String, stand: String
    @ViewBuilder var rechts: Rechts
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(kleur).frame(width: 9, height: 9).accessibilityHidden(true)
            Text(naam)
            Spacer(minLength: 8)
            Text(stand).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            rechts
        }
        .accessibilityElement(children: .combine)
    }
}
extension Regel where Rechts == EmptyView { init(kleur: Color, naam: String, stand: String) { self.init(kleur: kleur, naam: naam, stand: stand) { EmptyView() } } }

struct Paneel: View {
    @ObservedObject var model: Model
    @State private var adres = ""
    @State private var erbij = false // kies je er nog lampen bij?
    @FocusState private var typt: Bool
    private let losVanSchijf: Bool
    private static let versie = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    init(model: Model, losVanSchijf: Bool = Inrichten.nogNietGeinstalleerd) { self.model = model; self.losVanSchijf = losVanSchijf }

    private var titel: String {
        switch model.waar {
        case .arrangement: nl("Opname in Arrangement", en: "Recording in Arrangement")
        case .session: nl("Opname in Session", en: "Recording in Session")
        case .daw, .midi: model.wie.map { nl("Opname in \($0)", en: "Recording in \($0)") } ?? (model.waar == .daw ? nl("Opname bezig", en: "Recording") : nl("Opname via MIDI", en: "Recording via MIDI"))
        case .hand: nl("Rood met de hand", en: "Red by hand")
        case .niets: model.stap == .klaar ? nl("Klaar voor opname", en: "Ready to record") : nl("Bijna klaar", en: "Almost ready")
        }
    }
    private var uitleg: String {
        if model.waar != .niets { return model.stil.map { nl("\($0.toestel) antwoordt niet", en: "\($0.toestel) does not answer") } ?? nl("Je lampen zijn rood", en: "Your lights are red") }
        if model.stap != .klaar { return nl("Nog even instellen", en: "A few steps to go") }
        return nl("Wordt vanzelf rood bij een opname", en: "Turns red when you record")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RecBord(aan: model.waar != .niets, zegt: model.waar != .niets ? nl("Rood: opname bezig", en: "Red: recording") : nl("Uit", en: "Off"))
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).font(.system(size: 15, weight: .semibold))
                    Text(uitleg).font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                switch model.waar {
                case .niets: Button(nl("Rood zetten", en: "Turn red")) { model.wissel() }
                case .hand, .midi: Button(nl("Uitzetten", en: "Turn off")) { model.wissel() }
                default: EmptyView() // stopt vanzelf met de opname
                }
            }
            if losVanSchijf { kader(nl("Sleep Rec-licht eerst naar de map Programma's en open hem daar.", en: "First drag Rec-licht to the Applications folder and open it there.")) }
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                if model.stap == .weg { kiesWeg }
                ForEach(model.wegen, id: \.self) { w in switch w { case .hue: hue; case .matter: matter; case .ha: thuis } }
                if model.stap == .klaar, model.wegen.count < Weg.allCases.count, !model.kiest { nogLampen }
                programmas
                Regel(kleur: model.midiKlaar ? .green : .gray, naam: "MIDI", stand: model.leert ? nl("Druk op je knop…", en: "Press your button…") : model.regel?.tekst ?? nl("Poort “Rec-licht”", en: "Port “Rec-licht”")) {
                    Button(model.leert ? "Stop" : model.regel == nil ? nl("Leer", en: "Learn") : nl("Wis", en: "Clear")) { model.regel == nil || model.leert ? model.leer() : model.vergeetMidi() }.controlSize(.small)
                }
                if let r = model.regel { Toggle(nl("Elke druk zet hem om", en: "Each press toggles"), isOn: Binding(get: { r.wissel }, set: { model.zetWissel($0) })).toggleStyle(.checkbox).padding(.leading, 17) }
            }
            if let m = model.melding { Text(m).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Divider()
            if model.vraagOpstarten {
                kader(nl("Alles staat klaar. Moet Rec-licht voortaan vanzelf mee opstarten met je Mac?", en: "All set. Should Rec-licht open by itself when you log in to your Mac?")) {
                    Button(nl("Ja", en: "Yes")) { model.zetStartMee(true) }.buttonStyle(.borderedProminent)
                    Button(nl("Nee", en: "No")) { model.zetStartMee(false) }
                }
            }
            VStack(spacing: 8) {
                HStack {
                    Text(nl("Taal", en: "Language"))
                    Spacer()
                    Picker(nl("Taal", en: "Language"), selection: Binding(get: { model.inst.spreekt }, set: { model.zetTaal($0) })) { ForEach(Taal.allCases, id: \.self) { Text($0.naam).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                HStack {
                    Toggle(nl("Start vanzelf mee op", en: "Open at login"), isOn: Binding(get: { model.startMee }, set: { model.zetStartMee($0) })).toggleStyle(.checkbox)
                    Spacer()
                    Button(nl("Stop", en: "Quit")) { NSApplication.shared.terminate(nil) }.help(nl("Sluit Rec-licht helemaal", en: "Quits Rec-licht completely"))
                }
                HStack {
                    Link(nl("Handleiding", en: "Manual"), destination: handleiding)
                    Spacer()
                    Text(nl("Versie ", en: "Version ") + Self.versie).foregroundStyle(.tertiary)
                }.font(.caption)
            }
        }
        .padding(16)
        .frame(width: 330)
        .onAppear { adres = model.inst.adres }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in model.kijkScript(); model.kijkLampen() } // telkens je het paneel opent
        .onChange(of: model.inst.adres) { _, n in adres = n }
    }

    private var kiesWeg: some View {
        stap(nl("Waarmee bedien je je lampen? Lampen van andere merken werken met Matter of met Home Assistant.", en: "How do you control your lights? Lights of other brands work with Matter or with Home Assistant.")) {
            ForEach(Weg.allCases, id: \.self) { w in Button(w.naam) { model.voegToe(w) }.buttonStyle(.borderedProminent) }
        }
    }
    @ViewBuilder private var nogLampen: some View {
        if erbij {
            kader(nl("Waarmee bedien je die andere lampen?", en: "How do you control those other lights?")) {
                ForEach(Weg.allCases.filter { !model.wegen.contains($0) }, id: \.self) { w in Button(w.naam) { erbij = false; model.voegToe(w) } }
                Button(nl("Terug", en: "Back")) { erbij = false }.buttonStyle(.link)
            }
        } else {
            Button(nl("Voeg andere lampen toe", en: "Add other lights")) { erbij = true }.buttonStyle(.link).font(.callout).padding(.leading, 17)
        }
    }
    /// Terug naar de keuze bij de eerste keer, of een van de twee weer weghalen.
    @ViewBuilder func weg(_ w: Weg) -> some View {
        if model.stap == .adres { Button(nl("Terug", en: "Back")) { model.verwijder(w) } }
        else if model.wegen.count > 1 { Button(nl("Verwijder", en: "Remove")) { model.verwijder(w) } }
    }

    @ViewBuilder private var thuis: some View {
        Regel(kleur: model.thuis == nil ? .gray : model.thuis! ? .green : .red, naam: "Home Assistant", stand: model.thuis == nil ? nl("Zoeken…", en: "Looking…") : model.thuis! ? nl("Bereikbaar", en: "Connected") : nl("Antwoordt niet", en: "No answer"))
        HStack {
            Text(nl("IP-adres", en: "IP address"))
            TextField("192.168.1.20", text: $adres).textFieldStyle(.roundedBorder).focused($typt).onSubmit { model.zetAdres(adres) }
                .onChange(of: typt) { _, nu in if !nu, adres != model.inst.adres { model.zetAdres(adres) } }
                .accessibilityLabel(nl("Intern IP-adres van Home Assistant", en: "Internal IP address of Home Assistant"))
            weg(.ha)
        }.padding(.leading, 17)
        switch model.haStap {
        case .adres:
            stap(nl("Plak of typ hierboven het interne IP-adres van je Home Assistant en druk op Enter. Je vindt het in Home Assistant bij Instellingen, Systeem, Netwerk, onder **Lokaal netwerk**.", en: "Paste or type the internal IP address of your Home Assistant above and press Return. You find it in Home Assistant under Settings, System, Network, at **Local network**."),
                 nl("Vraagt je Mac of Rec-licht apparaten op je netwerk mag zoeken? Kies dan Sta toe.", en: "Does your Mac ask if Rec-licht may find devices on your network? Choose Allow."))
        case .lampen:
            if model.lampenOpen {
                stap(nl("Kies je lampen in je browser en bewaar. Test daarna met **Rood zetten** hierboven. Worden ze rood?", en: "Choose your lights in your browser and save. Then test with **Turn red** above. Do they turn red?")) {
                    Button(nl("Ja, dat werkt", en: "Yes, that works")) { model.lampenKlaar() }.buttonStyle(.borderedProminent)
                    Button(nl("Open opnieuw", en: "Open again")) { model.kiesLampen() }
                }
            } else {
                stap(nl("Kies in Home Assistant welke lampen rood worden. Deze knop opent die pagina in je browser.", en: "Choose in Home Assistant which lights turn red. This button opens that page in your browser.")) {
                    Button(nl("Kies mijn lampen", en: "Choose my lights")) { model.kiesLampen() }.buttonStyle(.borderedProminent)
                    Button(nl("Al gedaan", en: "Already done")) { model.lampenKlaar() }
                }
            }
        default:
            if model.thuis == false {
                kader(nl("Kijk het IP-adres na. Staat Rec-licht aan bij Privacy en beveiliging, Lokaal netwerk?", en: "Check the IP address. Is Rec-licht turned on under Privacy & Security, Local Network?")) {
                    Button(nl("Probeer opnieuw", en: "Try again")) { model.kijkThuis() }
                }
            }
        }
    }

    /// Welke muziekprogramma's staan er open, en wat moet je er nog kiezen?
    @ViewBuilder private var programmas: some View {
        ForEach(model.rijen) { r in
            let oud = r.daw.via == .script && model.scriptOud
            Regel(kleur: oud ? .orange : r.stand == .gekoppeld ? .green : .gray, naam: r.daw.naam, stand: stand(r, oud))
            if oud || model.stap == .daw || model.stap == .klaar { hulp(r, oud) }
        }
        if model.rijen.isEmpty {
            Regel(kleur: .gray, naam: "DAW", stand: nl("Geen open", en: "None open"))
            if model.stap == .daw {
                if model.pluginKlaar {
                    stap(nl("Open je muziekprogramma. Dan zie je hier wat je er één keer moet kiezen.", en: "Open your music software. Then you see here what to choose in it, just once.")) {
                        Button(nl("Overslaan", en: "Skip")) { model.zonderDaw() }
                    }
                } else {
                    stap(nl("Deze knop zet de plugin klaar voor je muziekprogramma.", en: "This button installs the plugin for your music software.")) {
                        Button(nl("Zet de plugin klaar", en: "Install the plugin")) { model.koppel() }.buttonStyle(.borderedProminent)
                        Button(nl("Overslaan", en: "Skip")) { model.zonderDaw() }
                    }
                }
            }
        }
    }
    private func stand(_ r: DawRij, _ oud: Bool) -> String {
        switch r.stand {
        case .gekoppeld: oud ? nl("Oude versie", en: "Old version") : nl("Gekoppeld", en: "Connected")
        case .dicht: nl("Staat niet open", en: "Not open")
        case .start: nl("Start op…", en: "Starting…")
        case .los: nl("Niet gekoppeld", en: "Not connected")
        }
    }
    @ViewBuilder private func hulp(_ r: DawRij, _ oud: Bool) -> some View {
        let naam = r.daw.naam
        if oud {
            if model.scriptVers { kader(nl("Er staat een nieuwe versie klaar. Start Live een keer opnieuw.", en: "A new version is in place. Restart Live once.")) }
            else { kader(nl("Er is een nieuwe versie. Zet ze klaar en start Live opnieuw.", en: "There is a new version. Install it and restart Live.")) { Button(nl("Bijwerken", en: "Update")) { model.koppel() }.buttonStyle(.borderedProminent) } }
        } else if r.stand == .los {
            if r.daw.via == .script {
                if !model.scriptKlaar {
                    stap(nl("Deze knop zet het script en de plugin klaar voor Live.", en: "This button installs the script and the plugin for Live.")) {
                        Button(nl("Koppel met Ableton Live", en: "Connect Ableton Live")) { model.koppel() }.buttonStyle(.borderedProminent)
                    }
                } else if model.netGekoppeld { stap(r.daw.stap) }
                else { stap(r.daw.stap) { Button(nl("Opnieuw klaarzetten", en: "Install again")) { model.koppel() } } }
            } else if r.ooit {
                kader(nl("Start \(naam) opnieuw terwijl Rec-licht open staat.", en: "Restart \(naam) while Rec-licht is open.")) { Button(nl("Toon de stappen", en: "Show the steps")) { model.vergeet(r.daw) } }
            } else {
                stap(r.daw.stap + (r.daw.via == .mackie && model.pluginKlaar ? nl(" Of zet de plugin **Rec-licht** op je masterspoor.", en: " Or put the plugin **Rec-licht** on your master track.") : ""))
            }
        }
    }

    // Een kader met wat je nu moet doen. Bij de eerste keer staat erboven bij de hoeveelste stap dat is.
    private var stapKop: String? { model.stap == .klaar ? nil : nl("Stap \(model.stap.nummer) van 3", en: "Step \(model.stap.nummer) of 3") }
    func stap(_ tekst: String, _ extra: String? = nil) -> some View { vak { woorden(tekst, extra, stapKop) } }
    func stap<K: View>(_ tekst: String, @ViewBuilder _ knoppen: () -> K) -> some View {
        let k = knoppen()
        return vak { woorden(tekst, nil, stapKop); HStack(spacing: 8) { k } }
    }
    func stap<K: View>(_ tekst: String, _ extra: String?, @ViewBuilder _ onder: () -> K) -> some View {
        let k = onder()
        return vak { woorden(tekst, extra, stapKop); k }
    }
    func kader(_ tekst: String) -> some View { vak { woorden(tekst, nil, nil) } }
    func kader<K: View>(_ tekst: String, @ViewBuilder _ knoppen: () -> K) -> some View {
        let k = knoppen()
        return vak { woorden(tekst, nil, nil); HStack(spacing: 8) { k } }
    }
    @ViewBuilder private func woorden(_ tekst: String, _ extra: String?, _ kop: String?) -> some View {
        if let kop { Text(kop).font(.callout.weight(.semibold)) }
        Text(LocalizedStringKey(tekst)).font(.callout).fixedSize(horizontal: false, vertical: true)
        if let extra { Text(extra).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
    private func vak<I: View>(@ViewBuilder _ inhoud: () -> I) -> some View {
        VStack(alignment: .leading, spacing: 8, content: inhoud)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
