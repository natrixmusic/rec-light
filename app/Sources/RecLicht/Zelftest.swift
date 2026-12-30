import AppKit
import Foundation
import Kern
import ServiceManagement

/// Zet alles klaar zoals de knop dat doet en vertelt wat er op zijn plaats staat. Voor de proef op de bouwserver.
@MainActor enum Zelftest {
    static func start() {
        do { print("klaargezet: \(try Inrichten.zetKlaar() ? "ja" : "enkel de plugin")") } catch { print("klaargezet: NEE, \(error.localizedDescription)") }
        print("bibliotheek: \(Inrichten.bibliotheek()?.path ?? "geen")")
        print("script: \(Inrichten.scriptStaat ?? "geen")")
        print("plugin: \(Inrichten.pluginStaat)")
        do { try SMAppService.mainApp.register(); print("start mee: \(SMAppService.mainApp.status.rawValue)") } catch { print("start mee: FOUT \(error.localizedDescription)") }
        try? SMAppService.mainApp.unregister()
    }
}
