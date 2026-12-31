#include "Plugin.h"
#if JUCE_MAC || JUCE_LINUX
 #include <arpa/inet.h>
 #include <netdb.h>
 #include <netinet/in.h>
 #include <sys/socket.h>
#endif
#if JUCE_MAC
 #include <dns_sd.h>
 #include <poll.h>
#endif

namespace
{
    constexpr int scriptPoort = 47799, appPoort = 47800;
    constexpr juce::int64 geduldMs = 3500, herhaalMs = 15000;
    const juce::String lokaal { "127.0.0.1" };
    const char* const namen[] = { "", "arrangement", "session", "hand", "midi", "daw" };

    juce::String inCijfers (const sockaddr* a)
    {
        char b[INET_ADDRSTRLEN] = {};
        return a != nullptr && a->sa_family == AF_INET && inet_ntop (AF_INET, &reinterpret_cast<const sockaddr_in*> (a)->sin_addr, b, sizeof (b)) != nullptr ? juce::String (b) : juce::String();
    }

    /// Zoekt het IP-adres bij een naam. De gewone manier (getaddrinfo) kan vele seconden vastzitten als de naam niet bestaat,
    /// en dan blijft Live hangen als je de plugin net weghaalt. Dit houdt op zodra het moet, en ten laatste na 2,5 seconden.
    juce::String zoekOp (const juce::String& naam, const Huis::Stop& stop)
    {
        if (naam.equalsIgnoreCase ("localhost")) return lokaal;
        if (stop()) return {};
       #if JUCE_MAC
        juce::String ip;
        DNSServiceRef ref = nullptr;
        const auto antwoord = [] (DNSServiceRef, DNSServiceFlags, uint32_t, DNSServiceErrorType fout, const char*, const sockaddr* a, uint32_t, void* uit)
        {
            if (fout == kDNSServiceErr_NoError) if (const auto c = inCijfers (a); c.isNotEmpty()) *static_cast<juce::String*> (uit) = c;
        };
        if (DNSServiceGetAddrInfo (&ref, 0, 0, kDNSServiceProtocol_IPv4, naam.toRawUTF8(), antwoord, &ip) != kDNSServiceErr_NoError) return {};
        const auto begin = juce::Time::getMillisecondCounter();
        while (ip.isEmpty() && ! stop() && juce::Time::getMillisecondCounter() - begin < 2500)
        {
            pollfd p { DNSServiceRefSockFD (ref), POLLIN, 0 };
            if (poll (&p, 1, 50) > 0 && DNSServiceProcessResult (ref) != kDNSServiceErr_NoError) break;
        }
        DNSServiceRefDeallocate (ref);
        return ip;
       #else
        addrinfo v {}, *a = nullptr;
        v.ai_family = AF_INET;
        if (getaddrinfo (naam.toRawUTF8(), nullptr, &v, &a) != 0 || a == nullptr) return {};
        const auto ip = inCijfers (a->ai_addr);
        freeaddrinfo (a);
        return ip;
       #endif
    }
}

//==============================================================================
namespace
{
    std::atomic<bool> gekozenNederlands { false }, gekozenThuis { true };
    juce::CriticalSection& bestandSlot() { static juce::CriticalSection s; return s; } // alle plugins in deze DAW delen een bestand
}
bool inHetNederlands() { return gekozenNederlands.load(); }
bool langsThuis() { return gekozenThuis.load(); }
juce::String nl (const char* nederlands, const char* engels) { return juce::String::fromUTF8 (inHetNederlands() ? nederlands : engels); }

void leesKeuze()
{
    const juce::ScopedLock l (bestandSlot());
    const auto h = Huis::lees();
    gekozenNederlands = h.taal == "nl";
    gekozenThuis = h.gebruikt;
}

void zetTaal (bool nederlands)
{
    const juce::ScopedLock l (bestandSlot());
    gekozenNederlands = nederlands;
    Huis::wijzig ([nederlands] (Huis& h) { h.taal = nederlands ? "nl" : "en"; return true; });
}

juce::File Huis::bestand()
{
    auto map = juce::File::getSpecialLocation (juce::File::userApplicationDataDirectory);
   #if JUCE_MAC
    map = map.getChildFile ("Application Support");
   #endif
    return map.getChildFile ("Rec-licht").getChildFile ("instellingen.json");
}

