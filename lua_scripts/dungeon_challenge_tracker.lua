-- ============================================================================
-- mod-dungeon-challenge: AIO client file 1 of 2, the run
-- The tracker, the mob counters and the summary of a running challenge. The
-- window is dungeon_challenge_ui.lua, which loads after this file (Eluna and AIO
-- load by name). Two files because the client's Lua allows 200 locals per file.
-- ============================================================================

local AIO = AIO or require("AIO")

-- This file registers itself with AIO here (the server script does not);
-- on the server side, stop execution here
if AIO.AddAddon() then
    return
end

-- FLUI (fl-lua-scripts AIO_UI/, the Forgotten Land window kit) draws the
-- windows and the run HUD in the player's theme.
local FLUI = assert(FLUI, "Dungeon Challenge needs AIO_UI/FLUI_Client.lua loaded first")

-- What the window file uses of this one.
DC_Run = DC_Run or {}

-- The colour of a challenge level, in every text.
function DC_Run.LevelColor(level)
    if level < 10 then return "|cff40ff40"
    elseif level < 20 then return "|cffffd100"
    elseif level < 50 then return "|cffff9a4d"
    else return "|cffff7359"
    end
end

local DifficultyColorHex = DC_Run.LevelColor

-- Saves a HUD frame's position per character. AIO puts a frame that was never
-- moved in the centre of the screen, so such a frame goes back to its place.
local function KeepPosition(frame, point, x, y)
    AIO.SavePosition(frame, true)
    local at, _, _, atX, atY = frame:GetPoint()
    if at == "CENTER" and math.abs(atX) < 1 and math.abs(atY) < 1 then
        frame:ClearAllPoints()
        frame:SetPoint(point, UIParent, point, x, y)
    end
end

-- ============================================================================
-- Active Run Tracker Frame
-- ============================================================================

local activeRunData = nil
-- { dungeonName, difficulty, timerSeconds, totalBosses, affixString,
--   startClientTime, bossesKilled, deathCount, penaltyTime,
--   bosses = { name, ... }, bossKills = { {name, time, position}, ... },
--   completed, completionTime, inTime }

AIO.AddSavedVarChar("DChallenge_TrackerPos")
DChallenge_TrackerPos = DChallenge_TrackerPos or {}

local TRACKER_W = 250
local TRK_PAD = 8
local TRK_INNER = TRACKER_W - 2 * TRK_PAD

local TrackerFrame = FLUI.Hud("DCTrackerFrame")
TrackerFrame:SetWidth(TRACKER_W)
TrackerFrame:SetHeight(180)
TrackerFrame:SetMovable(true)
TrackerFrame:EnableMouse(true)
TrackerFrame:RegisterForDrag("LeftButton")
TrackerFrame:SetScript("OnDragStart", TrackerFrame.StartMoving)
TrackerFrame:SetScript("OnDragStop", TrackerFrame.StopMovingOrSizing)
TrackerFrame:SetFrameStrata("HIGH")
TrackerFrame:Hide()

KeepPosition(TrackerFrame, "TOPRIGHT", -20, -180)

-- Close button
local trkClose = CreateFrame("Button", nil, TrackerFrame, "UIPanelCloseButton")
trkClose:SetPoint("TOPRIGHT", 2, 2)
trkClose:SetScale(0.65)
trkClose:SetScript("OnClick", function() TrackerFrame:Hide() end)

-- Title: "+Level - DungeonName"
local trkTitle = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
trkTitle:SetPoint("TOPLEFT", TRK_PAD, -TRK_PAD)
trkTitle:SetWidth(TRK_INNER - 16)
trkTitle:SetJustifyH("LEFT")

-- Affixes
local trkAffixes = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trkAffixes:SetPoint("TOPLEFT", trkTitle, "BOTTOMLEFT", 0, -1)
trkAffixes:SetWidth(TRK_INNER)
trkAffixes:SetJustifyH("LEFT")

