# CLAUDE.md — mod-dungeon-challenge

> **Internal docs live in the vault, not here** (rule since 2026-10-18: this public repo keeps only
> README.md with the general info and installation, this CLAUDE.md, the license and the code).
> Index, data structure, functions, log and todo: share-public `docs/World of Warcraft/module-repos/mod-dungeon-challenge/`
> (local checkout `C:\Users\Anwender\Documents\GitHub\share-public`). Update them there,
> in a vault worktree, in the same session as the code change.

Technical documentation for AI assistants working on this module.

## Fresh start of a run (2026-10-05; live on the host since HOST9, 2026-10-08, MIG-082, `e920046`)

The text below was written before the build; "candidate" means the code that is live now.

Branch `claude/dc-fresh-reentry-20261005` starts at accepted snapshot/doc ref100b.
Only server Lua and `DungeonChallengeScripts.cpp` change product behavior. Start
freezes an online solo/leader-owned party, refuses old running/occupied copies,
leaves the selected map first and waits for actual map acknowledgements. World
update admits the leader first, then matching members after the leader ACK. C++
unbinds only the destination's real dungeon/raid mode and joins an existing
matching run without Create/Start/affix reassignment. Other maps/storage keys and stored
snapshot/history/reward rows are untouched; there is no checkpoint resume.
The actual storage key follows core GetBound's shared `%2`/downscale normalization;
direct Unbind is called only for a present slot with that key. Selected non-raid
permanent binds are intentionally released for the new attempt; a permanent raid
bind is refused unless it is already the matching new run. This preserves weekly
lockouts, including shared normal/heroic slots. Restarting such a locked raid is
not accepted by this candidate; other distinct mode slots remain intact.

The existing synchronous pending row is recorded/read back BEFORE departure so
C++ can identify this Start and refuse active NPC/native runs missing Lua tracking.
This deliberately differs from the earlier proposed pending-after-outside barrier;
it adds no schema/API and requires coordinator review before any build. The
outside map cannot consume the intent; cancellation removes matching owned rows.
No teleport begins within event28's ACK stack and no ACK sleep/retry is used.

Read-only R3 confirmed native348's instance8 normal unload: old137 instances and
all68 protected controls equal. Real BEFORE is intentionally not run: broad
UnbindAllInstances can delete sole-owner unloaded old saves. CRTEST2/1431/2448
Chronolock is an existing level80 normal-mode actor with no binds or GM/RBAC rows;
no existing heroic actor was found. Auth age7 remains source-unqualified/updater1.
Compiler, runtime, client, Auth, deployment and group acceptance are all pending.
Ordinary summary/automatic Leave preserves every bind and marks leaving only when
Teleport accepts; a far-teleport ACK is still the actual exit proof. Refused exits
report an error without marking success. Source-only selected-HEROIC test planning
requires a fresh empty-memory-bind proof before ordinary mode choice/own fixtures;
no mode, reset or cleanup action has been granted. Auth startup also needs a
qualified no-transition SecretMgr/TOTP path in addition to updater/realm guards.
Deployed Hell Touched description drift is preserved; do not deploy this whole
source Lua blindly. The accepted snapshot4112 product is unchanged.

## Dungeon ids, boss lists and the window (2026-12-29)

- **Dungeon id = map id + 10000 per wing** (`DUNGEON_WING_STEP`, `GetDungeonMapId`): 10189-40189 are the four wings of
  map 189. Every `map_id` column of this module's tables, world and characters, holds a dungeon id, except
  `dungeon_challenge_spell_override`. `ChallengeRun` has both `dungeonId` and `mapId`.
- **Listed dungeons** (`listed_bosses = 1`, all Classic and Burning Crusade, eight of the eleven Turtle entries): `dungeon_challenge_boss` is the rule. One
  credit per position, when the last living creature of that position dies, however it dies. `ChallengeRun::bossMask` is
  saved with the run (`dungeon_challenge_active.boss_mask`). Every other dungeon keeps rank 3 / boss flag /
  `dungeon_challenge_boss_entry`; its list is for display only.
- **Boss credit** sits in `DungeonChallengeUnitScript::OnUnitDeath` -> `CreditBossKill`, not in `OnPlayerCreatureKill`.
- **The tracker counts nothing.** C++ sends addon whispers with the prefix `FLDC`: `BOSS;position;killed;total;elapsed;fight;name`,
  `DEATH;count;penalty`, `DONE;effective;inTime`.
- **Entry requirements** do not apply to a start (`OnPlayerNotAvoidSatisfy`, `MayEnterForChallenge`).
- **Two client files** because Lua 5.1 allows 200 locals per chunk; AIO loads them by name, tracker before window.
- **Settings** in Lua come from the `.conf` (`Setting()` / `GetConfigValue`); nothing is mirrored any more.
- `tests/dc_list_<map>[_<wing>].tbs`: one boss-list run per listed challenge. `dc_turtle_strength.tbs` compares level 1
  with the heroic version, `dc_turtle_loot.tbs` checks its loot. Test accounts start at most five instances an hour
  (`AccountInstancesPerHour`): a "starting" without an arrival is that limit.
