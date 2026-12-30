# Rec-licht

**Your lights turn red while Ableton Live is recording. When you stop, they go back to exactly how they were.**

Rec-licht ("rec light" in Dutch) is a small free app for the Mac. It sits in the menu bar, notices when Live is really recording, and tells [Home Assistant](https://www.home-assistant.io) about it over your own network. Nothing goes to the internet and you don't need an account.

*Nederlands? [Lees de handleiding in het Nederlands](LEESMIJ.md).*

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/en-ready-dark.png"><img src="docs/en-ready.png" width="300" alt="The Rec-licht panel: ready to record, with a dark REC sign"></picture>
  &nbsp;&nbsp;
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/en-recording-dark.png"><img src="docs/en-recording.png" width="300" alt="The Rec-licht panel while recording: the REC sign is lit red"></picture>
</p>

## Download

### [⬇ Download Rec-licht.dmg](https://github.com/natrixmusic/rec-light/releases/latest/download/Rec-licht.dmg)

You need:

- a Mac with macOS 14 or newer (Apple silicon or Intel)
- Ableton Live 12 on that Mac (Live 11 should work too, but that has not been tried yet)
- Home Assistant 2024.10 or newer on the same network, with at least one light in it

## Set it up

It takes about five minutes. The app walks you through it.

### 1. Install the app

1. Open the DMG and drag **Rec-licht** to **Applications**.
2. Open Rec-licht from your Applications folder.
3. macOS says it cannot check the app. Click **Done**, not Move to Trash.
4. Open **System Settings**, go to **Privacy & Security**, scroll down to **Security** and click **Open Anyway**. Confirm with your password.

You do this once for each version. macOS asks because Rec-licht is not signed with a paid Apple developer account. All the source code is here if you want to check it.

You now have a small round icon in the menu bar. That is Rec-licht. Click it to open the panel.

### 2. Fill in the internal IP address of Home Assistant

<img align="right" src="docs/en-step-1.png" width="260" alt="Step 1 in the panel: type the internal IP address">

1. In Home Assistant, go to **Settings**, **System**, **Network**. Under **Home Assistant URL**, at **Local network**, click **Copy**. You now have an address like `http://192.168.1.20:8123`.
2. Paste it in Rec-licht at **IP address** and press Return. Just typing `192.168.1.20` works too.
3. Does your Mac ask if Rec-licht may find devices on your local network? Click **Allow**. Without it, the app cannot reach Home Assistant.

The dot next to Home Assistant turns green.

If the dot is green right away, Rec-licht already found it as `homeassistant.local`. Then you can leave it like that.

<br clear="right">

### 3. Choose your lights

1. Click **Choose my lights** in the panel. Your browser opens Home Assistant, with the link already filled in.
2. Click **Preview** and then **Import blueprint**.
3. Click **Rec-licht: red lights while recording** in the list.
4. Choose your lights, and a color and brightness if you like. Click **Save**.
5. Back in Rec-licht, click **Turn red**. Your lights should turn red. Click **Turn off** and they go back.

<img src="docs/en-lights.png" width="640" alt="The form in Home Assistant where you choose the lights, the color and the brightness">

You can also add the blueprint without the app:

[![Open your Home Assistant and import the blueprint](https://my.home-assistant.io/badges/blueprint_import.svg)](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fnatrixmusic%2Frec-light%2Fblob%2Fmain%2Fhome-assistant%2Frec-licht.yaml)

### 4. Connect Ableton Live

1. Click **Connect Ableton Live** in the panel.
2. Quit Live completely and open it again.
3. In Live, open **Settings** (Cmd + comma) and go to **Tempo & MIDI**. In older versions it is called **Link, Tempo & MIDI**.
4. Under **Control Surface**, choose **RecLicht** in an empty slot. Leave Input and Output on None.

The dot next to Ableton Live turns green. Record something: the menu bar shows a red **REC** sign and your lights are red until you stop.

Finally, the app asks if it may open by itself when you log in. Say yes and you never have to think about it again.

## The plugin

<img align="right" src="docs/en-plugin.png" width="300" alt="The Rec-licht plugin window with a lit REC sign">

Connecting Live also installs a VST3 plugin called **Rec-licht**. You don't need it, but it is handy:

- It shows a big REC sign in its own window, for example on a second screen.
- With **Turn red by hand** you control the lights yourself. You can automate that button too.
- Behind the gear you can change the IP address.

Put it on your Main track. It never touches your sound.

Can't find it in Live? Turn on **VST3 System Folders** in Live's Settings, under Plug-Ins.

<br clear="right">

## With a button, a pedal or other music software

- **A button or pedal:** click **Learn** next to MIDI in the panel and press your button. With **Each press toggles**, one press turns the lights red and the next one turns them off.
- **Other music software:** add a **Mackie Control** in its settings and choose **Rec-licht** as the port it sends to. Its record light then drives your lights. MMC Record and Stop work as well.
- **The plugin** also works on its own in software that tells its plugins when it is recording.

Rec-licht is made for Ableton Live and tested with it. The other ways are tested with simulated messages, not with every program.

## Good to know

- In the Arrangement, the lights turn red as soon as recording really runs, count-in included. In Session, they are red while a clip is being recorded. Just arming a track does nothing yet.
- Is the app not open? Then the script in Live sends the message itself.
- Does your Mac crash or lose its network? Home Assistant puts the lights back after 45 seconds of silence.
- Does someone switch a light during a recording? It turns red again within 15 seconds.
- Pick the lights themselves in Home Assistant, not a whole Hue room. Then each light goes back to its own color.
- A smart plug works too, for example with an old "On air" sign on it.

## It doesn't work

| What you see | What to do |
| --- | --- |
| **Home Assistant: No answer** | Open `http://` + your IP address + `:8123` in the browser on the same Mac. Does that not work either? Then the address is wrong. If it does, turn on Rec-licht in System Settings, Privacy & Security, **Local Network**. |
| **Home Assistant: No answer**, and your Home Assistant only works with `https` | Rec-licht only talks plain `http` on your own network. If you set up a certificate in Home Assistant itself, it cannot connect. |
| **Connected, but the lights stay the same** | Open the automation in Home Assistant and choose **Run actions** in the menu with the three dots. Do the lights turn red now? Then the webhook ID in the automation is not `rec-licht`. If they don't, check which lights you chose and that the automation is on. |
| **RecLicht is not in the Control Surface list** | Quit Live completely and open it again. Still missing? Click **Connect Ableton Live** once more. |
| **Ableton Live: Not connected** | Choose RecLicht under Control Surface, in one slot only. |
| **The app won't open** | See step 1: System Settings, Privacy & Security, **Open Anyway**. That button is there for about an hour after you tried to open the app. |

Still stuck? [Open an issue](https://github.com/natrixmusic/rec-light/issues) and mention the version at the bottom of the panel, your macOS and your version of Live.

## How it works

```mermaid
flowchart LR
  subgraph Mac["Your Mac"]
    L["Ableton Live<br>script RecLicht"] <--> A["Rec-licht<br>in the menu bar"]
    P["Rec-licht plugin"] <--> L
    P <--> A
    M["MIDI"] --> A
  end
  A -- "webhook, on your own network" --> H["Home Assistant"]
  L -. "only when the app is not open" .-> H
  H --> R["Your lights"]
```

Live doesn't tell plugins when it is recording. A Control Surface script can see it, so that is what does the watching: it looks ten times per second whether something is really being recorded and never touches your set.

On the Mac, everything talks over `127.0.0.1`, UDP ports 47799 and 47800. The app sends one message to Home Assistant when a recording starts, repeats it every 15 seconds and sends another one when it stops.

### Make your own automation

You don't have to use the blueprint. Any automation with a webhook trigger works. The Mac sends a `POST` to `/api/webhook/rec-licht` with this JSON:

```json
{ "recording": true, "source": "arrangement", "from": "app" }
```

`source` is `arrangement`, `session`, `midi`, `daw` (other software) or `hand` (the button). `from` is `app`, `live` or `plugin`. There is also an older field `opname`, which is the same as `recording`.

### Settings file

The app, the plugin and the script share one file: `~/Library/Application Support/Rec-licht/instellingen.json`. The names are Dutch.

| Field | Meaning | Default |
| --- | --- | --- |
| `home_assistant` | IP address or name of Home Assistant | `homeassistant.local` |
| `poort` | port | `8123` |
| `webhook` | webhook ID, the same as in the automation | `rec-licht` |
| `aftellen` | also red during the count-in | `true` |
| `midi_overdub` | also red during MIDI overdub in Session | `true` |

Two studios in one house? Give each Mac its own `webhook` and make an automation for each.

## Remove it

1. Turn off **Open at login** in the panel and click **Quit**.
2. Delete Rec-licht from Applications, `Rec-licht.vst3` from `~/Library/Audio/Plug-Ins/VST3` and the folder `RecLicht` from `Remote Scripts` in your Ableton User Library.
3. Delete the folder `~/Library/Application Support/Rec-licht`.
4. Delete the automation in Home Assistant.

## Build it yourself

You need a Mac with Xcode and CMake. [build.yml](.github/workflows/build.yml) has every step: it is what builds and tests each version here on GitHub.

| Folder | What's in it |
| --- | --- |
| `app/` | the menu bar app, in Swift |
| `plugin/` | the VST3 plugin, with [JUCE](https://juce.com) |
| `ableton/` | the script for Live, in Python |
| `home-assistant/` | the blueprint, in English and Dutch |
| `hulp/` | packaging, icon and tests on a real Mac |

The code and its comments are in Dutch. Every version is tested automatically on macOS 15 and 26, on Apple silicon and Intel, with a simulated Live. The blueprint is tested in a real Home Assistant, both the oldest supported version and a recent one. With a real Live, version 1.0 was tried in Live 12 Suite on a Mac mini M4.

## License

[AGPL-3.0](LICENSE): free to use, change and share. If you share a changed version, share its source code too. The plugin uses JUCE and the VST3 SDK.

VST is a trademark of Steinberg Media Technologies GmbH. Ableton and Live are trademarks of Ableton AG. Rec-licht is a hobby project and has no ties with Ableton, Steinberg, Apple or Home Assistant.