Huis Huis::lees()
{
    Huis h;
    const auto st = juce::JSON::parse (bestand().loadFileAsString());
    h.naam = st.getProperty ("home_assistant", h.naam).toString();
    h.haak = st.getProperty ("webhook", h.haak).toString();
    h.poort = static_cast<int> (st.getProperty ("poort", h.poort));
    h.ip = st.getProperty ("ip", {}).toString();
    h.ipVan = st.getProperty ("ip_van", {}).toString();
    h.taal = st.getProperty ("taal", h.taal).toString();
    if (const auto* w = st["wegen"].getArray()) h.gebruikt = w->contains ("ha");
    return h;
}

bool Huis::wijzig (const std::function<bool (Huis&)>& doe)
{
    const juce::ScopedLock l (bestandSlot());
    auto h = lees();
    return doe (h) && h.bewaar();
}

bool Huis::bewaar() const
{
    auto st = juce::JSON::parse (bestand().loadFileAsString());
    if (st.getDynamicObject() == nullptr) st = juce::var (new juce::DynamicObject());
    auto* o = st.getDynamicObject();
    o->setProperty ("home_assistant", naam);
    o->setProperty ("poort", poort);
    o->setProperty ("webhook", haak);
    o->setProperty ("ip", ip);
    o->setProperty ("ip_van", ipVan);
    o->setProperty ("taal", taal);
    return bestand().getParentDirectory().createDirectory().wasOk() && bestand().replaceWithText (juce::JSON::toString (st));
}