- **Turtle dungeons** run in the core's heroic version (`world_tier_zone`), their names and lists are in
  `04_dungeon_challenge_turtle_dungeons.sql`. `.dchallenge way` also walks lava floors (maps 816 and 818 mark theirs so).

Where the older sections below say otherwise, this one is right.

## Module Overview

**mod-dungeon-challenge** is an AzerothCore 3.3.5a module that implements a Mythic+-style dungeon challenge system. Players click a **Dungeon Challenge Stone** (GameObject) to select a dungeon and difficulty level (1-100) via a **Lua gossip UI**, are teleported (solo or group), and must defeat all bosses within a timer. ~15% of dungeon mobs receive ALL available affixes for the current difficulty level (every 10 levels adds +1 affix to the pool).

**Key design decisions:**
- **Solo entry supported** — no group required, 1-5 players
- **GameObject + Lua UI** — interaction via clickable stone, gossip menus in Eluna Lua
- **No keystone item** — challenges start immediately on dungeon entry
- **Lua ↔ C++ communication** — via `dungeon_challenge_pending` DB table

## Architecture

### Directory Structure

```
mod-dungeon-challenge/
├── CMakeLists.txt                              # AzerothCore build integration
├── include.sh                                  # SQL path registration
├── conf/
│   └── mod_dungeon_challenge.conf.dist         # Configuration template
├── data/sql/
│   ├── db-world/
│   │   └── 00_dungeon_challenge_world.sql      # NPC, GameObject, dungeon table, spell overrides
│   └── db-characters/
│       └── 00_dungeon_challenge_characters.sql  # Leaderboard, history, snapshots, pending
├── lua_scripts/
│   ├── dungeon_challenge_server.lua            # AIO server: data loading, handlers, GO gossip
│   ├── dungeon_challenge_tracker.lua           # AIO client 1 of 2: run tracker, counters, summary, message table
│   └── dungeon_challenge_ui.lua                # AIO client 2 of 2: the window
├── src/
│   ├── DungeonChallenge.h                      # Header: All data structures + manager + DataMap
│   ├── DungeonChallenge.cpp                    # Singleton manager implementation
│   ├── DungeonChallengeNpc.cpp                 # NPC gossip menus (CreatureScript, fallback)
│   ├── DungeonChallengeScripts.cpp             # Hooks: WorldScript, PlayerScript, CreatureScript, UnitScript
│   └── mod_dungeon_challenge_loader.cpp        # Entry point
├── CLAUDE.md                                   # This document
└── README.md                                   # User guide
```

### Core Classes

| Class/Struct | File | Purpose |
|--------------|------|---------|
| `DungeonChallengeMgr` | DungeonChallenge.h/cpp | Singleton manager: config, runs, affixes, leaderboard, snapshots, spell overrides |
| `ChallengeRun` | DungeonChallenge.h | State of an active run (timer, bosses, deaths, penalty) |
| `MapChallengeData` | DungeonChallenge.h | DataMap::Base for Map instances (run reference, non-mythic lock) |
| `CreatureChallengeData` | DungeonChallenge.h | DataMap::Base for Creatures (processed, originalHealth, damageMultiplier, affix) |
| `SpellOverrideEntry` | DungeonChallenge.h | Per-spell damage tuning via DB |
| `BossKillSnapshot` | DungeonChallenge.h | Detailed boss kill record for leaderboards |
| `DungeonInfo` | DungeonChallenge.h | Dungeon metadata (map, entrance, timer, boss count) |
| `AffixInfo` | DungeonChallenge.h | Affix definition (name, description, min difficulty) |
| `LeaderboardEntry` | DungeonChallenge.h | Leaderboard entry |
| `DungeonChallengePendingStore` | DungeonChallenge.h | In-memory pending challenges (NPC fallback path) |
| `npc_dungeon_challenge` | DungeonChallengeNpc.cpp | CreatureScript for the gossip NPC (fallback) |
| `DungeonChallengeWorldScript` | DungeonChallengeScripts.cpp | Config loading, startup, pending cleanup |
| `DungeonChallengePlayerScript` | DungeonChallengeScripts.cpp | Login, map change (solo+group), death, pre-teleport heroic switch (`OnPlayerBeforeTeleport`) |
| `DungeonChallengeCreatureScript` | DungeonChallengeScripts.cpp | Creature update (Call for Help, Immolation, DataMap processing) |
| `DungeonChallengeCreatureDeathScript` | DungeonChallengeScripts.cpp | Creature death (boss kill, affixes, non-mythic lock, snapshots) |
| `DungeonChallengeUnitScript` | DungeonChallengeScripts.cpp | Damage modification via UnitScript hooks |
| `DungeonChallengeTimerScript` | DungeonChallengeScripts.cpp | Timer display (AllMapScript) |

