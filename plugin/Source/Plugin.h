// Rec-licht: plugin voor de masterbus (VST3 en Audio Unit). Toont een REC-bord en houdt je lampen rood tijdens een opname.
//
// Ableton Live vertelt aan geen enkele plugin dat het opneemt. Daarom luistert deze plugin naar het script
// RecLicht in Live en naar de app Rec-licht in de menubalk. Veel andere programma's zeggen het wel zelf aan
// een plugin, en dan is er niets extra nodig. Het geluid gaat er altijd onveranderd door.
#pragma once
#include <juce_audio_utils/juce_audio_utils.h>

/// Na de installatie is alles Engels. In de plugin en in de app kies je zelf een taal, en de andere volgt.
bool inHetNederlands();
juce::String nl (const char* nederlands, const char* engels);
void leesKeuze();                              // gekozen in de app of in een andere plugin?
bool langsThuis();                             // gaan de lampen langs Home Assistant? Philips Hue en Matter bedient de app zelf
void zetTaal (bool nederlands);

/// Waar Home Assistant staat, en in welke taal alles staat. De app, de plugin en het script in Live delen daarvoor een bestand.
struct Huis
{
    juce::String naam { "homeassistant.local" }, haak { "rec-licht" }, ip, ipVan; // ip: het laatst gevonden adres in cijfers, voor het script
    juce::String taal { "en" };
    int poort = 8123;
    bool gebruikt = true;                      // false = in de app koos je enkel lampen die ze zelf bedient

    static juce::File bestand();
    static Huis lees();
    static bool wijzig (const std::function<bool (Huis&)>&); // leest, wijzigt en bewaart in een keer. false = niet bewaard
    bool bewaar() const;                       // laat al de rest in het bestand staan
    bool zet (const juce::String&);            // zelfde regels als in de app, false = geen adres
    juce::String tekst() const { return poort == 8123 ? naam : naam + ":" + juce::String (poort); }
    using Stop = std::function<bool()>;        // moet het wachten ophouden?
    bool vraag (const juce::String& eersteRegel, const juce::String& lijf, const Stop&) const; // true = antwoord 200
};

/// Kijkt in de achtergrond of Home Assistant antwoordt.
class Nakijker final : private juce::Thread
{
public:
    enum Stand { niets, bezig, goed, fout };
    Nakijker() : juce::Thread ("Rec-licht adres") {}
    ~Nakijker() override { stopThread (10000); } // een naam opzoeken kan even duren
    void kijk() { hoe = bezig; opnieuw = true; if (! isThreadRunning()) startThread (juce::Thread::Priority::low); notify(); }
    Stand stand() const { return static_cast<Stand> (hoe.load()); }

private:
    void run() override;
    std::atomic<int> hoe { niets };
    std::atomic<bool> opnieuw { false };
};

class Verbinding final : private juce::Thread
{
public:
    enum Waar { niets, arrangement, session, hand, midi, daw };
    struct Stand { Waar waar = niets; bool gekoppeld = false, app = false, thuis = true; juce::String stil; }; // stil: wat er niet antwoordt

    explicit Verbinding (std::atomic<float>& handKnop);
    ~Verbinding() override;
    void begin();
    Stand stand() const;
    Nakijker::Stand volgensApp (const juce::String& adres) const; // niets = er draait geen app, kijk zelf
    void meldDaw (bool neemtOp) { dawOpname = neemtOp; dawTijd = juce::Time::getMillisecondCounter(); }
    int poort() const { return mijnPoort.load(); }
    static juce::String gast();                // in welk programma zitten we?

private:
    struct Bron { std::atomic<juce::int64> t { 0 }; std::atomic<int> waar { 0 }; std::atomic<bool> thuis { true }; };
    void run() override;
    void lees (const juce::String&);
    void meld (juce::DatagramSocket&, Waar);
    bool stuurNaarHuis (Waar, const Huis::Stop&);
    Waar eigen() const;
    static bool leeft (const Bron&);

    std::atomic<float>& handAan;
    Bron script, app;
    std::atomic<bool> dawOpname { false }, zelfThuis { true };
    std::atomic<juce::uint32> dawTijd { 0 };
    std::atomic<int> mijnPoort { 0 }, appAntwoord { 0 };
    juce::CriticalSection slot;
    juce::String appAdres, appStil;
    const juce::String id { juce::Uuid().toString() }, gastheer { gast() };
};

class RecLicht final : public juce::AudioProcessor
{
public:
    RecLicht();
    void prepareToPlay (double, int) override { verbinding.begin(); }
    void releaseResources() override {}
    bool isBusesLayoutSupported (const BusesLayout&) const override;
    void processBlock (juce::AudioBuffer<float>&, juce::MidiBuffer&) override { luister(); }
    void processBlock (juce::AudioBuffer<double>&, juce::MidiBuffer&) override { luister(); }
    bool supportsDoublePrecisionProcessing() const override { return true; }
    juce::AudioProcessorEditor* createEditor() override;
    bool hasEditor() const override { return true; }
    const juce::String getName() const override { return "Rec-licht"; }
    bool acceptsMidi() const override { return false; }
    bool producesMidi() const override { return false; }
    double getTailLengthSeconds() const override { return 0.0; }
    int getNumPrograms() override { return 1; }
    int getCurrentProgram() override { return 0; }
    void setCurrentProgram (int) override {}
    const juce::String getProgramName (int) override { return "Rec-licht"; }
    void changeProgramName (int, const juce::String&) override {}
    void getStateInformation (juce::MemoryBlock&) override;
    void setStateInformation (const void*, int) override;

    juce::AudioProcessorValueTreeState knoppen;
    Verbinding verbinding;
    Nakijker kijker;

private:
    void luister();
};
