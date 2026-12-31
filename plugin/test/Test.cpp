// Test de plugin zonder DAW: geluid onveranderd, seintjes van script en app, knop met de hand, zelf naar Home Assistant, en foto's van het bord.
#include "Plugin.h"
#include <iostream>

static int fouten = 0;
static void test (const char* naam, bool goed) { std::cout << (goed ? "goed  " : "FOUT  ") << naam << std::endl; if (! goed) ++fouten; }
static void foto (juce::AudioProcessorEditor& e, const juce::File& f)
{
    f.deleteFile();
    juce::FileOutputStream uit (f);
    juce::PNGImageFormat().writeImageToStream (e.createComponentSnapshot (e.getLocalBounds(), true, 2.0f), uit);
}

struct NepDaw final : juce::AudioPlayHead
{
    juce::Optional<PositionInfo> getPosition() const override { PositionInfo p; p.setIsRecording (op); p.setIsPlaying (op); return p; }
    bool op = false;
};

static juce::var bestand() { return juce::JSON::parse (Huis::bestand().loadFileAsString()); }

struct NepHuis final : juce::Thread // een heel klein Home Assistant
{
    NepHuis() : juce::Thread ("huis") { s.createListener (0, "127.0.0.1"); startThread(); }
    ~NepHuis() override { signalThreadShouldExit(); s.close(); stopThread (2000); }
    void run() override
    {
        while (! threadShouldExit())
        {
            std::unique_ptr<juce::StreamingSocket> k (s.waitForNextConnection());
            if (k == nullptr) continue;
            char b[1024] = {};
            if (k->waitUntilReady (true, 1000) == 1) k->read (b, 1023, false);
            { const juce::ScopedLock l (slot); laatste = b; ++aantal; }
            const juce::String a ("HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n");
            k->write (a.toRawUTF8(), static_cast<int> (a.length()));
        }
    }
    juce::StreamingSocket s; juce::CriticalSection slot; juce::String laatste; int aantal = 0;
};

