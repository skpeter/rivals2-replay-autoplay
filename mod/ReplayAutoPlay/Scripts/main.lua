--[[
  ReplayAutoPlay for Rivals of Aether II (UE4SS Lua mod)

  * 40 frames before a replay's last frame, the next NEWER replay is started
    straight away (oldest -> newest), without going back through the menu.
  * After the newest replay, the mod leaves it and parks on the replay list.
  * Extras > Replays is shown oldest -> newest.
  * The replay list header shows "AUTOPLAY: ON/OFF". Toggle it with the
    right shoulder button (RB / R1, "E" on keyboard by default) while on the
    replay list, or with F8 anywhere.

  See README.md / AGENTS.md in the project folder for details.
]]

local CONFIG = {
    AutoPlayNext         = true,           -- start the next replay when one is about to end
    ReorderList          = true,           -- show the replay list oldest -> newest
    ExitBeforeEndFrames  = 40,             -- leave each replay this many frames before its last frame (60 frames = 1 s of game time)
    ToggleKey            = "F8",           -- keyboard key that toggles auto-play anywhere (nil = off)
    MenuToggleAction     = "ShoulderRight", -- game menu action that toggles auto-play on the replay list (nil = off)
    ShowMenuIndicator    = true,           -- show "AUTOPLAY: ON/OFF" in the replay list header
    HideReplayControls   = true,           -- while autoplay is on, hide the timeline/controls when each replay starts (Hide Timeline button brings them back)
    MatchIntro           = true,           -- show the VS screen when a 1v1 replay starts, with the replay paused until it leaves
    IntroSeconds         = 2.5,            -- how long the VS screen stays up
    DevREPL              = false,          -- developer: run Mods/ReplayAutoPlay/cmd.lua when it appears
}