-- Separator 1
local trkSep1 = FLUI.Line(TrackerFrame)
trkSep1:SetPoint("TOPLEFT", trkAffixes, "BOTTOMLEFT", -2, -3)
trkSep1:SetWidth(TRK_INNER + 4)
trkSep1:SetHeight(1)

-- Timer remaining (large)
local trkTimer = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
trkTimer:SetPoint("TOPLEFT", trkSep1, "BOTTOMLEFT", 2, -4)
trkTimer:SetJustifyH("LEFT")

-- Timer detail (elapsed / total)
local trkTimerDetail = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trkTimerDetail:SetPoint("LEFT", trkTimer, "RIGHT", 6, 0)
trkTimerDetail:SetJustifyH("LEFT")

-- +2/+3 thresholds
local trkThresh = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trkThresh:SetPoint("TOPLEFT", trkTimer, "BOTTOMLEFT", 0, -2)
trkThresh:SetWidth(TRK_INNER)
trkThresh:SetJustifyH("LEFT")

-- Separator 2
local trkSep2 = FLUI.Line(TrackerFrame)
trkSep2:SetPoint("TOPLEFT", trkThresh, "BOTTOMLEFT", -2, -3)
trkSep2:SetWidth(TRK_INNER + 4)
trkSep2:SetHeight(1)

-- Boss list (multi-line)
local trkBosses = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trkBosses:SetPoint("TOPLEFT", trkSep2, "BOTTOMLEFT", 2, -3)
trkBosses:SetWidth(TRK_INNER)
trkBosses:SetJustifyH("LEFT")

-- Separator 3
local trkSep3 = FLUI.Line(TrackerFrame)
trkSep3:SetPoint("TOPLEFT", trkBosses, "BOTTOMLEFT", -2, -3)
trkSep3:SetWidth(TRK_INNER + 4)
trkSep3:SetHeight(1)

-- Deaths
local trkDeaths = TrackerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trkDeaths:SetPoint("TOPLEFT", trkSep3, "BOTTOMLEFT", 2, -3)
trkDeaths:SetWidth(TRK_INNER)
trkDeaths:SetJustifyH("LEFT")

