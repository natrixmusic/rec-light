# Rec-licht

**Je lampen worden rood zolang je opneemt. Stop je, dan gaan ze terug zoals ze stonden.**

Rec-licht is een kleine gratis app voor de Mac. Hij zit in de menubalk, merkt wanneer je muziekprogramma echt opneemt en zet dan je lampen rood: met **Philips Hue**, met **Matter**, of via [Home Assistant](https://www.home-assistant.io). Hij is gemaakt voor Ableton Live, en luistert ook naar Logic Pro, Pro Tools, Cubase, Reaper en [de meeste andere muziekprogramma's](#een-ander-muziekprogramma). Er gaat niets naar het internet en je hebt geen account nodig.

*English? [Read the manual in English](README.md).*

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/nl-ready-dark.png"><img src="docs/nl-ready.png" width="300" alt="Het paneel van Rec-licht: klaar voor opname, met een donker REC-bord"></picture>
  &nbsp;&nbsp;
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/nl-recording-dark.png"><img src="docs/nl-recording.png" width="300" alt="Het paneel van Rec-licht tijdens een opname: het REC-bord brandt rood"></picture>
</p>

## Downloaden

### [⬇ Download Rec-licht.dmg](https://github.com/natrixmusic/rec-light/releases/latest/download/Rec-licht.dmg)

Je hebt nodig:

- een Mac met macOS 14 of nieuwer (Apple silicon of Intel)
- Ableton Live 12 op die Mac (Live 11 zou ook moeten werken, maar dat is nog niet geprobeerd), of [een ander muziekprogramma](#een-ander-muziekprogramma)
- lampen die werken met **Philips Hue** (de vierkante Hue Bridge of de Bridge Pro), met **Matter**, of met **Home Assistant** (2024.10 of nieuwer), op hetzelfde netwerk als je Mac

## Instellen

Het duurt een minuut of vijf. De app leidt je er zelf door.

### 1. Zet de app op je Mac

1. Open de DMG en sleep **Rec-licht** naar **Programma's** (Applications).
2. Open Rec-licht vanuit de map Programma's.
3. macOS zegt dat het de app niet kan controleren. Klik op **Gereed** (Done). Gooi hem niet in de prullenmand.
4. Open **Systeeminstellingen**, ga naar **Privacy en beveiliging**, scrol naar beneden tot **Beveiliging** en klik op **Open toch** (Open Anyway). Bevestig met je wachtwoord.

Dat doe je één keer per versie. macOS vraagt het omdat Rec-licht niet ondertekend is met een betaald Apple-account voor ontwikkelaars. Alle broncode staat hier, als je ze wilt nakijken.

In de menubalk staat nu een klein rond icoon. Dat is Rec-licht. Klik erop, dan opent het paneel.

### 2. Kies je lampen

<img align="right" src="docs/nl-choose.png" width="260" alt="Stap 1 in het paneel: Philips Hue, Matter of Home Assistant">

Het paneel vraagt waarmee je je lampen bedient:

- **Philips Hue**: je hebt een Hue Bridge.
- **Matter**: je lampen zijn van een ander merk en werken met Matter. Kijk of het Matter-logo op de doos staat.
- **Home Assistant**: je hebt thuis Home Assistant. Dat werkt met bijna elk merk.

Heb je er meer dan één? Begin met een ervan. De andere kan je later toevoegen.

Vraagt je Mac of Rec-licht apparaten op je lokale netwerk mag zoeken? Klik op **Sta toe** (Allow). Anders raakt de app niet bij je lampen.

<br clear="right">

#### Met Philips Hue

<img align="right" src="docs/nl-hue-lights.png" width="260" alt="Stap 2 in het paneel: de Hue-lampen aanvinken die rood moeten worden">

1. Klik op **Philips Hue**. Rec-licht zoekt je Hue Bridge op je eigen netwerk.
2. Druk op de ronde knop op je Hue Bridge. Dat doe je maar één keer.
3. Vink de lampen aan die rood moeten worden.
4. Klik op **Test**. Ze worden drie seconden rood en gaan dan terug zoals ze stonden.
5. Klik op **Klaar**.

Een lamp zonder kleur of een slimme stekker gaat gewoon aan.

Vindt Rec-licht je bridge niet? Typ dan haar IP-adres in het paneel. Je vindt het in de Hue-app, bij de instellingen van je bridge.

<br clear="right">

#### Met Matter

<img align="right" src="docs/nl-matter-code.png" width="260" alt="Stap 1 in het paneel: de koppelcode van je lamp typen">

Matter is een standaard waar veel merken aan meedoen. Je lamp blijft gewoon in de app waar ze nu in zit. Rec-licht komt er alleen bij.

1. Klik op **Matter**.
2. Laat de app waar je lamp al in zit een koppelcode maken. [Waar vind ik die code?](#waar-vind-ik-de-koppelcode)
3. Typ de code in Rec-licht en klik op **Koppel**. Doe dat meteen, want de code werkt maar enkele minuten.
4. Vink de lampen aan die rood moeten worden.
5. Klik op **Test**. Ze worden drie seconden rood en gaan dan terug zoals ze stonden.
6. Klik op **Klaar**.

Kocht je je lampen een voor een? Dan heeft elke lamp een eigen code: klik op **Koppel nog een lamp of bridge**. Een bridge of hub heeft maar één code nodig voor al haar lampen.

<br clear="right">

##### Waar vind ik de koppelcode?

De namen staan hier in het Engels. In jouw app staat het misschien in het Nederlands.

| Je lamp zit in | Waar je moet kijken |
| --- | --- |
| Apple Woning | De instellingen van de lamp: **Turn On Pairing Mode**, en dan **Copy Code**. |
| Google Home | Houd je vinger op de lamp, dan **Settings**, **Linked Matter apps & services**, **Link apps & services**, **Use pairing code**. |
| Amazon Alexa | **Devices**, je lamp, **Other Assistants and Apps**, **Add Another**. |
| SmartThings | Je lamp, de drie puntjes, **Share with other services**, **Share device**. |
| Tapo | De instellingen van de lamp: **Matter Setup Code**. |
| Home Assistant | **Settings**, **Connectivity**, **Matter**, **Devices**, je lamp, **Share device**. |
| Een andere app | Zoek naar Matter bij de instellingen van de lamp. |

De code op de lamp zelf werkt hier niet. Is je lamp nieuw? Zet ze dan eerst in een van deze apps, zodat ze op je netwerk komt.

Heb je een Hue Bridge? Kies dan **Philips Hue** en niet Matter. Zo komen ook effecten en bewegende scènes terug.

#### Met Home Assistant

<img align="right" src="docs/nl-step-1.png" width="260" alt="Stap 1 in het paneel: het interne IP-adres invullen">

Vertel Rec-licht eerst waar je Home Assistant staat:

1. Klik op **Home Assistant**.
2. Ga in Home Assistant naar **Instellingen**, **Systeem**, **Netwerk**. Klik bij **Home Assistant-URL**, onder **Lokaal netwerk**, op **Kopiëren**. Je hebt nu een adres zoals `http://192.168.1.20:8123`.
3. Plak het in Rec-licht bij **IP-adres** en druk op Enter. Gewoon `192.168.1.20` typen mag ook.

Het bolletje naast Home Assistant wordt groen.

Is het bolletje meteen groen, dan vond Rec-licht hem al als `homeassistant.local`. Dan mag je het zo laten.

<br clear="right">

Kies daarna je lampen:

1. Klik in het paneel op **Kies mijn lampen**. Je browser opent Home Assistant, met de link al ingevuld.
2. Klik op **Voorbeeld** en daarna op **Importeer blueprint**.
3. Klik in de lijst op **Rec-licht: rood licht tijdens een opname**.
4. Kies je lampen, en als je wilt een kleur en helderheid. Klik op **Opslaan**.
5. Ga terug naar Rec-licht en klik op **Rood zetten**. Je lampen moeten rood worden. Klik op **Uitzetten** en ze gaan terug.

<img src="docs/nl-lights.png" width="640" alt="Het formulier in Home Assistant waar je de lampen, de kleur en de helderheid kiest">

Zonder de app kan je de blueprint ook toevoegen:

[![Open je Home Assistant en importeer de blueprint](https://my.home-assistant.io/badges/blueprint_import.svg)](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fnatrixmusic%2Frec-light%2Fblob%2Fmain%2Fhome-assistant%2Frec-licht-nl.yaml)

### 3. Koppel je muziekprogramma

Gebruik je iets anders dan Ableton Live? Ga dan naar [een ander muziekprogramma](#een-ander-muziekprogramma).

1. Klik in het paneel op **Koppel met Ableton Live**.
2. Sluit Live helemaal af en open het opnieuw.
3. Open in Live **Settings** (Cmd en komma) en ga naar **Tempo & MIDI**. In oudere versies heet dat **Link, Tempo & MIDI**.
4. Kies bij **Control Surface** in een leeg vak **RecLicht**. Laat Input en Output op None staan.

Het bolletje naast Ableton Live wordt groen. Neem iets op: in de menubalk staat een rood bordje **REC** en je lampen zijn rood tot je stopt.

Tot slot vraagt de app of hij vanzelf mag opstarten met je Mac. Zeg ja, dan moet je er nooit meer aan denken.

### Taal

Na de installatie is alles in het Engels. Kies **Nederlands** onderaan in het paneel, of achter het tandwieltje in de plugin. De andere volgt vanzelf.

## Een ander muziekprogramma

De meeste muziekprogramma's kunnen werken met een bedieningspaneel: een toestel met schuiven, knoppen en lampjes. Rec-licht doet zich zo voor. Je programma steekt zijn opnamelampje aan, en zo weet Rec-licht het. Het stuurt nooit iets dat je project kan veranderen.

Open eerst Rec-licht en dan je programma. In het paneel zie je welk programma het ziet, en wat je daar moet kiezen. Kies **Rec-licht** als input en als output:

| Programma | Wat je er kiest, één keer maar |
| --- | --- |
| Logic Pro | Start Logic opnieuw, het vindt Rec-licht vanzelf. Zo niet: **Control Surfaces**, **Setup**, **New**, **Install**, Mackie Control, met Rec-licht als output en input. |
| Pro Tools | **Setup**, **Peripherals**, **MIDI Controllers**: type **HUI**, met **Rec-licht HUI** bij Receive From en Send To. |
| Cubase, Nuendo | **Studio**, **Studio Setup**, het plusje, **Mackie Control**. Vanaf Cubase 16: **Settings**, **External Devices**. |
| Studio One | **Settings**, **External Devices**, **Add**, Mackie, **Control**. |
| Reaper | **Settings**, **Control/OSC/web**, **Add**, **Mackie Control Universal**. |
| Bitwig Studio | **Settings**, **Controllers**, **Add**, Mackie, **MCU Pro**. |
| FL Studio | **Options**, **MIDI Settings**: zet Rec-licht aan als output en als input, met hetzelfde poortnummer. Controller type **Mackie Control Universal**. |
| Digital Performer | **Setup**, **Control Surface Setup**: **Mackie Control** als driver en unit. |
| Reason | **Settings**, **MIDI**, **Add manually**: Mackie, **Control**. |
| LUNA | **Settings**, **Controllers**. |
| Ardour, Mixbus | **Preferences**, **Control Surfaces**, **Mackie**. |
| Waveform | **Settings**, **Control Surfaces**, **Mackie Control Universal**. |
| GarageBand | Kent geen bedieningspanelen. Je kan de plugin **Rec-licht** proberen op je masterspoor, bij Audio Units. |

**Liever niet, of staat het jouwe er niet bij?** Zet de plugin **Rec-licht** op je masterspoor, als VST3 of als Audio Unit. Dat werkt in programma's die aan hun plugins vertellen dat ze opnemen. Pro Tools kan hem niet openen.

Je kan in je programma ook zelf een **Mackie Control** toevoegen, met **Rec-licht** als input en output. Kent het enkel **HUI**? Kies dan **Rec-licht HUI**.

**Wat is er geprobeerd?** Elke versie wordt getest met een echte Reaper, op vier manieren: als Mackie Control, als HUI, en met de plugin als VST3 en als Audio Unit. De stappen voor de andere programma's komen van hun makers en van andere bedieningspanelen, en zijn nog niet geprobeerd. Lukte het bij jou, of net niet? [Laat het weten](https://github.com/natrixmusic/rec-light/issues).

## De plugin

<img align="right" src="docs/nl-plugin.png" width="300" alt="Het venster van de Rec-licht-plugin met een brandend REC-bord">

De knop in het paneel zet ook een plugin klaar die **Rec-licht** heet, als VST3 en als Audio Unit. Je hebt hem niet nodig, maar hij is handig:

- Hij toont een groot REC-bord in een eigen venster, bijvoorbeeld op een tweede scherm.
- Met **Rood zetten met de hand** bedien je de lampen zelf. Die knop kan je ook automatiseren.
- Achter het tandwieltje kan je het IP-adres en de taal wijzigen.

Zet hem op je Main-spoor. Hij raakt je geluid nooit aan.

Vind je hem niet in Live? Zet bij Settings, Plug-Ins **VST3 System Folders** aan.

<br clear="right">

## Met een knop of een pedaal

Klik in het paneel naast MIDI op **Leer** en druk op je knop. Met **Elke druk zet hem om** maakt de ene druk de lampen rood en zet de volgende ze uit.

MMC Record en Stop werken ook, op de poort **Rec-licht**.

## Goed om te weten

- In het Arrangement worden de lampen rood zodra de opname echt loopt, het aftellen telt mee. In Session zijn ze rood zolang er een clip opgenomen wordt. Enkel een spoor klaarzetten voor opname doet nog niets.
- Staat de app niet open? Met Home Assistant stuurt het script in Live het seintje dan zelf. Met Philips Hue en Matter moet de app open staan, dus laat hem vanzelf mee opstarten.
- Loopt je Mac vast of valt je netwerk weg? Home Assistant zet de lampen terug als het 45 seconden niets meer hoort. Met Philips Hue en Matter gaan ze terug zodra Rec-licht weer open staat.
- Zet iemand een lamp om tijdens een opname? Binnen 15 seconden is ze weer rood.
- Kies in Home Assistant de lampen zelf en geen hele Hue-kamer. Dan gaat elke lamp terug naar haar eigen kleur.
- Kies een lamp maar op één plaats: bij Philips Hue, bij Matter of in Home Assistant.
- Heeft een Matter-lamp geen stroom? De andere worden toch rood, en zij doet mee zodra ze weer stroom heeft.
- Een slimme stekker mag ook, bijvoorbeeld met een oud "On air"-bord eraan.

## Het werkt niet

| Wat je ziet | Wat je doet |
| --- | --- |
| **Home Assistant: Antwoordt niet** | Open `http://` + je IP-adres + `:8123` in de browser op dezelfde Mac. Lukt dat ook niet, dan klopt het adres niet. Lukt het wel, zet Rec-licht dan aan bij Systeeminstellingen, Privacy en beveiliging, **Lokaal netwerk**. |
| **Home Assistant: Antwoordt niet**, en je Home Assistant werkt enkel met `https` | Rec-licht praat gewone `http` op je eigen netwerk. Heb je in Home Assistant zelf een certificaat ingesteld, dan kan hij er niet bij. |
| **Bereikbaar, maar de lampen veranderen niet** | Open de automatisering in Home Assistant en kies **Acties uitvoeren** in het menu met de drie puntjes. Worden de lampen nu wel rood? Dan is de webhook-ID in de automatisering niet `rec-licht`. Worden ze niet rood, kijk dan welke lampen je koos en of de automatisering aan staat. |
| **Philips Hue: Niet gevonden** | Zit je Mac op hetzelfde netwerk als de bridge, en niet op een gastnetwerk? Staat Rec-licht aan bij Systeeminstellingen, Privacy en beveiliging, **Lokaal netwerk**? Je kan ook het IP-adres van de bridge in het paneel typen. |
| **Philips Hue: Antwoordt niet** | Kijk naar de stekker en de netwerkkabel van de bridge. Gaf je router haar een ander adres? Dan vindt Rec-licht haar vanzelf terug. |
| **Philips Hue: Te oud** | Werk je bridge bij in de Hue-app. De allereerste bridge, de ronde, werkt enkel via Home Assistant. |
| **Matter: Dat lukte niet** | Maak een nieuwe code en typ die meteen. Zit je Mac op hetzelfde netwerk als de lamp, en niet op een gastnetwerk? Staat Rec-licht aan bij Systeeminstellingen, Privacy en beveiliging, **Lokaal netwerk**? Een lamp kan maar in een beperkt aantal apps zitten, dus haal ze weg uit een app die je niet meer gebruikt. |
| **Matter: Antwoordt niet** | Heeft de lamp stroom, ook aan de schakelaar op de muur? Staat Rec-licht aan bij Systeeminstellingen, Privacy en beveiliging, **Lokaal netwerk**? |
| **RecLicht staat niet in de lijst bij Control Surface** | Sluit Live helemaal af en open het opnieuw. Nog niet? Klik nog eens op **Koppel met Ableton Live**. |
| **Ableton Live: Niet gekoppeld** | Kies RecLicht bij Control Surface, in één vak. |
| **Een ander programma: Niet gekoppeld** | Open eerst Rec-licht en dan je programma. Is Rec-licht gekozen als input **en** als output? |
| **De app wil niet openen** | Zie stap 1: Systeeminstellingen, Privacy en beveiliging, **Open toch**. Die knop staat er ongeveer een uur nadat je de app probeerde te openen. |

Zit je nog vast? [Meld het hier](https://github.com/natrixmusic/rec-light/issues) en zet erbij welke versie onderaan in het paneel staat, welke macOS je hebt en welk muziekprogramma.

## Hoe het werkt

```mermaid
flowchart LR
  subgraph Mac["Je Mac"]
    L["Ableton Live<br>script RecLicht"] <--> A["Rec-licht<br>in de menubalk"]
    P["Plugin Rec-licht"] <--> L
    P <--> A
    D["Logic, Pro Tools, Cubase, Reaper…"] -- "Mackie Control of HUI" --> A
    M["Je knop of pedaal"] -- MIDI --> A
  end
  A -- "op je eigen netwerk" --> B["Hue Bridge"]
  A -- "Matter, op je eigen netwerk" --> R["Je lampen"]
  A -- "webhook, op je eigen netwerk" --> H["Home Assistant"]
  L -. "enkel als de app niet open staat" .-> H
  B --> R
  H --> R
```

Live vertelt aan plugins niet dat het opneemt. Een script bij Control Surface ziet het wel, dus dat kijkt mee: tien keer per seconde gaat het na of er echt opgenomen wordt. Aan je set verandert het niets.

Andere programma's zien twee MIDI-poorten: **Rec-licht** spreekt Mackie Control, **Rec-licht HUI** spreekt HUI. Rec-licht kijkt enkel naar de lampjes van Record en Stop. Knippert Record, dan staat het klaar. Blijft het branden, dan loopt de opname.

Op de Mac praten de app, de plugin en het script via `127.0.0.1`, UDP-poorten 47799 en 47800.

**Philips Hue.** De app praat zelf met je bridge, op de manier die Philips Hue daarvoor voorziet. Hij vindt de bridge met Bonjour, dus er gaat niets naar het internet. Als je op de knop drukt, geeft de bridge een sleutel aan Rec-licht. Die sleutel, de vingerafdruk van het certificaat van de bridge en de lampen die je koos, staan in `~/Library/Application Support/Rec-licht/hue.json`, en enkel jij kan dat bestand lezen. Voor je lampen rood worden, schrijft Rec-licht op hoe ze stonden: helderheid, kleur, wit, kleurverloop, effect en bewegende scène.

**Matter.** De app gebruikt de Matter-software die in macOS zelf zit. Hij bedient je lampen zelf, naast de apps die je al gebruikt, zonder Bluetooth en zonder Apple-account. Zijn sleutels, je toestellen en de lampen die je koos, staan in `matter.json` en `matter-net.json` in dezelfde map, en enkel jij kan die bestanden lezen. Voor je lampen rood worden, schrijft Rec-licht op hoe ze stonden: aan of uit, helderheid, en kleur of wit.

**Home Assistant.** De app stuurt een seintje naar Home Assistant als een opname begint, herhaalt dat om de 15 seconden en stuurt er nog een als ze stopt.

### Zelf een automatisering maken

De blueprint is niet verplicht. Elke automatisering met een webhook als trigger werkt. De Mac stuurt een `POST` naar `/api/webhook/rec-licht` met deze JSON:

```json
{ "recording": true, "source": "arrangement", "from": "app" }
```

`source` is `arrangement` of `session` (Live), `midi` (een bedieningspaneel of je eigen knop), `daw` (een programma dat het aan de plugin vertelt) of `hand` (de knop in het paneel). `from` is `app`, `live` of `plugin`. Er zit ook nog een ouder veld `opname` in, dat is hetzelfde als `recording`.

### Het bestand met de instellingen

De app, de plugin en het script delen één bestand: `~/Library/Application Support/Rec-licht/instellingen.json`.

| Veld | Betekenis | Gewoonlijk |
| --- | --- | --- |
| `home_assistant` | IP-adres of naam van Home Assistant | `homeassistant.local` |
| `poort` | de poort | `8123` |
| `webhook` | de webhook-ID, dezelfde als in de automatisering | `rec-licht` |
| `aftellen` | ook rood tijdens het aftellen | `true` |
| `midi_overdub` | ook rood bij MIDI-overdub in Session | `true` |
| `taal` | de taal: `en` of `nl` | `en` |
| `wegen` | waarmee je lampen bediend worden: `hue`, `matter`, `ha`, of meer dan één | wat je koos in het paneel |

Twee studio's in één huis? Geef elke Mac een eigen `webhook` en maak voor elk een automatisering.

## Verwijderen

1. Gebruik je Matter? Klik ernaast op **Kies** en dan op **Ontkoppel**, dan vergeten je lampen Rec-licht.
2. Zet **Start vanzelf mee op** uit in het paneel en klik op **Stop**.
3. Gooi Rec-licht weg uit Programma's, `Rec-licht.vst3` uit `~/Library/Audio/Plug-Ins/VST3`, `Rec-licht.component` uit `~/Library/Audio/Plug-Ins/Components` en de map `RecLicht` uit `Remote Scripts` in je User Library van Ableton.
4. Gooi de map `~/Library/Application Support/Rec-licht` weg.
5. Gebruikte je Home Assistant? Verwijder daar de automatisering.

## Zelf bouwen

Je hebt een Mac met Xcode en CMake nodig. In [build.yml](.github/workflows/build.yml) staat elke stap: dat is wat hier op GitHub elke versie bouwt en test.

| Map | Wat zit erin |
| --- | --- |
| `app/` | de app in de menubalk, in Swift |
| `plugin/` | de plugin, VST3 en Audio Unit, met [JUCE](https://juce.com) |
| `ableton/` | het script voor Live, in Python |
| `home-assistant/` | de blueprint, in het Engels en het Nederlands |
| `hulp/` | inpakken, icoon en proeven op een echte Mac |

Elke versie wordt vanzelf getest op macOS 15 en 26, op Apple silicon en Intel, met een nagebootste Live en een echte Reaper. De blueprint wordt getest in een echte Home Assistant, de oudste versie die mag en een recente. Philips Hue en Matter worden getest met nagebootste lampen, en zijn nog niet geprobeerd met echte. Met een echte Live is versie 1.0 geprobeerd, in Live 12 Suite op een Mac mini M4.

## Licentie

[AGPL-3.0](LICENSE): vrij te gebruiken, te wijzigen en te delen. Deel je een gewijzigde versie, deel dan ook de broncode. De plugin gebruikt JUCE en de VST3 SDK.

VST is een handelsmerk van Steinberg Media Technologies GmbH. Ableton en Live zijn handelsmerken van Ableton AG. Ook de andere namen zijn van hun eigenaars. Rec-licht is een hobbyproject en heeft met geen van hen banden, ook niet met Philips Hue, Mackie, Apple of Home Assistant. Matter is een handelsmerk van de Connectivity Standards Alliance. Rec-licht is geen gecertificeerd Matter-product.
