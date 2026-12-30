// Echte muisklikken en toetsen, voor de proef op de bouwserver: muis <x> <y>, muis esc of muis typ <tekst> [enter]
import CoreGraphics
import Foundation
let a = Array(CommandLine.arguments.dropFirst())
func toets(_ k: CGKeyCode, _ tekst: String? = nil, _ vlag: CGEventFlags = []) {
    for neer in [true, false] {
        guard let e = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: neer) else { continue }
        e.flags = vlag
        if let u = tekst.map({ Array($0.utf16) }) { e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
        e.post(tap: .cghidEventTap)
        usleep(25_000)
    }
}
if a.count == 2, let x = Double(a[0]), let y = Double(a[1]) {
    for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap); usleep(70_000) }
} else if a.first == "typ", a.count > 1 {
    toets(0, nil, .maskCommand) // alles selecteren
    for c in a[1] { toets(0, String(c)) }
    if a.last == "enter" { toets(36) }
} else { toets(53) }