-- Helper: format seconds as MM:SS (with floor)
local function FmtTime(sec)
    sec = math.max(0, math.floor(sec))
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- Update tracker display (called from OnUpdate)
local function UpdateTrackerDisplay()
    if not activeRunData then return end

    local run = activeRunData
    local clientElapsed = GetTime() - run.startClientTime
    local effectiveElapsed = clientElapsed + run.penaltyTime
    local remaining = run.timerSeconds - effectiveElapsed

    -- If completed, freeze at completion time
    if run.completed then
        effectiveElapsed = run.completionTime
        remaining = run.timerSeconds - effectiveElapsed
    end

    -- Title
    local diffHex = DifficultyColorHex(run.difficulty)
    trkTitle:SetText(string.format("%s+%d|r - |cffffffff%s|r",
        diffHex, run.difficulty, run.dungeonName))

    -- Affixes
    trkAffixes:SetText(run.affixString == "None" and "|cff888888No affixes|r"
        or "|cffff8000" .. run.affixString .. "|r")

    -- Timer color
    local timerColor
    if run.completed then
        timerColor = run.inTime and "|cff00ff00" or "|cffff0000"
    elseif remaining > run.timerSeconds * 0.4 then
        timerColor = "|cff00ff00"
    elseif remaining > run.timerSeconds * 0.2 then
        timerColor = "|cffffff00"
    elseif remaining > 0 then
        timerColor = "|cffff0000"
    else
        timerColor = "|cff888888"
    end

    -- Timer text
    if run.completed then
        local tag = run.inTime and "COMPLETED" or "OVER TIME"
        trkTimer:SetText(string.format("%s%s %s|r",
            timerColor, tag, FmtTime(effectiveElapsed)))
        trkTimerDetail:SetText("")
    else
        trkTimer:SetText(string.format("%s%s|r",
            timerColor, FmtTime(math.max(0, remaining))))
        trkTimerDetail:SetText(string.format("|cffaaaaaa(%s / %s)|r",
            FmtTime(effectiveElapsed), FmtTime(run.timerSeconds)))
    end

    -- +2/+3 thresholds (complete within 80%/60% of timer)
    local thresh2 = run.timerSeconds * 0.8
    local thresh3 = run.timerSeconds * 0.6
    local rem2 = thresh2 - effectiveElapsed
    local rem3 = thresh3 - effectiveElapsed
    local c2 = rem2 > 0 and "|cff00ff00" or "|cffff0000"
    local c3 = rem3 > 0 and "|cff00ff00" or "|cffff0000"
    trkThresh:SetText(string.format(
        "%s+2 (%s): %s|r  %s+3 (%s): %s|r",
        c2, FmtTime(thresh2), FmtTime(math.max(0, rem2)),
        c3, FmtTime(thresh3), FmtTime(math.max(0, rem3))))

    -- Boss progress: the dungeon's list with the fallen ones ticked off. Where
    -- the list does not name every boss (random ones), the kills come first.
    local bossLines, killAt = {}, {}
    local named = #run.bosses == run.totalBosses
    for _, bk in ipairs(run.bossKills) do
        if bk.position > 0 then killAt[bk.position] = bk else named = false end
    end
    for i = 1, run.totalBosses do
        local bk
        if named then bk = killAt[i] else bk = run.bossKills[i] end
        if bk then
            table.insert(bossLines, string.format("|cff40ff40%s|r  |cffaaaaaa%s|r",
                named and run.bosses[i] or bk.name, FmtTime(bk.time)))
        else
            table.insert(bossLines, "|cff888888" .. (named and run.bosses[i] or "Boss " .. i) .. "|r")
        end
    end
    trkBosses:SetText(table.concat(bossLines, "\n"))

    -- Deaths
    if run.deathCount > 0 then
        trkDeaths:SetText(string.format(
            "|cffff0000%d %s|r  |cffff4444-%s|r",
            run.deathCount, run.deathCount == 1 and "death" or "deaths", FmtTime(run.penaltyTime)))
    else
        trkDeaths:SetText("|cff00ff000 deaths|r")
    end

    -- The frame ends below its last line
    local top, bottom = TrackerFrame:GetTop(), trkDeaths:GetBottom()
    if top and bottom then TrackerFrame:SetHeight(top - bottom + TRK_PAD) end
end

-- OnUpdate: tick tracker display
local trackerUpdateTimer = 0
TrackerFrame:SetScript("OnUpdate", function(self, elapsed)
    trackerUpdateTimer = trackerUpdateTimer + elapsed
    if trackerUpdateTimer >= 0.1 then
        trackerUpdateTimer = 0
        UpdateTrackerDisplay()
    end
end)

-- Auto-hide timer for completed runs
local autoHideTimer = nil

local function StartAutoHide(delay)
    autoHideTimer = delay
    TrackerFrame:SetScript("OnUpdate", function(self, elapsed)
        -- Continue updating display
        trackerUpdateTimer = trackerUpdateTimer + elapsed
        if trackerUpdateTimer >= 0.1 then
            trackerUpdateTimer = 0
            UpdateTrackerDisplay()
        end
        -- Count down auto-hide
        if autoHideTimer then
            autoHideTimer = autoHideTimer - elapsed
            if autoHideTimer <= 0 then
                autoHideTimer = nil
                TrackerFrame:Hide()
                activeRunData = nil
            end
        end
    end)
end

-- ============================================================================
-- Mob Counter Frame (top-center HUD: pulled mobs + total spawns left)
-- Fed by the server-side per-instance scanner via the MobCounters message.
-- ============================================================================

AIO.AddSavedVarChar("DChallenge_CounterPos")
DChallenge_CounterPos = DChallenge_CounterPos or {}

