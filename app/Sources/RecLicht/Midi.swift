import CoreMIDI
import Foundation
import Kern

/// Een eigen MIDI-poort "Rec-licht" waar elk muziekprogramma naar kan sturen, en meeluisteren met je MIDI-toestellen voor een aangeleerd commando.
@MainActor final class Midi {
    private var klant = MIDIClientRef(), poort = MIDIEndpointRef(), ingang = MIDIPortRef()
    private var lezers: [Int: MidiLezer] = [:], verbonden: Set<MIDIEndpointRef> = []
    private let hoor: @MainActor (MidiBericht, Bool) -> Void
    private(set) var klaar = false
    var toestellen = false { didSet { if toestellen != oldValue { koppel() } } } // enkel aan als er een commando geleerd is of wordt

    init(hoor: @escaping @MainActor (MidiBericht, Bool) -> Void) { self.hoor = hoor }

    func begin() {
        guard MIDIClientCreateWithBlock("Rec-licht" as CFString, &klant, { @Sendable [weak self] m in
            guard m.pointee.messageID == .msgSetupChanged, let self else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.koppel() } }
        }) == noErr else { return }
        let eigen = MIDIDestinationCreateWithBlock(klant, "Rec-licht" as CFString, &poort) { @Sendable [weak self] lijst, _ in
            guard let self else { return }
            let b = Midi.bytes(lijst)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.verwerk(b, 0, true) } }
        }
        MIDIObjectSetIntegerProperty(poort, kMIDIPropertyUniqueID, 0x5265634C) // vast nummer: Live onthoudt de poort
        MIDIInputPortCreateWithBlock(klant, "Rec-licht luistert" as CFString, &ingang) { @Sendable [weak self] lijst, ref in
            guard let self else { return }
            let b = Midi.bytes(lijst), n = Int(bitPattern: ref)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.verwerk(b, n, false) } }
        }
        klaar = eigen == noErr
        koppel()
    }

    private func koppel() {
        guard ingang != 0 else { return }
        let nu = toestellen ? Set((0..<MIDIGetNumberOfSources()).map(MIDIGetSource)) : []
        for b in verbonden.subtracting(nu) { MIDIPortDisconnectSource(ingang, b) }
        for b in nu.subtracting(verbonden) { MIDIPortConnectSource(ingang, b, UnsafeMutableRawPointer(bitPattern: Int(b))) }
        verbonden = nu
    }

    private func verwerk(_ b: [UInt8], _ wie: Int, _ eigen: Bool) {
        for m in lezers[wie, default: MidiLezer()].voer(b) { hoor(m, eigen) }
    }

    nonisolated private static func bytes(_ lijst: UnsafePointer<MIDIPacketList>) -> [UInt8] {
        lijst.unsafeSequence().flatMap { p in Array(UnsafeRawBufferPointer(start: UnsafeRawPointer(p) + MemoryLayout<MIDIPacket>.offset(of: \.data)!, count: Int(p.pointee.length))) }
    }

    func stop() { if klant != 0 { MIDIClientDispose(klant) } }
}
