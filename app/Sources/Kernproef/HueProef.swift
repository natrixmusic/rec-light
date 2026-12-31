// Proef van de Hue-kant, tegen een nagebootste bridge die even streng is als de echte.
import Foundation
import Kern

/// Een Hue Bridge in het klein. Ze weigert wat de echte ook weigert, en een lamp die uit is, luistert niet naar kleur of helderheid.
actor NepHue: HueLijn {
    typealias O = [String: Any]
    private(set) var lampen: [String: O] = [:]
    private var scenes: [String: O] = [:], getoond: [String: O]?
    var log: [String] = [], tijden: [Double] = [], druk = 0, stil = false, geenSleutel = false, traag = 0.0, tegelijk = 0, meest = 0, kieskeurig: Set<String> = []

    func lamp(_ id: String, _ o: O) { var o = o; o["id"] = id; o["owner"] = ["rid": "d" + id, "rtype": "device"]; o["metadata"] = ["name": "Lamp \(id)"]; o["type"] = "light"; lampen[id] = o }
    func scene(_ id: String, _ wie: [String: O], actief: Bool) { scenes[id] = ["id": id, "status": ["active": actief ? "dynamic_palette" : "inactive"], "actions": wie.map { ["target": ["rid": $0.key, "rtype": "light"], "action": $0.value] as O }] }
    func zet(stil: Bool? = nil, druk: Int? = nil, geenSleutel: Bool? = nil, traag: Double? = nil) { self.stil = stil ?? self.stil; self.druk = druk ?? self.druk; self.geenSleutel = geenSleutel ?? self.geenSleutel; self.traag = traag ?? self.traag }
    func maakKieskeurig(_ id: String) { kieskeurig.insert(id) }
    func weg(_ id: String) { lampen[id] = nil }
    func leeg() { log = []; tijden = []; meest = 0 }
    /// Alles van een lamp op een rij, om te vergelijken.
    func stand(_ id: String) -> String { lampen[id].map { l in l.keys.sorted().map { "\($0)=\(plat(l[$0]!))" }.joined(separator: " ") } ?? "weg" }
    private func plat(_ x: Any) -> String { x is O || x is [Any] ? String(decoding: (try? JSONSerialization.data(withJSONObject: x, options: .sortedKeys)) ?? Data(), as: UTF8.self) : "\(x)" }

    func vraag(_ methode: String, _ pad: String, _ lijf: Data?) async throws -> (Int, Data) {
        tegelijk += 1; meest = max(meest, tegelijk); defer { tegelijk -= 1 }
        log.append(methode + " " + pad.replacingOccurrences(of: "/clip/v2/resource/", with: ""))
        if methode == "PUT" { tijden.append(ProcessInfo.processInfo.systemUptime) }
        try? await Task.sleep(nanoseconds: 3_000_000)
        if stil { throw HueFout.stil }
        if druk > 0 { druk -= 1; return (429, Data()) }
        if geenSleutel { return (403, Data()) }
        let w = pad.split(separator: "/").map(String.init), soort = w[3]
        if methode == "GET" {
            switch soort {
            case "light": return antwoord(Array((getoond ?? lampen).values) + [["id": "raar"]]) // ook iets wat we niet begrijpen
            case "scene": return antwoord(Array(scenes.values))
            case "room": return antwoord([["id": "k1", "metadata": ["name": "Studio"], "children": lampen.keys.filter { $0 < "5" }.map { ["rid": "d" + $0, "rtype": "device"] }]])
            case "device": return antwoord(lampen.keys.map { ["id": "d" + $0, "metadata": ["name": "Toestel \($0)"]] })
            default: return (404, Data())
            }
        }
        let b = (lijf.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? O) ?? [:]
        if traag > 0, getoond == nil { // de bridge vertelt een tijdje nog de oude stand
            getoond = lampen
            Task { try? await Task.sleep(nanoseconds: UInt64(traag * 1e9)); getoond = nil }
        }
        if soort == "scene" {
            guard let s = scenes[w[4]], (b["recall"] as? O)?["action"] as? String == "dynamic_palette" else { return (scenes[w[4]] == nil ? 404 : 400, Data()) }
            for a in s["actions"] as! [O] { let id = (a["target"] as! O)["rid"] as! String; _ = pas(id, a["action"] as! O); if (lampen[id]!["on"] as! O)["on"] as! Bool { lampen[id]!["dynamics"] = ["status": "dynamic_palette"] } }
            return antwoord([])
        }
        guard lampen[w[4]] != nil else { return (404, Data()) }
        return pas(w[4], b) ? antwoord([["rid": w[4]]]) : (400, Data())
    }
    private func antwoord(_ l: [O]) -> (Int, Data) { (200, try! JSONSerialization.data(withJSONObject: ["errors": [], "data": l])) }
    private func pas(_ id: String, _ b: O) -> Bool {
        var l = lampen[id]!
        guard Set(b.keys).isSubset(of: ["on", "dimming", "color", "color_temperature", "gradient", "effects", "effects_v2", "dynamics"]) else { return false }
        for k in b.keys where l[k] == nil { return false } // dat kan deze lamp niet
        if kieskeurig.contains(id), b.count > 1 { return false } // neemt enkel losse stukjes aan
        if let a = (b["on"] as? O)?["on"] as? Bool { l["on"] = ["on": a] }
        func xy(_ o: Any?) -> O? { guard let p = (o as? O)?["xy"] as? [String: Double], let x = p["x"], let y = p["y"], (0...1).contains(x), (0...1).contains(y) else { return nil }; return p }
        let aan = (l["on"] as! O)["on"] as! Bool
        if let d = b["dimming"] as? O { guard let s = (d["brightness"] as? NSNumber)?.doubleValue, s > 0, s <= 100 else { return false }; if aan { l["dimming"] = ["brightness": s] } }
        func kleur(_ p: O) { var c = l["color"] as! O; c["xy"] = p; l["color"] = c; if l["color_temperature"] != nil { l["color_temperature"] = ["mirek": NSNull(), "mirek_valid": false] }; if l["gradient"] != nil { l["gradient"] = ["points": [Any](), "mode": "interpolated_palette", "points_capable": 5] }; if l["dynamics"] != nil { l["dynamics"] = ["status": "none"] } }
        if b["color"] != nil { guard let p = xy(b["color"]) else { return false }; if aan { kleur(p) } }
        if let t = b["color_temperature"] as? O { guard let m = t["mirek"] as? Int, (50...1000).contains(m) else { return false }; if aan { if l["color"] != nil { kleur(["x": 0.4, "y": 0.4]) }; l["color_temperature"] = ["mirek": m, "mirek_valid": true] } }
        if let g = b["gradient"] as? O {
            guard let p = g["points"] as? [O], (2...5).contains(p.count) else { return false }
            let punten = p.compactMap { xy($0["color"]) }
            guard punten.count == p.count, ["interpolated_palette", "interpolated_palette_mirrored", "random_pixelated"].contains(g["mode"] as? String ?? "interpolated_palette") else { return false }
            if aan { kleur(punten[0]); l["gradient"] = ["points": punten.map { ["color": ["xy": $0]] }, "mode": g["mode"] as? String ?? "interpolated_palette", "points_capable": 5] as O }
        }
        if let e = b["effects"] as? O { guard let n = e["effect"] as? String else { return false }; l["effects"] = ["status": n] }
        if let e = (b["effects_v2"] as? O)?["action"] as? O {
            guard let n = e["effect"] as? String else { return false }
            var s: O = ["effect": n]
            if var p = e["parameters"] as? O { if let c = p["color"] { guard xy(c) != nil else { return false } }; if let t = p["color_temperature"] as? O { p["color_temperature"] = ["mirek": t["mirek"]!, "mirek_valid": true] }; s["parameters"] = p }
            l["effects_v2"] = ["status": s]; if l["effects"] != nil { l["effects"] = ["status": n] }
        }
        lampen[id] = l
        return true
    }
}

