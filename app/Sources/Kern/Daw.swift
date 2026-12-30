// De muziekprogramma's die Rec-licht kent, en wat je er een keer in moet kiezen.
import Foundation

public struct Daw: Equatable, Sendable, Identifiable {
    /// Hoe hoort Rec-licht dat er opgenomen wordt? Met een script in Live, als bedieningspaneel (Mackie Control of HUI), of enkel via de plugin.
    public enum Via: Sendable { case script, mackie, hui, plugin }
    public let naam: String, via: Via
    let ids: [String], namen: [String] // begin van de bundel-ID, en namen in kleine letters
    private let engels: String, nederlands: String
    public var id: String { naam }
    /// Wat je er één keer in moet kiezen.
    public var stap: String { nl(nederlands, en: engels) }

    init(_ naam: String, _ via: Via, ids: [String] = [], ook: [String] = [], en: String, nl: String) {
        self.naam = naam; self.via = via; self.ids = ids; engels = en; nederlands = nl
        namen = [naam.lowercased()] + ook
    }

    public static let live = Daw("Ableton Live", .script, ids: ["com.ableton.live"],
        en: "Restart Live. Then choose **RecLicht** once under Settings, Tempo & MIDI, Control Surface.",
        nl: "Start Live opnieuw. Kies daarna één keer **RecLicht** bij Settings, Tempo & MIDI, Control Surface.")

    public static let alle: [Daw] = [
        live,
        Daw("Logic Pro", .mackie, ids: ["com.apple.logic"], ook: ["logic", "apple logic"],
            en: "Restart Logic, it finds Rec-licht by itself. If not: Control Surfaces, Setup, New, Install, **Mackie Control**. Choose **Rec-licht** as output and input.",
            nl: "Start Logic opnieuw, het vindt Rec-licht vanzelf. Zo niet: Control Surfaces, Setup, New, Install, **Mackie Control**. Kies **Rec-licht** als output en input."),
        Daw("Pro Tools", .hui, ids: ["com.avid.protools"], ook: ["protools"],
            en: "Setup, Peripherals, MIDI Controllers: choose type **HUI**, and **Rec-licht HUI** for Receive From and Send To.",
            nl: "Setup, Peripherals, MIDI Controllers: kies type **HUI**, en **Rec-licht HUI** bij Receive From en Send To."),
        Daw("Cubase", .mackie, ids: ["com.steinberg.cubase"], ook: ["steinberg cubase"],
            en: "Studio, Studio Setup, plus, **Mackie Control**. From Cubase 16: Settings, External Devices. Choose **Rec-licht** as MIDI input and output.",
            nl: "Studio, Studio Setup, plus, **Mackie Control**. Vanaf Cubase 16: Settings, External Devices. Kies **Rec-licht** als MIDI-input en output."),
        Daw("Nuendo", .mackie, ids: ["com.steinberg.nuendo"], ook: ["steinberg nuendo"],
            en: "Studio, Studio Setup, plus, **Mackie Control**. Choose **Rec-licht** as MIDI input and output.",
            nl: "Studio, Studio Setup, plus, **Mackie Control**. Kies **Rec-licht** als MIDI-input en output."),
        Daw("Studio One", .mackie, ids: ["com.presonus.studioone"], ook: ["fender studio pro", "studio pro"],
            en: "Settings, External Devices, Add, **Mackie**, **Control**. Choose **Rec-licht** for Receive From and Send To.",
            nl: "Settings, External Devices, Add, **Mackie**, **Control**. Kies **Rec-licht** bij Receive From en Send To."),
        Daw("Reaper", .mackie, ids: ["com.cockos.reaper"],
            en: "Settings, Control/OSC/web, Add, **Mackie Control Universal**. Choose **Rec-licht** as MIDI input and output.",
            nl: "Settings, Control/OSC/web, Add, **Mackie Control Universal**. Kies **Rec-licht** als MIDI-input en output."),
        Daw("Bitwig Studio", .mackie, ids: ["com.bitwig"],
            en: "Settings, Controllers, Add, **Mackie**, **MCU Pro**. Choose **Rec-licht** as input and output.",
            nl: "Settings, Controllers, Add, **Mackie**, **MCU Pro**. Kies **Rec-licht** als input en output."),
        Daw("FL Studio", .mackie, ids: ["com.image-line.flstudio"], ook: ["fruityloops", "osxfl"],
            en: "Options, MIDI Settings: enable **Rec-licht** as output and as input, with the same port number. Controller type: **Mackie Control Universal**.",
            nl: "Options, MIDI Settings: zet **Rec-licht** aan als output en als input, met hetzelfde poortnummer. Controller type: **Mackie Control Universal**."),
        Daw("Digital Performer", .mackie, ids: ["com.motu.digitalperformer"], ook: ["digitalperformer"],
            en: "Setup, Control Surface Setup: choose **Mackie Control** as driver and unit, and **Rec-licht** as port.",
            nl: "Setup, Control Surface Setup: kies **Mackie Control** als driver en unit, en **Rec-licht** als poort."),
        Daw("Reason", .mackie, ids: ["com.reasonstudios.reason", "se.propellerheads.reason"],
            en: "Settings, MIDI, Add manually: **Mackie**, **Control**. Choose **Rec-licht** as input and output.",
            nl: "Settings, MIDI, Add manually: **Mackie**, **Control**. Kies **Rec-licht** als input en output."),
        Daw("LUNA", .mackie, ids: ["com.uaudio.luna"],
            en: "Settings, Controllers: choose **Rec-licht** as input and as output device.",
            nl: "Settings, Controllers: kies **Rec-licht** als input en als output."),
        Daw("Ardour", .mackie, ids: ["org.ardour"],
            en: "Preferences, Control Surfaces: enable **Mackie** and choose **Rec-licht** to send and receive.",
            nl: "Preferences, Control Surfaces: zet **Mackie** aan en kies **Rec-licht** om te zenden en te ontvangen."),
        Daw("Mixbus", .mackie, ids: ["com.harrison"], ook: ["mixbus32c"],
            en: "Preferences, Control Surfaces: enable **Mackie** and choose **Rec-licht** to send and receive.",
            nl: "Preferences, Control Surfaces: zet **Mackie** aan en kies **Rec-licht** om te zenden en te ontvangen."),
        Daw("Waveform", .mackie, ids: ["com.tracktion"], ook: ["tracktion waveform", "tracktion"],
            en: "Settings, Control Surfaces: choose **Mackie Control Universal** with **Rec-licht** as port.",
            nl: "Settings, Control Surfaces: kies **Mackie Control Universal** met **Rec-licht** als poort."),
        Daw("GarageBand", .plugin, ids: ["com.apple.garageband"], ook: ["apple garageband"],
            en: "Put the plugin **Rec-licht** on your master track, under Audio Units, Natrix. We don't know yet if GarageBand tells its plugins that it is recording.",
            nl: "Zet de plugin **Rec-licht** op je masterspoor, bij Audio Units, Natrix. Of GarageBand aan zijn plugins vertelt dat het opneemt, weten we nog niet."),
    ]

