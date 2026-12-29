# AGENTS.md: technical notes for continuing work on ReplayAutoPlay

Everything here was found by poking the live game through UE4SS. It was
verified on **Rivals 2 build 1.8.2 (12-18-2026, UE 5.8, Steam app 2217000)**
with **UE4SS v4.0.0**. Re-check after game updates.

## Layout

```
mod/ReplayAutoPlay/Scripts/main.lua   the whole mod (deploy into <Win64>/ue4ss/Mods/)
ue4ss-config/UE4SS-settings.ini       UE4SS settings that don't crash the game
ue4ss-config/mods.txt                 enables only ReplayAutoPlay
tools/                                dev helpers (bash + PowerShell, Windows)
tools/snippets/*.lua                  handy REPL snippets (one-off probes are gitignored)
tools/package.py                      builds the release zips (layout = Win64 folder)
tests/run.lua                         offline tests: main.lua with fake UE4SS/game objects
.github/workflows/release.yml         tests on every push; release on push to main
```

Game paths:
- Win64: `C:\Program Files (x86)\Steam\steamapps\common\Rivals 2\Rivals2\Binaries\Win64`
  (UE4SS = `dwmapi.dll` proxy + `ue4ss\`; log at `ue4ss\UE4SS.log`).
- Replays: `%LOCALAPPDATA%\Rivals2\Saved\Replays\*.rpl`. Filenames start with
  `YYYY-MM-DD_HH-MM-SS-mmm`, so a lexical sort is chronological.

## Dev loop

1. Edit `mod/.../main.lua` here, then `bash tools/deploy.sh --dev`. This copies
   it into the game with `DevREPL = true`. Lua mods load at game start, so
   restart the game: `tools/restart.sh` kills it, relaunches via Steam, skips
   the intro and waits for the main menu.
2. With DevREPL on, the mod runs `Mods/ReplayAutoPlay/cmd.lua` on the game
   thread every tick and writes `print` output to `out.txt`.
   `tools/repl.sh file.lua` (or `echo 'code' | tools/repl.sh`) does the
   round trip. `TIMEOUT=n` sets half-second polls.
3. `tools/g.sh KEY,KEY...` focuses the game, sends keys, and screenshots to
   `tools/shot.png` (half size). `tools/crop.ps1 x y w h` zooms into `shot.png`.
   `tools/hold.ps1 -vk 0x45 -ms 90` taps a key with an explicit hold time.
4. Run `lua5.4 tests/run.lua` before pushing. The tests reach the mod's
   locals through upvalues of the game-thread loop (`findNext`, `getGI`, ...)
   and the exported `_G.ReplayAutoPlay`, so renaming those means updating
   the tests. `package.py` and the tests refuse a `main.lua` with DevREPL on.
5. Ship with `bash tools/deploy.sh` (DevREPL false). Delete stray `cmd.lua` /
   `out.txt` in the mod folder. Pushing to main publishes a release.

Keyboard in menus (synthetic `keybd_event`): Space = accept, X = back,
Enter = start (opens the profile dropdown in the main menu), arrows = navigate,
C = Action3 (delete), V = Action4 (favorite), Q/E = shoulders, R/F = triggers.
Mouse clicks don't register.

**Careful:** a stray click once opened the Rivals Discord invite in the user's
browser. Don't send blind input outside the game window.

To get to Replays: main menu, Down, Down, Space (Extras), then Space (Replays).
Or `tools/snippets/open_replays.lua` (`MainMenuExtrasTab:OnReplaysButtonPressed()`).

## UE4SS settings (why they're like that)

Default UE4SS crashed the game at the intro-to-menu transition (access
violation at `Rivals2-Win64-Shipping.exe+0x2320d16`, sometimes inside
UE4SS.dll). A control run without UE4SS was fine. The fix: every `Hook*` option
is 0 except `HookProcessEvent=1` and `HookEngineTick=1`, plus
`bForceGUObjectArrayForIteration = true`, and all bundled sample mods are off.
Consequences:
- `RegisterHook` works for UFunctions called through reflection/ProcessEvent.
- No BeginPlay/LoadMap/etc. callbacks. The mod polls with one
  `LoopInGameThreadAfterFrames(1, ...)` loop (game thread, every frame; the
  250 ms tick and 40 ms input poll are timed inside it). It used to be two
  `LoopAsync` threads + `ExecuteInGameThread`, and once the game crashed
  inside UE4SS.dll's Lua runtime (null read) when those ran more often, so
  keep Lua on the game thread. (`LoopInGameThreadWithDelay`,
  `ExecuteInGameThreadAfterFrames` and `Register*TickPre/PostCallback` also
  exist in this UE4SS.)

## Performance rules (the mod must never make the game worse to play)

People install this for replays, but it's loaded in every match they play. It
shipped once with a 65 ms freeze 4 times a second in live matches: all testing
was done in menus and replays, and nobody measured a match. So:

1. In a live match the mod does next to nothing: a few direct calls per 250 ms
   tick, nothing on the frames in between, no object searches, no asset loads.
2. Check the cheap condition first (replay mode? which menu?), then search.
   Looking something up "just in case" on a timer is how the freeze got in.
3. Moving code from another thread to the game thread is a performance change:
   everything it does now counts against the 8 ms (120 fps) frame.
4. Before calling any change to the tick, a loop or a hook done, run
   `tools/perf.sh` (dev build) **in a real match**. "On" must match "off": no
   extra frames over 12.5 ms. If you can't get into a match, say so to the user
   and ask them to play one; don't report it as fine.
5. Keep the "live match" and "watching a replay" tests passing, and add a case
   when you add a timer, loop or hook. They run before every release.

### No object searches in live matches

`FindFirstOf` / `FindAllOf` walk every object in the game (2-8 ms each on the
menu, more in a match). The tick used to make five of them every 250 ms, also
outside replays. That froze live matches for about 65 ms, 3.9 times a second.
Measured in one match by switching the tick on and off: 3.9 freezes/s on, 0 off.
- `getGI` / `getRS` / `getUI` look the game instance and its subsystems up once
  and keep them. They live as long as the game, so they are the only exception
  to "never keep UObjects in Lua across ticks".
- The replay list is only searched for when `GetCurrentMenuState()` is 1 (main
  menu). 2 = character select, 4 = VS screen, 5 = match or replay HUD, 6 = results.
- A test fails if the tick searches in states 2, 4, 5 or 6. To measure in-game,
  record `os.clock()` deltas from a `LoopInGameThreadAfterFrames(1, ...)` loop.

## Game API that matters

`RivalsGameInstance`
- `GetAllReplayFilenames()`: TArray<FString>. Use `arr[i]:get():ToString()`.
- `IsReplayMode()`, `bIsTransitioningMaps`.
- `EndSessionDirect(TSoftObjectPtr<UWorld>)` is what Pause > Quit calls. It
  needs a real soft pointer. Build it by
  `Property:ImportText("/Game/Maps/MainMenu/MainMenu.MainMenu", ...)` into
  `RivalsLoadingSubsystem.LevelToLoadAfterUnload`, then pass that property
  value. Passing `{}` or a string **crashes**.
- `PlayReplayFromFile(str)` alone does **not** play anything. It clears replay
  mode and leaves things broken.
- `RestartMatch()` restarts the replay already in memory and ignores
  `SetReplayFilename`.
- `GameplayStatics:OpenLevel` to the menu froze the game.

`RivalsReplaySubsystem`
- `GetReplayFilename()` (no `.rpl`), `GetCurrentReplayMs()`,
  `GetReplayEndTime()`, `GetReplayStartTime()`, `IsLoadingReplay()`,
  `SeekReplay(ms)` (handy for testing), `GetReplayHeaderData(fn)`.
- `GetReplayHeaderData` returns a **Lua table**. Assigning it to a struct
  property works, but array-of-struct fields (`PlayerData`) come through
  empty. Copy struct-to-struct (`a.ReplayHeaderData = b.ReplayHeaderData`)
  to keep them.
- Header fields: `ReplayEndTime` (0 = old-version replay, hidden by the game),
  `ReplayStartTime`, `PlayerData`, `IsFavorite`, `StageSkin`,
  `StageSkinAssetId`, `MatchType`, `Title`, `Description`,
  `ReplayInOutTimestamp`, `ModIDs`.
- At the end, a replay freezes on its last frame and stays in replay mode
  (ms ≈ end − 17).

`ReplayMenuItem` (BP: `WBP_NewReplayItem_C`)
- Props: `ReplayFilename` (with `.rpl`), `ReplayHeaderData`,
  `BP_ButtonInteract`, `BP_TitleText`, `BP_TimeText`, `BP_MatchTypeText`,
  `BP_StageImage`, `BP_P1..P4StockIcon`, `BP_MatchTypeImage`,
  `BP_FavoriteButton` (`bIsActive`, `BP_BaseImage`).
- `OnFocus(0)` selects (and refreshes the details panel).
  `OnPressedByPlayer(0)` + `OnReleasedByPlayer(0)` on a selected row plays it.
- **Key trick:** a bare `StaticConstructObject(ReplayMenuItem, gi)` with
  `ReplayFilename` + `ReplayHeaderData` set, then Pressed/Released, loads that
  replay from anywhere, including from inside another replay. That's how
  "next replay without the menu" works (`launchReplay`). The real list rows
  survive (hidden) through the first replay, but they're destroyed after a
  replay-to-replay load, so don't rely on them.
- Native `OnFocus` is reached through ProcessEvent, so `RegisterHook` on it
  works. Used to track the selected row.

`MainMenuReplayTab` (live one: Transient, `BP_MainMenuReplayTab`; the
workshop one has 0 rows)
- `BP_ReplayGrid` (VerticalBox of rows, newest first), `BP_HeaderSortText`,
  `BP_HeaderReplayCountText`. The header canvas also has a ScaleBox with the
  "Favorited replays will not be overwritten..." hint, and
  `BP_PageTooltipHorizontalBox` (QuickScrollDisplay prompt + text).
- Input arrives as BlueprintImplementableEvents on `ClientBehavior`
  (`BP_OnShoulderRight` etc.). They have no BP implementation, so
  **RegisterHook fails** on them.

## How each feature is implemented

**Sort label.** `BP_HeaderSortText` is set to "Oldest". It sits in the
`RightHeader` CanvasPanel, anchored to the right edge with offset Left
≈ -989, so in narrower windows (1080p, windowed) the start of the word was
cut off ("LDEST"). The mod re-anchors it to (0, 0.5) and sets X = 28.

**Reorder (oldest first).** Moving row widgets breaks Up/Down: the game
navigates by its internal newest-first array through native
`OnCustomNavigate`. Explicit nav rules only half-work, and overriding the
`OnCustomNavigate` return from a post-hook crashed. So rows stay put and their
*contents* are selection-sorted by swapping:
- filename
- header (struct copy through a scratch ReplayMenuItem)
- the three texts
- six image brushes + visibility
- favorite star

Afterwards, `OnFocus(0)` on the selected row refreshes the details panel.
Stage thumbnails load async on first open and land on the row that
originally held that replay. `fixStageImages` reroutes late arrivals for 15 s.

**Early exit / next replay.** `tick()` runs every 250 ms. It works in game
frames, not seconds. The match slows down after the final hit, so wall-clock
or ms-based offsets cut the ending short; the user wants to leave about 40
frames before the end. `GetCurrentReplayFrame()` matches the timeline's
counter, and the last frame is `floor((end - start) * 60 / 1000)`. For
example, the 12-19 replay gives 8017, which matches the timeline's
"x / 8,017". The trigger is `frame >= lastFrame - ExitBeforeEndFrames`
(default 40; verified to fire at 7977/8017). The frame is logged. When that
fires, and the replay has been watched for
at least 1.5 s, it calls `findNext()`. That's the smallest filename greater
than the current one, among replays with `ReplayEndTime > 0`. Then
`launchReplay` runs, and the state goes to "starting" until the filename
matches. If it fails or times out (20 s), `quitToReplayMenu` + "returning"
waits for the row to appear and presses it. If the user seeks back past the
threshold, the trigger re-arms.

**After the newest replay**, `quitToReplayMenu` returns to the list.

**HUD after a direct switch (`replayUiFixes`).** `RivalsUIManagerSubsystem`
tracks the current screen. `CurrentScreen` is the `WBP_HUD_Base_C` and
`GetCurrentMenuState()` is 5 during a replay; it's 1 on the menu. Loading a
replay from inside a replay keeps that state at HUD → HUD, but the stage
change removes all viewport widgets. Nothing re-adds the HUD, so the
bottom HUD, the timeline and pause (Enter/Start) are all gone.

The fix: for 15 s after a mod-started replay, if
`CurrentScreen:IsInViewport()` is false, call `AddToViewport(0)`. The HUD
then opens the replay timeline itself, and `GetCurrentPopup()` becomes the
`WBP_ReplayTimelineBase_C`. **Don't** also call
`RivalsUIManagerHelpers:OpenReplayTimeline`, because it creates a second
timeline that the manager doesn't track. Verified: pause menu, timeline, V
hide/show and Quit all work after the restore.

**Same stage (`hudRefill`).** If the next replay is on the stage that is
already loaded, nothing is removed from the viewport, so `IsInViewport()` stays
true. The HUD draws names, portraits and the top bar only when it is put on
screen (its slots' data, e.g. `CharacterName`, does update), so it kept showing
the previous players until the next stage change. The game never does this by
itself: from the replay list, every replay gets a new `WBP_HUD_Base_C`. Fix:
after a direct switch, once the frame is 0..179 (negative = stage still
loading, higher = the old replay's counter) and no pause menu is open, remove
the HUD **and its timeline**, then `AddToViewport(0)`. Without removing the
timeline, a second one stays behind. It takes about 100 ms once per switch,
under the VS screen. Logged as "refilled the match HUD (same stage)".
Verified on 1.8.2: Godai Delta and Julesvale pairs, V, pause and Quit.

**Hiding the replay controls.** The timeline's own "Hide Timeline" (Action4 /
V) just sets the timeline widget's visibility to Hidden (2). While autoplay
and `HideReplayControls` are on, `hideReplayControls()` hides **every**
on-screen `ReplayTimelineBase`, not just `GetCurrentPopup()`. It runs:
- in the same tick the HUD is re-added after a switch, so there's no flash;
- for each newly watched replay, including the first one started from the
  list: during the first 15 s it waits for a timeline to appear, then keeps
  it hidden for 2 more seconds.

After that it leaves it alone, so V toggles it back. Each hide logs "hid the
replay controls".

The small icon above some players' portraits in the HUD is the game's own; it
shows on normal menu-started replays too.

**Indicator.** `buildIndicator` replaces the hint ScaleBox content with a
new HorizontalBox:
- a `WBP_ActionButtonDisplayer_C`, created with
  `WidgetBlueprintLibrary:Create(tab, <class of QuickScrollDisplay>, pc)`.
  Settings are copied from the tab's Action4 prompt, then
  `SetPlayerController(pc)`. It shows the current key glyph and follows
  keyboard/pad switches.
- a TextBlock with the hint's font.

It gets rebuilt if the content is replaced.

**Controller toggle.** Menu input can't be hooked, so the input loop polls
`RivalsPlayerController:IsInputKeyDown({KeyName=FName(k)})` on every
controller every 40 ms while the replay list is visible:
- Pad keys come from `ACTION_PAD_KEYS`, e.g. `Gamepad_RightShoulder`.
- The keyboard key is read from the indicator icon's `KeyToDisplay`, default
  E.

The keyboard owner was the 4th `RivalsPlayerController`. Shoulders/triggers
were picked because the Store, Stats and Leaderboard screens use them (see
`tools/snippets/list_button_prompts.lua`), while pressing Q/E/R/F on the
replay list did nothing.

## Known gaps / ideas

- **The gamepad toggle has not been pressed on a real controller.** Only the
  keyboard key (E) was tested through the same polling path. If RB does
  nothing, check that `IsInputKeyDown(Gamepad_RightShoulder)` turns true
  while it's held (Steam Input remapping, GameCube adapters, etc.).
- The toggle state isn't saved between game sessions.
- No in-replay indicator. F8 works in replays, but the pad toggle only works
  on the list. Replay playback uses the shoulders/triggers (speed, free cam).
- The "starting" check only matches the filename. A replay that fails to load
  would sit until the 20 s timeout, then fall back to the menu route.

## Match intro (implemented, `MatchIntro`) and outro (dropped)

How a live local match does it (seen with two CPUs in Local Versus):
- Intro: `CurrentScreen` = `WBP_VersusScreen_C`
  (`/Game/UI/Widgets/WBP_VersusScreen.WBP_VersusScreen_C`, native
  `VersusScreenWidget`). Menu state 4, while the stage loads.
- Outro: the winner's 3D victory animation (`LevelSequenceActor` playing
  `SQ_<Char>_Victory_<Skin>`), then menu state 6 with
  `WBP_MatchResults_Base_C`, which contains `WBP_MatchResults_WinnerCallout_C`
  ("X WINS").

**Outro: dropped.** The user didn't want a stand-in, and the real one can't
run in a replay:
- `gi:InitResultsScreen()` spawns the victory sequence, but it never
  advances. `IsPlaying()` is true, but the frame stays 0, even mid-replay.
  Moving it by hand with `SetPlaybackPosition` changes the number but
  nothing redraws. It also freezes the replay.
- `WBP_MatchResults_Base_C` shows nothing without live results data.
- A stand-in (the VS widget with only the winner's portrait, plus the
  callout widget) worked, but was rejected because it isn't the real outro.
  If it's ever wanted, the winner can be read from the visible
  `WBP_HUD_PlayerSlot_C` widgets (`StockCount`, `Damage`, `CharacterName`,
  `PlayerIndex`). The loser's stock is already 0 at the exit trigger.

**Intro (`showIntro` / `updateIntro`):**
- **Don't** call the VS widget's own `InitVersusWidget()` after filling
  `PlayerInfo` / `PlayerEntities`; it **crashed the game**.
- `WidgetBlueprintLibrary:Create` a fresh `WBP_VersusScreen_C` and
  `AddToViewport(60)`. It constructs with the "0 players" placeholder
  layout, so collapse `Container_0Player` and show `Container_2Player`.
- Portraits: the BP's own `SetupPortrait(image, skin, colorSlot, isLeft)`,
  with skin and color from the replay header's `PlayerData`. The header
  table's `PlayerData` entries need `:get()`.
- Name plates (`2Player_Versus_Player_Left/Right`, HUD-style widgets) have
  placeholder text. Their own init reads online profile data, so don't call
  it. The mod fills them from the replay's `RivalsPlayerEntity` actors
  (SnapNet value structs, read `.Value`): `PlayerTagName` (CPUs get
  "Player2" etc.), `PlayerIcon` / `PlayerIconBorder` / `PlayerIconOverlay`
  (friendly ids like `Icon_LogoPixel`, passed to the plate's
  `BP_IconImage:SetAllByFriendlyId`), `bIsCpu`, `bActive`. The title words
  and nameplate are saved too (`PlayerTitlePrefix/Postfix/Nameplate`) but the
  title box stays collapsed. Each player has two active entity copies, and
  empty slots are inactive; entities are matched to header players by
  `GetSkin()`. `BP_IconBG` defaults to green: set it to
  `RivalsGameBlueprintFunctionLibrary:GetPlayerColor(pc, slot, 1, false)`,
  or grey for CPUs, like the real screen. Rank, streak, title, level and set
  count are collapsed.
- **The replay is paused under the intro** with `gi:SetPaused(true)`
  (`holdReplay` / `releaseReplay`). It holds the frame, the sounds and even a
  `SeekReplay`. (Writing `rs.bReplayPaused` does nothing.) It used to keep
  running, and its sounds were heard over the VS screen. Pause as soon as
  `IsLoadingReplay()` is false, while the frame is still negative: the stage
  keeps loading. The game un-pauses itself once when the match starts, so it's
  paused again in that same frame. Pausing only at the first frame let its
  sounds ring on for 1.5 s. Every exit (not 1v1, intro failed, quit, error)
  must end in `releaseReplay`; there are tests for each.
- Checking sound without ears: the game's Windows audio session peak meter
  (`IAudioMeterInformation`). Held replay = 0.000. The short burst when the VS
  screen appears is that screen's own sound.
- Timing: `pollIntro` runs on the 250 ms tick, and on every frame while the
  replay list is open or a replay is starting or loading, because the load can
  be shorter than a tick. A black cover was considered
  but not built: it would have to go up during the level swap, which removes
  all viewport widgets. While the intro is up it hides the replay timeline
  (it draws above the VS screen) and restores the old visibility afterwards,
  unless autoplay keeps it hidden. A failed widget create is retried on the
  next poll. The owning controller comes from
  `GetPlayerController(gi, 0)` (`liveController`), not `FindFirstOf`: replays
  also have a second, hidden world (`UEDPIE_9_<Stage>`) with its own
  `GameViewportClient`, and picking that one silently skipped the intro.
- **Never keep UObjects in Lua across ticks** (caches, saved widget lists).
  (Only exception: the game instance and its subsystems, see Performance.)
  Lua references don't keep them alive. The stage art cache used to hold the
  texture object; once the engine freed it, the next intro on the same stage
  passed a dangling pointer to `SetBrushFromTexture`, and the game crashed in
  its own code (no UE4SS on the stack) about 100 ms after the intro appeared.
  It was intermittent, roughly 1 in 4 repeats of the same stage. Cache paths
  or names and look the object up again. Repeating the user's Game0 -> Game1
  autoplay switch from the list reproduced it within 2 to 4 cycles; 16
  cycles ran clean after the fix.
- Stage name: `StageSkin.LocalizableName`. Stage art: `AllPlayer_StageBG`
  defaults to Aetherian Forest. Set it from
  `/Game/UI/Assets/StageImages/t_ui_<X>`, where X is the `StageSkin_<X>_C`
  stem, the `LevelName`, or `OriginalStageName` without spaces (the retro
  `LowPolyFireCap` → `FireCapital`).
- Animations: `Anim_Intro_2p` (0.3 s), hold for `IntroSeconds`, then
  `Anim_Depart_2p` (0.5 s, fades to black). Then remove the widget and
  `SeekReplay(GetReplayStartTime())` and un-pause. Only 1v1 replays get an intro.
- Verified on the local replays (right fighters and stage art, including
  the user's Fleet vs Kragg on Julesvale). Tags and icons were verified with
  the user's La Reina vs CPU Maypul replays (tag "GAME.SUCKS", custom icon),
  both picked from the list and after a direct replay-to-replay switch.

Driving menus from code (handy for tests; mouse clicks don't register and
the CSS cursor ignores keyboard):
- `CSSPlayerSlot.BP_AddCPUButton:OnButtonPressed(0)` /
  `OnButtonReleased(0)` (slots at `WBP_CharacterSelectScreen_C.
  BP_CssBottomSection.BP_PlayerSlot0..3`) adds a CPU. Enter starts.
- On stage select, `WBP_StageButton_C:OnReleasedByPlayer(0)` picks a stage.
- Holding X for about 1.5 s backs out of the CSS.

**Don't** run `ForEachUObject` over everything with `GetFullName` while in
the menus, or start `LoopAsync` timers from REPL code. One of the two
crashed the game ("Ref was not function" in the log right before).