local counterHidden = false  -- manual toggle via /dc counters

local COUNTER_W = 240

local CounterFrame = FLUI.Hud("DCCounterFrame")
CounterFrame:SetWidth(COUNTER_W)
CounterFrame:SetHeight(46)
CounterFrame:SetMovable(true)
CounterFrame:EnableMouse(true)
CounterFrame:RegisterForDrag("LeftButton")
CounterFrame:SetScript("OnDragStart", CounterFrame.StartMoving)
CounterFrame:SetScript("OnDragStop", CounterFrame.StopMovingOrSizing)
CounterFrame:SetFrameStrata("HIGH")
CounterFrame:Hide()

KeepPosition(CounterFrame, "TOP", 0, -45)

-- Line 1: currently pulled mobs
local cntPulled = CounterFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
cntPulled:SetPoint("TOP", CounterFrame, "TOP", 0, -9)
cntPulled:SetJustifyH("CENTER")

-- Line 2: remaining / total mob spawns
local cntSpawns = CounterFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
cntSpawns:SetPoint("TOP", cntPulled, "BOTTOM", 0, -3)
cntSpawns:SetJustifyH("CENTER")

local function UpdateCounterDisplay(pulled, left, total)
    local pulledColor = (pulled or 0) > 0 and "|cffff8000" or "|cff00ff00"
    cntPulled:SetText(string.format(
        "Mobs pulled: %s%d|r", pulledColor, pulled or 0))
    -- No total (0) on a wing: its map holds the other wings' mobs as well
    local hasTotal = (total or 0) > 0
    cntSpawns:SetText(hasTotal and string.format(
        "Total mob spawns left: |cff00ff00%d|r|cffaaaaaa/%d|r", left or 0, total) or "")
    CounterFrame:SetHeight(hasTotal and 46 or 30)
end

-- ============================================================================
-- Run Summary Frame (shown when a run ends: dungeon clear OR death)
-- ============================================================================

local summaryShown = false        -- guards the end-of-run pull while a summary is up
local summaryCountdown = nil       -- seconds left before auto-leave (client-driven)
local summaryLeaveSent = false

local SUMMARY_W = 340
local SUM_PAD = 16

local SummaryFrame = CreateFrame("Frame", "DCSummaryFrame", UIParent)
SummaryFrame:SetWidth(SUMMARY_W)
SummaryFrame:SetHeight(300)
SummaryFrame:SetPoint("CENTER", 0, 80)
SummaryFrame:SetMovable(true)
SummaryFrame:EnableMouse(true)
SummaryFrame:RegisterForDrag("LeftButton")
SummaryFrame:SetScript("OnDragStart", SummaryFrame.StartMoving)
SummaryFrame:SetScript("OnDragStop", SummaryFrame.StopMovingOrSizing)
FLUI.Skin(SummaryFrame, "dialog")
SummaryFrame:SetFrameStrata("DIALOG")
SummaryFrame:Hide()
table.insert(UISpecialFrames, "DCSummaryFrame")

local sumHeader = SummaryFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
sumHeader:SetPoint("TOP", 0, -12)
sumHeader:SetWidth(SUMMARY_W - 24)
sumHeader:SetJustifyH("CENTER")

local sumSub = SummaryFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sumSub:SetPoint("TOP", sumHeader, "BOTTOM", 0, -4)
sumSub:SetWidth(SUMMARY_W - 24)
sumSub:SetJustifyH("CENTER")

local sumBosses = SummaryFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
sumBosses:SetPoint("TOPLEFT", SUM_PAD, -56)
sumBosses:SetWidth(SUMMARY_W - 2 * SUM_PAD)
sumBosses:SetJustifyH("LEFT")

local sumStats = SummaryFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
sumStats:SetPoint("TOPLEFT", sumBosses, "BOTTOMLEFT", 0, -8)
sumStats:SetWidth(SUMMARY_W - 2 * SUM_PAD)
sumStats:SetJustifyH("LEFT")

