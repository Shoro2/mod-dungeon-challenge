-- ============================================================================
-- mod-dungeon-challenge: AIO Server Script
-- Handles server-side logic and communicates with client UI via AIO
--
-- Replaces the old gossip-based UI with a proper client-side AIO frame.
-- Communication with C++ module still happens via `dungeon_challenge_pending`.
-- ============================================================================

local AIO = AIO or require("AIO")

-- The client UI file registers itself ("if AIO.AddAddon() then return end" runs
-- when Eluna loads it). Registering it here as well, under a second name, made
-- AIO send it twice: every client ran two copies of the UI (two trackers, two
-- counters) and printed "UI loaded" twice (found 2026-10-28).

-- A DUNGEON id is the map id plus 10000 per wing: 34 = the whole map 34, 10189 =
-- the first wing of map 189. Every map_id column of this module's tables holds a
-- dungeon id (dungeon_challenge_spell_override alone holds a real map id).

-- ============================================================================
-- Configuration
-- ============================================================================

local GO_ENTRY = 500002
local MOB_SCAN_INTERVAL_MS = 1000 -- mob counter HUD scan interval per instance
local PULL_SCAN_RANGE = 100       -- yards around each player scanned for pulled mobs
local START_TIMEOUT_SECONDS = 30
local LIST_CHUNK = 12             -- dungeons per message of the list

-- The values the module runs with, from the module's .conf; the defaults are the
-- ones of DungeonChallengeMgr::LoadConfig.
local function Setting(name, default)
    return tonumber(GetConfigValue("DungeonChallenge." .. name)) or default
end

local function MapOf(dungeonId)
    return dungeonId % 10000
end

-- ============================================================================
-- Affix Data
-- ============================================================================

-- The table dungeon_challenge_affix (world DB) is authoritative, as in C++;
-- this list is the built-in fallback when the table is empty. Mob affixes
-- (kind 0) go on the affixed mobs, run affixes (kind 1) act on the whole
-- instance; weekly affixes rotate (DungeonChallenge.WeeklyAffixCount per week).
local AFFIXES = {
    { id = 1,  name = "Call for Help",   desc = "Calls allies within 30y for help",                     minDiff = 10,  spellId = 900060 },
    { id = 2,  name = "Speedy",          desc = "+100% move speed, +10% attack speed",                  minDiff = 20,  spellId = 900050 },
    { id = 3,  name = "Big Boy",         desc = "+50% HP, increased size",                              minDiff = 30,  spellId = 900056 },
    { id = 4,  name = "Immolation Aura", desc = "Periodic fire damage (Level x 80) to nearby players",  minDiff = 40,  spellId = 900051 },
    { id = 5,  name = "CC Immunity",     desc = "Immune to all crowd control",                           minDiff = 50,  spellId = 900052 },
    { id = 6,  name = "Heavy Hits",      desc = "+33% damage",                                           minDiff = 60,  spellId = 900058 },
    { id = 7,  name = "Lil' Bro",        desc = "Splits into 2 on death (1->2->4), -90% HP each tier",  minDiff = 70,  spellId = 900059 },
    { id = 8,  name = "Damage Reduce",   desc = "Allies within 30y take -25% damage",                    minDiff = 80,  spellId = 900055 },
    { id = 9,  name = "Bigger Boy",      desc = "Additional +50% HP, increased size, +10% damage",       minDiff = 90,  spellId = 900057 },
    { id = 10, name = "Hell Touched",    desc = "+666 hellfire dmg on hit, -2% stats per stack (10s, stacks 10)", minDiff = 100, spellId = 900054 },
}

local SECONDS_PER_WEEK = 604800
local ROTATION_EPOCH_OFFSET = 6 * 86400  -- weeks turn on Wednesday 00:00 UTC

local function LoadAffixes()
    local query = WorldDBQuery(
        "SELECT affix_id, name, description, min_level, kind, weekly, spell_id "
        .. "FROM dungeon_challenge_affix WHERE enabled = 1 ORDER BY affix_id")
    if not query then return end
    local loaded = {}
    repeat
        table.insert(loaded, {
            id      = query:GetUInt32(0),
            name    = query:GetString(1),
            desc    = query:GetString(2),
            minDiff = query:GetUInt32(3),
            kind    = query:GetUInt32(4),
            weekly  = query:GetUInt32(5) == 1,
            spellId = query:GetUInt32(6),
        })
    until not query:NextRow()
    AFFIXES = loaded
end

LoadAffixes()

local function CurrentWeek()
    return math.floor((os.time() - ROTATION_EPOCH_OFFSET) / SECONDS_PER_WEEK)
end

