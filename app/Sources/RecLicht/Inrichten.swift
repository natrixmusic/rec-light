import AppKit
import Darwin
import Foundation
import Kern

/// Zet de plugin (VST3 en Audio Unit) en het Ableton-script op hun plaats. Alles zit in de app zelf.
enum Inrichten {
    static let thuis = FileManager.default.homeDirectoryForCurrentUser
    static let instellingen = thuis.appending(path: "Library/Application Support/Rec-licht/instellingen.json")
    static let plugins = ["VST3/Rec-licht.vst3", "Components/Rec-licht.component"]
    static var bronScript: URL? { Bundle.main.resourceURL?.appending(path: "RecLicht") }
    private static func bron(_ p: String) -> URL? { Bundle.main.resourceURL?.appending(path: (p as NSString).lastPathComponent) }
    private static func eigen(_ p: String) -> URL { thuis.appending(path: "Library/Audio/Plug-Ins/" + p) }
    private static func systeem(_ p: String) -> URL { URL(filePath: "/Library/Audio/Plug-Ins/" + p) }

    struct Fout: LocalizedError { let errorDescription: String? }

    /// De User Library volgens de nieuwste Live, anders de gewone plaats.
    static func bibliotheek() -> URL? {
        let fm = FileManager.default, map = thuis.appending(path: "Library/Preferences/Ableton")
        let versies = ((try? fm.contentsOfDirectory(at: map, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("Live ") }
            .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        for v in versies {
            if let t = try? String(contentsOf: v.appending(path: "Library.cfg"), encoding: .utf8), let p = gebruikersBibliotheek(uitCfg: t), fm.fileExists(atPath: p) { return URL(filePath: p) }
        }
        let gewoon = thuis.appending(path: "Music/Ableton/User Library")
        return fm.fileExists(atPath: gewoon.path) ? gewoon : nil
    }
    static func script(in b: URL) -> URL { b.appending(path: "Remote Scripts/RecLicht") }

    /// Welke versie van het script staat er al? nil = geen
    static var scriptStaat: String? {
        guard let b = bibliotheek(), let t = try? String(contentsOf: script(in: b).appending(path: "rec_licht.py"), encoding: .utf8) else { return nil }
        guard let r = t.range(of: "VERSIE = '[^']*'", options: .regularExpression) else { return "1.0" }
        return String(t[r].dropFirst(10).dropLast())
    }
    static var pluginStaat: Bool { plugins.allSatisfy { p in [eigen(p), systeem(p)].contains { FileManager.default.fileExists(atPath: $0.path) } } }
    private static func versie(_ u: URL?) -> String? { u.flatMap { NSDictionary(contentsOf: $0.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String } }

    /// Staat er nog een plugin of script van een vorige versie? Dan vernieuwt de app die bij het opstarten zelf.
    static var verouderd: Bool {
        if let s = scriptStaat, ouder(s, scriptVersie) { return true }
        return plugins.contains { p in
            guard let nieuw = versie(bron(p)) else { return false }
            return [eigen(p), systeem(p)].contains { versie($0).map { ouder($0, nieuw) } ?? false }
        }
    }

    /// Staat Ableton Live op deze Mac?
    static var heeftLive: Bool { bibliotheek() != nil || FileManager.default.fileExists(atPath: thuis.appending(path: "Library/Preferences/Ableton").path) }

    /// true = ook het script voor Live. Zonder Live komt enkel de plugin op haar plaats, die werkt ook in andere programma's.
    static func zetKlaar() throws -> Bool {
        let fm = FileManager.default
        guard let bs = bronScript, fm.fileExists(atPath: bs.path), plugins.allSatisfy({ bron($0).map { fm.fileExists(atPath: $0.path) } ?? false }) else { throw Fout(errorDescription: nl("De plugin of het script ontbreekt in de app. Download de app opnieuw.", en: "The plugin or the script is missing from the app. Please download the app again.")) }
        let b = heeftLive ? bibliotheek() ?? kiesBibliotheek() : nil
        if b == nil, heeftLive { throw Fout(errorDescription: nl("Ik vind je User Library van Ableton niet. Start Live een keer en probeer opnieuw.", en: "I cannot find your Ableton User Library. Start Live once and try again.")) }
        // Staat de plugin al in de map van het systeem, dan vernieuwen we die. Anders komt hij in je eigen map: elke DAW kijkt in allebei.
        for p in plugins {
            let s = systeem(p)
            try vervang(fm.fileExists(atPath: s.path) && fm.isWritableFile(atPath: s.deletingLastPathComponent().path) ? s : eigen(p), door: bron(p)!)
        }
        guard let b else { return false }
        let s = script(in: b)
        try fm.createDirectory(at: s, withIntermediateDirectories: true)
        for f in ["__init__.py", "rec_licht.py"] { try vervang(s.appending(path: f), door: bs.appending(path: f)) }
        try? fm.removeItem(at: s.appending(path: "__pycache__"))
        return true
    }

    private static func vervang(_ doel: URL, door bron: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: doel.deletingLastPathComponent(), withIntermediateDirectories: true)
        let nieuw = doel.deletingLastPathComponent().appending(path: ".nieuw-" + doel.lastPathComponent)
        try? fm.removeItem(at: nieuw)
        try fm.copyItem(at: bron, to: nieuw)
        maakVrij(nieuw)
        if fm.fileExists(atPath: doel.path) { _ = try fm.replaceItemAt(doel, withItemAt: nieuw) } else { try fm.moveItem(at: nieuw, to: doel) }
        maakVrij(doel)
    }
    /// macOS zet op alles wat gedownload is een vlag. Je hebt de app zelf toegelaten, dus wat ze neerzet mag ook starten.
    private static func maakVrij(_ u: URL) {
        removexattr(u.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        guard let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: nil) else { return }
        for case let f as URL in e { removexattr(f.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }

    @MainActor private static func vraag() -> URL? {
        let p = NSOpenPanel()
        p.message = nl("Kies je User Library van Ableton", en: "Choose your Ableton User Library")
        p.canChooseDirectories = true
        p.canChooseFiles = false
        NSApp.activate(ignoringOtherApps: true)
        return p.runModal() == .OK ? p.url : nil
    }
    private static func kiesBibliotheek() -> URL? { Thread.isMainThread ? MainActor.assumeIsolated { vraag() } : nil }

    /// Draait de app nog vanaf de schijf waarmee ze gedownload is, of heeft macOS haar tijdelijk verplaatst?
    static var nogNietGeinstalleerd: Bool { let p = Bundle.main.bundlePath; return p.hasPrefix("/Volumes/") || p.contains("/AppTranslocation/") }
}