func hueProef() async {
    let map = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("rec-hue-\(getpid())")
    let gamut: [String: Any] = ["red": ["x": 0.6915, "y": 0.3083], "green": ["x": 0.17, "y": 0.7], "blue": ["x": 0.1532, "y": 0.0475]]
    func xy(_ x: Double, _ y: Double) -> [String: Any] { ["xy": ["x": x, "y": y]] }
    func kleur(_ x: Double, _ y: Double) -> [String: Any] { var c = xy(x, y); c["gamut"] = gamut; return c }
    let geenWit: [String: Any] = ["mirek": NSNull(), "mirek_valid": false], rust: [String: Any] = ["status": "none"]
    func aan(_ a: Bool) -> [String: Any] { ["on": a] }

    let h = NepHue(), brug = HueBridge(h, tussen: 0.02)
    await h.lamp("1", ["on": aan(true), "dimming": ["brightness": 42.5], "color": kleur(0.2, 0.15), "color_temperature": geenWit, "dynamics": rust, "effects": ["status": "no_effect"]])
    await h.lamp("2", ["on": aan(true), "dimming": ["brightness": 80.0], "color": kleur(0.4, 0.4), "color_temperature": ["mirek": 366, "mirek_valid": true], "dynamics": rust])
    await h.lamp("3", ["on": aan(false), "dimming": ["brightness": 10.0], "color": kleur(0.3, 0.6), "color_temperature": geenWit, "dynamics": rust])
    await h.lamp("4", ["on": aan(false), "dimming": ["brightness": 55.0]])       // enkel wit
    await h.lamp("5", ["on": aan(false)])                                        // een slimme stekker
    await h.lamp("6", ["on": aan(true), "dimming": ["brightness": 30.0], "color": kleur(0.5, 0.4), "color_temperature": geenWit, "dynamics": rust, "gradient": ["points": [["color": xy(0.5, 0.4)], ["color": xy(0.2, 0.2)], ["color": xy(0.3, 0.5)]], "mode": "random_pixelated", "points_capable": 5] as [String: Any]])
    await h.lamp("7", ["on": aan(true), "dimming": ["brightness": 25.0], "color": kleur(0.55, 0.41), "color_temperature": geenWit, "dynamics": rust, "effects": ["status": "candle"]])
    await h.lamp("8", ["on": aan(true), "dimming": ["brightness": 25.0], "color": kleur(0.55, 0.41), "color_temperature": geenWit, "dynamics": rust, "effects": ["status": "cosmos"], "effects_v2": ["status": ["effect": "cosmos", "parameters": ["color": xy(0.25, 0.1), "speed": 0.7]]] as [String: Any]])
    await h.lamp("9", ["on": aan(true), "dimming": ["brightness": 90.0], "color": kleur(0.3, 0.3), "color_temperature": geenWit, "dynamics": ["status": "dynamic_palette"]])
    await h.lamp("a", ["on": aan(true), "dimming": ["brightness": 90.0], "color": kleur(0.3, 0.3), "color_temperature": geenWit, "dynamics": ["status": "dynamic_palette"]])
    func meedoen(_ x: Double, _ y: Double) -> [String: Any] { ["on": aan(true), "dimming": ["brightness": 90.0], "color": xy(x, y)] }
    await h.scene("s1", ["9": meedoen(0.3, 0.3), "a": meedoen(0.3, 0.3)], actief: true)
    await h.scene("s2", ["9": meedoen(0.1, 0.3)], actief: false)
    let ids = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "a"]
    func kleurVan(_ id: String) async -> String { guard let c = (await h.lampen[id]?["color"] as? [String: Any])?["xy"] as? [String: Double] else { return "geen" }; return String(format: "%.3f %.3f", c["x"]!, c["y"]!) }
    func alles() async -> [String] { var r: [String] = []; for i in ids { r.append(await h.stand(i)) }; return r }
    func rood(_ w: [String]) async -> Bool { guard let s = try? await brug.standen(w) else { return false }; return s.count == w.count && s.values.allSatisfy(\.isRood) }
    func wacht(_ s: Double = 5, tot: () async -> Bool) async -> Bool { for _ in 0..<Int(s * 100) { if await tot() { return true }; try? await Task.sleep(nanoseconds: 10_000_000) }; return await tot() }

    // aanmelden
    t("Hue: nog niet op de knop gedrukt", HueAanmelding(Data(#"[{"error":{"type":101,"address":"/api","description":"link button not pressed"}}]"#.utf8)) == .knop)
    t("Hue: gekoppeld", HueAanmelding(Data(#"[{"success":{"username":"abc-123","clientkey":"00"}}]"#.utf8)) == .sleutel("abc-123"))
    t("Hue: iets anders", HueAanmelding(Data("<html>".utf8)) == .anders("") && HueAanmelding(Data(#"[{"error":{"type":7,"description":"x"}}]"#.utf8)) == .anders("x"))
    // welke lampen zijn er?
    let l = (try? await brug.lampen()) ?? []
    t("Hue: alle lampen met hun kamer", l.count == ids.count && l.first { $0.id == "1" } == Lamp(id: "1", naam: "Lamp 1", kamer: "Studio", kleur: true) && l.first { $0.id == "5" } == Lamp(id: "5", naam: "Lamp 5", kamer: "", kleur: false), "\(l)")
    let k = perKamer(l + [Lamp(id: "x", naam: "Lamp 10", kamer: "Studio", kleur: true), Lamp(id: "y", naam: "B", kamer: "bureau", kleur: true)])
    t("per kamer op naam, en zonder kamer achteraan", k.map(\.kamer) == ["bureau", "Studio", ""] && k[1].lampen.map(\.naam) == ["Lamp 1", "Lamp 2", "Lamp 3", "Lamp 4", "Lamp 10"], "\(k.map(\.kamer))")

    // rood en weer terug
    let blad = map.appendingPathComponent("stand.json"), voor = await alles()
    let r = Roodzetter(brug, onthoud: blad, opnieuw: 0.1, herhaal: 0.3)
    await h.leeg(); await r.zet(true, ids)
    let gelukt = await r.rond(), allesRood = await rood(ids), sterk = await h.stand("1").contains("\"brightness\":100")
    t("alle soorten lampen worden rood", gelukt && allesRood && sterk, "\(await alles())")
    let tijden = await h.tijden, meest = await h.meest
    t("met tijd ertussen, en nooit meer dan drie tegelijk", tijden.count >= ids.count && tijden.last! - tijden.first! > Double(tijden.count - 1) * 0.018 && meest <= 3, "\(meest) \(tijden)")
    t("de oude stand staat op schijf", FileManager.default.fileExists(atPath: blad.path))
    await r.zet(false, ids)
    let terug = await r.rond(), na = await alles()
    t("en ze gaan terug zoals ze stonden", terug && na == voor, zip(voor, na).filter { $0 != $1 }.map { "\n   was  \($0)\n   werd \($1)" }.joined())
    t("daarna blijft er niets op schijf", !FileManager.default.fileExists(atPath: blad.path))
    let recalls = await h.log.filter { $0 == "PUT scene/s1" }.count
    t("een bewegende scène start maar een keer opnieuw", recalls == 1, "\(recalls)")
    await r.zet(true, ["9"]); _ = await r.rond(); await r.zet(false, ["9"]); _ = await r.rond(); let v9 = await h.stand("9")
    t("en bij de volgende opname opnieuw, ook als die er meteen achter komt", v9 == voor[8], v9)

    // een lamp van die scène was met de hand uitgezet: dan mag de scène niet opnieuw starten
    try? await brug.terug("a", naar: JSONDecoder().decode(HueLicht.self, from: Data(#"{"id":"a","on":{"on":false}}"#.utf8)))
    let r5 = Roodzetter(brug, onthoud: blad); await h.leeg(); await r5.zet(true, ["9"]); _ = await r5.rond(); await r5.zet(false, ["9"]); _ = await r5.rond()
    let uitA = await h.stand("a").contains("\"on\":false"), uit9 = await kleurVan("9"), geen = await !h.log.contains("PUT scene/s1")
    t("de scène steekt geen lamp aan die iemand uitdeed", uitA && geen && uit9 == "0.300 0.300", uit9)

    // stoppen terwijl hij nog bezig is, en meteen weer beginnen, bij een bridge die even achterloopt
    let v1 = await h.stand("1"), v3 = await h.stand("3"), drie = ["1", "2", "3"]
    await h.zet(traag: 0.4)
    for _ in 0..<4 { await r.zet(true, drie); try? await Task.sleep(nanoseconds: 60_000_000); await r.zet(false, drie); try? await Task.sleep(nanoseconds: 70_000_000) }
    await r.zet(true, drie); _ = await r.rond(); let wr = await wacht { await rood(drie) }; await r.zet(false, drie); _ = await r.rond(); await h.zet(traag: 0)
    let v1b = await h.stand("1"), v3b = await h.stand("3")
    t("snel stoppen en herbeginnen: nog altijd terug naar de juiste kleur", wr && v1b == v1 && v3b == v3, "\n   \(v1)\n   \(v1b)\n   \(v3)\n   \(v3b)")
    try? await Task.sleep(nanoseconds: 450_000_000)

    // iemand zet tijdens de opname een lamp om, en vinkt een andere uit
    await r.zet(true, drie); _ = await r.rond()
    _ = try? await h.vraag("PUT", "/clip/v2/resource/light/1", Data(#"{"color":{"xy":{"x":0.2,"y":0.2}}}"#.utf8))
    let weer = await wacht { await rood(["1"]) }
    t("een lamp die iemand omzet, wordt weer rood", weer)
    let v2 = "mirek\":366"
    await r.zet(true, ["1", "3"]); _ = await r.rond(); let twee = await h.stand("2"), rest = await rood(["1", "3"])
    t("uitgevinkt tijdens een opname: die ene gaat al terug", twee.contains(v2) && rest, twee)

    // de bridge valt weg, en de app ook
    await h.zet(stil: true); await r.zet(false, ["1", "3"]); let mis = await r.rond()
    t("bridge onbereikbaar: dat lukt niet", !mis)
    await h.zet(stil: false)
    let later = await wacht { await h.stand("1") == v1 }, later3 = await wacht { await h.stand("3") == v3 }
    t("en zodra ze er weer is, gaan de lampen toch nog terug", later && later3)
    await r.zet(true, ["1"]); _ = await r.rond()
    let r2 = Roodzetter(brug, onthoud: blad, opnieuw: 0.1, herhaal: 60) // alsof de app gestopt was en opnieuw start
    let nog = await r2.moetNogTerug; await r2.zet(false, []); _ = await r2.rond(); let v1c = await h.stand("1")
    t("app gestopt tijdens een opname: bij de volgende start gaan ze terug", nog && v1c == v1, v1c)
    await r.zet(false, []); _ = await r.rond()

    // een lamp die een opdracht met alles tegelijk weigert, krijgt ze stukje voor stukje
    await h.maakKieskeurig("3"); await r.zet(true, ["3", "5"]); let kr = await r.rond(), kw = await rood(["3", "5"]); await r.zet(false, []); _ = await r.rond(); let kv = await h.stand("3"), k5 = await h.stand("5")
    t("weigert de bridge het geheel, dan lukt het stukje voor stukje", kr && kw && kv == v3 && k5.contains(#""on":false"#), kv)

    // te druk, geen toegang, en een lamp die niet meer bestaat
    await h.zet(druk: 2); let traag = await wacht { (try? await brug.standen(["1"]))?.count == 1 }; t("bridge te druk: even wachten en opnieuw", traag)
    await h.zet(geenSleutel: true); var f: HueFout?; do { _ = try await brug.standen(["1"]) } catch { f = error as? HueFout }; await h.zet(geenSleutel: false); t("geen toegang meer", f == .sleutel)
    final class Doos: @unchecked Sendable { var w: [String] = [] }
    let doos = Doos(), r3 = Roodzetter(brug, onthoud: map.appendingPathComponent("stand3.json"), opnieuw: 0.1, herhaal: 60) { doos.w.append($0 == nil ? "goed" : "fout") }
    await r3.zet(true, ["1", "4"]); _ = await r3.rond(); await h.weg("4"); await r3.zet(false, ["1", "4"]); let zonder = await r3.rond(), v1d = await h.stand("1")
    await r3.zet(false, ["1"]); _ = await r3.rond()
    t("een lamp die gewist is, houdt de rest niet tegen", zonder && v1d == v1 && doos.w == ["goed", "goed"], "\(doos.w)")
    let half = Roodzetter(brug, onthoud: map.appendingPathComponent("stand4.json"), herhaal: 60); await half.zet(true, ["1", "5"], sterkte: 40); _ = await half.rond(); let s1 = await h.stand("1"); await half.zet(false, []); _ = await half.rond()
    t("minder fel rood", s1.contains(#""brightness":40"#), s1)

    // wat we onthouden
    var kop = HueKoppeling(adres: "10.0.0.9", id: "001788FFFE23A1B2", sleutel: "geheim", vinger: "ab"); kop.lampen = [l[0]]; kop.klaar = true
    let kb = map.appendingPathComponent("hue.json"); try? bewaarGeheim(kop, kb); try? bewaarGeheim(kop, kb)
    let rechten = (try? FileManager.default.attributesOfItem(atPath: kb.path))?[.posixPermissions] as? NSNumber
    t("de koppeling staat in een bestand dat enkel jij kan lezen", HueKoppeling.lees(kb) == kop && kop.id == "001788fffe23a1b2" && rechten?.intValue == 0o600, "\(String(describing: rechten))")
    t("adres van een bridge", hueAdres(" https://192.168.1.30/ ") == "192.168.1.30" && hueAdres("192.168.1.30:8443") == "192.168.1.30:8443" && hueAdres("192.168.1.30:443/x") == "192.168.1.30" && hueAdres("hue.local") == "hue.local" && hueAdres("brug") == nil && hueAdres("a b") == nil)
    try? FileManager.default.removeItem(at: map)
}
