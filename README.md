# Audly

A Mac menu bar app for Sony headphones and earbuds. Sony's own app only runs on phones.

<p>
  <img src="docs/headphones.png" width="48%" align="top" alt="The panel for the WH-1000XM6">
  <img src="docs/earbuds.png" width="48%" align="top" alt="The panel for the WF-1000XM5">
</p>

> **This is an unofficial app.** It isn't made, approved or supported by Sony. Sony doesn't document how its
> headphones are controlled, so you use the app at your own risk.

## Supported headphones

| Headphones | Status |
| --- | --- |
| WH-1000XM6 | Works. Tested on real headphones with firmware 3.1.5 |
| WH-CH520 | Works. Tested on real headphones with firmware 1.0.8 |
| WH-1000XM5 | Should work. Checked only against recordings published by an owner |
| WF-1000XM5 | Should work. Checked only against recordings published by an owner |
| WF-1000XM6 | Should work. Not tested |
| WF-C700N, WF-C510 | Should work. Not tested |
| WH-CH720N | Should work. Not tested |
| LinkBuds Open, LinkBuds S | Should work. Not tested |
| LinkBuds Clip | Partly: no listening modes and no tap sensitivity. Not tested |
| WF-1000XM4 | Partly: no noise cancelling or ambient sound controls. Not tested |

Audly also tries to connect to other recent Sony headphones, such as the ULT WEAR, but nobody has confirmed that they work.

**Not supported:** WH-1000XM4, WH-1000XM3, WH-1000XM2, WF-1000XM3, WI-1000XM2 and older models, because they use an older
protocol. Sony speakers aren't supported either.

The headphones tell the app what they can do, and the panel shows only that, so simpler models have fewer settings. If you
try a model that hasn't been tested, please open an issue and say what works.

## What it does

Depending on the model:

- Shows battery, codec and firmware; for earbuds, the battery of each one and of the case
- Noise cancelling and ambient sound, with level, voice focus and automatic level
- Equalizer with Sony's presets and your own curve, and DSEE
- Background Music and Cinema listening modes
- Moves playback between two connected devices
- Under "More settings": loudness, pausing or turning off when taken off, the touch panel, head gestures, the noise button,
  Speak-to-Chat, hearing yourself in calls and voice guidance
- "Check for Updates" at the bottom of the panel looks for a newer version on GitHub, and one more click installs it

The top of the panel shows a 3D model of headphones or earbuds in the colour of yours, which the app reads from them. Drag it to
spin it. Every model in the list above has its own shape, and so does the ULT WEAR; other models get the closest one.

## Install

You need macOS 14 or later.

**With the download:** open the `.dmg` from the Releases page and drag Audly to Applications. The app isn't signed with a paid
Apple developer account, so macOS blocks it the first time. To allow it, try to open it once, then go to System Settings >
Privacy & Security and choose Open Anyway.

**From the source:** you need Apple's Command Line Tools with Swift 6 (`xcode-select --install`), but not Xcode. Run `./build.sh`
in this folder and move `build/Audly.app` to Applications.

Allow Bluetooth when macOS asks. The headphones must already be paired with your Mac.

## Good to know

- **Your settings stay as they are.** Connecting only reads what's already set on the headphones, for example from Sony's app,
  and shows it. Nothing changes until you change it in the panel.
- **One app at a time.** The headphones accept one controller. If the app can't connect, close Sony's app on your phone.
  Quit this app before you update the firmware with Sony's.
- **Loudness** is measured only with Sony's Safe Listening on ("Measure loudness"), and only while music plays.
- **Not in the app:** touch controls of earbuds, connecting to two devices at once, and connection quality.
- **WF-C700N with firmware 2.0.5:** these reportedly confirm a change of noise control without making it. Audly would then show
  the wrong mode.

## What has been tested

One pair of silver WH-1000XM6 with firmware 3.1.5 and one pair of WH-CH520 with firmware 1.0.8, on one Mac with an Apple chip. Not tested yet:

- Every other model
- Intel Macs. The app compiles for them, but nobody has run it on one.
- Other colours. Only silver was checked on real headphones; the rest follow the colour names in Sony's codes.

## Safety

