-- Offline tests for ReplayAutoPlay. They load main.lua with stand-ins for the
-- UE4SS API and the game objects it touches, so they run anywhere with Lua 5.4:
--   lua5.4 tests/run.lua        (run from the project root)
-- They cover the mod's own logic (replay order, end-of-replay trigger, next
-- replay / back to the list) and the shipped config files. Anything that
-- needs the real game (widgets, HUD, intro) is checked in-game, see AGENTS.md.

local ROOT = (arg and arg[0] and arg[0]:match("^(.*)[\\/]tests[\\/]")) or "."
local MAIN = ROOT .. "/mod/ReplayAutoPlay/Scripts/main.lua"

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok   " .. name)
    else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "values differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function readFile(p)
    local f = assert(io.open(p, "rb"), "missing file " .. p); local s = f:read("a"); f:close(); return s
end

-- ------------------------------------------------------------ fake game world
local function fstr(s) return { ToString = function() return s end } end
local function obj(t) t.IsValid = function() return true end; return t end

-- Builds a fresh copy of the mod with its own fake world.
local function loadMod()
    local W = {
        clock = 0,
        replays = {},        -- filename (with .rpl) -> ReplayEndTime
        inReplay = false, loading = false,
        current = nil,       -- current replay filename, no extension
        frame = 0, startMs = 1000, endMs = 1000 + 133617, -- 8017 frames, like the 12-19 replay
        launched = {}, quits = 0, logs = {}, hooks = {}, keybinds = {}, loops = {},
    }

    local gi = obj({
        bIsTransitioningMaps = false,
        GetAllReplayFilenames = function()
            local arr, names = {}, {}
            for n in pairs(W.replays) do names[#names + 1] = n end
            table.sort(names, function(a, b) return a > b end) -- the game lists newest first
            for i, n in ipairs(names) do arr[i] = { get = function() return fstr(n) end } end
            return arr
        end,
        IsReplayMode = function() return W.inReplay end,
        EndSessionDirect = function(_, level) W.quits = W.quits + 1; W.quitLevel = level end,
    })
    local rs = obj({
        GetReplayHeaderData = function(_, fn)
            local e = W.replays[fn]; if e == nil then error("no header for " .. fn) end
            return { ReplayEndTime = e }
        end,
        IsLoadingReplay = function() return W.loading end,
        GetReplayFilename = function() return fstr(W.current or "") end,
        GetCurrentReplayMs = function() return W.startMs + W.frame * 1000 / 60 end,
        GetReplayEndTime = function() return W.endMs end,
        GetReplayStartTime = function() return W.startMs end,
        GetCurrentReplayFrame = function() return W.frame end,
        SeekReplay = function() end,
    })
    local prop = {
        ImportText = function(_, text) W.importedLevel = text end,
        ContainerPtrToValuePtr = function() return {} end,
    }
    local ls = obj({
        LevelToLoadAfterUnload = "level-ptr",
        GetClass = function() return { Reflection = function() return { GetProperty = function() return prop end } end } end,
    })
    local itemClass = obj({})

    local env = setmetatable({}, { __index = _G })
    env.os = setmetatable({ clock = function() return W.clock end }, { __index = os })
    env.print = function(s) W.logs[#W.logs + 1] = tostring(s) end
    env.FindFirstOf = function(name)
        if name == "RivalsGameInstance" then return gi end
        if name == "RivalsReplaySubsystem" then return rs end
        if name == "RivalsLoadingSubsystem" then return ls end
    end
    env.FindAllOf = function() return nil end
    env.StaticFindObject = function(path) if path == "/Script/Rivals2.ReplayMenuItem" then return itemClass end end
    env.StaticConstructObject = function(cls, outer)
        assert(cls == itemClass and outer == gi, "ReplayMenuItem made with the wrong class/outer")
        local it = obj({})
        it.OnPressedByPlayer = function() it.pressed = true end
        it.OnReleasedByPlayer = function()
            assert(it.pressed, "released without a press")
            W.launched[#W.launched + 1] = it.ReplayFilename
        end
        return it
    end
    env.LoopInGameThreadAfterFrames = function(n, fn) W.loops[#W.loops + 1] = { n = n, fn = fn } end
    env.RegisterHook = function(path, fn) W.hooks[path] = fn end
    env.Key = { F8 = "F8-key" }
    env.RegisterKeyBind = function(k, fn) W.keybinds[k] = fn end
    env.ExecuteInGameThread = function(fn) fn() end

    local chunk = assert(loadfile(MAIN, "t", env))
    chunk()
    W.api = env.ReplayAutoPlay
    W.CONFIG = W.api.CONFIG
    -- tests drive the trigger logic; the intro/HUD code needs real widgets
    W.CONFIG.MatchIntro, W.CONFIG.HideReplayControls = false, false

    -- one game frame; the mod's tick runs when 250 ms have passed
    function W.step(seconds)
        W.clock = W.clock + (seconds or 0.25)
        for _, l in ipairs(W.loops) do l.fn() end
    end
    function W.play(name, frame)
        W.inReplay, W.loading, W.current, W.frame = true, false, name, frame or 0
    end
    function W.lastFrame() return math.floor((W.endMs - W.startMs) * 60 / 1000) end
    function W.logged(pat)
        for _, l in ipairs(W.logs) do if l:find(pat) then return true end end
        return false
    end
    return W
end

local function upvalue(fn, name, seen)
    seen = seen or {}
    if seen[fn] then return nil end
    seen[fn] = true
    for i = 1, 255 do
        local n, v = debug.getupvalue(fn, i)
        if not n then break end
        if n == name then return v end
        if type(v) == "function" then
            local found = upvalue(v, name, seen)
            if found ~= nil then return found end
        end
    end
end

local REPLAYS = {
    ["2026-12-01_10-00-00-000.rpl"] = 90000,
    ["2026-12-02_10-00-00-000.rpl"] = 0,      -- old game version: hidden, skipped
    ["2026-12-03_10-00-00-000.rpl"] = 90000,
    ["2026-12-04_10-00-00-000.rpl"] = 90000,
}
local function withReplays(W)
    for k, v in pairs(REPLAYS) do W.replays[k] = v end
    return W
end

-- ------------------------------------------------------------ mod loading
test("main.lua compiles", function()
    assert(load(readFile(MAIN), "@main.lua", "t"))
end)

test("loads and registers its loop, hook and F8 key bind", function()
    local W = loadMod()
    eq(#W.loops, 1, "game-thread loops")
    eq(W.loops[1].n, 1, "loop interval (frames)")
    assert(W.hooks["/Script/Rivals2.ReplayMenuItem:OnFocus"], "OnFocus hook not registered")
    assert(W.keybinds["F8-key"], "F8 key bind not registered")
    assert(W.logged("%[ReplayAutoPlay%] loaded"), "no load message")
end)

test("shipped defaults match the README", function()
    local C = loadMod().CONFIG
    eq(C.AutoPlayNext, true, "AutoPlayNext")
    eq(C.ReorderList, true, "ReorderList")
    eq(C.ExitBeforeEndFrames, 40, "ExitBeforeEndFrames")
    eq(C.ToggleKey, "F8", "ToggleKey")
    eq(C.MenuToggleAction, "ShoulderRight", "MenuToggleAction")
    eq(C.IntroSeconds, 2.5, "IntroSeconds")
end)

test("DevREPL is off in the shipped file", function()
    eq(loadMod().CONFIG.DevREPL, false, "DevREPL")
end)

test("every MenuToggleAction option has pad keys and a keyboard default", function()
    local W = loadMod()
    local pad = upvalue(W.loops[1].fn, "ACTION_PAD_KEYS")
    local kb = upvalue(W.loops[1].fn, "ACTION_KEYBOARD_DEFAULT")
    assert(pad and kb, "tables not found")
    for _, a in ipairs({ "ShoulderRight", "ShoulderLeft", "TriggerRight", "TriggerLeft" }) do
        assert(pad[a] and #pad[a] > 0, "no pad keys for " .. a)
        assert(kb[a], "no keyboard default for " .. a)
    end
end)

test("F8 toggles autoplay", function()
    local W = loadMod()
    W.keybinds["F8-key"](); eq(W.CONFIG.AutoPlayNext, false, "after 1st press")
    W.keybinds["F8-key"](); eq(W.CONFIG.AutoPlayNext, true, "after 2nd press")
end)

-- ------------------------------------------------------------ replay order
test("findNext: oldest to newest, skips old-version replays", function()
    local W = withReplays(loadMod())
    local findNext = upvalue(W.loops[1].fn, "findNext")
    assert(findNext, "findNext not found")
    local gi = upvalue(W.loops[1].fn, "getGI")()
    local rs = upvalue(W.loops[1].fn, "getRS")()
    eq(findNext(gi, rs, "2026-12-01_10-00-00-000"), "2026-12-03_10-00-00-000", "after 12-01 (12-02 is old)")
    eq(findNext(gi, rs, "2026-12-03_10-00-00-000"), "2026-12-04_10-00-00-000", "after 12-03")
    eq(findNext(gi, rs, "2026-12-04_10-00-00-000"), nil, "after the newest")
    eq(findNext(gi, rs, "2026-11-30_00-00-00-000"), "2026-12-01_10-00-00-000", "before the oldest")
end)

-- ------------------------------------------------------------ end-of-replay trigger
test("does nothing outside the game / on the menu", function()
    local W = withReplays(loadMod())
    for _ = 1, 20 do W.step() end
    eq(#W.launched, 0, "launched"); eq(W.quits, 0, "quits")
    assert(not W.logged("tick error"), "tick raised an error")
end)

test("starts the next replay ExitBeforeEndFrames before the last frame", function()
    local W = withReplays(loadMod())
    eq(W.lastFrame(), 8017, "last frame of the fake replay")
    W.play("2026-12-01_10-00-00-000", 100)
    for _ = 1, 10 do W.step() end                   -- 2.5 s in, far from the end
    eq(#W.launched, 0, "too early")
    W.frame = W.lastFrame() - 41; W.step()
    eq(#W.launched, 0, "one frame before the threshold")
    W.frame = W.lastFrame() - 40; W.step()
    eq(#W.launched, 1, "at the threshold")
    eq(W.launched[1], "2026-12-03_10-00-00-000.rpl", "next replay (skips the old one)")
    eq((W.api.state()), "starting", "state after launching")
end)

test("waits until the new replay is playing, then handles it in turn", function()
    local W = withReplays(loadMod())
    W.play("2026-12-01_10-00-00-000", W.lastFrame() - 10)
    W.step(); W.step(2)
    eq(#W.launched, 1, "first switch")
    eq((W.api.state()), "starting")
    W.loading = true; W.current = "2026-12-03_10-00-00-000"; W.step()
    eq((W.api.state()), "starting", "still loading")
    W.loading = false; W.frame = 5; W.step()
    eq((W.api.state()), "idle", "new replay detected")
    W.step(); W.step(2); W.frame = W.lastFrame() - 5; W.step()
    eq(#W.launched, 2, "second switch")
    eq(W.launched[2], "2026-12-04_10-00-00-000.rpl")
end)

test("a freshly loaded replay never triggers in its first 1.5 s", function()
    local W = withReplays(loadMod())
    W.play("2026-12-01_10-00-00-000", W.lastFrame()) -- e.g. user opened it and seeked to the end
    W.step(0.25); W.step(0.25); W.step(0.25)
    eq(#W.launched, 0, "within 1.5 s")
    W.step(1.5)
    eq(#W.launched, 1, "after 1.5 s")
end)

test("falls back to the replay list if the next replay doesn't start in 20 s", function()
    local W = withReplays(loadMod())
    W.play("2026-12-01_10-00-00-000", W.lastFrame() - 10)
    W.step(); W.step(2)
    eq(#W.launched, 1)
    -- the new replay never shows up: after 20 s the mod gives up and goes via the menu
    for _ = 1, 100 do W.step() end
    eq((W.api.state()), "returning", "fell back to the menu route")
    eq(W.quits, 1, "quit to the list once")
end)

test("after the newest replay it goes back to the replay list", function()
    local W = withReplays(loadMod())
    W.play("2026-12-04_10-00-00-000", W.lastFrame() - 10)
    W.step(); W.step(2)
    eq(#W.launched, 0, "nothing newer to launch")
    eq(W.quits, 1, "EndSessionDirect calls")
    eq(W.importedLevel, "/Game/Maps/MainMenu/MainMenu.MainMenu", "level handed to EndSessionDirect")
    eq(W.quitLevel, "level-ptr", "passes the soft pointer property, not a string")
    W.step(); W.step()
    eq(W.quits, 1, "only once")
end)

test("seeking back past the threshold re-arms the trigger", function()
    local W = withReplays(loadMod())
    W.replays = { ["2026-12-04_10-00-00-000.rpl"] = 90000 }
    W.play("2026-12-04_10-00-00-000", W.lastFrame() - 10)
    W.step(); W.step(2)
    eq(W.quits, 1)
    W.frame = 1000; W.step()                                  -- user seeks back
    W.frame = W.lastFrame() - 10; W.step()
    eq(W.quits, 2, "fired again after the seek")
end)

test("autoplay OFF: replays end normally", function()
    local W = withReplays(loadMod())
    W.CONFIG.AutoPlayNext = false
    W.play("2026-12-01_10-00-00-000", W.lastFrame() - 10)
    W.step(); W.step(2); W.step()
    eq(#W.launched, 0, "launched"); eq(W.quits, 0, "quits")
end)

test("ExitBeforeEndFrames is respected", function()
    local W = withReplays(loadMod())
    W.CONFIG.ExitBeforeEndFrames = 120
    W.play("2026-12-01_10-00-00-000", 0)
    W.step(); W.step(2)
    W.frame = W.lastFrame() - 121; W.step()
    eq(#W.launched, 0, "before")
    W.frame = W.lastFrame() - 120; W.step()
    eq(#W.launched, 1, "at the threshold")
end)

-- ------------------------------------------------------------ config files
local function iniValues(text)
    local t = {}
    for line in text:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;]-)%s*$")
        if k then t[k] = v end
    end
    return t
end

test("UE4SS-settings.ini: only the ProcessEvent and EngineTick hooks are on", function()
    local v = iniValues(readFile(ROOT .. "/ue4ss-config/UE4SS-settings.ini"))
    local n = 0
    for k, val in pairs(v) do
        if k:match("^Hook") then
            n = n + 1
            local want = (k == "HookUObjectProcessEvent" or k == "HookEngineTick") and "1" or "0"
            eq(val, want, k)
        end
    end
    assert(n >= 3, "no Hook* settings found")
    eq(v.HookUObjectProcessEvent, "1", "HookUObjectProcessEvent"); eq(v.HookEngineTick, "1", "HookEngineTick")
    eq((v.bForceGUObjectArrayForIteration or ""):lower(), "true", "bForceGUObjectArrayForIteration")
end)

test("mods.txt enables only ReplayAutoPlay", function()
    local on = {}
    for line in readFile(ROOT .. "/ue4ss-config/mods.txt"):gmatch("[^\r\n]+") do
        local name, flag = line:match("^%s*([%w_]+)%s*:%s*(%d)")
        if name and flag == "1" then on[#on + 1] = name end
    end
    eq(#on, 1, "enabled mods"); eq(on[1], "ReplayAutoPlay", "enabled mod")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
