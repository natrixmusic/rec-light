// Proef van de rekenregels. Stopt met code 1 als er iets niet klopt.
import Foundation
import Kern

var fouten = 0
func t(_ n: String, _ ok: Bool, _ x: String = "") { print(ok ? "goed " : "FOUT ", n, ok ? "" : x); if !ok { fouten += 1 } }
func s(_ j: String) -> Seintje { Seintje(Data(j.utf8))! }

t("na de installatie is alles Engels", Taal.nu == .en && Instellingen().spreekt == .en && nl("ja", en: "yes") == "yes")
Taal.nu = .nl
var o = Toestand()
t("leeg: niets", o.waar(0) == .niets && o.script(0) == nil)
o.hoor(s(#"{"v":1,"van":"script","versie":"1.1","opname":true,"waar":"arrangement","ha":true}"#), nu: 10)
t("script: arrangement", o.waar(11) == .arrangement && o.script(11)?.versie == "1.1")
t("script zwijgt: na 3,5 s weg", o.waar(13.6) == .niets && o.script(13.6) == nil)
o.hoor(s(#"{"van":"script","opname":false,"waar":""}"#), nu: 20); o.hand = true
t("knop in de app", o.waar(20) == .hand); o.midi = true
t("midi gaat voor de knop", o.waar(20) == .midi)
o.hoor(s(#"{"van":"plugin","id":"a","opname":true,"waar":"daw","bron":"Reaper"}"#), nu: 20)
t("andere DAW gaat voor midi", o.waar(20) == .daw)
o.hoor(s(#"{"van":"plugin","id":"b","opname":true,"waar":"hand"}"#), nu: 20); o.midi = false; o.hand = false
o.hoor(s(#"{"van":"plugin","id":"a","opname":false,"waar":""}"#), nu: 21)
t("knop in een plugin", o.waar(21) == .hand && o.plugins(21).count == 2)
t("plugins weg", o.waar(25) == .niets && o.plugins(25).isEmpty)
o.hoor(s(#"{"van":"script","opname":true,"waar":"session"}"#), nu: 30); o.hoor(s(#"{"van":"script","opname":false,"weg":true}"#), nu: 30.1)
t("Live gaat dicht", o.waar(30.2) == .niets && o.script(30.2) == nil)
t("rommel", Seintje(Data("rommel".utf8)) == nil && Seintje(Data("{}".utf8)) == nil && Seintje(Data("[1]".utf8)) == nil)
t("app naar plugin en terug", Seintje(Seintje.vanApp(.midi, thuis: false))! == s(#"{"van":"app","opname":true,"waar":"midi","ha":false}"#))

t("app zegt wat er niet antwoordt", String(decoding: Seintje.vanApp(.midi, thuis: true, stil: "Hue Bridge"), as: UTF8.self).contains(#""stil":"Hue Bridge""#) && !String(decoding: Seintje.vanApp(.midi, thuis: true), as: UTF8.self).contains("stil"))
let ap = try JSONSerialization.jsonObject(with: Seintje.vanApp(.niets, thuis: true, adres: "huis.local:81", antwoord: false)) as! [String: Any]
t("app zegt welk adres ze gebruikt en of het antwoordt", ap["adres"] as? String == "huis.local:81" && ap["antwoord"] as? Bool == false && !String(decoding: Seintje.vanApp(.niets, thuis: true), as: UTF8.self).contains("antwoord"))

var v = Verzender()
t("uit bij de start: niets sturen", !v.nodig(false, nu: 0))
t("aan: sturen", v.nodig(true, nu: 1)); t("niet dubbel", !v.nodig(true, nu: 5)); t("na 15 s opnieuw", v.nodig(true, nu: 16.1)); v.mislukt(true, nu: 17)
t("mislukt: na 2 s opnieuw", !v.nodig(true, nu: 18.5) && v.nodig(true, nu: 19.1)); t("uit: een keer", v.nodig(false, nu: 20) && !v.nodig(false, nu: 60))

var l = MidiLezer()
t("noot aan en uit, doorlopende status, klok ertussen", l.voer([0x90, 95, 0xF8, 127, 95, 0, 0x80, 60, 64] as [UInt8]) == [.noot(kanaal: 0, nummer: 95, kracht: 127), .noot(kanaal: 0, nummer: 95, kracht: 0), .los(kanaal: 0, nummer: 60)])
t("programmakeuze telt 1 byte", l.voer([0xC1, 5, 0xB2, 64, 100] as [UInt8]) == [.regelaar(kanaal: 2, nummer: 64, waarde: 100)])
t("MMC in twee stukken", l.voer([0xF0, 0x7F, 0x7F] as [UInt8]).isEmpty && l.voer([0x06, 0x06, 0xF7] as [UInt8]) == [.mmc(6)])
t("andere SysEx", l.voer([0xF0, 0, 0, 0x66, 0x14, 0xF7, 1, 2] as [UInt8]) == [.sysex([0, 0, 0x66, 0x14])])

var m = MidiOpname()
m.verwerk(.noot(kanaal: 0, nummer: 95, kracht: 127), eigenPoort: true); t("Mackie: aan", m.aan)
m.verwerk(.los(kanaal: 0, nummer: 95), eigenPoort: true); t("losgelaten noot is geen gedoofd lampje", m.aan)
m.verwerk(.noot(kanaal: 0, nummer: 95, kracht: 1), eigenPoort: true); t("knipperen: klaar, maar niet bezig", !m.aan)
for (n, v) in [(95, 127), (94, 127), (93, 0)] { m.verwerk(.noot(kanaal: 0, nummer: n, kracht: v), eigenPoort: true) }; t("Reaper neemt op", m.aan && m.paneel)
for (n, v) in [(95, 0), (94, 0), (93, 127)] { m.verwerk(.noot(kanaal: 0, nummer: n, kracht: v), eigenPoort: true) }; t("Reaper stopt", !m.aan)
m.verwerk(.noot(kanaal: 0, nummer: 95, kracht: 127), eigenPoort: true); t("Record brandt maar Stop ook: nog niet bezig", !m.aan)
m.verwerk(.noot(kanaal: 0, nummer: 93, kracht: 0), eigenPoort: true); t("en dan vertrekt hij", m.aan)
m.verwerk(.noot(kanaal: 0, nummer: 95, kracht: 0), eigenPoort: true); t("Mackie: uit", !m.aan)
m.verwerk(.noot(kanaal: 0, nummer: 95, kracht: 127), eigenPoort: false); t("noot 95 op een klavier: niets", !m.aan)
m.verwerk(.mmc(6), eigenPoort: true); t("MMC Record Strobe", m.aan); m.verwerk(.mmc(2), eigenPoort: true); t("MMC Play verandert niets", m.aan); m.verwerk(.mmc(1), eigenPoort: true); t("MMC Stop", !m.aan)
m.regel = MidiRegel(leer: .regelaar(kanaal: 3, nummer: 20, waarde: 127)); t("leren", m.regel?.tekst == "CC 20, kanaal 4" && MidiRegel(noot: true, kanaal: 0, nummer: 60).tekst == "Noot 60, kanaal 1" && MidiRegel(leer: .noot(kanaal: 0, nummer: 1, kracht: 0)) == nil)
m.verwerk(.regelaar(kanaal: 3, nummer: 20, waarde: 127), eigenPoort: false); t("aangeleerd: aan", m.aan); m.verwerk(.regelaar(kanaal: 3, nummer: 20, waarde: 0), eigenPoort: false); t("aangeleerd: uit", !m.aan)
m.regel?.wissel = true; for w in [127, 0, 127, 0] { m.verwerk(.regelaar(kanaal: 3, nummer: 20, waarde: w), eigenPoort: false); if w == 127 { m.aan ? t("wissel aan", true) : t("wissel uit", true) } }; t("wissel eindigt uit", !m.aan)

let vraag: [UInt8] = [0xF0, 0, 0, 0x66, 0x14, 0, 0xF7]
if case let .sysex(s)? = l.voer(vraag).first {
    t("Logic vraagt wie er is", Mackie.antwoord(s) == [0xF0, 0, 0, 0x66, 0x14, 1] + Array("RECLICH".utf8) + [0x11, 0x22, 0x33, 0x44, 0xF7] && Mackie.antwoord(s) == Mackie.hallo)
} else { t("Logic vraagt wie er is", false) }
t("en krijgt een bevestiging", Mackie.antwoord([0, 0, 0x66, 0x14, 2] + Array("RECLICH".utf8) + [1, 2, 3, 4]) == [0xF0, 0, 0, 0x66, 0x14, 3] + Array("RECLICH".utf8) + [0xF7])
t("een vraag aan een ander paneel: zwijgen", Mackie.antwoord([0, 0, 0x66, 0x10, 0]) == nil && Mackie.antwoord([0, 0, 0x66, 0x15, 0]) == nil && Mackie.antwoord([0x7E, 0x7F, 6, 1]) == nil && Mackie.antwoord([0, 0, 0x66, 0x14, 0x12, 0, 65]) == nil)

var h = Hui()
func hui(_ b: [UInt8], _ nu: Double) -> [[UInt8]] { l.voer(b).compactMap { h.verwerk($0, nu: nu) } }
t("HUI: antwoord op de ping", hui([0x90, 0, 0], 1) == [[0x90, 0, 0x7F]])
_ = hui([0xB0, 0x0C, 0x0E, 0x2C, 0x43, 0x2C, 0x04, 0x2C, 0x05], 2); t("HUI: stilstand", !h.opname(3))
for k in 0..<6 { _ = hui([0xB0, 0x0C, 0x0E, 0x2C, k % 2 == 0 ? 0x45 : 0x05], 3 + Double(k) * 0.5); t("HUI: Record knippert, nog niet bezig \(k)", !h.opname(3 + Double(k) * 0.5 + 0.49)) }
_ = hui([0xB0, 0x0C, 0x0E, 0x2C, 0x45, 0x2C, 0x44, 0x2C, 0x03], 10); t("HUI: opname loopt", h.wacht(10.5) && !h.opname(10.5) && h.opname(10.85) && !h.wacht(10.85) && h.opname(60))
_ = hui([0xB0, 0x0C, 0x0D, 0x2C, 0x05], 61); t("HUI: lampje in een andere zone", h.opname(61))
_ = hui([0xB0, 0x0C, 0x0E, 0x2C, 0x43], 62); t("HUI: gestopt", !h.opname(62)); _ = hui([0xB0, 0x0C, 0x0E, 0x2C, 0x05, 0x2C, 0x03], 63); t("HUI: weer in rust", !h.opname(70))

func d(_ n: String?, _ i: String? = nil) -> String? { Daw.herken(id: i, naam: n)?.naam }
t("DAW's herkennen aan hun naam", d("REAPER") == "Reaper" && d("Cubase Elements 14") == "Cubase" && d("Studio One 7") == "Studio One" && d("Fender Studio Pro 8") == "Studio One" && d("Ardour8") == "Ardour" && d("Reason 13") == "Reason" && d("LUNA") == "LUNA" && d("Pro Tools") == "Pro Tools" && d("Bitwig Studio") == "Bitwig Studio" && d("Logic Pro") == "Logic Pro")
t("en aan hun ID", d("Live", "com.ableton.live") == "Ableton Live" && d(nil, "com.apple.logic10") == "Logic Pro" && d("GarageBand", "com.apple.garageband10") == "GarageBand" && d("x", "com.steinberg.cubase15") == "Cubase")
t("en zoals de plugin ze noemt", d("Apple Logic") == "Logic Pro" && d("ProTools") == "Pro Tools" && d("Steinberg Cubase 10.5") == "Cubase" && d("FruityLoops") == "FL Studio" && d("DigitalPerformer") == "Digital Performer" && d("Ableton Live 11") == "Ableton Live")
t("andere programma's niet", d("Luna Display", "com.astro-hq.LunaDisplay") == nil && d("Reasonable") == nil && d("Live") == nil && d("Finder", "com.apple.finder") == nil && d("Logic Remote Helper") == nil && d(nil) == nil && d("") == nil)
for x in Daw.alle { let a = x.stap; Taal.nu = .en; let b = x.stap; Taal.nu = .nl; if a.count < 20 || b.count < 20 || a == b { t("stap in elke taal: \(x.naam)", false) } }
t("elke DAW staat er een keer in", Set(Daw.alle.map(\.naam)).count == Daw.alle.count)

var i = Instellingen()
i.taal = "nl"; t("Nederlands gekozen", i.spreekt == .nl); i.taal = "xx"; t("onbekende taal", i.spreekt == .en); i.taal = "en"
t("standaard: geen eigen adres", i.home_assistant == "homeassistant.local" && i.adres == "homeassistant.local" && !i.isNummer && i.ip.isEmpty)
t("IP-adres bij een naam onthouden", i.onthoud(ip: "10.0.0.7", van: "homeassistant.local") && i.ip == "10.0.0.7" && i.ip_van == "homeassistant.local" && !i.onthoud(ip: "10.0.0.7", van: "homeassistant.local") && !i.onthoud(ip: "10.0.0.8", van: "ander.local"))
t("adres met poort", i.zetAdres(" http://homeassistant.local:8124/lovelace ") && i.home_assistant == "homeassistant.local" && i.poort == 8124 && i.adres == "homeassistant.local:8124")
t("adres zonder poort", i.zetAdres("10.0.0.5") && i.poort == 8123 && i.isNummer && !i.onthoud(ip: "1.1.1.1", van: "10.0.0.5") && i.haak?.absoluteString == "http://10.0.0.5:8123/api/webhook/rec-licht")
t("onzin geweigerd", !i.zetAdres("") && !i.zetAdres("a b") && !i.zetAdres("1.2.3.4:99999") && i.home_assistant == "10.0.0.5")
t("stand van een DAW", DawStand(leeft: true, ooit: false, klaar: false, open: nil) == .gekoppeld && DawStand(leeft: false, ooit: false, klaar: true, open: 5) == .los && DawStand(leeft: false, ooit: true, klaar: true, open: nil) == .dicht && DawStand(leeft: false, ooit: true, klaar: true, open: 20) == .start && DawStand(leeft: false, ooit: true, klaar: true, open: 90) == .los && DawStand(leeft: false, ooit: true, klaar: false, open: nil) == .los)
t("versies", ouder("1.1", "1.2") && ouder("1.9", "1.10") && !ouder("1.2", "1.2"))
Taal.nu = .en; t("Engels", nl("ja", en: "yes") == "yes" && m.regel?.tekst == "CC 20, channel 4"); Taal.nu = .nl
t("stappen", Stap(gevonden: false, lampen: false) == .adres && Stap(gevonden: true, lampen: false) == .lampen && Stap(gevonden: true, lampen: true) == .klaar && Stap([], daw: false) == .weg && Stap([.lampen], daw: true) == .lampen && Stap([.adres, .klaar], daw: false) == .daw && Stap([.klaar], daw: true) == .klaar && Stap.weg.nummer == 1 && Stap.adres.nummer == 1 && Stap.daw.nummer == 3)
t("langs waar gaan de lampen?", try i.wegen == nil && !String(decoding: JSONEncoder().encode(i), as: UTF8.self).contains("wegen") && JSONDecoder().decode(Instellingen.self, from: Data(#"{"wegen":["hue","iets nieuws","ha"]}"#.utf8)).wegen == [.hue, .ha])
t("bericht aan Home Assistant", bericht(.session)["recording"] as? Bool == true && bericht(.session)["source"] as? String == "session" && bericht(.niets)["recording"] as? Bool == false && bericht(.niets)["opname"] as? Bool == false)
t("blueprint openen", i.blueprint?.absoluteString == "http://10.0.0.5:8123/_my_redirect/blueprint_import?blueprint_url=https://github.com/natrixmusic/rec-light/blob/main/home-assistant/rec-licht-nl.yaml")
let u = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("rec-proef-\(getpid())/instellingen.json"); i.webhook = "x"; try i.bewaar(u); t("bewaren en lezen", Instellingen.lees(u) == i); try Data(#"{"poort":1}"#.utf8).write(to: u); t("oud bestand", Instellingen.lees(u).poort == 1 && Instellingen.lees(u).webhook == "rec-licht"); try? FileManager.default.removeItem(at: u.deletingLastPathComponent())
let cfg = #"<Ableton><ContentLibrary><UserLibrary><LibraryProject Id="0"><ProjectLocation /><ProjectName Value="User Library" /><DisplayName Value="/x" /><ProjectPath Value="/Volumes/Muziek &amp; co/Ableton/" /></LibraryProject></UserLibrary><Places><ProjectPath Value="/fout" /></Places></ContentLibrary></Ableton>"#
t("User Library uit Library.cfg", gebruikersBibliotheek(uitCfg: cfg) == "/Volumes/Muziek & co/Ableton/User Library" && gebruikersBibliotheek(uitCfg: "<x/>") == nil)
let wachtOpHue = DispatchSemaphore(value: 0); Task.detached { await hueProef(); await matterProef(); wachtOpHue.signal() }; wachtOpHue.wait()
print(fouten == 0 ? "ALLES GOED" : "\(fouten) FOUTEN"); exit(fouten == 0 ? 0 : 1)
