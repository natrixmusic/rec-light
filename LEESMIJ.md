# Rec-licht

**Je lampen worden rood zolang Ableton Live opneemt. Stop je, dan gaan ze terug zoals ze stonden.**

Rec-licht is een kleine gratis app voor de Mac. Hij zit in de menubalk, merkt wanneer Live echt opneemt en vertelt dat aan [Home Assistant](https://www.home-assistant.io), over je eigen netwerk. Er gaat niets naar het internet en je hebt geen account nodig.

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
- Ableton Live 12 op die Mac (Live 11 zou ook moeten werken, maar dat is nog niet geprobeerd)
- Home Assistant 2024.10 of nieuwer op hetzelfde netwerk, met minstens één lamp erin

## Instellen

Het duurt een minuut of vijf. De app leidt je er zelf door.

### 1. Zet de app op je Mac

1. Open de DMG en sleep **Rec-licht** naar **Programma's** (Applications).
2. Open Rec-licht vanuit de map Programma's.
3. macOS zegt dat het de app niet kan controleren. Klik op **Gereed** (Done). Gooi hem niet in de prullenmand.
4. Open **Systeeminstellingen**, ga naar **Privacy en beveiliging**, scrol naar beneden tot **Beveiliging** en klik op **Open toch** (Open Anyway). Bevestig met je wachtwoord.

Dat doe je één keer per versie. macOS vraagt het omdat Rec-licht niet ondertekend is met een betaald Apple-account voor ontwikkelaars. Alle broncode staat hier, als je ze wilt nakijken.

In de menubalk staat nu een klein rond icoon. Dat is Rec-licht. Klik erop, dan opent het paneel.

### 2. Vul het interne IP-adres van Home Assistant in

<img align="right" src="docs/nl-step-1.png" width="260" alt="Stap 1 in het paneel: het interne IP-adres invullen">

1. Ga in Home Assistant naar **Instellingen**, **Systeem**, **Netwerk**. Klik bij **Home Assistant-URL**, onder **Lokaal netwerk**, op **Kopiëren**. Je hebt nu een adres zoals `http://192.168.1.20:8123`.
2. Plak het in Rec-licht bij **IP-adres** en druk op Enter. Gewoon `192.168.1.20` typen mag ook.
3. Vraagt je Mac of Rec-licht apparaten op je lokale netwerk mag zoeken? Klik op **Sta toe** (Allow). Anders raakt de app niet bij Home Assistant.

Het bolletje naast Home Assistant wordt groen.

Is het bolletje meteen groen, dan vond Rec-licht hem al als `homeassistant.local`. Dan mag je het zo laten.

<br clear="right">

### 3. Kies je lampen

1. Klik in het paneel op **Kies mijn lampen**. Je browser opent Home Assistant, met de link al ingevuld.
2. Klik op **Voorbeeld** en daarna op **Importeer blueprint**.
3. Klik in de lijst op **Rec-licht: rood licht tijdens een opname**.
4. Kies je lampen, en als je wilt een kleur en helderheid. Klik op **Opslaan**.
5. Ga terug naar Rec-licht en klik op **Rood zetten**. Je lampen moeten rood worden. Klik op **Uitzetten** en ze gaan terug.

<img src="docs/nl-lights.png" width="640" alt="Het formulier in Home Assistant waar je de lampen, de kleur en de helderheid kiest">

Zonder de app kan je de blueprint ook toevoegen:

[![Open je Home Assistant en importeer de blueprint](https://my.home-assistant.io/badges/blueprint_import.svg)](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fnatrixmusic%2Frec-light%2Fblob%2Fmain%2Fhome-assistant%2Frec-licht-nl.yaml)

### 4. Koppel Ableton Live

1. Klik in het paneel op **Koppel met Ableton Live**.
2. Sluit Live helemaal af en open het opnieuw.
3. Open in Live **Settings** (Cmd en komma) en ga naar **Tempo & MIDI**. In oudere versies heet dat **Link, Tempo & MIDI**.
4. Kies bij **Control Surface** in een leeg vak **RecLicht**. Laat Input en Output op None staan.

Het bolletje naast Ableton Live wordt groen. Neem iets op: in de menubalk staat een rood bordje **REC** en je lampen zijn rood tot je stopt.

Tot slot vraagt de app of hij vanzelf mag opstarten met je Mac. Zeg ja, dan moet je er nooit meer aan denken.

## De plugin

<img align="right" src="docs/nl-plugin.png" width="300" alt="Het venster van de Rec-licht-plugin met een brandend REC-bord">

Bij het koppelen komt er ook een VST3-plugin mee die **Rec-licht** heet. Je hebt hem niet nodig, maar hij is handig:

- Hij toont een groot REC-bord in een eigen venster, bijvoorbeeld op een tweede scherm.
- Met **Rood zetten met de hand** bedien je de lampen zelf. Die knop kan je ook automatiseren.
- Achter het tandwieltje kan je het IP-adres wijzigen.

Zet hem op je Main-spoor. Hij raakt je geluid nooit aan.

Vind je hem niet in Live? Zet bij Settings, Plug-Ins **VST3 System Folders** aan.

<br clear="right">

## Met een knop, een pedaal of een ander muziekprogramma

- **Een knop of pedaal:** klik in het paneel naast MIDI op **Leer** en druk op je knop. Met **Elke druk zet hem om** maakt de ene druk de lampen rood en zet de volgende ze uit.
- **Een ander muziekprogramma:** voeg in de instellingen daarvan een **Mackie Control** toe en kies **Rec-licht** als poort waar hij naar stuurt. Het opnamelampje ervan stuurt dan je lampen. MMC Record en Stop werken ook.
- **De plugin** werkt ook alleen, in programma's die aan hun plugins vertellen dat ze opnemen.

Rec-licht is gemaakt voor Ableton Live en daarmee getest. De andere manieren zijn getest met nagebootste signalen, niet met elk programma.

## Goed om te weten

- In het Arrangement worden de lampen rood zodra de opname echt loopt, het aftellen telt mee. In Session zijn ze rood zolang er een clip opgenomen wordt. Enkel een spoor klaarzetten voor opname doet nog niets.
- Staat de app niet open? Dan stuurt het script in Live het seintje zelf.
- Loopt je Mac vast of valt je netwerk weg? Home Assistant zet de lampen terug als het 45 seconden niets meer hoort.
- Zet iemand een lamp om tijdens een opname? Binnen 15 seconden is ze weer rood.
- Kies in Home Assistant de lampen zelf en geen hele Hue-kamer. Dan gaat elke lamp terug naar haar eigen kleur.
- Een slimme stekker mag ook, bijvoorbeeld met een oud "On air"-bord eraan.

## Het werkt niet

| Wat je ziet | Wat je doet |
| --- | --- |
| **Home Assistant: Antwoordt niet** | Open `http://` + je IP-adres + `:8123` in de browser op dezelfde Mac. Lukt dat ook niet, dan klopt het adres niet. Lukt het wel, zet Rec-licht dan aan bij Systeeminstellingen, Privacy en beveiliging, **Lokaal netwerk**. |
| **Home Assistant: Antwoordt niet**, en je Home Assistant werkt enkel met `https` | Rec-licht praat gewone `http` op je eigen netwerk. Heb je in Home Assistant zelf een certificaat ingesteld, dan kan hij er niet bij. |
| **Bereikbaar, maar de lampen veranderen niet** | Open de automatisering in Home Assistant en kies **Acties uitvoeren** in het menu met de drie puntjes. Worden de lampen nu wel rood? Dan is de webhook-ID in de automatisering niet `rec-licht`. Worden ze niet rood, kijk dan welke lampen je koos en of de automatisering aan staat. |
| **RecLicht staat niet in de lijst bij Control Surface** | Sluit Live helemaal af en open het opnieuw. Nog niet? Klik nog eens op **Koppel met Ableton Live**. |
| **Ableton Live: Niet gekoppeld** | Kies RecLicht bij Control Surface, in één vak. |
| **De app wil niet openen** | Zie stap 1: Systeeminstellingen, Privacy en beveiliging, **Open toch**. Die knop staat er ongeveer een uur nadat je de app probeerde te openen. |

Zit je nog vast? [Meld het hier](https://github.com/natrixmusic/rec-light/issues) en zet erbij welke versie onderaan in het paneel staat, welke macOS je hebt en welke Live.

## Hoe het werkt

```mermaid
flowchart LR
  subgraph Mac["Je Mac"]
    L["Ableton Live<br>script RecLicht"] <--> A["Rec-licht<br>in de menubalk"]
    P["Plugin Rec-licht"] <--> L
    P <--> A
    M["MIDI"] --> A
  end
  A -- "webhook, op je eigen netwerk" --> H["Home Assistant"]
  L -. "enkel als de app niet open staat" .-> H
  H --> R["Je lampen"]
```

Live vertelt aan plugins niet dat het opneemt. Een script bij Control Surface ziet het wel, dus dat kijkt mee: tien keer per seconde gaat het na of er echt opgenomen wordt. Aan je set verandert het niets.

Op de Mac praat alles via `127.0.0.1`, UDP-poorten 47799 en 47800. De app stuurt een seintje naar Home Assistant als een opname begint, herhaalt dat om de 15 seconden en stuurt er nog een als ze stopt.

### Zelf een automatisering maken

De blueprint is niet verplicht. Elke automatisering met een webhook als trigger werkt. De Mac stuurt een `POST` naar `/api/webhook/rec-licht` met deze JSON:

```json
{ "recording": true, "source": "arrangement", "from": "app" }
```

`source` is `arrangement`, `session`, `midi`, `daw` (een ander programma) of `hand` (de knop). `from` is `app`, `live` of `plugin`. Er zit ook nog een ouder veld `opname` in, dat is hetzelfde als `recording`.

### Het bestand met de instellingen

De app, de plugin en het script delen één bestand: `~/Library/Application Support/Rec-licht/instellingen.json`.

| Veld | Betekenis | Gewoonlijk |
| --- | --- | --- |
| `home_assistant` | IP-adres of naam van Home Assistant | `homeassistant.local` |
| `poort` | de poort | `8123` |
| `webhook` | de webhook-ID, dezelfde als in de automatisering | `rec-licht` |
| `aftellen` | ook rood tijdens het aftellen | `true` |
| `midi_overdub` | ook rood bij MIDI-overdub in Session | `true` |

Twee studio's in één huis? Geef elke Mac een eigen `webhook` en maak voor elk een automatisering.

## Verwijderen

1. Zet **Start vanzelf mee op** uit in het paneel en klik op **Stop**.
2. Gooi Rec-licht weg uit Programma's, `Rec-licht.vst3` uit `~/Library/Audio/Plug-Ins/VST3` en de map `RecLicht` uit `Remote Scripts` in je User Library van Ableton.
3. Gooi de map `~/Library/Application Support/Rec-licht` weg.
4. Verwijder de automatisering in Home Assistant.

## Zelf bouwen

Je hebt een Mac met Xcode en CMake nodig. In [build.yml](.github/workflows/build.yml) staat elke stap: dat is wat hier op GitHub elke versie bouwt en test.

| Map | Wat zit erin |
| --- | --- |
| `app/` | de app in de menubalk, in Swift |
| `plugin/` | de VST3-plugin, met [JUCE](https://juce.com) |
| `ableton/` | het script voor Live, in Python |
| `home-assistant/` | de blueprint, in het Engels en het Nederlands |
| `hulp/` | inpakken, icoon en proeven op een echte Mac |

Elke versie wordt vanzelf getest op macOS 15 en 26, op Apple silicon en Intel, met een nagebootste Live. De blueprint wordt getest in een echte Home Assistant, de oudste versie die mag en een recente. Met een echte Live is versie 1.0 geprobeerd, in Live 12 Suite op een Mac mini M4.

## Licentie

[AGPL-3.0](LICENSE): vrij te gebruiken, te wijzigen en te delen. Deel je een gewijzigde versie, deel dan ook de broncode. De plugin gebruikt JUCE en de VST3 SDK.

VST is een handelsmerk van Steinberg Media Technologies GmbH. Ableton en Live zijn handelsmerken van Ableton AG. Rec-licht is een hobbyproject en heeft geen banden met Ableton, Steinberg, Apple of Home Assistant.
