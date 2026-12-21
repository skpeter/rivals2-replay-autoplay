# Replay AutoPlay for Rivals of Aether II

Sit back and watch all your saved replays one after another, oldest first.

What the mod changes:

- **Extras > Replays is listed oldest to newest** instead of newest first.
- **Replays play back to back.** Just as a replay finishes (40 frames before
  its last frame, after the end-of-match slow motion), the next newer one
  starts right away. You don't go back through the menu between them.
- **Clean screen.** While autoplay is on, the replay timeline and controls
  at the bottom are hidden when each replay starts. Press the "Hide Timeline"
  button (`V` on keyboard by default) to bring them back. Pausing works as usual.
- **Match intro.** Replays normally skip the VS screen before a match. For
  1v1 replays the mod shows it.
- **It stops at the newest replay.** After the last one, the game returns to
  the replay list.
- **On/off switch.** The top of the replay list shows `AUTOPLAY: ON` or
  `AUTOPLAY: OFF`. Press the button shown next to it to switch:
  - controller: right shoulder button (RB on Xbox pads, R1 on PlayStation)
  - keyboard: `E` (or whatever key you have on "shoulder right")
  - `F8` on the keyboard also switches it, even in the middle of a replay

The setting goes back to ON every time you start the game.

## How it works (short version)

Rivals 2 doesn't have official support for this kind of mod, so it uses a
free tool called **UE4SS**. UE4SS loads alongside the game when it starts, and
lets small script files change how the game behaves. This mod is one of those
scripts (`mod/ReplayAutoPlay/Scripts/main.lua`).

While you're watching a replay, the script keeps an eye on the replay timer.
When it gets close to the end, it starts the next replay the same way the
replay list does when you pick one. Nothing in your game files or replay files
gets changed. Remove UE4SS and the game is exactly as before.

## Installing

Make sure the game is closed before continuing.

### 1. Find the game's folder

In Steam, right-click **Rivals of Aether II** > **Manage** > **Browse local files**.
Then open `Rivals2\Binaries\Win64`. This is the folder you'll put things in,
the one that has `Rivals2-Win64-Shipping.exe` in it.

Usually that's:
`C:\Program Files (x86)\Steam\steamapps\common\Rivals 2\Rivals2\Binaries\Win64`

### 2. Download and extract the release

Go to the latest release:
https://github.com/skpeter/rivals2-replay-autoplay/releases/latest

Download **`ReplayAutoPlay-<version>.zip`** (the one *without* `mod-only` in
the name). It already contains everything: UE4SS v4.0.0, settings that keep
the game from crashing, and the mod, in the right folders.

Extract the zip **into the `Win64` folder** from step 1 (right-click the zip >
**Extract All...**, then choose the `Win64` folder). If Windows asks about
replacing files, say yes.

You should end up with `Win64\dwmapi.dll` next to
`Rivals2-Win64-Shipping.exe`, and
`Win64\ue4ss\Mods\ReplayAutoPlay\Scripts\main.lua`.

That's the whole install: skip to [step 3](#3-try-it).

**Already have UE4SS v4.0.0?** Download `ReplayAutoPlay-<version>-mod-only.zip`
instead and extract it into `Win64` the same way. It adds the mod and replaces
UE4SS's settings with the ones from this project.

**Updating:** extract the new zip the same way and replace the files. If you
changed any settings in `main.lua`, set them again afterwards.

### 3. Try it

Start the game, go to **Extras > Replays**. The list should say `OLDEST` at
the top and show `AUTOPLAY: ON`. Pick the oldest replay and leave it running.

### Installing by hand (without the release zip)

If you'd rather set it up from the files in this project yourself:

**a. Get UE4SS.** Download **UE4SS_v4.0.0.zip** from the official releases page:
https://github.com/UE4SS-RE/RE-UE4SS/releases

Get the file called `UE4SS_v4.0.0.zip`, **not** the one with `zDEV` in the name.

Open the zip and copy everything inside it (a `dwmapi.dll` file and a `ue4ss`
folder) into the `Win64` folder from step 1.

**b. Use the settings from this project.** UE4SS's default settings make
Rivals 2 crash when it goes from the intro to the main menu. This project
includes settings that work. Copy these two files
over the ones UE4SS came with, and say yes when Windows asks to replace them:

| From this project | Copy to |
| --- | --- |
| `ue4ss-config\UE4SS-settings.ini` | `Win64\ue4ss\UE4SS-settings.ini` |
| `ue4ss-config\mods.txt` | `Win64\ue4ss\Mods\mods.txt` |

**c. Add the mod.** Copy the `mod\ReplayAutoPlay` folder into `Win64\ue4ss\Mods\`.

You should end up with
`Win64\ue4ss\Mods\ReplayAutoPlay\Scripts\main.lua`. Then [try it](#3-try-it).

## Changing settings

Open `Win64\ue4ss\Mods\ReplayAutoPlay\Scripts\main.lua` in Notepad. The
options are at the top:

| Option | What it does |
| --- | --- |
| `AutoPlayNext` | `true` = autoplay starts ON, `false` = starts OFF |
| `ReorderList` | `false` keeps the game's normal newest-first list |
| `ExitBeforeEndFrames` | how many frames before the replay's last frame to move on (default 40; the game runs 60 frames a second, and the replay timeline shows the frame count) |
| `ToggleKey` | keyboard key that switches autoplay anywhere (default `"F8"`) |
| `MenuToggleAction` | button that switches it on the replay list: `"ShoulderRight"`, `"ShoulderLeft"`, `"TriggerRight"` or `"TriggerLeft"` |
| `ShowMenuIndicator` | `false` hides the `AUTOPLAY: ON/OFF` text |
| `HideReplayControls` | `false` keeps the replay timeline and controls on screen during autoplay |
| `MatchIntro` | `false` turns off the VS screen at the start of each replay |
| `IntroSeconds` | how long the VS screen stays up (default `2.5`) |

Save the file and restart the game for changes to apply.

## Removing it

Delete `dwmapi.dll` from the `Win64` folder. That alone turns every UE4SS mod
off. To clean up completely, also delete the `ue4ss` folder next to it.

You can also use Steam's **Verify integrity of game files**. It won't remove
the files, but deleting `dwmapi.dll` is what matters.

## Good to know

- **Online play:** UE4SS works by loading extra code into the game. It's not
  clear how the game's anti-cheat feels about that, so to be safe, remove
  `dwmapi.dll` (or rename it) before playing ranked or online.
- **Game updates** can break the mod or UE4SS. If the game crashes on start
  after an update, delete `dwmapi.dll` and check back here later.
- Replays recorded on much older versions of the game don't show up in the
  replay list, and the mod skips them too.
- If something seems off, UE4SS writes a log to `Win64\ue4ss\UE4SS.log`.
  Lines from this mod start with `[ReplayAutoPlay]`.

## For developers

- `lua5.4 tests/run.lua` runs the offline tests. They load the mod with
  stand-ins for UE4SS and the game, and check the replay order, the
  end-of-replay trigger, the shipped defaults and the UE4SS config files.
- `python tools/package.py --version <label> --ue4ss UE4SS_v4.0.0.zip` builds
  the release zips into `dist/`.
- Every push runs the tests on GitHub Actions
  (`.github/workflows/release.yml`). A push to `main` that passes them
  publishes a new release (`r<build number>`) with both zips.
- `AGENTS.md` has the technical notes and the in-game dev tools in `tools/`.