local sumCountdown = SummaryFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sumCountdown:SetPoint("BOTTOM", 0, 44)
sumCountdown:SetWidth(SUMMARY_W - 24)
sumCountdown:SetJustifyH("CENTER")

local sumLeave = FLUI.Button(SummaryFrame, "Leave Now", 160, 26)
sumLeave:SetPoint("BOTTOM", 0, 12)
sumLeave:SetScript("OnClick", function()
    if not summaryLeaveSent then
        summaryLeaveSent = true
        AIO.Msg():Add("DungeonChallenge", "RequestLeave"):Send()
    end
    summaryCountdown = nil
    SummaryFrame:Hide()
end)

-- Format a "delta vs best" line: green if faster, red if slower, grey if no record.
local function FmtDelta(label, best, cur)
    if not best or best <= 0 then
        return string.format("%s: |cff00ff00first clear|r", label)
    end
    local d = cur - best
    if d < 0 then
        return string.format("%s: |cff00ff00-%s (new best!)|r", label, FmtTime(-d))
    elseif d == 0 then
        return string.format("%s: |cffffff00even|r", label)
    else
        return string.format("%s: |cffff0000+%s|r", label, FmtTime(d))
    end
end

-- Client-driven countdown: when it reaches 0, auto-trigger the leave.
SummaryFrame:SetScript("OnUpdate", function(self, elapsed)
    if summaryCountdown == nil then return end
    summaryCountdown = summaryCountdown - elapsed
    if summaryCountdown <= 0 then
        summaryCountdown = nil
        sumCountdown:SetText("|cffaaaaaaLeaving...|r")
        if not summaryLeaveSent then
            summaryLeaveSent = true
            AIO.Msg():Add("DungeonChallenge", "RequestLeave"):Send()
        end
    else
        sumCountdown:SetText(string.format(
            "|cffaaaaaaLeaving in |r|cffffd700%d|r|cffaaaaaas (or click below)|r",
            math.ceil(summaryCountdown)))
    end
end)

-- Watcher: while a run is active and not yet summarised, detect end-of-run on the
-- client (death or final boss) and pull the authoritative result from the server.
-- This covers deaths the Lua server cannot see (environmental/affix kills).
local watcherAccum = 0
local WatcherFrame = CreateFrame("Frame", "DCWatcherFrame", UIParent)
WatcherFrame:SetScript("OnUpdate", function(self, elapsed)
    if summaryShown or not activeRunData then return end
    watcherAccum = watcherAccum + elapsed
    if watcherAccum < 1.5 then return end
    watcherAccum = 0
    local ended = UnitIsDeadOrGhost("player")
        or (activeRunData.totalBosses and activeRunData.bossesKilled >= activeRunData.totalBosses)
    if ended then
        AIO.Msg():Add("DungeonChallenge", "RequestRunEnd"):Send()
    end
end)

-- ============================================================================
-- AIO Client Handlers (called from server)
-- ============================================================================

-- IMPORTANT: Use a GLOBAL handler table that persists across addon reloads.
-- AIO.AddHandlers only allows one registration per name, and the internal
-- handler wrapper holds a reference to the TABLE object. By using a global
-- table and updating its functions in-place, the old registration still
-- dispatches to the NEW function closures (which reference current locals).
if not DC_ClientHandlers then
    DC_ClientHandlers = {}
end

-- NOTE: AIO always passes 'player' as the first argument to client handlers,
-- even on the client side. All handlers must accept (player, ...) signature.

-- ============================================================================
-- Active Run Tracker Handlers
-- ============================================================================

