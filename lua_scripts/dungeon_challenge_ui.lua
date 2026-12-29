-- ============================================================================
-- mod-dungeon-challenge: AIO client file 2 of 2, the window
-- The list of dungeons and the detail page. The run's tracker is
-- dungeon_challenge_tracker.lua, which loads first.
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
local DifficultyColorHex = assert(DC_Run, "Dungeon Challenge needs dungeon_challenge_tracker.lua loaded first").LevelColor

-- What this character chose: favourites, filter, order, the last dungeon.
AIO.AddSavedVarChar("DChallenge_Prefs")
DChallenge_Prefs = DChallenge_Prefs or {}

-- ============================================================================
-- Layout (look A, Chris 2026-12-29: "1. a")
-- ============================================================================

local FRAME_W, FRAME_H = 800, 580
local TOP = FLUI.HEADER + 2
local BODY = 74                                   -- top of the three columns
local BODY_H = 460
local NAV_X, NAV_W, NAV_STEP = 20, 144, 27
local ROW_X, ROW_W, ROW_H, ROW_STEP, ROWS = 176, 240, 44, 46, 10
local DETAIL_X, DETAIL_W = 452, 326
local PAD, INNER_W = 12, 302                      -- inside the detail panel
local ANSWER_TIMEOUT = 10

local WHITE = "Interface\\Buttons\\WHITE8x8"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local CATEGORIES = {
    { id = 0, name = "All dungeons" },
    { id = 1, name = "Wrath" },
    { id = 2, name = "Burning Crusade" },
    { id = 3, name = "Classic" },
    { id = 4, name = "Forgotten Land" },
    { id = 5, name = "Turtle WoW" },
    { id = 6, name = "Delves" },
}
local CATEGORY_NAMES = {}
for _, c in ipairs(CATEGORIES) do CATEGORY_NAMES[c.id] = c.name end

-- ============================================================================
-- State
-- ============================================================================

local prefs = DChallenge_Prefs
prefs.favourites = prefs.favourites or {}
prefs.category = prefs.category or 0
prefs.sort = prefs.sort or "name"

local config = { maxLevel = 100, health = 0, damage = 0, deathPenalty = 0, affixPercent = 0,
    gold = 0, paragonXP = 0, rewards = {} }
local affixes = {}         -- this week's, by the level they start at
local dungeons = {}        -- every dungeon of the server
local dungeonById = {}
local shownDungeons = {}   -- after search and filter, in order
local ownBest = {}         -- dungeon id -> { in time, at all } (highest level)
local serverBest = {}      -- dungeon id -> highest level
local chosenLevel = {}     -- dungeon id -> level picked in this session
local listState = "none"   -- none, loading, ready
local selected             -- the dungeon on the detail page
local currentTab = "challenge"
local waitUntil = {}       -- "start", "list", "page" -> GetTime() of the timeout

-- ============================================================================
-- Helpers
-- ============================================================================