### Lua Scripts (AIO-based UI)

| File | Side | Purpose |
|------|------|---------|
| `lua_scripts/dungeon_challenge_server.lua` | Server | AIO server script: loads dungeon data from DB, registers AIO handlers for client requests (leaderboard, my runs, snapshots, start challenge), sends initial data on login via `AIO.AddOnInit`, handles GameObject gossip → opens client UI, **tracks active runs** and sends real-time updates (RunStart, BossKilled, DeathUpdate, RunCompleted, RunEnd) to client tracker via Eluna hooks, **runs a per-instance mob scanner** (1s `CreateLuaEvent`) that pushes `MobCounters` (pulled / spawns left / total) on change |
| `lua_scripts/dungeon_challenge_ui.lua` | Client | AIO client addon (sent to WoW client): creates a full UI frame with tabs (Dungeons, Leaderboard, My Runs, Records), dungeon/difficulty selection, confirm panel, **active run tracker** (timer, bosses, deaths, affixes, +2/+3 thresholds), **top-center mob counter HUD** (mobs pulled + total spawns left), slash commands `/dc`, `/dc tracker` and `/dc counters`. All UI is rendered as native WoW frames. |

**AIO Architecture**: The server script registers both client files via `AIO.AddAddon()`; nothing is sent at login, the window asks for the list when it first opens. The client creates WoW frames for the UI. Server-client communication uses `AIO.Msg():Add():Send()` pattern. The `dungeon_challenge_pending` DB table is still used for Lua→C++ challenge handoff.

### Design Patterns

1. **DataMap Pattern**: Custom data is attached to `Map` and `Creature` objects via `DataMap::Base`. `MapChallengeData` stores run reference and lock status. `CreatureChallengeData` stores processing status, original HP, damage multiplier, and affix.

2. **UnitScript Damage Hooks**: Damage scaling via `ModifyMeleeDamage()`, `ModifySpellDamageTaken()`, and `ModifyPeriodicDamageAurasTick()` hooks. The `extraDamageMultiplier` is stored in `CreatureChallengeData`.

3. **Spell Override System**: Per-spell damage tuning via DB table `dungeon_challenge_spell_override`. Map-specific or global overrides (modPct for direct, dotModPct for DoTs).

4. **Non-Mythic Lock**: If a creature dies before a challenge is active, the instance is locked as "non-challenge". Prevents exploits with partially cleared dungeons. The lock is silent (operator, 2026-10-03: no per-kill message); a player learns it only from the "This instance is locked!" reply when trying to start a challenge there.

5. **Lua ↔ C++ Communication**: The Lua GameObject UI writes pending challenge data (player_guid, map_id, difficulty) to the `dungeon_challenge_pending` characters DB table. The C++ `OnPlayerMapChanged` hook reads and deletes this entry when the player enters the dungeon. Stale entries are cleaned up on server startup.

6. **Snapshot-Based Records**: Each boss kill queues a detailed snapshot record per participant in the `dungeon_challenge_snapshot` table. Boss/player names use `CharacterDatabase.EscapeString`; the queue log does not confirm a committed row. Startup loads these records for lookup, not for restoring an active run.

7. **Mob Counter HUD**: A Lua-only feature (no C++ involved). The Lua server starts one repeating 1s `CreateLuaEvent` per challenge instance (on the RunStart map-change; stops itself when the instance is gone or empty). Counter semantics: **pulled** = alive hostile creatures with `IsInCombat()` within `PULL_SCAN_RANGE` (100y) of any participant, deduped by GUID — the grid search (`GetCreaturesInRange`) sees temp summons, so respawn copies, Lil' Bro splits, bosses and boss adds all count; **left/total** = alive / all DB-spawned mobs from `Map:GetCreatures()` (spawn-id store — temp summons excluded by design) using the same mob filter as the C++ affix pass (non-boss, non-critter, `unit_class != 0`, `faction != 35`). Total counts dead+alive store entries, so it stays stable across kills and grows only if lazily-loaded grids add spawns. Updates are sent via AIO `MobCounters` only when a value changes; the client renders a draggable top-center frame (`DCCounterFrame`, toggle `/dc counters`), shown on first update, hidden on RunCompleted/summary/RunEnd.