-- Server signals run has started (player entered dungeon). A run restored
-- after a restart or a reconnect also sends its elapsed time, bosses killed,
-- deaths, penalty and the kills so far.
DC_ClientHandlers.RunStart = function(player, dungeonName, difficulty, timerSeconds, totalBosses, affixString,
        elapsedSeconds, bossesKilled, deathCount, penaltyTime, bosses, kills)
    activeRunData = {
        dungeonName = dungeonName or "Unknown",
        difficulty = difficulty or 1,
        timerSeconds = timerSeconds or 1800,
        totalBosses = totalBosses or 3,
        affixString = affixString or "None",
        startClientTime = GetTime() - (elapsedSeconds or 0),
        bossesKilled = bossesKilled or 0,
        deathCount = deathCount or 0,
        penaltyTime = penaltyTime or 0,
        bosses = bosses or {},
        bossKills = kills or {},
        completed = false,
        completionTime = 0,
        inTime = false,
    }
    autoHideTimer = nil
    summaryShown = false
    summaryCountdown = nil
    summaryLeaveSent = false
    SummaryFrame:Hide()
    TrackerFrame:Show()
    -- Mob counter HUD: reset; shown by the first MobCounters update
    counterHidden = false
    CounterFrame:Hide()
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "|cff00ff00[Dungeon Challenge]|r Tracker active: |cffff8000%s|r +%d",
        dungeonName or "?", difficulty or 0))
end

-- Live mob counters from the server-side instance scanner.
-- summaryShown guard: after a wipe the run-end summary is up while the
-- scanner may still push (mobs evading) — don't pop the HUD back open.
DC_ClientHandlers.MobCounters = function(player, pulled, left, total)
    if not activeRunData or activeRunData.completed or summaryShown then return end
    UpdateCounterDisplay(pulled, left, total)
    if not counterHidden then
        CounterFrame:Show()
    end
end

-- Boss kills, deaths and the end of the run come straight from the server module
-- (DungeonChallengeMgr::SendTrackerMessage): only it knows what counts.
local function OnBossKilled(position, killed, total, elapsed, combat, name)
    activeRunData.bossesKilled = killed
    activeRunData.totalBosses = total
    local listed = #activeRunData.bosses == total and activeRunData.bosses[position]
    table.insert(activeRunData.bossKills, { name = listed and listed ~= "" and listed or name,
        time = elapsed, combat = combat, position = position })
end

local function OnRunCompleted(effectiveSeconds, inTime)
    activeRunData.completed = true
    activeRunData.completionTime = effectiveSeconds
    activeRunData.inTime = inTime
    CounterFrame:Hide()
    if inTime then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[Dungeon Challenge]|r |cff00ff00Completed in time!|r")
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[Dungeon Challenge]|r |cffff7359Completed over time.|r")
    end
    -- Auto-hide tracker after 60 seconds
    StartAutoHide(60)
end

WatcherFrame:RegisterEvent("CHAT_MSG_ADDON")
WatcherFrame:SetScript("OnEvent", function(self, event, prefix, message, channel, sender)
    if prefix ~= "FLDC" or sender ~= UnitName("player") or not activeRunData then return end
    local kind, a, b, c, d, e, name = strsplit(";", message, 7)
    if kind == "BOSS" then
        OnBossKilled(tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or activeRunData.totalBosses,
            tonumber(d) or 0, tonumber(e) or 0, name or "Boss")
    elseif kind == "DEATH" then
        activeRunData.deathCount = tonumber(a) or 0
        activeRunData.penaltyTime = tonumber(b) or 0
    elseif kind == "DONE" then
        OnRunCompleted(tonumber(a) or 0, b == "1")
    end
    UpdateTrackerDisplay()
end)

