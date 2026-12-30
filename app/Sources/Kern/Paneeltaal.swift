// Rec-licht doet zich voor als een bedieningspaneel. Een DAW stuurt daar lampjes naartoe, ook dat van Record.
import Foundation

/// Mackie Control, de taal van bijna elke DAW. Enkel de begroeting: de lampjes staan in MidiOpname.
public enum Mackie {
    private static let kop: [UInt8] = [0xF0, 0x00, 0x00, 0x66, 0x14], nummer = Array("RECLICH".utf8) // een serienummer telt 7 tekens
    /// Zo meldt een echt paneel zich als je het aanzet.
    public static let hallo = kop + [0x01] + nummer + [0x11, 0x22, 0x33, 0x44, 0xF7]
    /// Een DAW vraagt "wie is daar?". Met dit antwoord zet Logic het paneel vanzelf klaar. `s` is een SysEx zonder F0 en F7.
    public static func antwoord(_ s: [UInt8]) -> [UInt8]? {
        guard s.count >= 5, Array(s[0..<4]) == Array(kop.dropFirst()) else { return nil }
        switch s[4] {
        case 0x00: return hallo
        case 0x02: return kop + [0x03] + nummer + [0xF7]
        case 0x13: return kop + [0x14] + Array("V1.02".utf8) + [0xF7]
        default: return nil
        }
    }
}

/// HUI, de taal van Pro Tools. Elk lampje heeft een zone en een poort: zone 0E is het transport, poort 3 is Stop en poort 5 Record.
public struct Hui: Sendable {
    /// Een knipperend lampje betekent: klaar om op te nemen. Pas als het zo lang blijft branden, loopt de opname echt.
    public static let vast = 0.8
    private var zone = -1, stil = false, sinds: Double?
    public init() {}
    /// Geeft wat we moeten antwoorden. Pro Tools vraagt elke seconde of het paneel er nog is, en geeft het anders op.
    public mutating func verwerk(_ b: MidiBericht, nu: Double) -> [UInt8]? {
        switch b {
        case .noot(kanaal: 0, nummer: 0, kracht: 0): return [0x90, 0x00, 0x7F]
        case let .regelaar(kanaal: 0, nummer: 0x0C, waarde: z): zone = z
        case let .regelaar(kanaal: 0, nummer: 0x2C, waarde: w) where zone == 0x0E:
            let aan = w & 0x40 != 0
            if w & 0x0F == 3 { stil = aan }
            if w & 0x0F == 5 { sinds = aan ? sinds ?? nu : nil }
        default: break
        }
        return nil
    }
    public func opname(_ nu: Double) -> Bool { !stil && sinds.map { nu - $0 >= Self.vast } ?? false }
    /// Het lampje ging net aan: straks weten we of het blijft branden.
    public func wacht(_ nu: Double) -> Bool { !stil && sinds != nil && !opname(nu) }
    public mutating func leeg() { sinds = nil }
}