8. **Run-End Summary**: When a run ends (dungeon clear, or a death/wipe — see `ShouldEndRunOnDeath`), C++ enters `CHALLENGE_STATE_SUMMARY`, blocks the graveyard repop (`OnPlayerCanRepopAtGraveyard`), and writes a `dungeon_challenge_runend` row per participant. The client detects end-of-run (`UnitIsDeadOrGhost` / all bosses killed — this also catches environmental/affix deaths the Lua server's `ON_KILLED_BY_CREATURE` hook misses) and pulls the result via `RequestRunEnd`; the Lua server renders the AIO summary (boss splits + personal/global-best deltas) and, on the countdown reaching 0 or the **Leave** button (`RequestLeave`), teleports the player home + unbinds. A C++ `OnMapUpdate` fallback (`FallbackSeconds`) is the safety net.

### Data Flow

```
Server startup:
    AIO.AddAddon("dungeon_challenge_ui.lua") → client receives UI code
    AIO.AddOnInit() → on login, sends dungeon/affix/config data to client
    ↓
Player clicks Dungeon Challenge Stone (GameObject)
    ↓
Lua Server: OnGossipHello → GossipComplete → AIO.Handle(player, "ShowUI")
    ↓
Lua Client: ShowUI handler → MainFrame:Show() → ShowDungeonPanel()
    ↓
Client: Player selects dungeon + difficulty (all client-side, no server round-trips)
    ↓
Client: Clicks "START CHALLENGE" → AIO.Msg():Add("StartChallenge", mapId, diff):Send()
    ↓
Lua Server: StartChallenge handler
    ├─ Validation (group size ≤ 5, difficulty range)
    ├─ REPLACE INTO dungeon_challenge_pending — SYNCHRONOUS (CharDBQuery), so the
    │  row is committed before Teleport fires the C++ hook
    ├─ AIO.Handle(member, "ChallengeStarted", ...) for each group member
    └─ Teleport (solo or all group members)
    ↓
C++: OnPlayerBeforeTeleport() (PlayerScript hook, inside Player::TeleportTo)
    ├─ Destination is a challenge dungeon + pending row exists?
    ├─ Sets HEROIC before the instance is created: Group::SetDungeonDifficulty
    │  for groups (the GROUP difficulty decides the new instance), player
    │  difficulty for solo
    ├─ Maps without a heroic MapDifficulty entry (e.g. FL Akleia) are exempt
    │  and run their single difficulty
    └─ Raid-type maps (FL Conclave/Hoto/Nak'talim) are exempt too — instance
       creation uses RAID difficulty there, so they run their raid-normal set
       (a dungeon-difficulty bounce would loop forever; the safety net skips
       raids as well)
    ↓
C++: OnPlayerMapChanged() (PlayerScript hook)
    ├─ Check in-memory pending (NPC fallback) OR DB pending (Lua path)
    ├─ Check non-mythic lock (IsInstanceLocked)
    ├─ CreateChallengeRun() → ChallengeRun object + MapChallengeData link
    ├─ AssignAffixesToCreatures() → ~5% mobs get affixes + DataMap
    └─ StartRun() immediately (State = RUNNING)
    ↓
Dungeon running:
    ├─ OnAllCreatureUpdate() → ProcessCreature() via DataMap + Call for Help + Immolation tick
    ├─ ModifyMeleeDamage/ModifySpellDamageTaken → Damage via extraDamageMultiplier
    ├─ OnPlayerCreatureKill() → Boss kill + snapshot + affix on-death + non-mythic lock
    ├─ OnPlayerJustDied() → Death counter + penalty; on wipe → EndRunByDeath() (SUMMARY)
    └─ OnMapUpdate() → Timer display with penalty; SUMMARY-state fallback teleport
    ↓
Run ends (AllBossesKilled clear OR death/wipe)
    ├─ CompleteRun() / EndRunByDeath() → state = CHALLENGE_STATE_SUMMARY
    ├─ (clear) SaveBossKillSnapshot + SaveRunToLeaderboard + SaveHistory + DistributeRewards
    ├─ OnPlayerCanRepopAtGraveyard() → false (dead player stays in place)
    ├─ WriteRunEndSignal() → dungeon_challenge_runend (one row per participant)
    ↓
Client detects end-of-run → AIO RequestRunEnd → Lua ShowRunSummary (splits + best deltas)
    ├─ Summary countdown 0 OR "Leave" → AIO RequestLeave → Teleport home + UnbindAllInstances
    ├─ FailRunIfPlayerLeft()/HandleParticipantExit() → resurrect + RemoveChallengeRun when empty
    └─ OnDestroyInstance() → Cleanup (instance unloads / resets)
```

## Configuration

| Config Key | Default | Description |
|------------|---------|-------------|
| `DungeonChallenge.Enable` | 1 | Module on/off |
| `DungeonChallenge.AffixPercentage` | 15 | % of mobs with ALL available affixes |
| `DungeonChallenge.MaxDifficulty` | 100 | Maximum difficulty level (every 10 levels +1 affix) |
| `DungeonChallenge.HealthMultiplierPerLevel` | 15 | +HP% per level |
| `DungeonChallenge.DamageMultiplierPerLevel` | 8 | +DMG% per level (via UnitScript hooks) |
| `DungeonChallenge.TimerBaseMinutes` | 30 | Base timer (fallback) |
| `DungeonChallenge.LootBonusPerLevel` | 50000 | Gold bonus per level (copper) |
| `DungeonChallenge.NpcEntry` | 500000 | Creature entry of the NPC (fallback) |
| `DungeonChallenge.AnnounceOnLogin` | 1 | Login message |
| `DungeonChallenge.DeathPenaltySeconds` | 15 | Time penalty per death (seconds) |
| `DungeonChallenge.GameObjectEntry` | 500002 | GameObject entry for the Dungeon Challenge Stone |
| `DungeonChallenge.ParagonXPPerLevel` | 10 | Paragon XP per difficulty level (doubled if in time) |
| `DungeonChallenge.SummarySeconds` | 30 | Run-end summary / auto-leave countdown (seconds). |
| `DungeonChallenge.DeathEndsRunMode` | 0 | 0 = wipe ends run, 1 = any death. |
| `DungeonChallenge.FallbackSeconds` | 40 | Server safety teleport-home/reset if the client add-on is absent (must be > SummarySeconds) |

Keys added since 2026-10-16 (run credit, summons, Mythic+ round 2, start doors): `README.md` and `conf/*.conf.dist`.

## Scaling Formulas

```
HP Multiplier = 1.0 + (HealthMultiplierPerLevel/100 × Level)
  Level 1:  1.15x  |  Level 10: 2.50x  |  Level 50: 8.50x  |  Level 100: 16.00x

DMG Multiplier = 1.0 + (DamageMultiplierPerLevel/100 × Level)
  Via UnitScript hooks (ModifyMeleeDamage, ModifySpellDamageTaken, ModifyPeriodicDamageAurasTick)
  Stored in CreatureChallengeData::extraDamageMultiplier
  Level 1:  1.08x  |  Level 10: 1.80x  |  Level 50: 5.00x  |  Level 100: 9.00x

Spell Override: dungeon_challenge_spell_override table
  modPct = Direct Damage Modifier (-1 = no override)
  dotModPct = DoT Damage Modifier (-1 = no override)
  Map-specific or global (map_id = 0)

Gold Reward = LootBonusPerLevel × Level × (inTime ? 2 : 1)
  Level 10 in time: 100g  |  Level 10 over time: 50g

Paragon XP = ParagonXPPerLevel × Level × (inTime ? 2 : 1)
  Level 50 in time: 10 × 50 × 2 = 1000 XP
  Level 100 in time: 10 × 100 × 2 = 2000 XP

Timer penalty per death: +DeathPenaltySeconds (Default: 15s)
  Effective time = elapsedTime + penaltyTime
```

## Affix System

### Available Affixes

Every 10 levels adds +1 affix to the pool. Selected mobs receive ALL available affixes.

| ID | Name | Effect | Min Level | DBC Spell |
|----|------|--------|-----------|-----------|
| 1 | Call for Help | Calls allies within 30y when entering combat | 10 | 900060 (visual) |
| 2 | Speedy | +100% move speed, +10% attack speed | 20 | 900050 (full DBC) |
| 3 | Big Boy | +50% HP, increased size | 30 | 900056 (size DBC, HP C++) |
| 4 | Immolation Aura | Periodic fire damage = Level × 80 to players within 8y | 40 | 900051 (visual, damage C++) |
| 5 | CC Immunity | Immune to all crowd control | 50 | 900052 (full DBC) |
| 6 | Heavy Hits | +33% damage | 60 | 900058 (full DBC) |
| 7 | Lil' Bro | Splits 1→2→4 on death, -90% HP each tier | 70 | 900059 (visual, logic C++) |
| 8 | Damage Reduce | Allies within 30y take -25% damage | 80 | 900055 (visual, logic C++) |
| 9 | Bigger Boy | +50% HP, increased size, +10% damage | 90 | 900057 (size+dmg DBC, HP C++) |
| 10 | Hell Touched | +666 fire+shadow dmg on hit, -2% stats debuff per stack (10s, 10 stacks = -20%) | 100 | 900054 (visual) + 900053 (debuff) |

### DBC Spell IDs (created manually in Stoneharry spell editor)

| Spell ID | Name | Purpose |
|----------|------|---------|
| 900050 | Speedy | Aura on NPC: +100% move speed, +10% melee haste |
| 900051 | Immolation Aura | Aura on NPC: fire visual (damage in C++) |
| 900052 | CC Immunity | Aura on NPC: mechanic immunity (all CC) |
| 900053 | Hell Touched Aura | Debuff on player: -2% all stats per stack, 10s, stackable to 10 (-20% at full) |
| 900054 | Hell Touched | Aura on NPC: Hell Touched visual (stat effect neutralized to 0%) |
| 900055 | Damage Reduction Aura | Aura on NPC: Damage Reduction visual |
| 900056 | Big Boy | Aura on NPC: size increase |
| 900057 | Bigger Boy | Aura on NPC: size + damage increase |
| 900058 | Heavy Hits | Aura on NPC: +33% damage |
| 900059 | Lil Bro | Aura on NPC: Lil Bro visual |
| 900060 | Call for Help | Aura on NPC: Call for Help visual |

### Affix Assignment

1. Collect all living, non-boss, non-friendly creatures in the dungeon
2. Calculate count: `max(1, totalCreatures × affixPercentage / 100)` (default 10%)
3. Shuffle-and-pick: Random selection of which mobs get affixed
4. ALL affixes whose `minDifficulty ≤ current level` are assigned to each selected mob
5. Affixes are stored in `CreatureChallengeData::affixes` vector (DataMap)

### Affix Implementation Details

- **Call for Help**: C++ `OnAllCreatureUpdate()` → on enter combat, pull allies within 30y. DBC aura 900060 = visual only.
- **Speedy**: DBC aura 900050 handles everything (+100% speed, +10% haste). No C++.
- **Big Boy**: C++ `SetMaxHealth * 1.5`. DBC aura 900056 handles size increase.
- **Immolation**: C++ `OnAllCreatureUpdate()` → 2s tick, `EnvironmentalDamage(DAMAGE_FIRE, difficulty * 80)` within 8y. DBC aura 900051 = visual.
- **CC Immunity**: DBC aura 900052 handles all mechanic immunities. No C++.
- **Heavy Hits**: DBC aura 900058 handles +33% damage. No C++.
- **Lil' Bro**: C++ `OnPlayerCreatureKill()` → generation-based split (gen 0→2 copies gen 1, gen 1→2 copies gen 2, gen 2→stop). Total: 1+2+4=7 mobs. Only gen 0 drops loot. DBC aura 900059 = visual.
- **Damage Reduce**: C++ `ApplyAffixToCreature()` → sets incomingDamageReduction = 0.25 on allies within 30y; UnitScript reduces player→creature damage. DBC aura 900055 = visual.
- **Bigger Boy**: C++ `SetMaxHealth * 1.5`. DBC aura 900057 handles size + damage increase.
- **Hell Touched**: C++ UnitScript `ModifyMeleeDamage()`/`ModifySpellDamageTaken()` → EnvironmentalDamage(666) + CastSpell(900053 debuff). DBC aura 900054 = visual on NPC.

## Database Tables

### World DB

| Table | Purpose |
|-------|---------|
| `dungeon_challenge_dungeons` | Dungeon definitions (MapID, entrance, timer, bosses). Entrance coords mirror the `areatrigger_teleport` entrance rows — the same source the RDF teleport uses (`LFGMgr::LoadLFGDungeons` → `GetMapEntranceTrigger`). The seed SQL uses no `DROP TABLE` so an updater re-apply keeps later-added rows (e.g. FL dungeons). Both loaders (C++ and Lua) only read rows with `enabled = 1` — new dungeons can be staged disabled |
| `dungeon_challenge_spell_override` | Per-spell damage tuning (spellId, mapId, modPct, dotModPct) |
| `dungeon_challenge_boss_group` | Multi-mob encounters counted as ONE boss (creature_entry, map_id, group_id). C++ grants the boss credit when the LAST living group member dies; the Lua tracker is told by C++. Seeded: Malachar trio in FL Ak'Tazia (80260-80262 / 84260-84262) |
| `dungeon_challenge_boss` | (map_id = dungeon id, creature_entry, position, end_boss, name): boss list per dungeon; the rule where `dungeon_challenge_dungeons.listed_bosses` = 1 |
| `dungeon_challenge_door` | (map_id = dungeon id, gameobject_entry): doors opened for a run |
| `creature_template` (Entry 500000) | Challenge NPC (fallback) |
| `gameobject_template` (Entry 500002) | Dungeon Challenge Stone (primary interaction) |

### Characters DB

| Table | Purpose |
|-------|---------|
| `dungeon_challenge_leaderboard` | Leaderboard (top runs per dungeon/level) |
| `dungeon_challenge_history` | All runs of a player |
| `dungeon_challenge_best` | Aggregated best scores |
| `dungeon_challenge_snapshot` | Boss kill records (per boss, per participant) |
| `dungeon_challenge_pending` | Temporary: Lua→C++ challenge start handoff |
| `dungeon_challenge_runend` | Temporary: C++→Lua run-end signal (outcome, times, deaths, home coords) for the summary |

## IDs and Ranges

| Type | ID/Range | Usage |
|------|----------|-------|
| NPC Entry | 500000 | Dungeon Challenge NPC (fallback) |
| GameObject Entry | 500002 | Dungeon Challenge Stone (primary) |
| Gossip Actions | 1000-5999 | Menu navigation (Lua + C++) |
| Spells | 900050-900060 | Affix DBC spells (all affixes have a DBC aura) |
| Maps | 574-668 | WotLK 5-man dungeons |
| Maps | 738-748 | FL custom dungeons (standalone maps). Heroic-capable: 739/740/744/745/746/748 (twin-spawn masks; on 744/748 bosses exist ONLY in the heroic set). Single-difficulty: 747. Raid-type maps run at the forced `raid_difficulty`: 742 Conclave 10-player, 743 Hoto 25-player (its 10-player set is a broken low-level stub; "Big shark" demoted to trash via `32_fl_hoto_challenge_prep.sql`) — requires `Instance.IgnoreRaid = 1` (set 2026-07-18). 738 Nak'talim disabled (planned quest-chain unlock). Boss ranks curated via `ForgottenLand2.0/output/sql/31_fl_dungeon_challenge_bossranks.sql`. 740 Ak'Tazia = 2 encounters: the Malachar trio is grouped via `dungeon_challenge_boss_group` (operator-confirmed one encounter). 748 Yelma: the 38× entry 200145 "??????" blockers (HealthModifier 2300) are INTENTIONAL anti-skip walls — do not "fix" them |

## Code Conventions

- AzerothCore C++ standard (see share-public/CLAUDE.md)
- 4-space indentation, no tabs
- `UpperCamelCase` for classes and methods
- `_lowerCamelCase` for private members
- `UPPER_SNAKE_CASE` for enums/constants
- Lua: `local` variables, `camelCase` functions, `UPPER_SNAKE_CASE` constants
- Commit messages: Conventional Commits (feat/fix/docs)
- Language: English for all code, comments, and user-facing strings

## Mythic+ round 2 (2026-10-17): ideas 4-10 of the survey

Operator 2026-10-16: "ja die hören sich alle gut an" (survey: share-public
`forgotten-land/research/2026-10-10-dc-mythic-plus-survey.md` §3). Code in
`DungeonChallenge.cpp` / `DungeonChallengeScripts.cpp`; SQL in
`data/sql/db-world/01_dungeon_challenge_mythic_ideas.sql` and
`data/sql/db-characters/01_dungeon_challenge_mythic_ideas.sql` (idempotent).

| Idea | What | Where |
|---|---|---|
| 4 | Boss/trash health and damage factors per dungeon, on top of the level multipliers | world `dungeon_challenge_scale`; `GetCreatureHealthMultiplier` / `GetCreatureDamageMultiplier`; `CreatureChallengeData::healthMultiplier` (mob heals use it) |
| 5 | Affixes as data + weekly rotation | world `dungeon_challenge_affix` (fallback: the built-in 10); `kind` 0 mob / 1 run; `weekly` affixes turn like a wheel (`GetWeeklyAffixes`: pool by id, week w takes `WeeklyAffixCount` from w x count; week = Wednesday 00:00 UTC); a run fixes `ChallengeRun::affixes` at its start |
| 6 | Run affixes 11 Lightning Sphere (NPC 500100 `npc_dc_lightning_sphere`, map-summoned so it is scaled), 12 Entangling Roots (57095), 13 Enrage (55285); random explosions left out (too punishing per the survey) | `UpdateRunAffixes` (map update), `UpdateCreatureRunAffixes` (creature update) |
| 7 | Item rewards per level band, doubled in time; mail when the bags are full | world `dungeon_challenge_reward` (seed: Emblem of Frost 49426, 1 per started 10 levels) |
| 8 | Fight time per boss (first player hit to kill, reset on evade) | `UnitScript::OnDamage` / `OnUnitEnterEvadeMode`; characters `dungeon_challenge_snapshot.combat_time`; chat line, Lua records tab and run summary |
| 9 | Low-level dungeons lifted: trash to `uplift_level`, elites +1, bosses +2, WotLK base stats; spell damage x expected player health ratio with diminishing returns | `UpliftCreature`, `ScaleUpliftedSpellDamage`, `LoadExpectedPlayerHealth`; world `dungeon_challenge_boss_entry` (bosses below rank 3). Turtle Crescent Grove (802) enabled; Stormwind Vault 35, Karazhan Crypt 800, Hateforge Quarry 808, Gilneas City 815 staged `enabled = 0` until their boss lists are checked in a full clear |
| 10 | A running run survives a restart or an instance unload | characters `dungeon_challenge_active` (written at start, boss kill, death; deleted on every end); `TryRestoreRun` in `OnPlayerMapChanged` (participants only, `RestoreWindowMinutes`); the clock is absolute, so downtime counts. Lua rebuilds its tracker from the same row (`TryRestoreTracking`). `OnDestroyInstance` keeps the row on purpose |

This replaces the "no checkpoint resume" line of the fresh-attempt contract
above: an interrupted run now comes back when a participant re-enters its
instance; a fresh Start still unbinds and starts anew.

Commands (`.dchallenge`): `affixes [level]` (players), `status` (GM: run,
affixes, factors, last boss fight, the selected creature's level/boss/factors),
`reload`, `scale`, `week` (pin a rotation week, 0 = real), `force <11-13>`,
`start <map> <level>`, `forget` (drop the run from memory, keep its row), `way`
(mesh walk from the start to every listed boss: closed doors, unreachable
bosses; run it for every new dungeon) - the last six are admin tools for tests and tuning. Lua mirrors: `WEEKLY_AFFIX_COUNT`
and the rotation wheel in `dungeon_challenge_server.lua` (the UI lists only this
week's affixes; a pinned week reaches C++ runs, not the UI).

Bot scenarios: `tests/dc_mythic_affixes.tbs` (4, 5, 6a/6b), `dc_mythic_rewards.tbs`
(7, 8, Enrage), `dc_mythic_uplift.tbs` (9), `dc_mythic_restore.tbs` (10, via
`forget` + `relog`: the test bot module takes its bots out of instances at
shutdown, so a real restart is not bot-testable), `dc_npc_paging.tbs`.

The NPC's dungeon lists (start, leaderboard, records) page at 20 dungeons
(`DUNGEONS_PER_PAGE`): the core ASSERTs past 32 gossip options.

## Known Limitations / TODOs

1. **DBC Spells**: Affix spells 900050-900054 must be created manually in Stoneharry spell editor
2. **Boss Detection**: rank >= 3, world boss, the dungeon-boss flag, or a `dungeon_challenge_boss_entry` row (since 2026-10-17)
3. **Timer UI**: Active run tracker frame implemented via AIO (TrackerFrame). Shows timer, boss progress, deaths, affixes, +2/+3 thresholds. Toggle with `/dc tracker`. The top-center mob counter HUD (DCCounterFrame) toggles with `/dc counters`
4. **Prepared Statements**: Currently format-string-based queries → should use prepared statements
5. **Creature Scaling**: `GetCreatureBySpawnIdStore()` must be verified against correct API
6. **Run-end leave / interrupted retry**: Current run-end paths return participants home and use broad `UnbindAllInstances`; the C++ summary fallback covers stragglers. This does not prove fresh re-entry after an interruption: Lua tracking is process-local, RequestLeave needs a tracked exit destination, and same-map Start uses a near teleport. The accepted interruption contract is old run ended plus a fresh instance; selected-map/difficulty-only retry remains a separate unimplemented feature.
7. **Snapshot Reload**: Snapshots are loaded at startup but not periodically refreshed
8. **Lua CONFIG sync**: Config values are sent to client via AIO.AddOnInit on login (server-side config is authoritative)
9. **AIO Dependency**: Requires AIO framework (AIO.lua + dependencies) in server `lua_scripts/` folder


## Snapshot names (2026-10-05; live on the host since HOST8, 2026-10-08, MIG-081)

The record of the test before the release:

Exact boss/player-name escaping was locally accepted: full TU MSVC syntax, direct
native MySQL utf8mb4 four-case quote/plain proof, incremental linked worldserver,
guarded install/start, and one actual native PlayerKill of Xon'ta80205. Existing
solo test director TBOT00/account1434/GUID2451 only; native348 PASS7/0 in fresh
744 heroic instance8. Exactly one committed snapshot1 matched all14 source fields
and exact names, Queued participants1 once, Errors tail0, samePID35752/8085.
No client Start-button/fresh-re-entry, full dungeon/final boss or host crash closure
was tested. The quote/plain player controls used direct native API synthetic names.

All59 own Character/account/Paragon image tables, seven hashed Auth tables, DC and
updater data match the fresh baseline after precise owned cleanup. Original native
cleanup FAIL remains retained: headless login sets Auth.online but its destructor
skips the offline reset. A separate granted cleanup restored ONLY own account1434
online1->0 using full current account-column hash predicates/affected_rows1 and
removed the byte-matched scenario. Exactly one new empty unbound744 instance8
remains for the normal1800000ms unload; all137 old instances/other67protected
controls exact. No manual instance delete/reset/unload; no full instance equality
claim while that residual exists. All four cleanup leases released.

Retained pre-enqueue timestamp-log mistake and pre-write nonexistent group_instance
SELECT each caused zero writes in their failed phases. Actual core uses leader
player binds; no group_instance exists. Corrected continuations use distinct fresh
receipts, never a second gameplay enqueue. Source snapshot4112 product diff stays
unchanged; these are isolated documentation updates, not canonical fleet changes.

Durable sanitized evidence and source-qualified separate re-entry scope live in the
share-public vault under forgotten-land/runbooks/2026-10-05-dc-snapshot-restore-review.md.
Source publication, root vault integration and MIG081 host window belong to the
coordinator. No production deploy or lifecycle implementation is implied.