int main (int argc, char** argv)
{
    juce::ScopedJuceInitialiser_GUI gui;
    const auto map = juce::File::getCurrentWorkingDirectory().getChildFile (argc > 1 ? argv[1] : ".");
    map.createDirectory();
    const auto draai = [] (int ms) { juce::MessageManager::getInstance()->runDispatchLoopUntil (ms); };
    using V = Verbinding;

    NepHuis huis;
    const auto inst = Huis::bestand();
    if (inst.existsAsFile()) { std::cout << "Er zijn al echte instellingen, de test raakt ze niet aan." << std::endl; return 2; }
    inst.create();
    inst.replaceWithText (R"({"home_assistant":"127.0.0.1","poort":)" + juce::String (huis.s.getBoundPort()) + R"(,"webhook":"proef"})");

    RecLicht p, tweede;
    NepDaw daw;
    p.setPlayHead (&daw);
    p.setPlayConfigDetails (2, 2, 48000.0, 512);
    p.prepareToPlay (48000.0, 512);
    tweede.prepareToPlay (48000.0, 512);
    draai (400);
    test ("twee plugins krijgen elk een eigen poort", p.verbinding.poort() > 0 && tweede.verbinding.poort() > 0 && p.verbinding.poort() != tweede.verbinding.poort());

    juce::AudioBuffer<float> b (2, 512), k;
    juce::MidiBuffer m;
    juce::Random w (1);
    for (int c = 0; c < 2; ++c) for (int i = 0; i < 512; ++i) b.setSample (c, i, w.nextFloat() * 2.0f - 1.0f);
    k.makeCopyOf (b);
    p.processBlock (b, m);
    bool gelijk = true;
    for (int c = 0; c < 2; ++c) for (int i = 0; i < 512; ++i) gelijk = gelijk && juce::exactlyEqual (b.getSample (c, i), k.getSample (c, i));
    test ("geluid gaat er onveranderd door", gelijk && p.getLatencySamples() == 0);
    test ("zonder script: niet gekoppeld, niet rood", ! p.verbinding.stand().gekoppeld && p.verbinding.stand().waar == V::niets);

    // helemaal alleen: de plugin stuurt zelf naar Home Assistant
    p.knoppen.getParameter ("hand")->setValueNotifyingHost (1.0f); draai (700);
    { const juce::ScopedLock l (huis.slot); test ("alleen, met de hand: zelf naar Home Assistant", huis.aantal == 1 && huis.laatste.contains ("POST /api/webhook/proef") && huis.laatste.contains ("\"recording\":true") && huis.laatste.contains ("\"opname\":true")); }
    p.knoppen.getParameter ("hand")->setValueNotifyingHost (0.0f); draai (700);
    { const juce::ScopedLock l (huis.slot); test ("en weer uit", huis.aantal == 2 && huis.laatste.contains ("\"recording\":false") && huis.laatste.contains ("\"opname\":false")); }
    daw.op = true; for (int i = 0; i < 8; ++i) { p.processBlock (b, m); draai (100); }
    { const juce::ScopedLock l (huis.slot); test ("andere DAW neemt op: rood zonder script", p.verbinding.stand().waar == V::daw && huis.aantal == 3 && huis.laatste.contains ("\"recording\":true") && huis.laatste.contains ("\"opname\":true")); }
    daw.op = false; p.processBlock (b, m); draai (600);
    { const juce::ScopedLock l (huis.slot); test ("DAW stopt: uit", p.verbinding.stand().waar == V::niets && huis.aantal == 4); }

    std::unique_ptr<juce::AudioProcessorEditor> e (p.createEditor());
    juce::DatagramSocket script, app;
    test ("poorten van script en app zijn vrij", script.bindToPort (47799, "127.0.0.1") && app.bindToPort (47800, "127.0.0.1"));
    std::map<int, juce::String> plugins;
    const auto hoor = [&] (juce::DatagramSocket& s) { while (s.waitUntilReady (true, 20) == 1) { char buf[1024]; juce::String van; int vp = 0; const auto n = s.read (buf, sizeof (buf), false, van, vp); if (n <= 0) break; plugins[vp] = juce::String::fromUTF8 (buf, n); } };
    draai (1200); hoor (script);
    test ("beide plugins melden zich bij het script", plugins.size() == 2 && plugins.count (p.verbinding.poort()) == 1);
    const auto zend = [&] (juce::DatagramSocket& s, const juce::String& t) { for (auto& [poort, x] : plugins) s.write ("127.0.0.1", poort, t.toRawUTF8(), static_cast<int> (t.getNumBytesAsUTF8())); draai (450); };
    zend (script, R"({"v":1,"van":"script","opname":false,"waar":"","ha":true})");
    test ("script leeft: gekoppeld", p.verbinding.stand().gekoppeld && tweede.verbinding.stand().gekoppeld);
    draai (300); foto (*e, map.getChildFile ("plugin-klaar.png"));
    zend (script, R"({"v":1,"van":"script","opname":true,"waar":"arrangement","ha":true})");
    test ("opname in Arrangement", p.verbinding.stand().waar == V::arrangement && tweede.verbinding.stand().waar == V::arrangement);
    draai (900); foto (*e, map.getChildFile ("plugin-rood.png"));
    zend (script, R"({"v":1,"van":"script","opname":true,"waar":"session","ha":false})");
    test ("opname in Session, Home Assistant weg", p.verbinding.stand().waar == V::session && ! p.verbinding.stand().thuis);
    zend (script, R"({"v":1,"van":"script","opname":false,"waar":"","ha":true})");
    test ("opname gestopt", p.verbinding.stand().waar == V::niets);
    zend (app, R"({"v":1,"van":"app","opname":true,"waar":"midi","ha":true})");
    test ("app meldt een opname via MIDI", p.verbinding.stand().waar == V::midi && p.verbinding.stand().app);
    zend (app, R"({"v":1,"van":"app","opname":false,"waar":"","ha":true,"weg":true})");
    test ("app gaat dicht", ! p.verbinding.stand().app && p.verbinding.stand().waar == V::niets);
    zend (script, "rommel {{{");
    test ("rommel doet niets", p.verbinding.stand().waar == V::niets);

    int voor; { const juce::ScopedLock l (huis.slot); voor = huis.aantal; }
    zend (script, R"({"v":1,"van":"script","opname":false,"waar":"","ha":true})");
    p.knoppen.getParameter ("hand")->setValueNotifyingHost (1.0f); draai (400); plugins.clear(); hoor (script);
    const auto g = juce::JSON::parse (plugins[p.verbinding.poort()]);
    { const juce::ScopedLock l (huis.slot); test ("met script: knop gaat via het script, niet dubbel", static_cast<bool> (g["opname"]) && g["waar"].toString() == "hand" && huis.aantal == voor); }
    juce::MemoryBlock staat;
    p.getStateInformation (staat);
    tweede.setStateInformation (staat.getData(), static_cast<int> (staat.getSize()));
    test ("stand wordt bewaard in het project", tweede.knoppen.getRawParameterValue ("hand")->load() > 0.5f);
    p.knoppen.getParameter ("hand")->setValueNotifyingHost (0.0f); tweede.knoppen.getParameter ("hand")->setValueNotifyingHost (0.0f);
    draai (4200);
    test ("script weg: na enkele seconden losgekoppeld", ! p.verbinding.stand().gekoppeld);
    draai (300); foto (*e, map.getChildFile ("plugin-los.png"));

    // het tandwieltje: adres kiezen in de plugin zelf
    { Huis h; test ("standaard: homeassistant.local", h.naam == "homeassistant.local" && h.poort == 8123 && h.haak == "rec-licht" && h.tekst() == "homeassistant.local"); }
    { Huis h; test ("adres met poort", h.zet (" http://homeassistant.local:8124/lovelace ") && h.naam == "homeassistant.local" && h.poort == 8124 && h.tekst() == "homeassistant.local:8124"); }
    { Huis h; h.zet ("10.0.0.5"); test ("onzin geweigerd", ! h.zet ("") && ! h.zet ("a b") && ! h.zet ("1.2.3.4:99999") && ! h.zet ("1.2.3.4:x") && ! h.zet ("a:1:2") && ! h.zet (":80") && h.naam == "10.0.0.5" && h.poort == 8123); }
    inst.replaceWithText (R"({"home_assistant":"127.0.0.1","poort":1,"webhook":"proef","aftellen":false,"ip":"9.9.9.9","ip_van":"oud"})");
    auto* wiel = dynamic_cast<juce::Button*> (e->findChildWithID ("tandwiel"));
    auto* blad = e->findChildWithID ("instelblad");
    auto* veld = dynamic_cast<juce::TextEditor*> (blad->findChildWithID ("adres"));
    auto* bewaar = dynamic_cast<juce::Button*> (blad->findChildWithID ("bewaar"));
    const auto tot = [&] (const char* t) { for (int i = 0; i < 40 && ! blad->getDescription().contains (t); ++i) draai (100); return blad->getDescription().contains (t); };
    test ("blad is eerst dicht", ! blad->isVisible());
    foto (*e, map.getChildFile ("plugin-tandwiel.png"));
    wiel->triggerClick(); draai (150);
    test ("tandwiel opent het blad met het adres van nu", blad->isVisible() && veld->getText() == "127.0.0.1:1");
    test ("verkeerd adres: geen antwoord", tot ("No answer"));
    foto (*e, map.getChildFile ("plugin-instellen-fout.png"));
    veld->setText ("wat is dit?"); bewaar->triggerClick(); draai (150);
    test ("onzin: niet bewaard", blad->getDescription().contains ("not a valid address") && static_cast<int> (bestand()["poort"]) == 1);
    veld->setText ("http://127.0.0.1:" + juce::String (huis.s.getBoundPort()) + "/"); bewaar->triggerClick();
    test ("goed adres: bewaard en bereikbaar", tot ("Saved. Home Assistant answers"));
    foto (*e, map.getChildFile ("plugin-instellen-goed.png"));
    test ("al de rest in het bestand blijft staan", static_cast<int> (bestand()["poort"]) == huis.s.getBoundPort() && bestand()["webhook"].toString() == "proef" && ! static_cast<bool> (bestand().getProperty ("aftellen", true)) && bestand()["ip"].toString().isEmpty());
    veld->setText ("localhost:" + juce::String (huis.s.getBoundPort())); bewaar->triggerClick(); draai (200);
    test ("een naam: het IP-adres wordt onthouden", tot ("Saved. Home Assistant answers") && bestand()["home_assistant"].toString() == "localhost" && bestand()["ip"].toString() == "127.0.0.1" && bestand()["ip_van"].toString() == "localhost");

    // draait de app, dan vraagt de plugin het aan haar en raakt ze zelf het netwerk niet aan
    const auto aantal = [&] { const juce::ScopedLock l (huis.slot); return huis.aantal; };
    const auto alsApp = [&] (const juce::String& adres, const char* antwoord) { hoor (app); zend (app, R"({"v":1,"van":"app","opname":false,"waar":"","ha":true,"weg":false,"adres":")" + adres + "\"" + antwoord + "}"); };
    const auto nu = Huis::lees().tekst();
    alsApp (nu, R"(,"antwoord":true)");
    const auto eerder = aantal();
    test ("de app zegt dat het adres antwoordt", tot ("Home Assistant answers"));
    veld->setText ("10.0.0.7"); bewaar->triggerClick(); draai (300);
    test ("nieuw adres: even wachten op de app", blad->getDescription() == "Saved. Checking..." && bestand()["home_assistant"].toString() == "10.0.0.7");
    alsApp ("10.0.0.7", "");
    test ("de app is nog aan het kijken", blad->getDescription() == "Saved. Checking...");
    alsApp ("10.0.0.7", R"(,"antwoord":false)");
    test ("de app krijgt geen antwoord", tot ("No answer") && aantal() == eerder);
    alsApp ("10.0.0.7", R"(,"antwoord":true)");
    test ("en nu wel", tot ("Saved. Home Assistant answers") && aantal() == eerder);

    // de taal: standaard Engels, en te kiezen op hetzelfde blad
    auto* engels = dynamic_cast<juce::Button*> (blad->findChildWithID ("taal-en"));
    auto* ned = dynamic_cast<juce::Button*> (blad->findChildWithID ("taal-nl"));
    auto* terug = dynamic_cast<juce::Button*> (blad->findChildWithID ("terug"));
    test ("na de installatie is alles Engels", Huis().taal == "en" && engels->getToggleState() && ! ned->getToggleState() && terug->getButtonText() == "Back" && blad->getTitle() == "Settings" && bestand()["taal"].toString() == "en");
    ned->triggerClick(); draai (200);
    test ("Nederlands kiezen: het blad verandert meteen", ned->getToggleState() && ! engels->getToggleState() && terug->getButtonText() == "Terug" && blad->getTitle() == "Instellingen" && blad->getDescription().contains ("Home Assistant antwoordt"));
    test ("en de keuze staat in het bestand, met al de rest", bestand()["taal"].toString() == "nl" && bestand()["home_assistant"].toString() == "10.0.0.7" && ! static_cast<bool> (bestand().getProperty ("aftellen", true)));
    draai (1300); test ("en blijft staan", ned->getToggleState() && inHetNederlands());
    { std::unique_ptr<juce::AudioProcessorEditor> f (tweede.createEditor()); draai (200); test ("ook in een nieuw venster", dynamic_cast<juce::Button*> (f->findChildWithID ("tandwiel"))->getTitle() == "Instellingen"); }
    { auto st = bestand(); st.getDynamicObject()->setProperty ("taal", "en"); inst.replaceWithText (juce::JSON::toString (st)); }
    for (int i = 0; i < 30 && terug->getButtonText() != "Back"; ++i) draai (100);
    test ("gekozen in de app: de plugin volgt", terug->getButtonText() == "Back" && engels->getToggleState() && ! ned->getToggleState());
    test ("de knop voor de DAW is Engels en houdt haar nummer", p.knoppen.getParameter ("hand")->getName (50) == "Red light" && p.knoppen.getParameter ("hand")->getParameterID() == "hand" && p.knoppen.getParameter ("hand")->getText (1.0f, 10) == "On" && p.knoppen.getParameter ("hand")->getValueForText ("aan") > 0.5f);
    terug->triggerClick(); draai (150);
    test ("terug sluit het blad", ! blad->isVisible());

    e.reset();

    // weghalen mag nooit blijven hangen, ook niet als de naam niet bestaat terwijl het licht rood staat
    draai (4000); // script en app zijn weg
    inst.replaceWithText (R"({"home_assistant":"bestaat-echt-niet-4711.local","poort":8123,"webhook":"proef"})");
    {
        auto weg = std::make_unique<RecLicht>();
        weg->prepareToPlay (48000.0, 512);
        weg->knoppen.getParameter ("hand")->setValueNotifyingHost (1.0f);
        weg->kijker.kijk();
        draai (900);
        const auto begin = juce::Time::getMillisecondCounter();
        weg.reset();
        const auto duur = static_cast<int> (juce::Time::getMillisecondCounter() - begin);
        std::cout << "      weghalen duurde " << duur << " ms" << std::endl;
        test ("weghalen gaat meteen, ook met een naam die niet bestaat", duur < 700);
    }
    inst.replaceWithText (R"({"home_assistant":"bestaat-echt-niet-4711.local","poort":)" + juce::String (huis.s.getBoundPort()) + R"(,"webhook":"laatst","ip":"127.0.0.1","ip_van":"bestaat-echt-niet-4711.local"})");
    {
        auto weg = std::make_unique<RecLicht>();
        weg->prepareToPlay (48000.0, 512);
        weg->knoppen.getParameter ("hand")->setValueNotifyingHost (1.0f);
        for (int i = 0; i < 60 && [&] { const juce::ScopedLock l (huis.slot); return ! huis.laatste.contains ("laatst"); }(); ++i) draai (100);
        { const juce::ScopedLock l (huis.slot); test ("naam onvindbaar: het laatst gekende IP-adres werkt nog", huis.laatste.contains ("/webhook/laatst") && huis.laatste.contains ("\"opname\":true")); }
        weg.reset();
        const juce::ScopedLock l (huis.slot);
        test ("weghalen terwijl het rood is: licht nog netjes uit", huis.laatste.contains ("\"opname\":false"));
    }

    // Philips Hue: de lampen hangen aan de app zelf. De plugin laat Home Assistant met rust, en er is geen adres te kiezen
    {
        const auto poort = juce::String (huis.s.getBoundPort());
        inst.replaceWithText (R"({"home_assistant":"127.0.0.1","poort":)" + poort + R"(,"webhook":"hue","wegen":["hue"]})"); draai (1300);
        const auto toen = aantal();
        p.knoppen.getParameter ("hand")->setValueNotifyingHost (1.0f); draai (900);
        test ("enkel Hue: niets naar Home Assistant", aantal() == toen && ! p.verbinding.stand().thuis && p.verbinding.stand().stil.isEmpty() && p.verbinding.stand().waar == V::hand);
        std::unique_ptr<juce::AudioProcessorEditor> f (p.createEditor()); draai (200);
        foto (*f, map.getChildFile ("plugin-hue-geen-app.png"));
        auto* b2 = f->findChildWithID ("instelblad");
        dynamic_cast<juce::Button*> (f->findChildWithID ("tandwiel"))->triggerClick(); draai (200);
        test ("en geen adres te kiezen, wel een taal", ! b2->findChildWithID ("adres")->isVisible() && ! b2->findChildWithID ("bewaar")->isVisible() && b2->findChildWithID ("taal-nl")->isVisible() && b2->getDescription() == "Open the Rec-licht app");
        zend (app, R"({"v":1,"van":"app","opname":true,"waar":"hand","ha":true})");
        test ("de app bedient de lampen", p.verbinding.stand().thuis && b2->getDescription() == "The app is open");
        foto (*f, map.getChildFile ("plugin-hue-instellen.png"));
        zend (app, R"({"v":1,"van":"app","opname":true,"waar":"hand","ha":true,"stil":"Hue Bridge"})");
        test ("de Hue Bridge antwoordt niet", ! p.verbinding.stand().thuis && p.verbinding.stand().stil == "Hue Bridge" && b2->getDescription() == "Hue Bridge does not answer");
        inst.replaceWithText (R"({"home_assistant":"127.0.0.1","poort":)" + poort + R"(,"webhook":"hue","wegen":["hue","ha"]})");
        for (int i = 0; i < 30 && ! b2->findChildWithID ("adres")->isVisible(); ++i) draai (100);
        test ("Home Assistant erbij gekozen in de app: het adres staat er weer", b2->findChildWithID ("adres")->isVisible() && b2->findChildWithID ("bewaar")->isVisible());
        p.knoppen.getParameter ("hand")->setValueNotifyingHost (0.0f); draai (4200);
    }

    // hetzelfde in beide talen, ook voor de handleiding
    inst.replaceWithText (R"({"home_assistant":"192.168.1.20","poort":8123,"webhook":"rec-licht"})");
    for (const auto taal : { "nl", "en" })
    {
        zetTaal (juce::String (taal) == "nl");
        std::unique_ptr<juce::AudioProcessorEditor> f (p.createEditor());
        const auto bij = [&] (const char* n) { foto (*f, map.getChildFile ("plugin-" + juce::String (taal) + "-" + n + ".png")); };
        for (int i = 0; i < 3; ++i) zend (script, R"({"v":1,"van":"script","opname":false,"waar":"","ha":true})");
        bij ("klaar");
        for (int i = 0; i < 3; ++i) zend (script, R"({"v":1,"van":"script","opname":true,"waar":"arrangement","ha":true})");
        bij ("rood");
        dynamic_cast<juce::Button*> (f->findChildWithID ("tandwiel"))->triggerClick(); draai (200);
        test (taal, f->findChildWithID ("instelblad")->getTitle() == (inHetNederlands() ? "Instellingen" : "Settings"));
        alsApp ("192.168.1.20", R"(,"antwoord":true)");
        bij ("instellen");
        zend (script, R"({"v":1,"van":"script","opname":false,"waar":"","ha":true})");
    }
    inst.getParentDirectory().deleteRecursively();
    std::cout << (fouten == 0 ? "ALLES GOED" : "ER ZIJN FOUTEN") << std::endl;
    return fouten;
}