-- Gamepad keys that belong to each menu action (the keyboard key is read from
-- the game's own button prompt, so keyboard rebinds are followed).
local ACTION_PAD_KEYS = {
    ShoulderRight = { "Gamepad_RightShoulder" },
    ShoulderLeft  = { "Gamepad_LeftShoulder" },
    TriggerRight  = { "Gamepad_RightTrigger" },
    TriggerLeft   = { "Gamepad_LeftTrigger" },
}
local ACTION_KEYBOARD_DEFAULT = { ShoulderRight = "E", ShoulderLeft = "Q", TriggerRight = "F", TriggerLeft = "R" }

local MENU_MAP_PATH = "/Game/Maps/MainMenu/MainMenu.MainMenu"
local TICK_MS = 250
local INPUT_MS = 40

local function log(msg) print("[ReplayAutoPlay] " .. tostring(msg) .. "\n") end
local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end
local function stripExt(name) return (name:gsub("%.rpl$", "")) end
local function now() return os.clock() end

-- ---------------------------------------------------------------- state
local state = "idle"        -- idle | starting | returning
local nextName = nil        -- replay we are trying to start (no extension)
local deadline = 0
local seenAt = nil          -- (returning) when the target row first appeared
local handledName = nil     -- replay whose ending we already acted on
local watchName, watchSince = nil, nil -- replay currently being watched, and since when

-- FindFirstOf / FindAllOf walk every object in the game (2-8 ms each on the menu,
-- more in a match), so calling them on every tick froze live matches for ~65 ms
-- four times a second. The game instance and its subsystems exist for as long as
-- the game runs, so these (and ONLY these) are looked up once and kept.
local persistent = {}
local function getPersistent(class)
    local o = persistent[class]
    if valid(o) then return o end
    o = FindFirstOf(class)
    if valid(o) then persistent[class] = o; return o end
    persistent[class] = nil
end
local function getGI() return getPersistent("RivalsGameInstance") end
local function getRS() return getPersistent("RivalsReplaySubsystem") end
local function getUI() return getPersistent("RivalsUIManagerSubsystem") end

-- The replay list only exists on the main menu. Everything that searches for it
-- checks this first, so nothing is searched for during a live match.
local MENU_STATE_MAIN = 1   -- 2 = character select, 4 = VS screen, 5 = match/replay HUD, 6 = results
local function onMainMenu()
    local ui = getUI()
    return ui ~= nil and ui:GetCurrentMenuState() == MENU_STATE_MAIN
end

-- All playable replays, oldest first (filenames start with a timestamp).
-- Replays recorded by an older game version have an end time of 0; the game
-- hides those, so they are skipped here too.
local function sortedReplays(gi, rs)
    local names = {}
    local arr = gi:GetAllReplayFilenames()
    for i = 1, #arr do
        local fn = arr[i]:get():ToString()
        local ok, endTime = pcall(function() return rs:GetReplayHeaderData(fn).ReplayEndTime end)
        if ok and endTime and endTime > 0 then names[#names + 1] = stripExt(fn) end
    end
    table.sort(names)
    return names
end

local function findNext(gi, rs, current)
    for _, n in ipairs(sortedReplays(gi, rs)) do
        if n > current then return n end
    end
end

-- Leave the replay exactly like Pause > Quit does (returns to the replay list).
local function quitToReplayMenu(gi)
    if gi.bIsTransitioningMaps then return false end -- already leaving (e.g. user pressed Quit)
    local ls = FindFirstOf("RivalsLoadingSubsystem")
    if not valid(ls) then return false end
    local prop = ls:GetClass():Reflection():GetProperty("LevelToLoadAfterUnload")
    if not prop then return false end
    prop:ImportText(MENU_MAP_PATH, prop:ContainerPtrToValuePtr(ls), 0, ls)
    gi:EndSessionDirect(ls.LevelToLoadAfterUnload)
    return true
end

-- ---------------------------------------------------------------- replay list
local function liveReplayTabs()
    local out = {}
    for _, t in ipairs(FindAllOf("MainMenuReplayTab") or {}) do
        if valid(t) and t:GetFullName():find("Transient", 1, true) and valid(t.BP_ReplayGrid) then out[#out + 1] = t end
    end
    return out
end

-- The replay list rows stay alive (hidden) while a replay plays, so a row can be
-- "pressed" from inside a replay to load the next one directly.
local function rowFor(name)
    for _, t in ipairs(liveReplayTabs()) do
        local grid = t.BP_ReplayGrid
        for i = 0, grid:GetChildrenCount() - 1 do
            local it = grid:GetChildAt(i)
            if valid(it) and it.ReplayFilename and stripExt(it.ReplayFilename:ToString()) == name then return it, t end
        end
    end
end

local function pressRow(it)
    it:OnFocus(0); it:OnPressedByPlayer(0); it:OnReleasedByPlayer(0)
end

-- ---------------------------------------------------------------- list reorder
-- The game navigates the rows by its own internal (newest-first) list, so moving
-- the row widgets breaks Up/Down. Instead the rows stay put and their CONTENTS
-- (replay file, header data, texts, images, favourite star) are reassigned so
-- the list reads oldest -> newest. Selecting / playing / deleting a row then
-- acts on the replay it shows.
local ROW_TEXTS  = { "BP_TitleText", "BP_TimeText", "BP_MatchTypeText" }
local ROW_IMAGES = { "BP_StageImage", "BP_P1StockIcon", "BP_P2StockIcon", "BP_P3StockIcon", "BP_P4StockIcon", "BP_MatchTypeImage" }

local function snapshotRow(it)
    local s = { name = it.ReplayFilename:ToString(), text = {}, img = {}, vis = {} }
    for _, k in ipairs(ROW_TEXTS) do s.text[k] = it[k]:GetText():ToString(); s.vis[k] = it[k]:GetVisibility() end
    for _, k in ipairs(ROW_IMAGES) do s.img[k] = it[k].Brush.ResourceObject; s.vis[k] = it[k]:GetVisibility() end
    local fav = it.BP_FavoriteButton
    if valid(fav) then s.favActive = fav.bIsActive; s.favImg = fav.BP_BaseImage.Brush.ResourceObject end
    return s
end

local function applyRow(it, s)
    it.ReplayFilename = s.name
    for _, k in ipairs(ROW_TEXTS) do it[k]:SetText(FText(s.text[k])); it[k]:SetVisibility(s.vis[k]) end
    for _, k in ipairs(ROW_IMAGES) do it[k]:SetBrushResourceObject(s.img[k]); it[k]:SetVisibility(s.vis[k]) end
    local fav = it.BP_FavoriteButton
    if valid(fav) and s.favImg ~= nil then
        fav.bIsActive = s.favActive
        pcall(function() fav.BP_BaseImage:SetBrushResourceObject(s.favImg) end)
    end
end

-- Swap everything two rows show. The header struct (which holds the player
-- list, favourite flag, ...) is copied struct-to-struct through a scratch
-- ReplayMenuItem, because converting it through a Lua table drops PlayerData.
local function swapRows(a, b, tmp)
    local sa, sb = snapshotRow(a), snapshotRow(b)
    tmp.ReplayHeaderData = a.ReplayHeaderData
    a.ReplayHeaderData = b.ReplayHeaderData
    b.ReplayHeaderData = tmp.ReplayHeaderData
    applyRow(a, sb); applyRow(b, sa)
end

local lastFocusedRow = nil  -- row the game last selected (tracked by a hook below)

-- Stage thumbnails load asynchronously the first time the list opens, and the
-- loader writes into the row widget that ORIGINALLY held that replay. For a few
-- seconds after a reorder, move any thumbnail that lands late to the row that
-- now shows its replay.
local stageFix = nil  -- { rows, origName[addr], lastSet[addr], correct[name], untilT }

local function rowName(w) return w.ReplayFilename:ToString() end
local function stageOf(w) local o = w.BP_StageImage.Brush.ResourceObject; if valid(o) then return o end end
local function sameObj(a, b) return (a == nil and b == nil) or (a ~= nil and b ~= nil and a:GetAddress() == b:GetAddress()) end

local function fixStageImages()
    if not stageFix then return end
    if now() > stageFix.untilT then stageFix = nil; return end
    local f = stageFix
    for _, w in ipairs(f.rows) do
        if not valid(w) then stageFix = nil; return end
        local a, cur = w:GetAddress(), stageOf(w)
        if cur and not sameObj(cur, f.lastSet[a]) then f.correct[f.origName[a]] = cur end
    end
    for _, w in ipairs(f.rows) do
        local a, want = w:GetAddress(), f.correct[rowName(w)]
        if want and not sameObj(stageOf(w), want) then w.BP_StageImage:SetBrushResourceObject(want) end
        f.lastSet[a] = stageOf(w)
    end
end

local function reorderTab(tab)
    local grid = tab.BP_ReplayGrid
    local n = grid:GetChildrenCount()
    if n < 2 then return end
    local rows, names = {}, {}
    for i = 0, n - 1 do
        local ch = grid:GetChildAt(i)
        if not valid(ch) or not ch.ReplayFilename then return end
        rows[#rows + 1] = ch
        names[#names + 1] = ch.ReplayFilename:ToString()
    end
    local sorted = true
    for i = 2, n do if names[i - 1] > names[i] then sorted = false; break end end
    if sorted then return end

    local cls = StaticFindObject("/Script/Rivals2.ReplayMenuItem")
    local tmp = valid(cls) and StaticConstructObject(cls, tab)
    if not valid(tmp) then log("reorder: could not create scratch row"); return end

    local fix = { rows = rows, origName = {}, lastSet = {}, correct = {}, untilT = now() + 15 }
    for i, w in ipairs(rows) do fix.origName[w:GetAddress()] = names[i]; fix.correct[names[i]] = stageOf(w) end

    -- selection sort by filename (timestamp first => oldest first)
    for i = 1, n - 1 do
        local m = i
        for j = i + 1, n do if names[j] < names[m] then m = j end end
        if m ~= i then
            swapRows(rows[i], rows[m], tmp)
            names[i], names[m] = names[m], names[i]
        end
    end
    pcall(function()
        tab.BP_HeaderSortText:SetText(FText("Oldest"))
        -- The game anchors this text to the header's right edge, about 989 units left
        -- of it, so on narrower windows the start of the word falls off the left side.
        -- Pin it to the left edge with a small margin instead.
        local slot = tab.BP_HeaderSortText.Slot
        local top = slot:GetOffsets().Top
        slot:SetAnchors({ Minimum = { X = 0, Y = 0.5 }, Maximum = { X = 0, Y = 0.5 } })
        slot:SetPosition({ X = 28, Y = top })
    end)
    for _, w in ipairs(rows) do fix.lastSet[w:GetAddress()] = stageOf(w) end
    stageFix = fix

    -- the details panel was filled before the swap: refresh it from the selected row
    local sel = rows[1]
    for _, r in ipairs(rows) do if valid(lastFocusedRow) and r:GetAddress() == lastFocusedRow:GetAddress() then sel = r end end
    pcall(function() sel:OnFocus(0) end)
    log("replay list shown oldest -> newest")
end

-- ---------------------------------------------------------------- menu indicator
-- Replaces the header hint ("Favorited replays will not be overwritten...")
-- with  [button icon] AUTOPLAY: ON/OFF.  The icon is the game's own
-- WBP_ActionButtonDisplayer, so it shows the right glyph for keyboard or pad.
local indicators = {}  -- [tab address] = { box, text, icon }

local function findHeaderParts(tab)
    local header = tab.BP_HeaderReplayCountText:GetParent()
    local scaleBox, promptTemplate
    for i = 0, header:GetChildrenCount() - 1 do
        local c = header:GetChildAt(i)
        local cn = c:GetClass():GetFName():ToString()
        if cn == "ScaleBox" then scaleBox = c end
        if cn == "HorizontalBox" and c:GetChildrenCount() > 0 then promptTemplate = c:GetChildAt(0) end
    end
    return scaleBox, promptTemplate
end

local function buildIndicator(tab)
    local scaleBox, template = findHeaderParts(tab)
    if not valid(scaleBox) or not valid(template) then return nil end
    local hint = scaleBox:GetContent()
    local wt = tab.WidgetTree
    local box = StaticConstructObject(StaticFindObject("/Script/UMG.HorizontalBox"), wt)
    local text = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), wt)
    if valid(hint) then pcall(function() text:SetFont(hint.Font) end) end

    local icon = nil
    if CONFIG.MenuToggleAction then
        -- copy look + player from one of the tab's own prompts (Favorite)
        local ref = nil
        for _, o in ipairs(FindAllOf("ActionButtonDisplayer") or {}) do
            if valid(o) and o:GetFullName():find(tab:GetFName():ToString(), 1, true) and o.ActionName:ToString() == "Action4" then ref = o end
        end
        local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
        icon = lib:Create(tab, template:GetClass(), ref and ref.CurrentPlayerController or FindFirstOf("RivalsPlayerController"))
        if valid(icon) then
            icon.ActionName = FName(CONFIG.MenuToggleAction)
            if ref then
                for _, k in ipairs({ "GamepadType", "DisplayFor", "Colored", "Outlined", "OutlinedSize", "FontSizeOverride", "FontSize", "ShouldListenForInputChange" }) do
                    pcall(function() icon[k] = ref[k] end)
                end
                pcall(function() icon:SetPlayerController(ref.CurrentPlayerController) end)
            end
            local s = box:AddChild(icon)
            pcall(function() s:SetVerticalAlignment(2) end)
        end
    end
    local ts = box:AddChild(text)
    pcall(function() ts:SetPadding({ Left = 8, Top = 0, Right = 0, Bottom = 0 }) end)
    pcall(function() ts:SetVerticalAlignment(2) end)
    scaleBox:SetContent(box)
    return { box = box, text = text, icon = icon, scaleBox = scaleBox }
end

local COLOR_OFF = { SpecifiedColor = { R = 0.45, G = 0.45, B = 0.55, A = 1.0 }, ColorUseRule = 0 }

local function updateIndicator(tab)
    if not CONFIG.ShowMenuIndicator then return end
    local key = tab:GetAddress()
    local ind = indicators[key]
    if not ind or not valid(ind.box) or not valid(ind.scaleBox) or not sameObj(ind.scaleBox:GetContent(), ind.box) then
        ind = buildIndicator(tab)
        indicators[key] = ind
        if not ind then return end
    end
    local on = CONFIG.AutoPlayNext
    if ind.on ~= on then
        ind.text:SetText(FText(on and "AUTOPLAY: ON" or "AUTOPLAY: OFF"))
        if on then ind.text:SetColorAndOpacity(tab.BP_HeaderReplayCountText.ColorAndOpacity)
        else pcall(function() ind.text:SetColorAndOpacity(COLOR_OFF) end) end
        ind.on = on
    end
    return ind
end

-- ---------------------------------------------------------------- toggling
local function setAutoPlay(on, why)
    CONFIG.AutoPlayNext = on
    handledName = nil
    if not on and state ~= "idle" then state = "idle" end
    log("auto-play " .. (on and "ON" or "OFF") .. " (" .. why .. ")")
end

-- Controller toggle: the game's menu input is native and can't be hooked, so the
-- button is polled while the replay list is on screen. Shoulder/trigger buttons
-- are used by other menus (store, stats, leaderboards) but do nothing here.
local menuOpen = false      -- set by tick(): replay list visible and its toggle button enabled
local listOpen = false      -- set by tick(): replay list visible
local controllers = {}      -- RivalsPlayerControllers (refreshed by tick)
local toggleKeys = {}       -- FKey tables to poll
local wasDown = false

local function refreshToggleKeys(ind)
    local names = {}
    for _, k in ipairs(ACTION_PAD_KEYS[CONFIG.MenuToggleAction] or {}) do names[#names + 1] = k end
    local kb = ACTION_KEYBOARD_DEFAULT[CONFIG.MenuToggleAction]
    if ind and valid(ind.icon) then
        local shown = ind.icon.KeyToDisplay.KeyName:ToString()
        if shown ~= "" and shown ~= "None" and not shown:find("^Gamepad") and not shown:find("^GameCube") then kb = shown end
    end
    if kb then names[#names + 1] = kb end
    toggleKeys = {}
    for _, n in ipairs(names) do toggleKeys[#toggleKeys + 1] = { KeyName = FName(n) } end
end

local function pollToggle()
    if not menuOpen or #toggleKeys == 0 then wasDown = false; return end
    local down = false
    for _, pc in ipairs(controllers) do
        if valid(pc) then
            for _, k in ipairs(toggleKeys) do
                local ok, r = pcall(function() return pc:IsInputKeyDown(k) end)
                if ok and r then down = true; break end
            end
        end
        if down then break end
    end
    if down and not wasDown then setAutoPlay(not CONFIG.AutoPlayNext, "menu button") end
    wasDown = down
end

-- ---------------------------------------------------------------- in-replay UI
-- Loading a replay from inside a replay doesn't change the UI manager's state
-- (it stays "HUD"), so the game never re-adds the HUD that the stage change
-- removed from the screen. Without the HUD there's no pause menu or timeline
-- either. Re-adding the HUD fixes all three: the HUD opens the timeline itself
-- (so don't also call OpenReplayTimeline, that makes a second one).
-- The HUD only fills in names and portraits when it is put on screen. If the next
-- replay is on the SAME stage nothing gets removed, so the HUD stays up with the
-- previous players: take it off and put it back once the new match is there.
local hudRestoreUntil = 0
local hudRefill = false       -- direct switch: the HUD may still show the previous players
local MATCH_START_FRAMES = 180 -- below this the new match is running, not the old replay's last frames
local hideTimelineUntil = 0   -- watch for the replay controls until this time
local hideFound = false       -- controls were found (and hidden) for this replay

-- Hide every on-screen replay timeline (its controls are part of it), exactly
-- like its own "Hide Timeline" button does, so that button shows it again.
-- Returns how many timelines are on screen.
local function hideReplayControls()
    local n = 0
    for _, tl in ipairs(FindAllOf("ReplayTimelineBase") or {}) do
        if valid(tl) and tl:IsInViewport() then
            n = n + 1
            if tl:GetVisibility() ~= 2 then tl:SetVisibility(2) end -- ESlateVisibility::Hidden
        end
    end
    return n
end

local function wantHiddenControls()
    return CONFIG.AutoPlayNext and CONFIG.HideReplayControls
end

-- Take the HUD and its timeline off screen, like a stage change does. The timeline
-- has to go too: the HUD opens a new one, and the old one would stay as a duplicate.
local function removeHud(hud)
    for _, tl in ipairs(FindAllOf("ReplayTimelineBase") or {}) do
        if valid(tl) and tl:IsInViewport() then tl:RemoveFromParent() end
    end
    hud:RemoveFromParent()
end

local function replayUiFixes(rs)
    local u = getUI()
    if not u then return end
    if now() < hudRestoreUntil then
        local hud = u.CurrentScreen
        if valid(hud) and hud:GetClass():GetFName():ToString():find("HUD", 1, true) then
            local onScreen = hud:IsInViewport()
            local refill = false
            if onScreen and hudRefill then
                local frame = rs:GetCurrentReplayFrame() -- negative while the stage is still loading
                refill = frame >= 0 and frame < MATCH_START_FRAMES and not getGI():IsPauseMenuVisible()
            end
            if refill then removeHud(hud) end
            if refill or not onScreen then
                hud:AddToViewport(0)  -- fills in the players and opens the replay timeline right away
                log(refill and "refilled the match HUD (same stage)" or "put the match HUD back on screen")
                hudRestoreUntil, hudRefill = 0, false
                if wantHiddenControls() then hideReplayControls() end -- same frame: no flash
            end
        end
    end
    -- Once per replay while autoplay is on: hide the controls as soon as they
    -- appear, then keep them hidden for 2 more seconds in case the game shows
    -- them again while the match starts. After that, the Hide Timeline button
    -- is the user's again.
    if now() < hideTimelineUntil then
        if not wantHiddenControls() then hideTimelineUntil = 0; return end
        if hideReplayControls() > 0 and not hideFound then
            hideFound = true
            hideTimelineUntil = now() + 2
            log("hid the replay controls")
        end
    end
end

-- ---------------------------------------------------------------- main tick
-- Start a replay from anywhere (also from inside another replay) by "pressing"
-- a ReplayMenuItem made on the spot: the row's native press handler loads the
-- replay named in ReplayFilename. The real list rows only survive the first
-- replay-to-replay hop, so a fresh one is made each time.
-- Player 0's controller in the world that is on screen, asked for through the
-- game instance. Searching for a controller or a viewport is wrong here: a replay
-- also has a second, hidden world (UEDPIE_9_<Stage>) with a viewport of its own,
-- and when the search found that one the intro was silently skipped.
local function liveController()
    local gi = getGI()
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if not gi or not valid(gs) then return nil end
    local pc = gs:GetPlayerController(gi, 0)
    if valid(pc) then return pc end
end

local function launchReplay(gi, rs, name)
    local cls = StaticFindObject("/Script/Rivals2.ReplayMenuItem")
    local it = valid(cls) and StaticConstructObject(cls, gi)
    if not valid(it) then return false end
    local fn = name .. ".rpl"
    it.ReplayFilename = fn
    local row = rowFor(name)
    if row then it.ReplayHeaderData = row.ReplayHeaderData      -- full copy (incl. player list)
    else it.ReplayHeaderData = rs:GetReplayHeaderData(fn) end    -- enough to load it
    it:OnPressedByPlayer(0); it:OnReleasedByPlayer(0)
    return true
end

local function goViaMenu(gi, nxt)
    if quitToReplayMenu(gi) then
        state, nextName, seenAt, deadline = "returning", nxt, nil, now() + 60
        hudRefill = false -- the menu route gets a new HUD
        return true
    end
end

local function startNext(gi, rs, cur, nxt)
    log(cur .. " ending; starting " .. nxt)
    local ok, launched = pcall(launchReplay, gi, rs, nxt)
    if ok and launched then
        state, nextName, deadline = "starting", nxt, now() + 20
        hudRefill = true
    else
        log("direct start failed (" .. tostring(launched) .. "); going back to the list instead")
        goViaMenu(gi, nxt)
    end
end

-- Match intro ------------------------------------------------------------------
-- Replays skip the VS screen. The game's own VS setup reads live-match data
-- that replays don't have (and crashed when forced), so the mod fills the VS
-- screen widget by hand from the replay header: 2-player layout, portraits
-- through its own SetupPortrait. The replay is paused underneath (it used to
-- keep running, and its sounds were heard over the VS screen) and starts from
-- its first frame when the VS screen leaves.
local VS_CLASS      = "/Game/UI/Widgets/WBP_VersusScreen.WBP_VersusScreen_C"
local CPU_COLOR = { R = 0.42, G = 0.42, B = 0.5, A = 1.0 }
local PLATE_CLUTTER = { "BP_PlayerRankDisplay", "BP_WinStreakDisplay", "BP_TitleDisplayerSizeBox", "BP_CharacterLevelDisplay", "BP_ScaleBox_SetCount" }

local function makeWidget(path, z)
    local cls = StaticFindObject(path)
    if not valid(cls) then cls = LoadAsset(path) end
    local pc = liveController()
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if not valid(cls) or not valid(pc) or not valid(lib) then return nil end
    local w = lib:Create(pc, cls, pc)
    if not valid(w) then return nil end
    w:AddToViewport(z)
    return w
end

local function headerPlayers(rs, name)
    local h = rs:GetReplayHeaderData(name .. ".rpl")
    local ps = {}
    for _, e in ipairs(h.PlayerData or {}) do
        local v = e:get()
        if valid(v.Skin) then ps[#ps + 1] = { slot = v.PlayerSlot, skin = v.Skin, color = v.ColorSlot } end
    end
    table.sort(ps, function(a, b) return a.slot < b.slot end)
    return ps, h.StageSkin
end

-- The VS screen's stage art is /Game/UI/Assets/StageImages/t_ui_<Stage>. The
-- widget defaults to Aetherian Forest, so set the replay's stage. <Stage> is
-- the stage skin's class stem (StageSkin_Julesvale_C), its level name, or for
-- alternate skins (LowPolyFireCap) the original stage name without spaces.
-- Caches the asset PATH, never the texture: nothing roots a texture held only
-- by Lua, so the engine can free it, and the next intro on that stage then
-- handed Slate a dangling pointer (crashed the game a frame later).
local stageArtPath = {}
local function loadArt(path)
    local t = StaticFindObject(path)
    if not valid(t) then local ok, l = pcall(LoadAsset, path); t = ok and l or nil end
    if valid(t) then return t end
end
local function stageArt(stage)
    if not valid(stage) then return nil end
    local stem = stage:GetClass():GetFName():ToString():match("^StageSkin_(.-)_C$") or ""
    if stageArtPath[stem] ~= nil then return stageArtPath[stem] and loadArt(stageArtPath[stem]) or nil end
    local cands = { stem, stage.LevelName:ToString(), (stage.OriginalStageName:ToString():gsub("%s", "")) }
    for _, c in ipairs(cands) do
        if c ~= "" and c ~= "None" then
            local path = "/Game/UI/Assets/StageImages/t_ui_" .. c .. ".t_ui_" .. c
            local t = loadArt(path)
            if t then stageArtPath[stem] = path; return t end
        end
    end
    stageArtPath[stem] = false
end

local function setStageArt(w, stage)
    local t = stageArt(stage)
    if t then w.AllPlayer_StageBG:SetBrushFromTexture(t, false) end
end

local function removeWidget(w) if valid(w) then pcall(function() w:RemoveFromParent() end) end end

local intro = nil   -- { w, phase = "in" | "out", t }

-- Player tag and profile icon live on the replay's RivalsPlayerEntity actors
-- (SnapNet value structs: .Value). There are two copies of each, and empty
-- slots are inactive. Entities are matched to the header's players by skin;
-- ties (mirror matches) go by slot, which runs opposite to the entities'
-- object numbers.
local function objNum(o) return tonumber(o:GetFName():ToString():match("_(%d+)$")) or 0 end
local function playerProfiles(ps)
    local cands, seen = {}, {}
    for _, e in ipairs(FindAllOf("RivalsPlayerEntity") or {}) do
        if valid(e) and e.bActive.Value then
            local skin = e:GetSkin()
            local c = {
                n = objNum(e),
                skin = valid(skin) and skin:GetFullName() or "",
                tag = e.PlayerTagName.Value:ToString(),
                icon = e.PlayerIcon.Value:ToString(),
                border = e.PlayerIconBorder.Value:ToString(),
                overlay = e.PlayerIconOverlay.Value:ToString(),
                cpu = e.bIsCpu.Value,
            }
            local key = c.skin .. "|" .. c.tag .. "|" .. c.icon
            if not seen[key] then seen[key] = true; cands[#cands + 1] = c end
        end
    end
    table.sort(cands, function(a, b) return a.n > b.n end)
    local used, out = {}, {}
    for i, p in ipairs(ps) do
        local want = p.skin:GetFullName()
        for j, c in ipairs(cands) do if not used[j] and c.skin == want then used[j] = true; out[i] = c; break end end
    end
    return out
end

local function fillIntro(w, ps, stage, profiles)
    setStageArt(w, stage)
    w.Container_0Player:SetVisibility(1)          -- Collapsed (the empty placeholder layout)
    w.Container_2Player:SetVisibility(3)          -- HitTestInvisible
    for i, side in ipairs({ "Left", "Right" }) do
        w:SetupPortrait(w["2Player_Image_" .. side .. "Char"], ps[i].skin, ps[i].color, i == 1)
        local plate = w["2Player_Versus_Player_" .. side]
        local prof = profiles[i]
        local tag = (prof and prof.tag ~= "") and prof.tag or ("Player" .. (ps[i].slot + 1))
        plate.BP_PlayerNameText:SetText(FText(tag))
        if prof and prof.icon ~= "" then
            pcall(function() plate.BP_IconImage:SetAllByFriendlyId(prof.icon, prof.border, prof.overlay) end)
        end
        for _, n in ipairs(PLATE_CLUTTER) do plate[n]:SetVisibility(1) end
        -- icon frame: player color like the real screen (grey for CPUs); the widget default is green
        pcall(function()
            local color = CPU_COLOR
            if not (prof and prof.cpu) then
                local lib = StaticFindObject("/Script/Rivals2.Default__RivalsGameBlueprintFunctionLibrary")
                color = lib:GetPlayerColor(liveController(), ps[i].slot, 1.0, false)
            end
            plate.BP_IconBG:SetColorAndOpacity(color)
        end)
    end
    local stageText = w["2Player_Text_StageName"]
    local stageName = valid(stage) and stage.LocalizableName:ToString() or ""
    if stageName ~= "" then stageText:SetText(FText(stageName)) else stageText:SetVisibility(1) end
end

-- true when done (shown, or not a 1v1); false/error means try again later
local function showIntro(rs, name)
    local ps, stage = headerPlayers(rs, name)
    if #ps ~= 2 then return true end -- only 1v1 layouts are filled in
    local okP, profiles = pcall(playerProfiles, ps)
    if not okP then log("player info error: " .. tostring(profiles)); profiles = {} end
    local w = makeWidget(VS_CLASS, 60)
    if not w then return false end
    local ok, e = pcall(fillIntro, w, ps, stage, profiles)
    if not ok then removeWidget(w); error(e) end
    w:PlayAnimation(w.Anim_Intro_2p, 0, 1, 0, 1.0, false)
    intro = { w = w, phase = "in", t = now() } -- tlVis: timeline visibility before the intro hid it
    log("showing the match intro (replay frame " .. rs:GetCurrentReplayFrame() .. ")")
    return true
end

-- The replay is held (paused) from the moment it's loaded until the intro is
-- done. Pausing at its first frame is too late: sounds that start there ring on
-- under the intro. Only ever pauses in replay mode, and every way out of the
-- intro has to end in releaseReplay, or the game would stay paused.
local HOLD_MAX = 15   -- let go if a held replay hasn't reached its first frame after this many seconds
local INTRO_TRIES = 12
local held = nil      -- os.clock() when the hold started, nil = not holding
local function holdReplay(gi)
    held = held or now()
    if not gi:IsPaused() and not gi.bIsTransitioningMaps then gi:SetPaused(true) end
end
local function releaseReplay(gi)
    if not held then return end
    held = nil
    -- the user opened the pause menu during the intro: closing it resumes the replay
    if gi:IsReplayMode() and gi:IsPauseMenuVisible() then return end
    if gi:IsPaused() then gi:SetPaused(false) end
end

-- Runs on the 250 ms tick, and on every frame while a replay is about to start:
-- the replay list is open, the mod is starting one, or one is loading (introArmed).
-- The load can take less than a tick, and the game un-pauses itself when the match
-- starts and has to be paused again in that same frame. Never every frame in a match.
local introFor = nil  -- replay the intro was shown for (reset when leaving replays)
local introArmed = false
local introRetryAt, introTries = 0, 0
local introErrLogged = false
local function pollIntro()
    introArmed = false
    if not CONFIG.MatchIntro then return end
    if intro then
        -- the replay timeline draws above the VS screen: keep it out of the way while the intro is up
        if intro.phase == "in" then
            for _, tl in ipairs(FindAllOf("ReplayTimelineBase") or {}) do
                if valid(tl) and tl:IsInViewport() and tl:GetVisibility() ~= 2 then
                    intro.tlVis = intro.tlVis or tl:GetVisibility(); tl:SetVisibility(2)
                end
            end
        end
        return
    end
    local gi, rs = getGI(), getRS()
    if not gi or not rs then return end
    if not gi:IsReplayMode() then introFor = nil; return end
    if rs:IsLoadingReplay() then introArmed = true; return end
    if rs:GetReplayEndTime() <= 0 then return end
    local name = stripExt(rs:GetReplayFilename():ToString())
    if name == introFor then return end
    local frame = rs:GetCurrentReplayFrame()
    if frame < 0 then -- negative while the stage is still loading (it keeps loading while paused)
        holdReplay(gi)
        introArmed, introRetryAt, introTries = true, 0, 0
        if now() - held > HOLD_MAX then introFor, introArmed = name, false; releaseReplay(gi) end
        return
    end
    if frame >= 180 then -- opened mid-replay (or the old replay's frame during a switch)
        if state ~= "starting" then introFor = name end
        return
    end
    holdReplay(gi)
    if now() < introRetryAt then return end
    local ok, done = pcall(showIntro, rs, name)
    if ok and done then
        introFor = name
        if not intro then releaseReplay(gi) end -- not a 1v1: no intro to wait for
        return
    end
    -- a failed widget create can happen while the level is still settling: try again next poll
    introRetryAt, introTries = now() + TICK_MS / 1000, introTries + 1
    if introTries >= INTRO_TRIES then
        introFor = name; releaseReplay(gi)
        log("could not show the match intro; playing without it")
    end
    if not ok and not introErrLogged then introErrLogged = true; log("intro error (will retry): " .. tostring(done)) end
end

-- returns true while the intro is still up
local function updateIntro(gi, rs)
    if not intro then return false end
    if not valid(intro.w) or not intro.w:IsInViewport() then
        -- wiped by a stage change while still up: let pollIntro show it again
        if intro.phase == "in" then introFor = nil; introTries = 0
        else releaseReplay(gi) end
        intro = nil; return false
    end
    holdReplay(gi) -- stays paused even if the user opens and closes the pause menu
    if intro.phase == "in" and now() - intro.t >= CONFIG.IntroSeconds then
        intro.w:PlayAnimation(intro.w.Anim_Depart_2p, 0, 1, 0, 1.0, false)
        intro.phase, intro.t = "out", now()
    elseif intro.phase == "out" and now() - intro.t >= 0.5 then
        removeWidget(intro.w)
        -- give back the timeline the intro hid (autoplay keeps it hidden). Look it up
        -- again: engine objects held in Lua across ticks can be freed underneath us.
        if intro.tlVis and not wantHiddenControls() then
            for _, tl in ipairs(FindAllOf("ReplayTimelineBase") or {}) do
                if valid(tl) and tl:IsInViewport() and tl:GetVisibility() == 2 then pcall(function() tl:SetVisibility(intro.tlVis) end) end
            end
        end
        intro = nil
        rs:SeekReplay(rs:GetReplayStartTime()) -- watch the match from its first frame
        releaseReplay(gi)
        return false
    end
    return true
end

local function tick()
    local gi, rs = getGI(), getRS()
    if not gi or not rs then return end
    local inReplay = gi:IsReplayMode()

    -- replay list: reorder + indicator
    menuOpen, listOpen = false, false
    local inMenu = not inReplay and onMainMenu()
    if inMenu then
        if CONFIG.ReorderList then
            local ok0, e0 = pcall(fixStageImages); if not ok0 then stageFix = nil; log("stage fix error: " .. tostring(e0)) end
        end
        for _, tab in ipairs(liveReplayTabs()) do
            if tab.BP_ReplayGrid:GetChildrenCount() > 0 then
                if CONFIG.ReorderList then
                    local ok, e = pcall(reorderTab, tab); if not ok then log("reorder error: " .. tostring(e)) end
                end
                if tab:IsVisible() then
                    listOpen = true
                    menuOpen = CONFIG.MenuToggleAction ~= nil
                    local ok, ind = pcall(updateIndicator, tab)
                    if not ok then log("indicator error: " .. tostring(ind)); ind = nil end
                    if menuOpen then refreshToggleKeys(ind) end
                end
            end
        end
        if menuOpen then controllers = FindAllOf("RivalsPlayerController") or {} end
    end

    if inReplay then
        local okU, eU = pcall(replayUiFixes, rs)
        if not okU then hudRestoreUntil = 0; log("HUD fix error: " .. tostring(eU)) end
    else intro = nil; releaseReplay(gi) end

    if state == "starting" then
        if inReplay and not rs:IsLoadingReplay() and stripExt(rs:GetReplayFilename():ToString()) == nextName then
            state = "idle"
            hudRestoreUntil = now() + 15
            hideTimelineUntil, hideFound = now() + 15, false
        elseif now() > deadline then
            log("replay did not start: " .. tostring(nextName))
            state = "idle"
            if inReplay then goViaMenu(gi, nextName) end
        end
        return
    elseif state == "returning" then
        if now() > deadline then log("timed out waiting for replay list"); state = "idle"; return end
        local it = inMenu and rowFor(nextName)
        if it and it:IsVisible() then
            seenAt = seenAt or now()
            if now() - seenAt >= 1.0 then
                log("starting " .. nextName)
                pressRow(it)
                state, deadline = "starting", now() + 60
            end
        end
        return
    end

    -- idle: watch the replay that is playing
    if not inReplay or rs:IsLoadingReplay() then watchName, handledName = nil, nil; return end
    local cur = stripExt(rs:GetReplayFilename():ToString())
    local ms, endTime = rs:GetCurrentReplayMs(), rs:GetReplayEndTime()
    if endTime <= 0 or ms < 0 then return end
    if cur ~= watchName then
        watchName, watchSince, handledName = cur, now(), nil
        -- new replay: hide its controls once they appear (unless a switch already armed it)
        if now() >= hideTimelineUntil then hideTimelineUntil, hideFound = now() + 15, false end
    end
    local okI, introUp = pcall(updateIntro, gi, rs)
    if not okI then log("intro error: " .. tostring(introUp)); removeWidget(intro and intro.w); intro = nil; releaseReplay(gi)
    elseif introUp then return end

    -- Work in game frames (60 per second of game time, same numbers as the
    -- replay timeline's "7,978 / 8,017"). The match slows down after the last
    -- hit, so a fixed number of seconds would cut the ending short.
    local frame = rs:GetCurrentReplayFrame()
    local lastFrame = math.floor((endTime - rs:GetReplayStartTime()) * 60 / 1000)
    local threshold = lastFrame - CONFIG.ExitBeforeEndFrames
    if handledName == cur then
        if frame < threshold - 90 then handledName = nil end -- seeked back: arm again
        return
    end
    if not CONFIG.AutoPlayNext then return end
    -- give the replay a moment to settle so a fresh load never triggers instantly
    if now() - watchSince < 1.5 or frame < threshold then return end

    log(string.format("%s at frame %d / %d", cur, frame, lastFrame))
    handledName = cur
    local nxt = findNext(gi, rs, cur)
    if nxt then
        startNext(gi, rs, cur, nxt)
    else
        log("finished newest replay (" .. cur .. "); back to the replay list")
        quitToReplayMenu(gi)
    end
end

-- ---------------------------------------------------------------- dev REPL
local DIR = debug.getinfo(1, "S").source:match("^@(.*[\\/])Scripts[\\/]") or ""
local function runCmd()
    local f = io.open(DIR .. "cmd.lua", "r")
    if not f then return end
    local src = f:read("a"); f:close()
    os.remove(DIR .. "cmd.lua")
    local buf = {}
    local env = setmetatable({ print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
        buf[#buf + 1] = table.concat(t, "\t")
    end }, { __index = _G })
    local fn, err = load(src, "cmd", "t", env)
    if not fn then buf[#buf + 1] = "LOAD ERROR: " .. tostring(err)
    else local ok, e = pcall(fn); if not ok then buf[#buf + 1] = "RUNTIME ERROR: " .. tostring(e) end end
    local o = io.open(DIR .. "out.txt.tmp", "w"); o:write(table.concat(buf, "\n")); o:close()
    os.remove(DIR .. "out.txt"); os.rename(DIR .. "out.txt.tmp", DIR .. "out.txt")
end

-- ---------------------------------------------------------------- wiring
_G.ReplayAutoPlay = { CONFIG = CONFIG, state = function() return state, nextName, handledName end }

-- Both loops run on the game thread (UE4SS's LoopInGameThread*), so no Lua
-- runs on a second thread. Two LoopAsync threads handing work to the game
-- thread crashed inside UE4SS's Lua runtime once.
local lastTick = 0
local function onTick()
    if not _G.ReplayAutoPlay.bypass then -- set by tools/perf.sh to measure the game without the mod
        if CONFIG.MatchIntro then pcall(pollIntro) end
        local ok, e = pcall(tick)
        if not ok then log("tick error: " .. tostring(e)); state = "idle" end
    end
    if CONFIG.DevREPL then pcall(runCmd) end
end

local lastInput = 0
LoopInGameThreadAfterFrames(1, function()
    local t = now()
    if t - lastTick >= TICK_MS / 1000 then lastTick = t; onTick()
    elseif introArmed or listOpen or state == "starting" then pcall(pollIntro) end
    if menuOpen and t - lastInput >= INPUT_MS / 1000 then lastInput = t; pcall(pollToggle) end
end)

pcall(function()
    RegisterHook("/Script/Rivals2.ReplayMenuItem:OnFocus", function(self)
        pcall(function() lastFocusedRow = self:get() end)
    end)
end)

if CONFIG.ToggleKey and Key and Key[CONFIG.ToggleKey] then
    RegisterKeyBind(Key[CONFIG.ToggleKey], function()
        ExecuteInGameThread(function() setAutoPlay(not CONFIG.AutoPlayNext, CONFIG.ToggleKey) end)
    end)
end

log("loaded (auto-play " .. (CONFIG.AutoPlayNext and "ON" or "OFF") .. ", reorder " .. (CONFIG.ReorderList and "ON" or "OFF") .. ")")