local function FormatTime(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function BossCount(n)
    return n == 1 and "1 boss" or n .. " bosses"
end

local function Ask(handler, ...)
    AIO.Msg():Add("DungeonChallenge", handler, ...):Send()
end

local function ClickSound()
    PlaySound("igMainMenuOptionCheckBoxOn")
end

local function NewText(parent, font, x, y, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetJustifyH(justify or "LEFT")
    if width then
        fs:SetWidth(width)
        fs:SetWordWrap(false)
    end
    return fs
end

local function Tooltip(frame, build)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        build(self)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function BestInTime(id)
    return ownBest[id] and ownBest[id][1] or 0
end

local function BestAtAll(id)
    return ownBest[id] and ownBest[id][2] or 0
end

-- The server's pictures are the client's own art: dungeon finder backgrounds
-- (256 x 128, dark, a few empty pixels around) and loading screens (square
-- files the client draws at 4:3). These cut the middle out for the detail page
-- and a square for a list row.
local function IsFinderArt(path)
    return path:find("LFGFrame", 1, true) ~= nil
end

local LOW_HORIZON = { LoadScreenForgotten = true, LoadScreenMurloc = true, LoadScreenAzalan = true,
    Xalabath = true, aktazia = true, Icedragonslair = true, HeartOceandungeon = true, geneticarchive = true,
    akleia = true, Yelma = true }

local function SetBanner(texture, path)
    texture:SetTexture(path)
    if IsFinderArt(path) then
        texture:SetTexCoord(0.016, 0.984, 0.19, 0.865)
    elseif LOW_HORIZON[path:match("([^\\]+)$")] then
        texture:SetTexCoord(0, 1, 0.282, 0.747)
    else
        texture:SetTexCoord(0, 1, 0.306, 0.771)
    end
end

local function SetRowIcon(texture, dungeon)
    if dungeon.icon ~= "" then
        texture:SetTexture(dungeon.icon)
        texture:SetTexCoord(0, 1, 0, 1)
    elseif dungeon.picture ~= "" then
        texture:SetTexture(dungeon.picture)
        if IsFinderArt(dungeon.picture) then
            texture:SetTexCoord(0.266, 0.734, 0.03, 0.97)
        else
            texture:SetTexCoord(0.35, 0.65, 0.33, 0.73)
        end
    else
        texture:SetTexture(UNKNOWN_ICON)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

-- ============================================================================
-- Main window
-- ============================================================================

-- Movable, Escape closes, position and size saved per character: all from FLUI.
local MainFrame = FLUI.Window("DungeonChallengeFrame", {
    width = FRAME_W, height = FRAME_H, point = { "CENTER", 0, 30 },
    title = "Dungeon Challenge", icon = "Interface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster",
})

local RefreshList, RefreshDetail, RefreshPage -- defined below

-- One line for the server's answers, under the detail page.
local statusText = NewText(MainFrame, "GameFontHighlightSmall", DETAIL_X + 4, 545, 310)

local function SetStatus(text, refused)
    statusText:SetFontObject(refused and GameFontRedSmall or GameFontHighlightSmall)
    statusText:SetText(text or "")
end

-- ----------------------------------------------------------------------------
-- Search and order
-- ----------------------------------------------------------------------------

local search = CreateFrame("EditBox", "DCSearch", MainFrame, "InputBoxTemplate")
search:SetSize(140, 20)
search:SetPoint("TOPLEFT", NAV_X + 6, -TOP)
search:SetAutoFocus(false)
search:SetMaxLetters(40)

local searchHint = search:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
searchHint:SetPoint("LEFT", 1, 0)
searchHint:SetText("Dungeon or boss")

local function SearchWords()
    local words = {}
    for word in search:GetText():lower():gmatch("%S+") do table.insert(words, word) end
    return words
end

local SORTS = {
    { key = "name", label = "Name", width = 56 },
    { key = "time", label = "Time", width = 50 },
    { key = "best", label = "Your best", width = 74 },
}
local sortButtons = {}

NewText(MainFrame, "GameFontDisableSmall", ROW_X + 2, TOP + 4):SetText("Sort by")
do
    local x = ROW_X + 48
    for _, sort in ipairs(SORTS) do
        local b = FLUI.Button(MainFrame, sort.label, sort.width, 20, "DCSort_" .. sort.key, { small = true })
        b:SetPoint("TOPLEFT", x, -TOP)
        b:SetScript("OnClick", function()
            ClickSound()
            prefs.sort = sort.key
            RefreshList(true)
        end)
        sortButtons[sort.key] = b
        x = x + sort.width + 4
    end
end

local function SortKey(name)
    return (name:lower():gsub("^the ", ""))
end

local ORDER = {
    name = function(a, b) return a.sortName < b.sortName end,
    time = function(a, b)
        if a.timer ~= b.timer then return a.timer < b.timer end
        return a.sortName < b.sortName
    end,
    best = function(a, b)
        if BestInTime(a.id) ~= BestInTime(b.id) then return BestInTime(a.id) > BestInTime(b.id) end
        if BestAtAll(a.id) ~= BestAtAll(b.id) then return BestAtAll(a.id) > BestAtAll(b.id) end
        return a.sortName < b.sortName
    end,
}

-- ----------------------------------------------------------------------------
-- Left column: categories, and three filters that work inside a category
-- ----------------------------------------------------------------------------

local STATES = {
    { key = "favourites", name = "Favourites", test = function(d) return prefs.favourites[d.id] end },
    { key = "open", name = "Not beaten yet", test = function(d) return BestAtAll(d.id) == 0 end },
    { key = "intime", name = "Beaten in time", test = function(d) return BestInTime(d.id) > 0 end },
}

local function InCategory(dungeon, category)
    return category == 0 or dungeon.category == category
end

local function NavButton(name, y, onClick)
    local b = CreateFrame("Button", nil, MainFrame)
    b:SetSize(NAV_W, 26)
    b:SetPoint("TOPLEFT", NAV_X, -y)
    b.mark = FLUI.Selection(b)
    FLUI.Hover(b)
    b.text = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetText(name)
    b.count = b:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    b.count:SetPoint("RIGHT", -8, 0)
    b:SetScript("OnClick", function()
        ClickSound()
        onClick()
        search:SetText("")
        search:ClearFocus()
        RefreshList(true)
    end)
    return b
end

local categoryButtons, stateButtons = {}, {}
do
    local y = BODY
    for _, category in ipairs(CATEGORIES) do
        categoryButtons[category.id] = NavButton(category.name, y, function() prefs.category = category.id end)
        y = y + NAV_STEP
    end
    y = y + 8
    local line = FLUI.Line(MainFrame)
    line:SetPoint("TOPLEFT", NAV_X + 4, -y)
    line:SetSize(NAV_W - 8, 1)
    y = y + 8
    for _, state in ipairs(STATES) do
        local b = NavButton(state.name, y, function()
            prefs.state = prefs.state ~= state.key and state.key or nil
        end)
        Tooltip(b, function()
            GameTooltip:AddLine(state.name, 1, 0.82, 0)
            GameTooltip:AddLine("Shows only these dungeons of the chosen group. Click again to show all of them.", 1, 1, 1, true)
        end)
        stateButtons[state.key] = b
        y = y + NAV_STEP
    end

    local divider = FLUI.Line(MainFrame)
    divider:SetPoint("TOPLEFT", ROW_X - 6, -BODY)
    divider:SetSize(1, BODY_H)
end

-- ----------------------------------------------------------------------------
-- Middle column: the list
-- ----------------------------------------------------------------------------

local rows = {}
local scroll = CreateFrame("ScrollFrame", "DCListScroll", MainFrame, "FauxScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", ROW_X, -BODY)
scroll:SetSize(ROW_W, BODY_H)

local listHint = NewText(MainFrame, "GameFontDisable", ROW_X + 8, BODY + 12, ROW_W - 16)
local footer = NewText(MainFrame, "GameFontDisableSmall", NAV_X + 4, 548, 380)

local function Select(dungeon)
    if selected == dungeon then return end
    selected = dungeon
    prefs.selected = dungeon and dungeon.id or nil
    if waitUntil.start == nil then SetStatus() end
    RefreshDetail()
end

local function BuildRow(index)
    local row = CreateFrame("Button", "DCRow" .. index, MainFrame)
    row:SetSize(ROW_W, ROW_H)
    row:SetPoint("TOPLEFT", ROW_X, -(BODY + (index - 1) * ROW_STEP))
    row.mark = FLUI.Selection(row)
    FLUI.Hover(row)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("TOPLEFT", 6, -6)
    row.star = row:CreateTexture(nil, "OVERLAY")
    row.star:SetSize(14, 14)
    row.star:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 4, -4)
    row.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")

    row.name = NewText(row, "GameFontNormal", 46, 8, 148)
    row.info = NewText(row, "GameFontHighlightSmall", 46, 25, 146)
    row.best = NewText(row, "GameFontNormal", ROW_W - 48, 8, 42, "RIGHT")
    row.bestLabel = NewText(row, "GameFontDisableSmall", ROW_W - 48, 25, 42, "RIGHT")

    local line = FLUI.Line(row, true)
    line:SetPoint("BOTTOMLEFT", 2, -1)
    line:SetSize(ROW_W - 4, 1)

    row:SetScript("OnClick", function(self)
        ClickSound()
        search:ClearFocus()
        Select(self.dungeon)
        RefreshList()
    end)
    return row
end

for i = 1, ROWS do rows[i] = BuildRow(i) end

local function RefreshRows()
    FauxScrollFrame_Update(scroll, #shownDungeons, ROWS, ROW_STEP)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for i, row in ipairs(rows) do
        local d = shownDungeons[offset + i]
        row.dungeon = d
        if d then
            SetRowIcon(row.icon, d)
            -- a wing shows its map above and its own name below
            local map, wing = d.name:match("^(.-): (.+)$")
            row.name:SetText(map or d.name)
            row.info:SetText((wing or BossCount(d.bossCount)) .. " \194\183 " .. d.timer .. " min")
            local inTime, atAll = BestInTime(d.id), BestAtAll(d.id)
            if inTime > 0 then
                row.best:SetText(DifficultyColorHex(inTime) .. inTime .. "|r")
                row.bestLabel:SetText("in time")
            elseif atAll > 0 then
                row.best:SetText("|cff999999" .. atAll .. "|r")
                row.bestLabel:SetText("too late")
            else
                row.best:SetText("")
                row.bestLabel:SetText("not yet")
            end
            if prefs.favourites[d.id] then row.star:Show() else row.star:Hide() end
            if d == selected then row.mark:Show() else row.mark:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
end

scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_STEP, RefreshRows)
end)