    /// Welk programma is dit? Eerst de ID, dan de naam, met of zonder versie erachter: "Cubase Elements 14", "Ardour8".
    public static func herken(id: String?, naam: String?) -> Daw? {
        if let i = id?.lowercased(), let d = alle.first(where: { $0.ids.contains { i.hasPrefix($0) } }) { return d }
        guard let n = naam?.lowercased() else { return nil }
        return alle.first { d in d.namen.contains { n == $0 || (n.hasPrefix($0) && isVersie(n.dropFirst($0.count))) } }
    }
    private static let versies: Set<Substring> = ["pro", "le", "ai", "lite", "elements", "artist", "suite", "standard", "intro", "free", "producer", "unlimited", "ultimate", "essentials", "prime", "x", "trial", "demo", "beta"]
    private static func isVersie(_ rest: Substring) -> Bool {
        guard rest.first == " " || rest.first!.isNumber else { return false }
        return rest.split(separator: " ").allSatisfy { $0.first!.isNumber || versies.contains($0) }
    }
}

/// Hoe staat het met een muziekprogramma?
public enum DawStand: Sendable {
    case gekoppeld, dicht, start, los
    /// Wie ooit gekoppeld was, moet na een herstart niets meer kiezen. Pas als het programma een minuut open staat zonder teken van leven, klopt er iets niet.
    public init(leeft: Bool, ooit: Bool, klaar: Bool = true, open: Double?) {
        self = leeft ? .gekoppeld : !ooit || !klaar ? .los : open == nil ? .dicht : open! < 60 ? .start : .los
    }
}
