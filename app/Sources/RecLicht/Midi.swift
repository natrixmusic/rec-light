import CoreMIDI
import Foundation
import Kern

/// Rec-licht doet zich voor als twee bedieningspanelen: "Rec-licht" (Mackie Control, voor bijna elke DAW) en "Rec-licht HUI" (voor Pro Tools).
/// Een DAW stuurt daar haar lampjes naartoe. Is er een commando aangeleerd, dan luistert dit ook naar je MIDI-toestellen.
@MainActor final class Midi {
    enum Van: Hashable { case mackie, hui, toestel(MIDIEndpointRef) }
    private var klant = MIDIClientRef(), ingang = MIDIPortRef()
    private var bronnen: [Van: MIDIEndpointRef] = [:] // langs hier antwoorden we aan de DAW
    private var lezers: [Van: MidiLezer] = [:], verbonden: Set<MIDIEndpointRef> = []
    private let hoor: @MainActor (MidiBericht, Van) -> Void
    private(set) var klaar = false
    var toestellen = false { didSet { if toestellen != oldValue { koppel() } } } // enkel aan als er een commando geleerd is of wordt

    init(hoor: @escaping @MainActor (MidiBericht, Van) -> Void) { self.hoor = hoor }

    func begin() {
        guard MIDIClientCreateWithBlock("Rec-licht" as CFString, &klant, { @Sendable [weak self] m in
            guard m.pointee.messageID == .msgSetupChanged, let self else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.koppel() } }
        }) == noErr else { return }
        klaar = paneel(.mackie, "Rec-licht", 0x5265634C) // vaste nummers: een DAW onthoudt daarmee de poort
        _ = paneel(.hui, "Rec-licht HUI", 0x52656348)
        MIDIInputPortCreateWithBlock(klant, "Rec-licht luistert" as CFString, &ingang) { @Sendable [weak self] lijst, ref in
            guard let self, let ref else { return }
            let b = Midi.bytes(lijst), e = MIDIEndpointRef(UInt(bitPattern: ref))
            DispatchQueue.main.async { MainActor.assumeIsolated { self.verwerk(b, .toestel(e)) } }
        }
        koppel()
    }

    private func paneel(_ van: Van, _ naam: String, _ nummer: Int32) -> Bool {
        var in_ = MIDIEndpointRef(), uit = MIDIEndpointRef()
        let a = MIDIDestinationCreateWithBlock(klant, naam as CFString, &in_) { @Sendable [weak self] lijst, _ in
            guard let self else { return }
            let b = Midi.bytes(lijst)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.verwerk(b, van) } }
        }
        let b = MIDISourceCreate(klant, naam as CFString, &uit)
        MIDIObjectSetIntegerProperty(in_, kMIDIPropertyUniqueID, nummer)
        MIDIObjectSetIntegerProperty(uit, kMIDIPropertyUniqueID, nummer + 1)
        bronnen[van] = uit
        return a == noErr && b == noErr
    }

    private func koppel() {
        guard ingang != 0 else { return }
        let nu = toestellen ? Set((0..<MIDIGetNumberOfSources()).map(MIDIGetSource)).subtracting(bronnen.values) : [] // niet naar onszelf luisteren
        for b in verbonden.subtracting(nu) { MIDIPortDisconnectSource(ingang, b) }
        for b in nu.subtracting(verbonden) { MIDIPortConnectSource(ingang, b, UnsafeMutableRawPointer(bitPattern: UInt(b))) }
        verbonden = nu
    }

    private func verwerk(_ b: [UInt8], _ van: Van) {
        for m in lezers[van, default: MidiLezer()].voer(b) {
            if van == .mackie, case let .sysex(s) = m, let a = Mackie.antwoord(s) { stuur(a, van) }
            hoor(m, van)
        }
    }

    func stuur(_ b: [UInt8], _ van: Van) {
        guard let bron = bronnen[van], !b.isEmpty, b.count < 200 else { return }
        var l = MIDIPacketList()
        let p = MIDIPacketListInit(&l)
        _ = MIDIPacketListAdd(&l, MemoryLayout<MIDIPacketList>.size, p, mach_absolute_time(), b.count, b)
        MIDIReceived(bron, &l)
    }

    nonisolated private static func bytes(_ lijst: UnsafePointer<MIDIPacketList>) -> [UInt8] {
        lijst.unsafeSequence().flatMap { p in Array(UnsafeRawBufferPointer(start: UnsafeRawPointer(p) + MemoryLayout<MIDIPacket>.offset(of: \.data)!, count: Int(p.pointee.length))) }
    }

    func stop() { if klant != 0 { MIDIClientDispose(klant) } }
}