The app has no commands for firmware, factory reset, restart, power off or the two-device setting. Every message is checked
against a list of allowed ones before it leaves (`Safety` in `Sources/HeadphoneLink/Command.swift`).

The app uses the internet only when you click "Check for Updates", and then only to reach GitHub. It installs a download only if
it matches the checksum GitHub gives for it and is a newer Audly with an intact signature. Otherwise it changes nothing.

On older models some of the same messages mean something else; one of them turns the headphones off. So the app only opens the
connection that newer models have, and sends nothing but a greeting until they answer it the newer way.

Turning on Background Music while Voice Control is on can reportedly restart the headphones. This app first asks the headphones
whether the mode is available. If they say no, it goes back to the mode that was on.

## For developers

    ./build.sh            # builds for this Mac
    ./build.sh universal  # builds for Apple and Intel chips
    ./build.sh dmg        # the same, packed into build/Audly-<version>.dmg
    ./build.sh check      # builds the separate program for checking, see below
    ./test.sh             # runs all tests; no headphones needed

- `Sources/HeadphoneLink`: the headphone protocol, without Bluetooth or UI. `Command.swift` holds every message the app can send,
  `State.swift` what each model can do, and `Model.swift` which models are allowed.
- `Sources/HeadphoneControl`: everything between the protocol and the panel. `Connection` finds the headphones, reads them and
  reconnects, `Session` is one open connection, `Changes` sends and confirms changes, `LoudnessWatch` follows the loudness, and
  `Controller` is what the panel talks to. `Bluetooth.swift` describes what is needed from Bluetooth and `SystemBluetooth` provides it.
- `Sources/AppUpdate`: looks for a newer version, downloads it, checks it and replaces the app.
- `Sources/AudlyPanel`: the panel. The files whose names end in `Model` or `Models` build the 3D shapes in code with the tools in
  `Sculpting` and `Solid`, `HeadphoneScene` has the colours and lights, and `HeroView` the movement.
- `Sources/Audly`: the menu bar icon and the window.
- `Sources/SimulatedHeadphones`: headphones, Bluetooth and a clock that exist only in memory, for the tests and drawings.
- `Resources/dmg`: the background and layout of the disk image's window.

The tests connect to simulated headphones that lose answers, switch off, refuse changes or answer late. They also run on GitHub
for every change.

`Audly Check` is a separate program and isn't part of the download. Results go to the file or existing folder you name:

    open -n "build/Audly Check.app" --args --draw "$PWD/drawings"            # draws the panel in every state and colour
    open -n "build/Audly Check.app" --args --test-animation "$PWD/drawings"  # opens and closes the panel, checks the movement

These use the headphones, so quit Audly first:

    open -n "build/Audly Check.app" --args --report "$PWD/report.txt"            # reads everything, changes nothing
    open -n "build/Audly Check.app" --args --watch-loudness "$PWD/loudness.txt"  # reads the loudness for a while, changes nothing
    open -n "build/Audly Check.app" --args --test-reconnect "$PWD/reconnect.txt" # connects several times, changes nothing
    open -n "build/Audly Check.app" --args --test-changes "$PWD/changes.txt"     # changes each setting and puts it back
    open -n "build/Audly Check.app" --args --test-settings "$PWD/changes.txt"    # only "More settings" and automatic ambient
    open -n "build/Audly Check.app" --args --test-touch "$PWD/changes.txt"       # only the touch panel
    open -n "build/Audly Check.app" --args --test-loudness "$PWD/changes.txt"    # only measuring loudness; play music first
    open -n "build/Audly Check.app" --args --test-devices "$PWD/changes.txt"     # all settings, and switches device and back

Reports contain the names and Bluetooth addresses of your paired devices. Remove those before you share one.

### Publishing a new version

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`. `AudlyRepository` in the same file says which
   GitHub repository the app checks, as `owner/name`. The repository has to be public.
2. Run `./build.sh dmg`.
3. On GitHub, make a release with the version as its tag, for example `v1.1.0`, and attach the `.dmg`. Drafts and pre-releases
   aren't offered as updates.

## License

Audly is available under the [MIT license](LICENSE).

Sony and the names of its models belong to Sony.