-- Run-end summary (dungeon clear OR death) — pulled via RequestRunEnd.
DC_ClientHandlers.ShowRunSummary = function(player, outcome, dungeonName, difficulty,
        effTime, inTime, deaths, bossKills, personalBest, globalBest, countdown)
    summaryShown = true        -- stop the watcher from polling again
    bossKills = bossKills or {}
    effTime = effTime or 0
    deaths = deaths or 0

    -- The summary replaces the live tracker and the mob counter HUD.
    autoHideTimer = nil
    TrackerFrame:Hide()
    CounterFrame:Hide()

    local cleared = (outcome == 1)
    if cleared then
        sumHeader:SetText("|cff00ff00DUNGEON CLEARED!|r")
    else
        sumHeader:SetText("|cffff0000RUN ENDED|r")
    end
    sumSub:SetText(string.format("%s+%d|r |cffffffff%s|r",
        DifficultyColorHex(difficulty or 1), difficulty or 1, dungeonName or "Dungeon"))

    -- Boss split times
    local lines = {}
    for i, bk in ipairs(bossKills) do
        local fight = ""
        if (bk.combat or 0) > 0 then
            fight = string.format("  |cffffff00(fight %s)|r", FmtTime(bk.combat))
        end
        table.insert(lines, string.format("|cff00ff00- %s|r  |cffaaaaaa%s|r%s",
            bk.name or ("Boss " .. i), FmtTime(bk.time or 0), fight))
    end
    if #lines == 0 then
        lines = { "|cff666666- No bosses defeated|r" }
    end
    sumBosses:SetText(table.concat(lines, "\n"))

    -- Totals, deaths, and the best-time deltas
    local stats = {}
    local totalColor = inTime and "|cff00ff00" or "|cffff0000"
    table.insert(stats, string.format("Total time: %s%s|r", totalColor, FmtTime(effTime)))
    if deaths > 0 then
        table.insert(stats, string.format("Deaths: |cffff0000%d|r", deaths))
    else
        table.insert(stats, "Deaths: |cff00ff000|r")
    end
    table.insert(stats, " ")
    if cleared then
        -- Show the signed delta vs the player's personal and the global best.
        table.insert(stats, FmtDelta("Personal best", personalBest, effTime))
        table.insert(stats, FmtDelta("Global best", globalBest, effTime))
    else
        -- A wipe has no comparable completion time: show the bests for reference.
        local function BestRef(label, best)
            if best and best > 0 then
                return string.format("%s: |cffffffff%s|r", label, FmtTime(best))
            end
            return string.format("%s: |cffaaaaaa(no record)|r", label)
        end
        table.insert(stats, BestRef("Personal best", personalBest))
        table.insert(stats, BestRef("Global best", globalBest))
    end
    sumStats:SetText(table.concat(stats, "\n"))

    -- Size the frame to its content
    SummaryFrame:SetHeight(56 + sumBosses:GetHeight() + 8 + sumStats:GetHeight() + 78)

    -- Start the client-driven countdown (drives the auto-leave at 0)
    summaryLeaveSent = false
    summaryCountdown = countdown or 30

    SummaryFrame:Show()
end

-- Run ended (player left dungeon or run was abandoned)
DC_ClientHandlers.RunEnd = function(player)
    activeRunData = nil
    summaryShown = false
    summaryCountdown = nil
    summaryLeaveSent = false
    TrackerFrame:Hide()
    CounterFrame:Hide()
    SummaryFrame:Hide()
end

-- Only register once — avoids AIO "already registered" assert on addon reload
if not DC_HandlersRegistered then
    AIO.AddHandlers("DungeonChallenge", DC_ClientHandlers)
    DC_HandlersRegistered = true
end

-- /dc tracker: shows or hides the tracker of the current run.
function DC_Run.ToggleTracker()
    if TrackerFrame:IsShown() then
        TrackerFrame:Hide()
    elseif activeRunData then
        TrackerFrame:Show()
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[Dungeon Challenge]|r No active run to track.")
    end
end

-- /dc counters: shows or hides the mob counters at the top of the screen.
function DC_Run.ToggleCounters()
    if CounterFrame:IsShown() then
        counterHidden = true
        CounterFrame:Hide()
    elseif activeRunData and not activeRunData.completed then
        counterHidden = false
        CounterFrame:Show()
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[Dungeon Challenge]|r No active run.")
    end
end