-- Same wheel as DungeonChallengeMgr::GetWeeklyAffixes: the weekly pool by id,
-- week w takes WeeklyAffixCount affixes starting at w x count.
local function WeeklyAffixIds(week)
    local pool = {}
    for _, a in ipairs(AFFIXES) do
        if a.weekly then table.insert(pool, a.id) end
    end
    table.sort(pool)
    local chosen = {}
    local count = math.min(Setting("WeeklyAffixCount", 2), #pool)
    if count <= 0 then return chosen end
    local start = (week * count) % #pool
    for i = 0, count - 1 do
        chosen[pool[((start + i) % #pool) + 1]] = true
    end
    return chosen
end

-- The affixes of this week: always-on ones plus this week's weekly ones.
local function ActiveAffixes()
    local weekly = WeeklyAffixIds(CurrentWeek())
    local result = {}
    for _, a in ipairs(AFFIXES) do
        if not a.weekly or weekly[a.id] then table.insert(result, a) end
    end
    return result
end

local function AffixNameById(id)
    for _, a in ipairs(AFFIXES) do
        if a.id == id then return a.name end
    end
    return "#" .. id
end

-- ============================================================================
-- Active Run UI Tracking State
-- ============================================================================

local trackedRuns = {}  -- playerGuidLow -> shared run tracking table

local function BuildAffixString(difficulty)
    local names = {}
    for _, a in ipairs(ActiveAffixes()) do
        if difficulty >= a.minDiff then
            table.insert(names, a.name)
        end
    end
    if #names == 0 then return "None" end
    return table.concat(names, ", ")
end

-- ============================================================================
-- Dungeons and their bosses (world DB)
-- ============================================================================

local dungeons = {}       -- in the order of the list
local dungeonById = {}    -- dungeon id -> entry of dungeons
local challengeMaps = {}  -- real map id -> true
local bossEntries = {}    -- creature entry -> true: bosses below rank 3
local rewards = {}        -- item rewards per level band

local function LoadDungeons()
    dungeons, dungeonById, challengeMaps = {}, {}, {}
    local query = WorldDBQuery(
        "SELECT map_id, name, entrance_x, entrance_y, entrance_z, entrance_o, "
        .. "timer_minutes, boss_count, category, picture, icon, listed_bosses "
        .. "FROM dungeon_challenge_dungeons WHERE enabled = 1 ORDER BY category, name")
    if query then
        repeat
            local d = {
                id           = query:GetUInt32(0),
                name         = query:GetString(1),
                entranceX    = query:GetFloat(2),
                entranceY    = query:GetFloat(3),
                entranceZ    = query:GetFloat(4),
                entranceO    = query:GetFloat(5),
                timerMinutes = query:GetUInt32(6),
                bossCount    = query:GetUInt32(7),
                category     = query:GetUInt32(8),
                picture      = query:GetString(9),
                icon         = query:GetString(10),
                listed       = query:GetUInt32(11) == 1,
                bosses       = {},  -- position -> name
                bossPosition = {},  -- creature entry -> position
                endBoss      = 0,   -- position of the end boss, 0 = none marked
            }
            d.mapId = MapOf(d.id)
            table.insert(dungeons, d)
            dungeonById[d.id] = d
            challengeMaps[d.mapId] = true
        until not query:NextRow()
    end
    print("[mod-dungeon-challenge] AIO Server: Loaded " .. #dungeons .. " dungeons.")
end

-- Bosses the core does not know as bosses: they stay out of the mob counter.
local function LoadBossEntries()
    bossEntries = {}
    local query = WorldDBQuery("SELECT creature_entry FROM dungeon_challenge_boss_entry")
    if query then
        repeat
            bossEntries[query:GetUInt32(0)] = true
        until not query:NextRow()
    end
end

-- The boss lists: names for the window and the tracker. Where listed_bosses = 1
-- the list also says how many bosses end the run, as in C++.
local function LoadBosses()
    local query = WorldDBQuery(
        "SELECT map_id, creature_entry, position, end_boss, name FROM dungeon_challenge_boss ORDER BY map_id, position")
    if not query then return end
    repeat
        local d = dungeonById[query:GetUInt32(0)]
        if d then
            local entry, position, name = query:GetUInt32(1), query:GetUInt32(2), query:GetString(4)
            if d.listed then bossEntries[entry] = true end
            if position > 0 then
                d.bossPosition[entry] = position
                if name ~= "" or not d.bosses[position] then d.bosses[position] = name end
                if query:GetUInt32(3) == 1 then d.endBoss = position end
            end
        end
    until not query:NextRow()
    for _, d in ipairs(dungeons) do
        if d.listed then d.bossCount = #d.bosses end
        -- a list with random bosses (Violet Hold) names places, not creatures:
        -- there a kill keeps the creature's own name
        if #d.bosses ~= d.bossCount then d.bossPosition = {} end
    end
end

local function LoadRewards()
    rewards = {}
    local query = WorldDBQuery(
        "SELECT r.min_level, r.max_level, r.item_count, t.name FROM dungeon_challenge_reward r "
        .. "JOIN item_template t ON t.entry = r.item_entry ORDER BY r.min_level")
    if query then
        repeat
            table.insert(rewards, { query:GetUInt32(0), query:GetUInt32(1), query:GetUInt32(2), query:GetString(3) })
        until not query:NextRow()
    end
end

-- A dungeon with a heroic version runs in it (mod-turtle-content's world tier),
-- so its level 1 is already that hard. Without that module there is no table.
local function LoadHeroicVersions()
    if not WorldDBQuery("SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() "
        .. "AND TABLE_NAME = 'world_tier_zone'") then return end
    local query = WorldDBQuery("SELECT DISTINCT MapId FROM world_tier_zone WHERE Difficulty = 1")
    if not query then return end
    local heroic = {}
    repeat
        heroic[query:GetUInt32(0)] = true
    until not query:NextRow()
    for _, d in ipairs(dungeons) do
        d.heroicVersion = heroic[d.mapId] or false
    end
end

LoadDungeons()
LoadBossEntries()
LoadBosses()
LoadRewards()
LoadHeroicVersions()

-- ============================================================================
-- What the window shows
-- ============================================================================

-- Answers that many players ask for, kept a few seconds.
local answers = {}
local function Cached(key, seconds, make)
    local answer = answers[key]
    if not answer or os.time() >= answer.until_ then
        answer = { until_ = os.time() + seconds, value = make() }
        answers[key] = answer
    end
    return answer.value
end

local function ConfigForClient()
    return {
        maxLevel     = Setting("MaxDifficulty", 100),
        health       = Setting("HealthMultiplierPerLevel", 15),
        damage       = Setting("DamageMultiplierPerLevel", 8),
        deathPenalty = Setting("DeathPenaltySeconds", 15),
        affixPercent = Setting("AffixPercentage", 15),
        gold         = Setting("LootBonusPerLevel", 50000),
        paragonXP    = Setting("ParagonXPPerLevel", 10),
        rewards      = rewards,
    }
end

-- The highest level each dungeon was finished at: { dungeon id, in time, at all }.
local function OwnBests(player)
    local rows = {}
    local query = CharDBQuery(string.format(
        "SELECT map_id, MAX(IF(in_time = 1, difficulty, 0)), MAX(difficulty) FROM dungeon_challenge_history "
        .. "WHERE player_guid = %d AND completion_time > 0 GROUP BY map_id", player:GetGUIDLow()))
    if query then
        repeat
            table.insert(rows, { query:GetUInt32(0), query:GetUInt32(1), query:GetUInt32(2) })
        until not query:NextRow()
    end
    return rows
end

local function ServerBests()
    return Cached("bests", 30, function()
        local rows = {}
        local query = CharDBQuery("SELECT map_id, MAX(difficulty) FROM dungeon_challenge_leaderboard GROUP BY map_id")
        if query then
            repeat
                table.insert(rows, { query:GetUInt32(0), query:GetUInt32(1) })
            until not query:NextRow()
        end
        return rows
    end)
end

-- ============================================================================
-- AIO Handlers (server-side, called from client)
-- ============================================================================

local ServerHandlers = {}

local function Refuse(player, text)
    AIO.Handle(player, "DungeonChallenge", "Error", text)
end

-- The window opens for the first time in this session: the whole list, in parts
-- so that no single message grows large.
ServerHandlers.RequestList = function(player)
    -- Only this week's affixes: the client shows what a run at a level gets.
    local affixes = {}
    for _, a in ipairs(ActiveAffixes()) do
        table.insert(affixes, { id = a.id, name = a.name, desc = a.desc, minLevel = a.minDiff,
            spellId = a.spellId, weekly = a.weekly or false, area = a.kind == 1 })
    end
    AIO.Handle(player, "DungeonChallenge", "ListBegin", ConfigForClient(), affixes)

    local part = {}
    for i, d in ipairs(dungeons) do
        table.insert(part, { d.id, d.name, d.category, d.timerMinutes, d.bossCount, d.picture, d.icon,
            d.bosses, d.endBoss, d.heroicVersion or false })
        if #part == LIST_CHUNK or i == #dungeons then
            AIO.Handle(player, "DungeonChallenge", "ListPart", part)
            part = {}
        end
    end
    AIO.Handle(player, "DungeonChallenge", "ListEnd", OwnBests(player), ServerBests())
end

-- Every later opening: only the best levels.
ServerHandlers.RequestBests = function(player)
    AIO.Handle(player, "DungeonChallenge", "Bests", OwnBests(player), ServerBests())
end

-- The best runs of one dungeon: { level, seconds, deaths, leader }.
ServerHandlers.RequestLeaderboard = function(player, dungeonId)
    if not dungeonById[dungeonId] then return end
    AIO.Handle(player, "DungeonChallenge", "LeaderboardData", dungeonId, Cached("board" .. dungeonId, 10, function()
        local rows = {}
        local query = CharDBQuery(string.format(
            "SELECT difficulty, completion_time, death_count, leader_name FROM dungeon_challenge_leaderboard "
            .. "WHERE map_id = %d ORDER BY difficulty DESC, completion_time ASC LIMIT 20", dungeonId))
        if query then
            repeat
                table.insert(rows, { query:GetUInt32(0), query:GetUInt32(1), query:GetUInt32(2), query:GetString(3) })
            until not query:NextRow()
        end
        return rows
    end))
end

-- The player's own runs of one dungeon, as leader or member, newest first:
-- { level, seconds (0 = not finished), deaths, in time, date }.
ServerHandlers.RequestMyRuns = function(player, dungeonId)
    if not dungeonById[dungeonId] then return end
    local rows = {}
    local query = CharDBQuery(string.format(
        "SELECT difficulty, completion_time, death_count, in_time, DATE_FORMAT(date_completed, '%%d %%b %%Y') "
        .. "FROM dungeon_challenge_history WHERE player_guid = %d AND map_id = %d ORDER BY id DESC LIMIT 20",
        player:GetGUIDLow(), dungeonId))
    if query then
        repeat
            table.insert(rows, { query:GetUInt32(0), query:GetUInt32(1), query:GetUInt32(2),
                query:GetUInt32(3) == 1, query:GetString(4) })
        until not query:NextRow()
    end
    AIO.Handle(player, "DungeonChallenge", "MyRunsData", dungeonId, rows)
end

-- The best kill of every boss of one dungeon, the highest level first and then
-- the earliest in the run: { position, name, level, seconds, fight, player }.
ServerHandlers.RequestSnapshots = function(player, dungeonId)
    local dungeon = dungeonById[dungeonId]
    if not dungeon then return end
    AIO.Handle(player, "DungeonChallenge", "SnapshotData", dungeonId, Cached("records" .. dungeonId, 30, function()
        local rows, known = {}, {}
        local query = CharDBQuery(string.format(
            "SELECT creature_entry, creature_name, difficulty, snap_time, combat_time, player_name FROM ("
            .. "SELECT creature_entry, creature_name, difficulty, snap_time, combat_time, player_name, "
            .. "ROW_NUMBER() OVER (PARTITION BY creature_entry ORDER BY difficulty DESC, snap_time ASC, id ASC) AS place "
            .. "FROM dungeon_challenge_snapshot WHERE map_id = %d) AS kills WHERE place = 1 "
            .. "ORDER BY difficulty DESC, snap_time ASC", dungeonId))
        if query then
            repeat
                -- a place several creatures can fill (the Ring of Law) keeps its best kill
                local position = dungeon.bossPosition[query:GetUInt32(0)] or 0
                if position == 0 or not known[position] then
                    known[position] = true
                    table.insert(rows, { position, query:GetString(1), query:GetUInt32(2), query:GetUInt32(3),
                        query:GetUInt32(4), query:GetString(5) })
                end
            until not query:NextRow()
        end
        table.sort(rows, function(a, b)
            if a[1] ~= b[1] then return a[1] < b[1] end
            return a[4] < b[4]
        end)
        return rows
    end))
end

-- Client requests to start a challenge run
local startHandoffs = {} -- leaderGuidLow -> transient request; never a resumable run
local startingPlayers = {} -- memberGuidLow -> same request

local function CancelStart(handoff, message)
    startHandoffs[handoff.leaderLow] = nil
    for _, member in ipairs(handoff.members) do
        startingPlayers[member.low] = nil
        -- Remove only this unconsumed intent, never old snapshots/history/rewards.
        CharDBQuery(string.format(
            "DELETE FROM dungeon_challenge_pending WHERE player_guid=%d AND map_id=%d AND difficulty=%d",
            member.low, handoff.dungeon.id, handoff.level))
        if trackedRuns[member.low] == handoff.run and handoff.run.state == "pending" then
            trackedRuns[member.low] = nil
        end
        local p = GetPlayerByGUID(member.guid)
        if p then Refuse(p, message) end
    end
end

local function SameParty(handoff, players)
    local group = players[1]:GetGroup()
    if not handoff.groupGuid then return #players == 1 and not group end
    if not group or group:GetGUID() ~= handoff.groupGuid
        or not group:IsLeader(handoff.members[1].guid)
        or group:GetMembersCount() ~= #handoff.members then return false end
    for _, p in ipairs(players) do
        local current = p:GetGroup()
        if not current or current:GetGUID() ~= handoff.groupGuid then return false end
    end
    return true
end

-- Map change runs inside the worldport ACK stack. It only marks readiness here;
-- the next world update resolves fresh players and starts at most one next phase.
RegisterPlayerEvent(28, function(event, player)
    local h = startingPlayers[player:GetGUIDLow()]
    if not h then return end
    if h.phase == "outside" and player:GetMapId() ~= h.mapId then
        h.outside[player:GetGUIDLow()] = true
    elseif h.phase == "leader" and player:GetGUIDLow() == h.leaderLow
        and player:GetMapId() == h.mapId then
        h.leaderEntered = true
    end
end)

RegisterPlayerEvent(4, function(event, player) -- logout cancels; never retry on reconnect
    local h = startingPlayers[player:GetGUIDLow()]
    if h then CancelStart(h, "Start cancelled because a participant logged out.") end
end)

RegisterServerEvent(13, function(event, diff)
    local requests = {}
    for _, h in pairs(startHandoffs) do table.insert(requests, h) end
    for _, h in ipairs(requests) do
        if startHandoffs[h.leaderLow] == h then
            if os.time() >= h.deadline then
                CancelStart(h, "Start cancelled: map acknowledgement timed out.")
            else
                local players = {}
                for _, member in ipairs(h.members) do
                    local p = GetPlayerByGUID(member.guid)
                    if not p then break end -- normal far teleport is not in-world until ACK
                    table.insert(players, p)
                end
                if #players == #h.members then
                    local alive = true
                    for _, p in ipairs(players) do if not p:IsAlive() then alive = false end end
                    if not alive then
                        CancelStart(h, "Start cancelled because a participant died.")
                    elseif not SameParty(h, players) then
                        CancelStart(h, "Start cancelled because the party changed.")
                    elseif h.phase == "outside" then
                        local ready = true
                        for i, p in ipairs(players) do
                            if p:GetMapId() == h.mapId or not h.outside[h.members[i].low] then ready = false end
                        end
                        if ready then
                            h.phase = "leader"
                            if not players[1]:Teleport(h.mapId, h.dungeon.entranceX, h.dungeon.entranceY,
                                h.dungeon.entranceZ, h.dungeon.entranceO) then
                                CancelStart(h, "The leader could not enter a fresh challenge instance.")
                            end
                        end
                    elseif h.phase == "leader" and h.leaderEntered then
                        -- Leader ACK establishes the authoritative group destination
                        -- bind before any other member is admitted. No fixed ACK sleep.
                        if players[1]:GetMapId() ~= h.mapId
                            or players[1]:GetInstanceId() == h.members[1].oldInstance then
                            CancelStart(h, "The leader did not reach a fresh challenge instance.")
                        else
                            h.phase = "members"
                            for i = 2, #players do
                                if not players[i]:Teleport(h.mapId, h.dungeon.entranceX, h.dungeon.entranceY,
                                    h.dungeon.entranceZ, h.dungeon.entranceO) then
                                    CancelStart(h, "A participant could not enter the leader's instance.")
                                    break
                                end
                            end
                        end
                    elseif h.phase == "members" then
                        local ready = players[1]:GetMapId() == h.mapId
                        local instanceId = players[1]:GetInstanceId()
                        for _, p in ipairs(players) do
                            if p:GetMapId() ~= h.mapId or p:GetInstanceId() ~= instanceId then ready = false end
                        end
                        if ready then
                            startHandoffs[h.leaderLow] = nil
                            for _, member in ipairs(h.members) do startingPlayers[member.low] = nil end
                        end
                    end
                end
            end
        end
    end
end)

ServerHandlers.StartChallenge = function(player, dungeonId, difficulty)
    if type(dungeonId) ~= "number" or type(difficulty) ~= "number" then return end
    if difficulty % 1 ~= 0 or difficulty < 1 or difficulty > Setting("MaxDifficulty", 100) then
        return Refuse(player, "Invalid difficulty level!")
    end
    local dungeon = dungeonById[dungeonId]
    if not dungeon then
        return Refuse(player, "Dungeon not found!")
    end
    local mapId = dungeon.mapId

    -- Validate group size
    local group = player:GetGroup()
    if group and group:GetMembersCount() > 5 then
        return Refuse(player, "Maximum of 5 players allowed!")
    end
    if group and not group:IsLeader(player:GetGUID()) then
        return Refuse(player, "Only the group leader can start a challenge.")
    end
    local members = { player } -- leader first; remaining entry waits for its ACK
    if group then
        for _, member in ipairs(group:GetMembers()) do
            if member:GetGUIDLow() ~= player:GetGUIDLow() then table.insert(members, member) end
        end
        if #members ~= group:GetMembersCount() then
            return Refuse(player, "All participants must be online.")
        end
    end
    local guid = player:GetGUIDLow()
    local h = { leaderLow = guid, groupGuid = group and group:GetGUID(), members = {}, outside = {},
        mapId = mapId, level = difficulty, dungeon = dungeon, phase = "outside", deadline = os.time() + START_TIMEOUT_SECONDS }
    local frozen = {}
    for _, member in ipairs(members) do frozen[member:GetGUIDLow()] = true end
    for _, member in ipairs(members) do
        local low = member:GetGUIDLow()
        local previous = trackedRuns[low]
        local obstacle
        if not member:IsAlive() then
            obstacle = " is dead."
        elseif member:IsInCombat() then
            obstacle = " is in combat."
        elseif startingPlayers[low]
            or (previous and (previous.state == "running" or previous.state == "pending"))
            or CharDBQuery(string.format("SELECT player_guid FROM dungeon_challenge_pending WHERE player_guid=%d", low)) then
            obstacle = " is still in a challenge."
        end
        if obstacle then
            return Refuse(player, member:GetName() .. obstacle)
        end
        local home = member:GetHomebind()
        if member:GetMapId() == mapId then
            local outsideMap = GetMapById(home.mapId, 0)
            if home.mapId == mapId or not outsideMap or outsideMap:IsDungeon() then
                return Refuse(player, "No safe outside destination is available.")
            end
            for _, occupant in pairs(member:GetMap():GetPlayers()) do
                if not frozen[occupant:GetGUIDLow()] then
                    return Refuse(player, "Other players still occupy the old instance.")
                end
            end
        else
            h.outside[low] = true
        end
        table.insert(h.members, { guid = member:GetGUID(), low = low, home = home, oldInstance = member:GetInstanceId() })
    end

    -- Track run for active UI
    local runTrack = {
        dungeon = dungeon,
        mapId = mapId,
        difficulty = difficulty,
        dungeonName = dungeon.name,
        timerSeconds = dungeon.timerMinutes * 60,
        startTime = nil,
        state = "pending",
        affixString = BuildAffixString(difficulty),
        personalBest = {},   -- [guidLow] = pre-run personal best seconds (or nil)
        globalBest = nil,    -- pre-run global best seconds (or nil)
        exitDest = {},       -- [guidLow] = { map, x, y, z } home destination from the C++ signal
        exited = {},         -- [guidLow] = true once the exit teleport is accepted
    }

    -- Capture pre-run bests so the summary delta is not polluted by the run we are
    -- about to insert into the leaderboard. Global once; personal per member.
    local gbq = CharDBQuery(string.format(
        "SELECT MIN(completion_time) FROM dungeon_challenge_leaderboard "
        .. "WHERE map_id = %d AND difficulty = %d", dungeonId, difficulty))
    if gbq then
        local gv = gbq:GetUInt32(0)
        if gv and gv > 0 then runTrack.globalBest = gv end
    end

    local function capturePersonalBest(p)
        local pq = CharDBQuery(string.format(
            "SELECT MIN(completion_time) FROM dungeon_challenge_history "
            .. "WHERE player_guid = %d AND map_id = %d AND difficulty = %d AND completion_time > 0",
            p:GetGUIDLow(), dungeonId, difficulty))
        if pq then
            local pv = pq:GetUInt32(0)
            if pv and pv > 0 then runTrack.personalBest[p:GetGUIDLow()] = pv end
        end
    end

    if group then
        for _, member in ipairs(group:GetMembers()) do
            trackedRuns[member:GetGUIDLow()] = runTrack
            capturePersonalBest(member)
        end
    else
        trackedRuns[guid] = runTrack
        capturePersonalBest(player)
    end
    h.run = runTrack
    startHandoffs[guid] = h
    for _, member in ipairs(h.members) do
        startingPlayers[member.low] = h
        -- Existing synchronous pending is also the C++ pre-departure intent
        -- guard for NPC/native runs which have no Lua tracker. It is consumed
        -- only on target entry; cancellation removes its matching owned row.
        CharDBQuery(string.format(
            "INSERT INTO dungeon_challenge_pending (player_guid,map_id,difficulty) VALUES (%d,%d,%d)",
            member.low, dungeonId, difficulty))
        local intent = CharDBQuery(string.format(
            "SELECT map_id,difficulty FROM dungeon_challenge_pending WHERE player_guid=%d", member.low))
        if not intent or intent:GetUInt32(0) ~= dungeonId or intent:GetUInt32(1) ~= difficulty then
            CancelStart(h, "The Start request could not be recorded. No teleport was attempted.")
            return
        end
    end
    for i, member in ipairs(members) do
        AIO.Handle(member, "DungeonChallenge", "ChallengeStarted", dungeon.name, difficulty, player:GetName())
        if member:GetMapId() == mapId then
            local home = h.members[i].home
            if not member:Teleport(home.mapId, home.x, home.y, home.z, 0) then
                CancelStart(h, "The old run is active or its instance cannot be left safely.")
                return
            end
        end
    end
end

-- ============================================================================
-- Run-End Summary (pulled by the client when it detects death / dungeon clear)
-- ============================================================================

-- The counted bosses of a run, from the records C++ writes for every participant:
-- { name, time, combat, position }.
local function BossKillsOf(dungeon, instanceId, guidLow, startedAfter)
    local kills = {}
    local query = CharDBQuery(string.format(
        "SELECT creature_entry, creature_name, snap_time, combat_time FROM dungeon_challenge_snapshot "
        .. "WHERE instance_id = %d AND player_guid = %d AND start_time >= %d ORDER BY id",
        instanceId, guidLow, startedAfter))
    if query then
        repeat
            local position = dungeon and dungeon.bossPosition[query:GetUInt32(0)] or 0
            local name = position > 0 and dungeon.bosses[position] or ""
            table.insert(kills, { name = name ~= "" and name or query:GetString(1), time = query:GetUInt32(2),
                combat = query:GetUInt32(3), position = position })
        until not query:NextRow()
    end
    return kills
end

-- Read the C++ run-end signal for one player and, if present, render the summary.
-- Safe to call repeatedly: the signal row is deleted on first success.
local function TryShowSummaryFor(p)
    if not p then return end
    local g = p:GetGUIDLow()
    local run = trackedRuns[g]
    if run and run.exited[g] then return end  -- already leaving

    local q = CharDBQuery(string.format(
        "SELECT outcome, total_time, effective_time, in_time, deaths, map_id, difficulty, "
        .. "home_map, home_x, home_y, home_z, instance_id "
        .. "FROM dungeon_challenge_runend WHERE player_guid = %d", g))
    if not q then return end  -- run has not ended yet; the client keeps polling

    local outcome    = q:GetUInt8(0)
    local totalTime  = q:GetUInt32(1)
    local effTime    = q:GetUInt32(2)
    local inTime     = q:GetUInt8(3) == 1
    local deaths     = q:GetUInt32(4)
    local dungeon    = dungeonById[q:GetUInt32(5)]
    local difficulty = q:GetUInt32(6)
    local homeMap    = q:GetUInt32(7)
    local homeX      = q:GetFloat(8)
    local homeY      = q:GetFloat(9)
    local homeZ      = q:GetFloat(10)
    local instanceId = q:GetUInt32(11)

    -- Consume the signal so the summary is only sent once.
    CharDBExecute(string.format(
        "DELETE FROM dungeon_challenge_runend WHERE player_guid = %d", g))

    local dungeonName  = dungeon and dungeon.name or "Dungeon"
    -- instance ids come back into use: only kills of the run that just ended
    local bossKills    = BossKillsOf(dungeon, instanceId, g, os.time() - totalTime - 300)
    local personalBest = (run and run.personalBest[g]) or 0  -- 0 = no record (avoids nil mid-args)
    local globalBest   = (run and run.globalBest) or 0

    -- Store the home destination so RequestLeave can teleport the player out.
    if run then
        run.state = "ended"
        run.exitDest[g] = { map = homeMap, x = homeX, y = homeY, z = homeZ }
    end

    AIO.Handle(p, "DungeonChallenge", "ShowRunSummary",
        outcome, dungeonName, difficulty, effTime, inTime, deaths,
        bossKills, personalBest, globalBest, Setting("SummarySeconds", 30))
end

-- Client polls this while the local player is dead or after the last boss.
-- The first request also fans out to group members so everyone sees the summary
-- even if their own client did not trigger it (e.g. the "any death" mode).
ServerHandlers.RequestRunEnd = function(player)
    local group = player:GetGroup()
    if group then
        for _, member in ipairs(group:GetMembers()) do
            TryShowSummaryFor(member)
        end
    else
        TryShowSummaryFor(player)
    end
end

-- "Leave" button on the summary, and the client's auto-leave when the countdown
-- reaches 0: teleport the player home; binds are preserved until a fresh Start.
ServerHandlers.RequestLeave = function(player)
    local g = player:GetGUIDLow()
    local run = trackedRuns[g]
    if not run or not run.exitDest[g] or run.exited[g] then return end
    local d = run.exitDest[g]
    if player:Teleport(d.map, d.x, d.y, d.z, 0) then
        run.exited[g] = true -- Accepted request; actual map ACK remains authoritative.
    else
        AIO.Handle(player, "DungeonChallenge", "Error", "Could not leave the challenge instance.")
    end
end

AIO.AddHandlers("DungeonChallenge", ServerHandlers)

-- ============================================================================
-- GameObject Gossip: Open UI via AIO instead of gossip menus
-- ============================================================================

local function OnGossipHello(event, player, object)
    player:GossipComplete()
    AIO.Handle(player, "DungeonChallenge", "ShowUI")
end

RegisterGameObjectGossipEvent(GO_ENTRY, 1, OnGossipHello)

-- ============================================================================
-- Active Run UI: Eluna Event Hooks
-- ============================================================================

-- Helper: Boss detection matching C++ IsChallengeBoss()
-- C++ checks: rank >= 3 OR isWorldBoss() OR IsDungeonBoss()
-- IsDungeonBoss() checks flags_extra set dynamically by instance scripts
local function IsChallengeBoss(creature)
    if creature:GetRank() >= 3 then return true end
    if creature:IsWorldBoss() then return true end
    if bossEntries[creature:GetEntry()] then return true end
    -- IsDungeonBoss may not exist in all Eluna versions; check safely
    if creature.IsDungeonBoss and creature:IsDungeonBoss() then return true end
    return false
end

-- ============================================================================
-- Mob Counter HUD (top-center client frame)
--
-- One scanner per active challenge instance (MOB_SCAN_INTERVAL_MS). Counts:
--   pulled     — alive hostile creatures in combat within PULL_SCAN_RANGE of
--                any participant (grid search, so respawn copies, Lil' Bro
--                splits, bosses and their adds are all included)
--   left/total — alive / all regular DB-spawned mobs, using the same mob
--                definition as the C++ affix pass (non-boss, non-critter,
--                unit_class ~= 0, faction ~= 35). Temp summons are not
--                dungeon spawns and are excluded here by design.
-- Values are pushed to all instance players via AIO only when they change.
-- ============================================================================

local CREATURE_TYPE_CRITTER = 8
local FACTION_FRIENDLY = 35

-- Mirror of the C++ AssignAffixesToCreatures() mob filter
local function IsCountableMob(creature)
    if IsChallengeBoss(creature) then return false end
    if creature:GetCreatureType() == CREATURE_TYPE_CRITTER then return false end
    if creature:GetClass() == 0 then return false end
    if creature:GetFaction() == FACTION_FRIENDLY then return false end
    return true
end

local mobScanners = {}  -- instanceId -> { eventId, pulled, left, total }

local function StopMobScanner(instanceId)
    local scan = mobScanners[instanceId]
    if not scan then return end
    mobScanners[instanceId] = nil
    if scan.eventId then
        RemoveEventById(scan.eventId)
    end
end

local function ScanInstanceMobs(instanceId, mapId, isWing)
    if not mobScanners[instanceId] then return end

    -- The map is re-fetched every tick; the instance may be gone already
    local map = GetMapById(mapId, instanceId)
    if not map then
        StopMobScanner(instanceId)
        return
    end

    local players = map:GetPlayers()
    if not players or #players == 0 then
        StopMobScanner(instanceId)
        return
    end

    -- Regular spawn population: alive / all DB-spawned mobs.
    -- GetCreatures() is keyed by spawn id — pairs, never ipairs/#.
    -- A wing shares its map with the other wings: no total there (0).
    local left, total = 0, 0
    for _, c in pairs(isWing and {} or map:GetCreatures()) do
        if IsCountableMob(c) then
            total = total + 1
            if c:IsAlive() then
                left = left + 1
            end
        end
    end

    -- Pulled: hostile creatures in combat near any participant (deduped)
    local pulled = 0
    local seen = {}
    for _, p in pairs(players) do
        for _, c in pairs(p:GetCreaturesInRange(PULL_SCAN_RANGE, 0, 1, 1)) do
            local guid = c:GetGUIDLow()
            if not seen[guid] and c:IsInCombat()
                and c:GetCreatureType() ~= CREATURE_TYPE_CRITTER then
                seen[guid] = true
                pulled = pulled + 1
            end
        end
    end

    local scan = mobScanners[instanceId]
    if pulled == scan.pulled and left == scan.left and total == scan.total then
        return
    end
    scan.pulled, scan.left, scan.total = pulled, left, total

    for _, p in pairs(players) do
        AIO.Handle(p, "DungeonChallenge", "MobCounters", pulled, left, total)
    end
end

local function StartMobScanner(instanceId, mapId, dungeonId)
    if mobScanners[instanceId] then return end
    local scan = {}
    mobScanners[instanceId] = scan
    scan.eventId = CreateLuaEvent(function()
        ScanInstanceMobs(instanceId, mapId, dungeonId ~= mapId)
    end, MOB_SCAN_INTERVAL_MS, 0)  -- repeats = 0: run until removed
end

-- A run saved before a restart (C++ dungeon_challenge_active) is restored by
-- C++ when a participant enters its instance. Lua's tracking lives only in
-- this process, so it is rebuilt from the same row: one shared table per
-- instance, as for a fresh run.
local restoredRuns = {}  -- instanceId -> run tracking table

-- The tracker of the client; its boss, death and end messages come straight from
-- C++ (DungeonChallengeMgr::SendTrackerMessage), which alone knows what counts.
local function SendRunStart(player, run, saved, kills)
    saved = saved or { elapsed = 0, killed = 0, deaths = 0, penalty = 0 }
    AIO.Handle(player, "DungeonChallenge", "RunStart",
        run.dungeonName, run.difficulty, run.timerSeconds, run.dungeon.bossCount, run.affixString,
        saved.elapsed, saved.killed, saved.deaths, saved.penalty, run.dungeon.bosses, kills or {})
end

local function TryRestoreTracking(player)
    local guid = player:GetGUIDLow()
    if trackedRuns[guid] then return end
    local instanceId = player:GetInstanceId()
    local q = CharDBQuery(string.format(
        "SELECT difficulty, start_time, timer_duration, death_count, penalty_time, bosses_killed, "
        .. "participants, affixes, map_id FROM dungeon_challenge_active WHERE instance_id = %d", instanceId))
    if not q then return end
    local dungeon = dungeonById[q:GetUInt32(8)]
    if not dungeon or dungeon.mapId ~= player:GetMapId() then return end

    local isParticipant = false
    for low in string.gmatch(q:GetString(6), "%d+") do
        if tonumber(low) == guid then isParticipant = true end
    end
    if not isParticipant then return end

    local run = restoredRuns[instanceId]
    if not run or run.state ~= "running" or run.startTime ~= q:GetUInt32(1) then
        local names = {}
        for id in string.gmatch(q:GetString(7), "%d+") do
            table.insert(names, AffixNameById(tonumber(id)))
        end
        run = {
            dungeon = dungeon,
            mapId = dungeon.mapId,
            difficulty = q:GetUInt32(0),
            dungeonName = dungeon.name,
            timerSeconds = q:GetUInt32(2),
            startTime = q:GetUInt32(1),
            state = "running",
            affixString = #names > 0 and table.concat(names, ", ") or "None",
            personalBest = {},
            globalBest = nil,
            exitDest = {},
            exited = {},
            restored = true,
        }
        restoredRuns[instanceId] = run
    end
    trackedRuns[guid] = run

    SendRunStart(player, run, { elapsed = math.max(0, os.time() - run.startTime), killed = q:GetUInt32(5),
        deaths = q:GetUInt32(3), penalty = q:GetUInt32(4) }, BossKillsOf(dungeon, instanceId, guid, run.startTime))
    StartMobScanner(instanceId, run.mapId, run.dungeon.id)
end

-- Detect dungeon entry: start run timer + send RunStart to client
RegisterPlayerEvent(28, function(event, player)  -- PLAYER_EVENT_ON_MAP_CHANGE
    local guid = player:GetGUIDLow()
    local run = trackedRuns[guid]
    if not run then
        -- C++ restores a saved run in its own map-change hook, which may run
        -- after this one: look one moment later.
        if challengeMaps[player:GetMapId()] then
            player:RegisterEvent(function(eventId, delay, repeats, pl)
                TryRestoreTracking(pl)
            end, 500, 1)
        end
        return
    end

    local newMapId = player:GetMapId()

    if newMapId == run.mapId then
        if run.state == "pending" then
            -- First player to enter starts the run timer
            run.state = "running"
            run.startTime = os.time()
        end
        if run.state == "running" then
            -- Send RunStart to this player (works for first and subsequent members)
            SendRunStart(player, run)

            -- Start the per-instance mob counter scanner (no-op if running).
            -- Late joiners/reconnects get the current values immediately —
            -- the scanner itself only pushes on change.
            local instanceId = player:GetInstanceId()
            StartMobScanner(instanceId, run.mapId, run.dungeon.id)
            local scan = mobScanners[instanceId]
            if scan and scan.total then
                AIO.Handle(player, "DungeonChallenge", "MobCounters",
                    scan.pulled, scan.left, scan.total)
            end
        end
    elseif run.state ~= "pending" then
        -- Player left the dungeon
        AIO.Handle(player, "DungeonChallenge", "RunEnd")
        trackedRuns[guid] = nil
    end
end)

-- Cleanup on logout
RegisterPlayerEvent(4, function(event, player)  -- PLAYER_EVENT_ON_LOGOUT
    trackedRuns[player:GetGUIDLow()] = nil
end)

print("[mod-dungeon-challenge] AIO Server: Script loaded (GO Entry: " .. GO_ENTRY .. ")")