bool Huis::zet (const juce::String& getypt)
{
    auto t = getypt.trim();
    for (const auto* p : { "http://", "https://" }) if (t.startsWithIgnoreCase (p)) t = t.substring (juce::String (p).length());
    t = t.upToFirstOccurrenceOf ("/", false, false);
    const auto deel = juce::StringArray::fromTokens (t, ":", {});
    if (deel.isEmpty() || deel.size() > 2 || deel[0].isEmpty() || ! deel[0].containsOnly ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")) return false;
    const auto p = deel.size() == 2 ? deel[1].getIntValue() : 8123;
    if (p < 1 || p > 65535 || (deel.size() == 2 && ! deel[1].containsOnly ("0123456789"))) return false;
    naam = deel[0];
    poort = p;
    return true;
}

bool Huis::vraag (const juce::String& eersteRegel, const juce::String& lijf, const Stop& stop) const
{
    const auto isNaam = naam.containsAnyOf ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ");
    const auto gevonden = isNaam ? zoekOp (naam, stop) : naam;
    const auto cijfers = gevonden.isNotEmpty() ? gevonden : ipVan == naam ? ip : juce::String();
    juce::StreamingSocket s;
    if (cijfers.isEmpty() || ! s.connect (cijfers, poort, 1500)) return false;
    const auto v = eersteRegel + " HTTP/1.1\r\nHost: " + tekst() + "\r\n"
                 + (lijf.isEmpty() ? juce::String() : "Content-Type: application/json\r\nContent-Length: " + juce::String (lijf.getNumBytesAsUTF8()) + "\r\n")
                 + "Connection: close\r\n\r\n" + lijf;
    if (s.write (v.toRawUTF8(), static_cast<int> (v.getNumBytesAsUTF8())) < 0) return false;
    auto klaar = 0;
    for (int i = 0; i < 20 && klaar == 0 && (i < 5 || ! stop()); ++i) klaar = s.waitUntilReady (true, 100);
    char buf[64] = {};
    if (klaar != 1 || s.read (buf, 63, false) <= 12 || ! juce::String (buf).contains (" 200 ")) return false;
    if (isNaam) // onthoud het IP-adres, want het script in Live mag nooit op het opzoeken wachten
        wijzig ([&] (Huis& h)
        {
            if (h.naam != naam || (h.ip == cijfers && h.ipVan == naam)) return false;
            h.ip = cijfers;
            h.ipVan = naam;
            return true;
        });
    return true;
}

void Nakijker::run()
{
    while (! threadShouldExit())
    {
        if (! opnieuw.exchange (false)) { wait (-1); continue; }
        const auto ok = Huis::lees().vraag ("GET /manifest.json", {}, [this] { return threadShouldExit() || opnieuw.load(); });
        if (! opnieuw.load()) hoe = ok ? goed : fout;
    }
}

//==============================================================================
Verbinding::Verbinding (std::atomic<float>& handKnop) : juce::Thread ("Rec-licht"), handAan (handKnop) {}
Verbinding::~Verbinding() { stopThread (10000); }
void Verbinding::begin() { if (! isThreadRunning()) startThread (juce::Thread::Priority::low); }
bool Verbinding::leeft (const Bron& b) { return juce::Time::currentTimeMillis() - b.t.load() < geduldMs; }

juce::String Verbinding::gast()
{
    const juce::PluginHostType g;
    if (g.type != juce::PluginHostType::UnknownHost) return g.getHostDescription();
    const auto app = juce::File (juce::PluginHostType::getHostPath()).getParentDirectory().getParentDirectory().getParentDirectory(); // X.app/Contents/MacOS/X
    return app.hasFileExtension ("app") ? app.getFileNameWithoutExtension() : juce::String();
}

Verbinding::Waar Verbinding::eigen() const // wat deze plugin zelf weet
{
    if (dawOpname.load() && juce::Time::getMillisecondCounter() - dawTijd.load() < 2000) return daw;
    return handAan.load() > 0.5f ? hand : niets;
}

Verbinding::Stand Verbinding::stand() const
{
    Stand s;
    s.app = leeft (app);
    s.gekoppeld = leeft (script);
    const auto a = s.app ? app.waar.load() : 0, l = s.gekoppeld ? script.waar.load() : 0;
    s.waar = l == arrangement || l == session ? static_cast<Waar> (l) : a != 0 ? static_cast<Waar> (a) : l != 0 ? static_cast<Waar> (l) : eigen();
    s.thuis = s.app ? app.thuis.load() : langsThuis() && (s.gekoppeld ? script.thuis.load() : zelfThuis.load());
    if (! s.thuis && (s.app || langsThuis()))
    {
        const juce::ScopedLock l (slot);
        s.stil = s.app && appStil.isNotEmpty() ? appStil : "Home Assistant";
    }
    return s;
}

void Verbinding::lees (const juce::String& tekst)
{
    const auto v = juce::JSON::parse (tekst);
    if (! v.isObject() || ! v.hasProperty ("opname")) return;
    auto& b = v["van"].toString() == "app" ? app : script;
    int w = 0;
    if (static_cast<bool> (v["opname"])) { w = arrangement; for (int i = 1; i < 6; ++i) if (v["waar"].toString() == namen[i]) w = i; }
    if (&b == &app)
    {
        const juce::ScopedLock l (slot);
        appAdres = v.getProperty ("adres", {}).toString();
        appStil = v.getProperty ("stil", {}).toString().substring (0, 40);
        appAntwoord = ! v.hasProperty ("antwoord") ? Nakijker::bezig : static_cast<bool> (v["antwoord"]) ? Nakijker::goed : Nakijker::fout;
    }
    b.waar = w;
    b.thuis = static_cast<bool> (v.getProperty ("ha", true)) && ! v.hasProperty ("stil");
    b.t = static_cast<bool> (v.getProperty ("weg", false)) ? 0 : juce::Time::currentTimeMillis();
}

Nakijker::Stand Verbinding::volgensApp (const juce::String& adres) const
{
    const juce::ScopedLock l (slot);
    if (! leeft (app) || appAdres.isEmpty()) return Nakijker::niets;
    return appAdres == adres ? static_cast<Nakijker::Stand> (appAntwoord.load()) : Nakijker::bezig; // de app leest een nieuw adres binnen de seconde
}

void Verbinding::meld (juce::DatagramSocket& s, Waar w)
{
    auto o = std::make_unique<juce::DynamicObject>();
    o->setProperty ("v", 1);
    o->setProperty ("van", "plugin");
    o->setProperty ("id", id);
    o->setProperty ("opname", w != niets);
    o->setProperty ("waar", namen[w]);
    o->setProperty ("bron", gastheer);
    const auto t = juce::JSON::toString (juce::var (o.release()), true);
    const auto n = static_cast<int> (t.getNumBytesAsUTF8());
    s.write (lokaal, scriptPoort, t.toRawUTF8(), n);
    s.write (lokaal, appPoort, t.toRawUTF8(), n);
}

bool Verbinding::stuurNaarHuis (Waar w, const Huis::Stop& stop) // enkel als er geen app en geen script is
{
    const auto h = Huis::lees();
    if (! h.gebruikt) return false;            // de lampen hangen aan de app
    const juce::String aan = w != niets ? "true" : "false"; // "opname" is de naam van voor versie 1.2, die blijft meegaan
    return h.vraag ("POST /api/webhook/" + h.haak, R"({"recording":)" + aan + R"(,"opname":)" + aan + R"(,"source":")" + namen[w] + R"(","from":"plugin"})", stop);
}

void Verbinding::run()
{
    juce::DatagramSocket s;
    s.bindToPort (0, lokaal); // een vrije poort: zo kunnen er meerdere plugins naast elkaar draaien
    mijnPoort = juce::jmax (0, s.getBoundPort());

    const Huis::Stop stop = [this] { return threadShouldExit(); };
    Waar was = niets;
    bool zelfAan = false;
    juce::int64 gemeld = 0, gepost = 0;
    while (! threadShouldExit())
    {
        if (s.waitUntilReady (true, 120) == 1)
        {
            char buf[2048];
            juce::String van;
            int vanPoort = 0;
            const auto n = s.read (buf, sizeof (buf), false, van, vanPoort);
            if (n > 0) lees (juce::String::fromUTF8 (buf, n));
            else wait (50);
        }

        const auto nu = juce::Time::currentTimeMillis();
        const auto w = eigen();
        if (nu - gemeld >= 1000) leesKeuze();
        if (w != was || nu - gemeld >= 1000) { meld (s, w); was = w; gemeld = nu; }

        const auto alleen = ! leeft (app) && ! leeft (script);
        if (alleen && w != niets && (! zelfAan || nu - gepost >= herhaalMs)) { zelfThuis = stuurNaarHuis (w, stop); zelfAan = true; gepost = nu; }
        else if (zelfAan && w == niets) { if (alleen) zelfThuis = stuurNaarHuis (niets, stop); zelfAan = false; }
        else if (! alleen) zelfAan = false; // app of script neemt het over
    }
    if (was != niets) meld (s, niets);
    if (zelfAan) stuurNaarHuis (niets, stop); // niets meer opzoeken: het laatst gevonden IP-adres volstaat
}

//==============================================================================
RecLicht::RecLicht()
    : AudioProcessor (BusesProperties().withInput ("In", juce::AudioChannelSet::stereo()).withOutput ("Out", juce::AudioChannelSet::stereo())),
      knoppen (*this, nullptr, "rec-licht", { std::make_unique<juce::AudioParameterBool> (juce::ParameterID { "hand", 1 }, "Red light", false,
                   juce::AudioParameterBoolAttributes().withStringFromValueFunction ([] (bool b, int) { return juce::String (b ? "On" : "Off"); })
                                                       .withValueFromStringFunction ([] (const juce::String& t) { return juce::StringArray { "aan", "on", "1" }.contains (t.trim().toLowerCase()); })) }),
      verbinding (*knoppen.getRawParameterValue ("hand"))
{
}

bool RecLicht::isBusesLayoutSupported (const BusesLayout& l) const
{
    return l.getMainInputChannelSet() == l.getMainOutputChannelSet() && ! l.getMainOutputChannelSet().isDisabled();
}

void RecLicht::luister()
{
    bool op = false;
    if (auto* k = getPlayHead()) if (const auto p = k->getPosition()) op = p->getIsRecording();
    verbinding.meldDaw (op);
}

void RecLicht::getStateInformation (juce::MemoryBlock& d)
{
    if (auto x = knoppen.copyState().createXml()) copyXmlToBinary (*x, d);
}

void RecLicht::setStateInformation (const void* d, int n)
{
    if (auto x = getXmlFromBinary (d, n)) if (x->hasTagName (knoppen.state.getType())) knoppen.replaceState (juce::ValueTree::fromXml (*x));
}

//==============================================================================
namespace kleur
{
    const juce::Colour boven { 0xff24282e }, onder { 0xff15181c }, tekst { 0xffeef0f2 }, zacht { 0xffa3aab2 }, vak { 0xff343a41 }, groen { 0xff34c759 }, rood { 0xffff5247 };
    void achtergrond (juce::Graphics& g, juce::Rectangle<int> r)
    {
        g.setGradientFill ({ boven, 0, 0, onder, 0, static_cast<float> (r.getHeight()), false });
        g.fillRect (r);
    }
}

/// Het tandwieltje.
class Tandwiel final : public juce::Button
{
public:
    Tandwiel() : juce::Button ("Rec-licht") { setMouseCursor (juce::MouseCursor::PointingHandCursor); }
    void vertaal() { const auto t = nl ("Instellingen", "Settings"); setTitle (t); setTooltip (t); }
    void paintButton (juce::Graphics& g, bool over, bool ingedrukt) override
    {
        const auto vlak = getLocalBounds().toFloat();
        if (over || ingedrukt || hasKeyboardFocus (false)) { g.setColour (kleur::vak); g.fillRoundedRectangle (vlak, 6.0f); }
        const auto m = vlak.getCentre();
        const auto s = vlak.getWidth() * 0.32f;
        juce::Path tanden;
        for (int i = 0; i < 8; ++i)
        {
            const auto h = juce::MathConstants<float>::twoPi * static_cast<float> (i) / 8.0f;
            tanden.startNewSubPath (m.getPointOnCircumference (s * 0.70f, h));
            tanden.lineTo (m.getPointOnCircumference (s, h));
        }
        g.setColour (over ? kleur::tekst : kleur::zacht);
        g.strokePath (tanden, juce::PathStrokeType (s * 0.38f, juce::PathStrokeType::mitered, juce::PathStrokeType::butt));
        g.drawEllipse (juce::Rectangle<float> (s * 1.16f, s * 1.16f).withCentre (m), s * 0.36f);
    }
};

/// Het blad achter het tandwieltje: waar staat Home Assistant, en welke taal wil je? Bedient de app je lampen zelf, dan valt er hier geen adres te kiezen.
class Instelblad final : public juce::Component, private juce::Timer
{
public:
    std::function<void()> dicht;

    Instelblad (Nakijker& k, const Verbinding& v) : kijker (k), verbinding (v)
    {
        setComponentID ("instelblad");
        veld.setComponentID ("adres");
        bewaar.setComponentID ("bewaar");
        terug.setComponentID ("terug");
        setFocusContainerType (FocusContainerType::keyboardFocusContainer);
        engels.setComponentID ("taal-en");
        ned.setComponentID ("taal-nl");
        for (auto* c : std::initializer_list<juce::Component*> { &veld, &terug, &bewaar, &engels, &ned }) addAndMakeVisible (c);
        veld.setFont (juce::Font (juce::FontOptions (16.0f)));
        veld.setIndents (9, 0);
        veld.setJustification (juce::Justification::centredLeft);
        veld.setTextToShowWhenEmpty (Huis().naam, juce::Colour (0xff6b7178));
        veld.setColour (juce::TextEditor::backgroundColourId, juce::Colour (0xff0f1215));
        veld.setColour (juce::TextEditor::textColourId, kleur::tekst);
        veld.setColour (juce::TextEditor::outlineColourId, juce::Colour (0xff4a5058));
        veld.setColour (juce::TextEditor::focusedOutlineColourId, kleur::zacht);
        veld.setColour (juce::TextEditor::highlightColourId, juce::Colour (0xff4a5058));
        veld.setColour (juce::TextEditor::highlightedTextColourId, kleur::tekst);
        veld.setColour (juce::CaretComponent::caretColourId, kleur::tekst);
        veld.onReturnKey = [this] { bewaren(); };
        veld.onEscapeKey = [this] { sluit(); };
        for (auto* k : { &terug, &bewaar, &engels, &ned })
        {
            k->setColour (juce::TextButton::buttonColourId, k == &bewaar ? kleur::tekst : kleur::vak);
            k->setColour (juce::TextButton::textColourOffId, k == &bewaar ? kleur::onder : kleur::tekst);
            k->setColour (juce::TextButton::buttonOnColourId, kleur::tekst);
            k->setColour (juce::TextButton::textColourOnId, kleur::onder);
            k->setColour (juce::ComboBox::outlineColourId, juce::Colours::transparentBlack);
        }
        for (auto* k : { &engels, &ned })
        {
            k->setClickingTogglesState (true);
            k->setRadioGroupId (1);
            k->setConnectedEdges (k == &engels ? juce::Button::ConnectedOnRight : juce::Button::ConnectedOnLeft);
            k->onClick = [this] { zetTaal (ned.getToggleState()); timerCallback(); };
        }
        vertaal();
        terug.onClick = [this] { sluit(); };
        bewaar.onClick = [this] { bewaren(); };
    }

    void open()
    {
        leesKeuze();
        zetThuis (langsThuis());
        adres = Huis::lees().tekst();
        veld.setText (adres, false);
        bewaard = fout = zelf = false;
        setVisible (true);
        toFront (false);
        startTimerHz (10);
        timerCallback();
        if (isShowing()) { if (thuis) veld.grabKeyboardFocus(); else terug.grabKeyboardFocus(); }
    }
    void sluit() { stopTimer(); setVisible (false); if (dicht) dicht(); }

    void bewaren()
    {
        const auto ok = Huis::wijzig ([this] (Huis& h)
        {
            const auto was = h.tekst();
            fout = ! h.zet (veld.getText().trim().isEmpty() ? Huis().naam : veld.getText());
            if (h.tekst() != was) { h.ip.clear(); h.ipVan.clear(); }
            if (! fout) adres = h.tekst();
            return ! fout;
        });
        if (! fout)
        {
            bewaard = ok;
            veld.setText (adres, false);
            zelf = false;
        }
        timerCallback();
    }

private:
    void zetThuis (bool t)
    {
        thuis = t;
        veld.setVisible (t);
        bewaar.setVisible (t);
        repaint();
    }
    void vertaal()
    {
        nederlands = inHetNederlands();
        setTitle (nl ("Instellingen", "Settings"));
        veld.setTitle (nl ("Intern IP-adres van Home Assistant", "Internal IP address of Home Assistant"));
        terug.setButtonText (nl ("Terug", "Back"));
        bewaar.setButtonText (nl ("Bewaren", "Save"));
        (nederlands ? ned : engels).setToggleState (true, juce::dontSendNotification);
        repaint();
    }
    void resized() override
    {
        auto r = getLocalBounds().reduced (20, 18);
        auto t = r.withHeight (24).translated (0, -2).removeFromRight (172);
        engels.setBounds (t.removeFromLeft (80));
        ned.setBounds (t);
        r.removeFromTop (54);
        veld.setBounds (r.removeFromTop (34));
        auto k = r.removeFromBottom (30);
        terug.setBounds (k.removeFromLeft (110));
        bewaar.setBounds (k.removeFromRight (110));
    }
    void paint (juce::Graphics& g) override
    {
        kleur::achtergrond (g, getLocalBounds());
        g.setColour (kleur::tekst);
        g.setFont (juce::Font (juce::FontOptions (16.0f, juce::Font::bold)));
        g.drawText (nl ("Instellingen", "Settings"), 20, 18, getWidth() - 40 - 176, 20, juce::Justification::centredLeft);
        g.setColour (kleur::zacht);
        g.setFont (juce::Font (juce::FontOptions (13.0f)));
        if (thuis)
        {
            g.drawText (nl ("Intern IP-adres van Home Assistant", "Internal IP address of Home Assistant"), 20, 46, getWidth() - 40, 18, juce::Justification::centredLeft);
            g.drawText (nl ("Geldt ook voor de app en voor Live.", "Also applies to the app and to Live."), 20, 138, getWidth() - 40, 18, juce::Justification::centredLeft);
        }
        else g.drawFittedText (nl ("De app Rec-licht bedient je lampen. Je kiest ze daar, in de menubalk van je Mac.", "The Rec-licht app controls your lights. You choose them there, in the menu bar of your Mac."), 20, 56, getWidth() - 40, 40, juce::Justification::topLeft, 2);
        g.setColour (lampje);
        g.fillEllipse (21.0f, 121.0f, 8.0f, 8.0f);
        g.setColour (kleur::tekst);
        g.drawText (stand, 37, 116, getWidth() - 57, 18, juce::Justification::centredLeft);
    }
    void timerCallback() override
    {
        using K = Nakijker;
        if (nederlands != inHetNederlands()) vertaal();
        if (thuis != langsThuis()) zetThuis (langsThuis());
        if (! thuis)
        {
            const auto v = verbinding.stand();
            zeg (! v.app ? nl ("Open de app Rec-licht", "Open the Rec-licht app") : v.thuis ? nl ("De app staat open", "The app is open") : v.stil + " " + nl ("antwoordt niet", "does not answer"), v.app && v.thuis ? kleur::groen : kleur::rood);
            return;
        }
        auto s = verbinding.volgensApp (adres);
        if (s == K::niets) // zonder de app kijken we zelf, anders vraagt macOS nodeloos of Live je netwerk op mag
        {
            if (! zelf) { zelf = true; kijker.kijk(); }
            s = kijker.stand();
        }
        const juce::String begin = bewaard ? nl ("Bewaard. ", "Saved. ") : juce::String();
        const auto t = fout ? nl ("Dat adres begrijp ik niet", "That is not a valid address") : begin + (s == K::goed ? nl ("Home Assistant antwoordt", "Home Assistant answers") : s == K::fout ? nl ("Geen antwoord op dit adres", "No answer at this address") : nl ("Even kijken...", "Checking..."));
        zeg (t, fout || s == K::fout ? kleur::rood : s == K::goed ? kleur::groen : kleur::zacht);
    }
    void zeg (const juce::String& t, juce::Colour l)
    {
        if (t == stand && l == lampje) return;
        stand = t;
        lampje = l;
        setDescription (t); // voor wie het laat voorlezen
        repaint();
    }

    Nakijker& kijker; // van de plugin zelf: zo hapert het sluiten van het venster nooit
    const Verbinding& verbinding;
    juce::TextEditor veld;
    juce::TextButton terug, bewaar, engels { "English" }, ned { "Nederlands" };
    juce::String stand, adres;
    juce::Colour lampje;
    bool bewaard = false, fout = false, zelf = false, nederlands = false, thuis = true;
};

class Bord final : public juce::AudioProcessorEditor, private juce::Timer
{
public:
    explicit Bord (RecLicht& e) : AudioProcessorEditor (e), eigenaar (e), blad (e.kijker, e.verbinding), koppeling (e.knoppen, "hand", knop)
    {
        e.verbinding.begin();
        leesKeuze();
        vertaal();
        knop.setColour (juce::ToggleButton::textColourId, juce::Colour (0xffc9ced4));
        knop.setColour (juce::ToggleButton::tickColourId, juce::Colour (0xffff5247));
        knop.setColour (juce::ToggleButton::tickDisabledColourId, juce::Colour (0xff6b7178));
        addAndMakeVisible (knop);
        addAndMakeVisible (wiel);
        addChildComponent (blad);
        wiel.setComponentID ("tandwiel");
        wiel.onClick = [this] { blad.open(); };
        blad.dicht = [this] { if (isShowing()) wiel.grabKeyboardFocus(); };
        setSize (340, 236);
        startTimerHz (30);
        timerCallback();
    }

    void resized() override
    {
        knop.setBounds (20, getHeight() - 36, getWidth() - 40, 26);
        wiel.setBounds (getWidth() - 20 - 30, getHeight() - 97, 30, 30);
        blad.setBounds (getLocalBounds());
    }

    void paint (juce::Graphics& g) override
    {
        const auto r = getLocalBounds().toFloat();
        kleur::achtergrond (g, getLocalBounds());

        const auto bak = r.withTrimmedBottom (92).reduced (20, 18), glas = bak.reduced (9);
        const auto l = gloed;
        for (int i = 6; i > 0 && l > 0.01f; --i) // zacht schijnsel rond het bord
        {
            g.setColour (juce::Colour (0xffff2a1f).withAlpha (0.055f * l));
            g.fillRoundedRectangle (bak.expanded (static_cast<float> (i) * 4.5f), 16.0f + static_cast<float> (i) * 4.0f);
        }
        g.setGradientFill ({ juce::Colour (0xff4a5058), 0, bak.getY(), juce::Colour (0xff2a2e34), 0, bak.getBottom(), false });
        g.fillRoundedRectangle (bak, 14.0f);
        const auto donker = juce::Colour (0xff3a0f0d), licht = juce::Colour (0xffe3291d), kern = juce::Colour (0xffff6a55);
        juce::ColourGradient v (donker.interpolatedWith (kern, l), glas.getCentreX(), glas.getCentreY(), donker.interpolatedWith (licht, l), glas.getX(), glas.getY(), true);
        g.setGradientFill (v);
        g.fillRoundedRectangle (glas, 8.0f);
        g.setGradientFill ({ juce::Colours::white.withAlpha (0.10f + 0.08f * l), 0, glas.getY(), juce::Colours::transparentWhite, 0, glas.getCentreY(), false });
        g.fillRoundedRectangle (glas.withTrimmedBottom (glas.getHeight() * 0.5f), 8.0f);

        g.setFont (juce::Font (juce::FontOptions (70.0f, juce::Font::bold)));
        g.setColour (juce::Colour (0xff8a3a34).interpolatedWith (juce::Colours::white, l));
        g.drawText ("REC", glas, juce::Justification::centred);

        g.setColour (juce::Colour (0xffeef0f2));
        g.setFont (juce::Font (juce::FontOptions (16.0f, juce::Font::bold)));
        g.drawText (titel, 20, static_cast<int> (bak.getBottom()) + 8, getWidth() - 40 - 36, 20, juce::Justification::centredLeft);
        g.setColour (juce::Colour (0xffa3aab2));
        g.setFont (juce::Font (juce::FontOptions (13.0f)));
        g.drawText (uitleg, 20, static_cast<int> (bak.getBottom()) + 27, getWidth() - 40 - 36, 18, juce::Justification::centredLeft);
    }

private:
    void vertaal()
    {
        nederlands = inHetNederlands();
        knop.setButtonText (nl ("Rood zetten met de hand", "Turn red by hand"));
        wiel.vertaal();
    }
    void timerCallback() override
    {
        using V = Verbinding;
        if (nederlands != inHetNederlands()) vertaal();
        const auto s = eigenaar.verbinding.stand();
        const auto rood = s.waar != V::niets;
        const auto live = gast.isAbletonLive();
        const auto stil = s.stil.isEmpty() ? nl ("Open de app Rec-licht", "Open the Rec-licht app") : s.stil + " " + nl ("antwoordt niet", "does not answer");
        const auto t = s.waar == V::arrangement ? nl ("Opname in Arrangement", "Recording in Arrangement") : s.waar == V::session ? nl ("Opname in Session", "Recording in Session")
                     : s.waar == V::hand ? nl ("Rood met de hand", "Red by hand") : s.waar == V::midi ? nl ("Opname via MIDI", "Recording via MIDI") : s.waar == V::daw ? nl ("Opname bezig", "Recording")
                     : live && ! s.gekoppeld ? nl ("Nog niet gekoppeld met Live", "Not connected to Live yet") : nl ("Klaar voor opname", "Ready to record");
        const auto u = rood ? (s.thuis ? nl ("Je lampen zijn rood", "Your lights are red") : stil)
                     : live && ! s.gekoppeld ? nl ("Kies RecLicht bij Control Surface in Live", "Choose RecLicht as Control Surface in Live") : ! s.thuis ? stil : nl ("Wordt vanzelf rood bij een opname", "Turns red when you record");
        const auto doel = rood ? 1.0f : 0.0f, nieuw = gloed + (doel - gloed) * 0.22f, rust = std::abs (doel - nieuw) < 0.004f ? doel : nieuw;
        if (t == titel && u == uitleg && juce::approximatelyEqual (rust, gloed)) return;
        titel = t; uitleg = u; gloed = rust;
        repaint();
    }

    RecLicht& eigenaar;
    juce::ToggleButton knop;
    Tandwiel wiel;
    Instelblad blad;
    juce::TooltipWindow tip { this };
    juce::AudioProcessorValueTreeState::ButtonAttachment koppeling;
    juce::PluginHostType gast;
    float gloed = 0.0f;
    bool nederlands = false;
    juce::String titel, uitleg;
};

juce::AudioProcessorEditor* RecLicht::createEditor() { return new Bord (*this); }
juce::AudioProcessor* JUCE_CALLTYPE createPluginFilter() { return new RecLicht(); }