local function ScrollTo(offset)
    offset = math.max(0, math.min(offset, #shownDungeons - ROWS))
    FauxScrollFrame_SetOffset(scroll, offset)
    DCListScrollScrollBar:SetValue(offset * ROW_STEP)
end

-- toTop: the filter or the order changed, so the list starts at its top again.
RefreshList = function(toTop)
    local words = SearchWords()
    local searching = #words > 0
    local state
    for _, s in ipairs(STATES) do
        if s.key == prefs.state then state = s end
    end

    wipe(shownDungeons)
    for _, d in ipairs(dungeons) do
        local fits
        if searching then -- a search looks through every dungeon
            fits = true
            for _, word in ipairs(words) do
                if not d.searchText:find(word, 1, true) then fits = false end
            end
        else
            fits = InCategory(d, prefs.category) and (not state or state.test(d))
        end
        if fits then table.insert(shownDungeons, d) end
    end
    table.sort(shownDungeons, ORDER[prefs.sort] or ORDER.name)

    for _, category in ipairs(CATEGORIES) do
        local n = 0
        for _, d in ipairs(dungeons) do
            if InCategory(d, category.id) then n = n + 1 end
        end
        local b = categoryButtons[category.id]
        b.count:SetText(listState == "ready" and n or "")
        if not searching and prefs.category == category.id then b.mark:Show() else b.mark:Hide() end
    end
    for _, s in ipairs(STATES) do
        local n = 0
        for _, d in ipairs(dungeons) do
            if InCategory(d, prefs.category) and s.test(d) then n = n + 1 end
        end
        local b = stateButtons[s.key]
        b.count:SetText(listState == "ready" and n or "")
        if not searching and state == s then b.mark:Show() else b.mark:Hide() end
    end
    for key, b in pairs(sortButtons) do b:SetSelected(key == prefs.sort) end

    if listState ~= "ready" then
        listHint:SetText(listState == "loading" and "Loading ..." or "No answer from the server.")
        footer:SetText("")
    else
        listHint:SetText(#shownDungeons == 0 and "No dungeon fits." or "")
        footer:SetText(string.format("%d of %d dungeons", #shownDungeons, #dungeons))
    end
    if toTop then ScrollTo(0) end
    RefreshRows()
end

search:SetScript("OnTextChanged", function(self)
    if self:GetText() == "" and not self.focused then searchHint:Show() else searchHint:Hide() end
    RefreshList(true)
end)
search:SetScript("OnEditFocusGained", function(self)
    self.focused = true
    searchHint:Hide()
end)
search:SetScript("OnEditFocusLost", function(self)
    self.focused = false
    if self:GetText() == "" then searchHint:Show() end
end)
search:SetScript("OnEscapePressed", function(self)
    self:SetText("")
    self:ClearFocus()
end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

-- ----------------------------------------------------------------------------
-- Right column: the detail page
-- ----------------------------------------------------------------------------

local Detail = FLUI.Panel(MainFrame, "DCDetail")
Detail:SetPoint("TOPLEFT", DETAIL_X, -BODY)
Detail:SetSize(DETAIL_W, BODY_H + 2)

local art = CreateFrame("Frame", nil, Detail)
art:SetPoint("TOPLEFT", 4, -4)
art:SetSize(DETAIL_W - 8, 110)
local banner = art:CreateTexture(nil, "BACKGROUND")
banner:SetAllPoints()
-- the finder's backgrounds are dark: the same picture added once more
local bannerLight = art:CreateTexture(nil, "BORDER")
bannerLight:SetAllPoints()
bannerLight:SetBlendMode("ADD")
bannerLight:SetVertexColor(0.9, 0.9, 0.9)
local shade = art:CreateTexture(nil, "ARTWORK")
shade:SetTexture(WHITE)
shade:SetPoint("BOTTOMLEFT")
shade:SetPoint("BOTTOMRIGHT")
shade:SetHeight(62)
shade:SetGradientAlpha("VERTICAL", 0.02, 0.02, 0.04, 0.95, 0.02, 0.02, 0.04, 0)

local detailName = NewText(art, "GameFontNormalLarge", 8, 68, 300)
local detailInfo = NewText(art, "GameFontHighlightSmall", 8, 90, 300)

local star = CreateFrame("Button", "DCFavourite", art)
star:SetSize(20, 20)
star:SetPoint("TOPRIGHT", -6, -6)
star.icon = star:CreateTexture(nil, "ARTWORK")
star.icon:SetAllPoints()
star.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
star:SetScript("OnClick", function()
    if not selected then return end
    ClickSound()
    prefs.favourites[selected.id] = not prefs.favourites[selected.id] or nil
    RefreshDetail()
    RefreshList()
end)
Tooltip(star, function()
    GameTooltip:AddLine("Favourite", 1, 0.82, 0)
    GameTooltip:AddLine("Click to add this dungeon to your favourites or to take it out.", 1, 1, 1, true)
end)

local TABS = {
    { key = "challenge", label = "Challenge" },
    { key = "leaderboard", label = "Leaderboard" },
    { key = "myruns", label = "My runs" },
    { key = "records", label = "Records" },
}
local tabButtons = {}
for i, tab in ipairs(TABS) do
    local b = FLUI.Button(Detail, tab.label, 75, 20, "DCTab_" .. tab.key, { small = true })
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 78, -120)
    b:SetScript("OnClick", function()
        ClickSound()
        currentTab = tab.key
        RefreshPage()
    end)
    tabButtons[tab.key] = b
end

local detailHint = NewText(Detail, "GameFontDisable", PAD, 160, INNER_W)

-- Challenge tab: level, affixes, bosses, reward, start ------------------------

local ChallengePage = CreateFrame("Frame", nil, Detail)
ChallengePage:SetAllPoints()

NewText(ChallengePage, "GameFontNormal", PAD, 150):SetText("Level")
local levelText = NewText(ChallengePage, "GameFontNormalHuge", PAD, 166)
local bestText = NewText(ChallengePage, "GameFontDisableSmall", 90, 151, INNER_W - 78, "RIGHT")

local slider = CreateFrame("Slider", "DCLevelSlider", ChallengePage, "OptionsSliderTemplate")
slider:SetPoint("TOPLEFT", 92, -170)
slider:SetSize(146, 16)
slider:SetMinMaxValues(1, 100)
slider:SetValueStep(1)
slider:EnableMouseWheel(true)
DCLevelSliderLow:SetText("")
DCLevelSliderHigh:SetText("")
DCLevelSliderText:SetText("")

local enemyText = NewText(ChallengePage, "GameFontHighlight", PAD, 203, INNER_W)

NewText(ChallengePage, "GameFontNormal", PAD, 224):SetText("Affixes")
local affixText = NewText(ChallengePage, "GameFontDisableSmall", 80, 226, INNER_W - 68, "RIGHT")
local AFFIX_SIZE, AFFIX_STEP = 22, 25
local affixIcons = {}

local function AffixIcon(index)
    local b = CreateFrame("Frame", nil, ChallengePage)
    b:SetSize(AFFIX_SIZE, AFFIX_SIZE)
    b:SetPoint("TOPLEFT", PAD + (index - 1) * AFFIX_STEP, -241)
    b:EnableMouse(true)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    Tooltip(b, function(self)
        local a = self.affix
        GameTooltip:AddLine(a.name, 1, 0.82, 0)
        GameTooltip:AddLine(a.desc, 1, 1, 1, true)
        GameTooltip:AddLine(a.area and "Acts on the whole dungeon."
            or string.format("About %d %% of the enemies carry the affixes.", config.affixPercent), 0.6, 0.6, 0.6, true)
        if a.weekly then GameTooltip:AddLine("This week only.", 0.6, 0.75, 1) end
        if self.active then
            GameTooltip:AddLine("Active at this level.", 0.25, 1, 0.25)
        else
            GameTooltip:AddLine("From level " .. a.minLevel .. ".", 1, 0.6, 0.3)
        end
    end)
    return b
end

local function PageLine(y)
    local line = FLUI.Line(ChallengePage)
    line:SetPoint("TOPLEFT", PAD, -y)
    line:SetSize(INNER_W, 1)
    return line
end

PageLine(270)
NewText(ChallengePage, "GameFontNormal", PAD, 277):SetText("Bosses")
local endBossText = NewText(ChallengePage, "GameFontDisableSmall", 80, 279, INNER_W - 68, "RIGHT")
local BOSS_TOP, BOSS_STEP = 294, 14
local bossTexts = {}
local afterBosses = PageLine(368)
local rewardHead = NewText(ChallengePage, "GameFontNormal", PAD, 375)
rewardHead:SetText("Reward")
local ruleText = NewText(ChallengePage, "GameFontDisableSmall", 80, 377, INNER_W - 68, "RIGHT")
local rewardText = NewText(ChallengePage, "GameFontHighlightSmall", PAD, 392, INNER_W)
local heroicText = NewText(ChallengePage, "GameFontHighlightSmall", PAD, 408)
heroicText:SetWidth(INNER_W)
heroicText:SetTextColor(1, 0.6, 0.3)
heroicText:SetText("Runs in its heroic version: level 1 is as hard as that, made for groups around Paragon 100.")

local groupText = NewText(ChallengePage, "GameFontDisableSmall", PAD, 440, 84)
local startButton = FLUI.Button(ChallengePage, "Start", 180, 26, "DCStartButton")
startButton:SetPoint("TOPLEFT", 98, -430)

local function LevelOf(dungeon)
    local level = chosenLevel[dungeon.id] or (BestInTime(dungeon.id) + 1)
    return math.max(1, math.min(config.maxLevel, level))
end

local function GroupSize()
    if GetNumRaidMembers() > 0 then return GetNumRaidMembers() end
    return GetNumPartyMembers() + 1
end

-- Why the start button is off, or nil. The server decides again on a click.
local function StartObstacle()
    if waitUntil.start then return "" end
    if GroupSize() > 5 then return "A challenge is for up to 5 players." end
    if GroupSize() > 1 and not UnitIsPartyLeader("player") then
        return "Only the group leader can start a challenge."
    end
end

local function RefreshStart()
    if not selected then return end
    local obstacle = StartObstacle()
    startButton:SetText(waitUntil.start and "Starting ..." or "Start level " .. LevelOf(selected))
    if obstacle then startButton:Disable() else startButton:Enable() end
    groupText:SetText(string.format("Group %d of 5", GroupSize()))
    if obstacle and obstacle ~= "" then
        SetStatus(obstacle, true)
        startButton.obstacle = true
    elseif startButton.obstacle then
        SetStatus()
        startButton.obstacle = nil
    end
end

local function RefreshLevel()
    if not selected then return end
    local level = LevelOf(selected)
    levelText:SetText(DifficultyColorHex(level) .. level .. "|r")
    if slider:GetValue() ~= level then slider:SetValue(level) end

    enemyText:SetText(string.format("Enemies: |cffffd100+%g %%|r health, |cffffd100+%g %%|r damage",
        config.health * level, config.damage * level))

    local active, nextLevel = 0
    for i, a in ipairs(affixes) do
        affixIcons[i] = affixIcons[i] or AffixIcon(i)
        local b = affixIcons[i]
        b.affix = a
        b.active = level >= a.minLevel
        b.icon:SetTexture(select(3, GetSpellInfo(a.spellId)) or UNKNOWN_ICON)
        b.icon:SetDesaturated(not b.active)
        b.icon:SetAlpha(b.active and 1 or 0.4)
        if b.active then active = active + 1 elseif not nextLevel then nextLevel = a.minLevel end
        b:Show()
    end
    for i = #affixes + 1, #affixIcons do affixIcons[i]:Hide() end
    affixText:SetText(string.format("%d active%s", active, nextLevel and ", more at level " .. nextLevel or ""))

    local parts = { string.format("%d gold", config.gold * level * 2 / 10000) }
    for _, r in ipairs(config.rewards) do
        if level >= r[1] and level <= r[2] then table.insert(parts, string.format("%dx %s", r[3] * 2, r[4])) end
    end
    if config.paragonXP > 0 then table.insert(parts, string.format("%d Paragon XP", config.paragonXP * level * 2)) end
    rewardText:SetText(table.concat(parts, ", "))
    RefreshStart()
end

local function SetLevel(level)
    if not selected then return end
    level = math.max(1, math.min(config.maxLevel, math.floor(level + 0.5)))
    if level == LevelOf(selected) then return end
    chosenLevel[selected.id] = level
    RefreshLevel()
end

slider:SetScript("OnValueChanged", function(self, value) SetLevel(value) end)
slider:SetScript("OnMouseWheel", function(self, delta)
    if selected then SetLevel(LevelOf(selected) + delta) end
end)

local function LevelButton(text, x, width, name, change, hint)
    local b = FLUI.Button(ChallengePage, text, width, 20, name, { small = true })
    b:SetPoint("TOPLEFT", x, -168)
    b:SetScript("OnClick", function()
        if not selected then return end
        ClickSound()
        SetLevel(change(LevelOf(selected), IsShiftKeyDown() and 10 or 1))
    end)
    Tooltip(b, function() GameTooltip:AddLine(hint, 1, 1, 1) end)
end
LevelButton("-", 64, 24, "DCLevelDown", function(level, step) return level - step end, "Shift-click: 10 levels")
LevelButton("+", 242, 24, "DCLevelUp", function(level, step) return level + step end, "Shift-click: 10 levels")
LevelButton("max", 270, 40, "DCLevelMax", function() return config.maxLevel end, "The highest level")

startButton:SetScript("OnClick", function()
    if not selected or StartObstacle() then return end
    PlaySound("igMainMenuOption")
    waitUntil.start = GetTime() + ANSWER_TIMEOUT
    SetStatus("Asking the server ...")
    RefreshStart()
    Ask("StartChallenge", selected.id, LevelOf(selected))
end)

local function RefreshChallenge()
    local d = selected
    local own, all, server = BestInTime(d.id), BestAtAll(d.id), serverBest[d.id]
    local mine = own > 0 and "your best " .. own or all > 0 and "your best " .. all .. " (too late)" or "not beaten yet"
    bestText:SetText(mine .. (server and "  \194\183  server best " .. server or ""))

    slider:SetMinMaxValues(1, config.maxLevel)

    local n = 0
    for i, name in ipairs(d.bosses) do
        local fs = bossTexts[i]
        if not fs then
            fs = NewText(ChallengePage, "GameFontHighlightSmall", PAD + ((i - 1) % 2) * 158,
                BOSS_TOP + math.floor((i - 1) / 2) * BOSS_STEP, i % 2 == 1 and 156 or INNER_W - 158)
            bossTexts[i] = fs
        end
        fs:SetText(i == d.endBoss and "|cffffd100" .. name .. "|r" or name)
        fs:Show()
        n = i
    end
    for i = n + 1, #bossTexts do bossTexts[i]:Hide() end
    endBossText:SetText(n == 0 and BossCount(d.bossCount) or n > 1 and "in any order" or "")

    -- the lines below follow the length of the list
    local y = BOSS_TOP + math.max(1, math.ceil(n / 2)) * BOSS_STEP + 5
    afterBosses:SetPoint("TOPLEFT", PAD, -y)
    rewardHead:SetPoint("TOPLEFT", PAD, -(y + 7))
    ruleText:SetPoint("TOPLEFT", 80, -(y + 9))
    rewardText:SetPoint("TOPLEFT", PAD, -(y + 24))
    heroicText:SetPoint("TOPLEFT", PAD, -(y + 40))
    ruleText:SetText(string.format("half if late  \194\183  a death costs %d s", config.deathPenalty))
    if d.heroicVersion then heroicText:Show() else heroicText:Hide() end
    RefreshLevel()
end

-- Leaderboard, My runs, Records: one table ------------------------------------

local TablePage = CreateFrame("Frame", nil, Detail)
TablePage:SetAllPoints()
TablePage:Hide()

local TABLE_TOP, TABLE_STEP, TABLE_ROWS, TABLE_COLUMNS = 150, 14, 20, 5
local tableHeads, tableCells = {}, {}
for c = 1, TABLE_COLUMNS do tableHeads[c] = NewText(TablePage, "GameFontNormalSmall", PAD, TABLE_TOP) end
for r = 1, TABLE_ROWS do
    tableCells[r] = {}
    for c = 1, TABLE_COLUMNS do
        tableCells[r][c] = NewText(TablePage, "GameFontHighlightSmall", PAD, TABLE_TOP + 4 + r * TABLE_STEP)
    end
end
local tableLine = FLUI.Line(TablePage)
tableLine:SetPoint("TOPLEFT", PAD, -(TABLE_TOP + 14))
tableLine:SetSize(INNER_W, 1)

local GREEN, LATE, GREY = "|cff40ff40", "|cffff7359", "|cff999999"

local function TimeCell(dungeon, seconds)
    if seconds == 0 then return GREY .. "not finished|r" end
    return (seconds < dungeon.timer * 60 and GREEN or LATE) .. FormatTime(seconds) .. "|r"
end

local function LevelCell(level)
    return DifficultyColorHex(level) .. level .. "|r"
end

-- head, width, justification of each column; cells(dungeon, row, index) = one line.
local TABLES = {
    leaderboard = {
        request = "RequestLeaderboard",
        empty = "Nobody has finished this dungeon as a challenge yet.",
        columns = { { "", 20 }, { "Level", 40 }, { "Time", 60 }, { "Deaths", 50 }, { "Leader", 124 } },
        cells = function(d, row, i)
            local own = row[4] == UnitName("player")
            return GREY .. i .. "|r", LevelCell(row[1]), TimeCell(d, row[2]), row[3],
                own and "|cffffd100" .. row[4] .. "|r" or row[4]
        end,
    },
    myruns = {
        request = "RequestMyRuns",
        empty = "You have not run this dungeon yet.",
        columns = { { "Level", 44 }, { "Time", 86 }, { "Deaths", 60 }, { "Date", 104 } },
        cells = function(d, row)
            return LevelCell(row[1]), TimeCell(d, row[2]), row[3], row[5]
        end,
    },
    records = {
        request = "RequestSnapshots",
        empty = "No boss has fallen here in a challenge yet.",
        columns = { { "Boss", 116 }, { "Level", 32 }, { "Killed at", 48 }, { "Fight", 32 }, { "By", 66 } },
        cells = function(d, row)
            local name = d.bosses[row[1]]
            return name and name ~= "" and name or row[2], LevelCell(row[3]), FormatTime(row[4]),
                row[5] > 0 and FormatTime(row[5]) or "", row[6]
        end,
    },
}

-- entries nil: still waiting.
local function ShowTable(kind, entries)
    local def = TABLES[kind]
    local x = PAD
    for c = 1, TABLE_COLUMNS do
        local column = def.columns[c]
        tableHeads[c]:SetText(entries and #entries > 0 and column and column[1] or "")
        for r = 0, TABLE_ROWS do
            local fs = r == 0 and tableHeads[c] or tableCells[r][c]
            fs:SetPoint("TOPLEFT", x, -(TABLE_TOP + (r > 0 and 4 + r * TABLE_STEP or 0)))
            fs:SetWidth(column and column[2] or 1)
            fs:SetWordWrap(false)
        end
        x = x + (column and column[2] + 2 or 0)
    end
    for r = 1, TABLE_ROWS do
        local row = entries and entries[r]
        local cells = row and { def.cells(selected, row, r) } or {}
        for c = 1, TABLE_COLUMNS do tableCells[r][c]:SetText(cells[c] or "") end
    end
    if entries and #entries > 0 then tableLine:Show() else tableLine:Hide() end
    detailHint:SetText(not entries and "Loading ..." or #entries == 0 and def.empty or "")
end

-- An answer counts only for the page that is still open.
local function ReceiveTable(kind, dungeonId, entries)
    if currentTab ~= kind or not selected or selected.id ~= dungeonId then return end
    waitUntil.page = nil
    ShowTable(kind, entries or {})
end

RefreshPage = function()
    for key, b in pairs(tabButtons) do b:SetSelected(key == currentTab) end
    ChallengePage:Hide()
    TablePage:Hide()
    detailHint:SetText("")
    waitUntil.page = nil
    if not selected then
        detailHint:SetText(listState == "ready" and "Choose a dungeon on the left." or "")
        return
    end
    if currentTab == "challenge" then
        RefreshChallenge()
        ChallengePage:Show()
    else
        ShowTable(currentTab, nil)
        TablePage:Show()
        waitUntil.page = GetTime() + ANSWER_TIMEOUT
        Ask(TABLES[currentTab].request, selected.id)
    end
end

RefreshDetail = function()
    local d = selected
    for _, b in pairs(tabButtons) do
        if d then b:Show() else b:Hide() end
    end
    if d then
        art:Show()
        if d.picture ~= "" then
            SetBanner(banner, d.picture)
            banner:Show()
        else
            banner:Hide()
        end
        if d.picture ~= "" and IsFinderArt(d.picture) then
            SetBanner(bannerLight, d.picture)
            bannerLight:Show()
        else
            bannerLight:Hide()
        end
        detailName:SetText(d.name)
        detailInfo:SetText(string.format("%s  \194\183  %s  \194\183  %d minutes", CATEGORY_NAMES[d.category],
            BossCount(d.bossCount), d.timer))
        local favourite = prefs.favourites[d.id]
        star.icon:SetDesaturated(not favourite)
        star.icon:SetAlpha(favourite and 1 or 0.6)
    else
        art:Hide()
    end
    RefreshPage()
end

-- ----------------------------------------------------------------------------
-- Opening, waiting, group changes
-- ----------------------------------------------------------------------------

local function SetBests(own, server)
    wipe(ownBest)
    wipe(serverBest)
    for _, row in ipairs(own or {}) do ownBest[row[1]] = { row[2], row[3] } end
    for _, row in ipairs(server or {}) do serverBest[row[1]] = row[2] end
end

-- The list opens where the last dungeon is.
local function RevealSelected()
    for i, d in ipairs(shownDungeons) do
        if d == selected then ScrollTo(i - math.floor(ROWS / 2)) end
    end
end

local function OpenWindow()
    currentTab = "challenge"
    SetStatus()
    if listState == "ready" then
        Ask("RequestBests")
    elseif listState ~= "loading" then
        listState = "loading"
        waitUntil.list = GetTime() + ANSWER_TIMEOUT
        Ask("RequestList")
    end
    RefreshList()
    RefreshDetail()
    MainFrame:Show()
end

local function ToggleWindow()
    if MainFrame:IsShown() then MainFrame:Hide() else OpenWindow() end
end

MainFrame:SetScript("OnHide", function()
    search:ClearFocus()
    waitUntil.start = nil
end)

local waitTick = 0
MainFrame:SetScript("OnUpdate", function(self, elapsed)
    waitTick = waitTick + elapsed
    if waitTick < 0.25 then return end
    waitTick = 0
    local now = GetTime()
    if waitUntil.start and now >= waitUntil.start then
        waitUntil.start = nil
        SetStatus("No answer from the server.", true)
        RefreshStart()
    end
    if waitUntil.list and now >= waitUntil.list then
        waitUntil.list = nil
        listState = "none"
        RefreshList()
    end
    if waitUntil.page and now >= waitUntil.page then
        waitUntil.page = nil
        detailHint:SetText("No answer from the server.")
    end
end)

MainFrame:RegisterEvent("PARTY_MEMBERS_CHANGED")
MainFrame:RegisterEvent("PARTY_LEADER_CHANGED")
MainFrame:RegisterEvent("RAID_ROSTER_UPDATE")
MainFrame:SetScript("OnEvent", function(self)
    if self:IsShown() and currentTab == "challenge" then RefreshStart() end
end)

-- ============================================================================
-- What the server sends (the table is registered in dungeon_challenge_tracker.lua).
-- The first parameter of every handler is the player.
-- ============================================================================

-- The whole list, sent once per session when the window opens for the first time.
DC_ClientHandlers.ListBegin = function(player, cfg, weekAffixes)
    config = cfg or config
    affixes = weekAffixes or {}
    table.sort(affixes, function(a, b)
        if a.minLevel ~= b.minLevel then return a.minLevel < b.minLevel end
        return a.id < b.id
    end)
    dungeons, dungeonById = {}, {}
end

DC_ClientHandlers.ListPart = function(player, part)
    for _, row in ipairs(part or {}) do
        local d = {
            id = row[1], name = row[2], category = row[3], timer = row[4], bossCount = row[5],
            picture = row[6], icon = row[7], bosses = row[8], endBoss = row[9], heroicVersion = row[10],
        }
        if not CATEGORY_NAMES[d.category] or d.category == 0 then d.category = 4 end
        d.sortName = SortKey(d.name)
        d.searchText = (d.name .. " " .. CATEGORY_NAMES[d.category] .. " " .. table.concat(d.bosses, " ")):lower()
        table.insert(dungeons, d)
        dungeonById[d.id] = d
    end
end

DC_ClientHandlers.ListEnd = function(player, own, server)
    listState = "ready"
    waitUntil.list = nil
    SetBests(own, server)
    RefreshList()
    selected = dungeonById[prefs.selected or 0] or shownDungeons[1]
    RevealSelected()
    RefreshRows()
    RefreshDetail()
end

-- The best levels, on every later opening.
DC_ClientHandlers.Bests = function(player, own, server)
    SetBests(own, server)
    RefreshList()
    if currentTab == "challenge" and selected then RefreshChallenge() end
end

-- The game object opens and closes the window.
DC_ClientHandlers.ShowUI = function(player)
    ToggleWindow()
end

DC_ClientHandlers.LeaderboardData = function(player, dungeonId, entries)
    ReceiveTable("leaderboard", dungeonId, entries)
end

DC_ClientHandlers.MyRunsData = function(player, dungeonId, entries)
    ReceiveTable("myruns", dungeonId, entries)
end

DC_ClientHandlers.SnapshotData = function(player, dungeonId, entries)
    ReceiveTable("records", dungeonId, entries)
end

-- Challenge started notification
DC_ClientHandlers.ChallengeStarted = function(player, dungeonName, difficulty, starterName)
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "|cff00ff00[Dungeon Challenge]|r |cffff8000%s|r started: "
        .. "|cff00ff00%s|r at Level |cffff8000%d|r!",
        starterName or "?", dungeonName or "?", difficulty or 0))
    waitUntil.start = nil
    MainFrame:Hide()
end

-- A refusal: in the window's status line, or in the chat when it is closed.
DC_ClientHandlers.Error = function(player, errorMsg)
    waitUntil.start = nil
    if MainFrame:IsShown() then
        SetStatus(errorMsg or "Unknown error", true)
        RefreshStart()
        return
    end
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cffff0000[Dungeon Challenge]|r " .. (errorMsg or "Unknown error"))
end

-- ============================================================================
-- Slash Command to toggle UI
-- ============================================================================

SLASH_DUNGEONCHALLENGE1 = "/dc"
SLASH_DUNGEONCHALLENGE2 = "/dungeonchallenge"
SlashCmdList["DUNGEONCHALLENGE"] = function(msg)
    msg = (msg or ""):lower():trim()

    if msg == "tracker" then
        DC_Run.ToggleTracker()
    elseif msg == "counters" then
        DC_Run.ToggleCounters()
    else
        ToggleWindow()
    end
end

DEFAULT_CHAT_FRAME:AddMessage(
    "|cff00ff00[Dungeon Challenge]|r UI loaded. Use |cffFFD700/dc|r to toggle.")
