#include "DungeonChallenge.h"
#include "ScriptedGossip.h"
#include "Group.h"
#include "MapMgr.h"

// ============================================================================
// Gossip Menu IDs
// ============================================================================

enum DungeonChallengeGossip
{
    // Main Menu Actions
    GOSSIP_ACTION_MAIN_MENU         = 1000,
    GOSSIP_ACTION_SELECT_DUNGEON    = 1100,
    GOSSIP_ACTION_SELECT_DIFFICULTY = 1200,
    GOSSIP_ACTION_START_RUN         = 1300,
    GOSSIP_ACTION_LEADERBOARD       = 1400,
    GOSSIP_ACTION_MY_RUNS           = 1500,
    GOSSIP_ACTION_CURRENT_RUN_INFO  = 1600,
    GOSSIP_ACTION_ABANDON_RUN       = 1700,
    GOSSIP_ACTION_LEADERBOARD_DUNGEON = 1800,
    GOSSIP_ACTION_BUY_KEYSTONE      = 1900,
    GOSSIP_ACTION_SNAPSHOTS         = 1950,
    GOSSIP_ACTION_SNAPSHOT_DUNGEON  = 1960,

    // Offsets
    GOSSIP_DUNGEON_OFFSET           = 2000,
    GOSSIP_DIFFICULTY_OFFSET        = 3000,
    GOSSIP_LEADERBOARD_OFFSET       = 4000,
    GOSSIP_SNAPSHOT_OFFSET          = 5000,

    // Page of a dungeon list: offset + page number
    GOSSIP_DUNGEON_PAGE_OFFSET      = 6000,
    GOSSIP_LEADERBOARD_PAGE_OFFSET  = 6100,
    GOSSIP_SNAPSHOT_PAGE_OFFSET     = 6200,
    GOSSIP_PAGE_OFFSET_END          = 6300,
};

// A gossip menu holds at most GOSSIP_MAX_MENU_ITEMS (32) options and the core
// ASSERTs past that (GossipDef.cpp). The dungeon lists grow with every dungeon
// and delve, so they page: this many dungeons per page, plus up to three
// navigation options.
constexpr uint32 DUNGEONS_PER_PAGE = 20;

// ============================================================================
// Player Selection State (temporary, per-session)
// ============================================================================

struct PlayerChallengeSelection
{
    uint32 selectedDungeonId;
    uint32 selectedDifficulty;
    std::string selectedDungeonName;
};

static std::unordered_map<ObjectGuid, PlayerChallengeSelection> _playerSelections;

// ============================================================================
// NPC Script: npc_dungeon_challenge
// ============================================================================

class npc_dungeon_challenge : public CreatureScript
{
public:
    npc_dungeon_challenge() : CreatureScript("npc_dungeon_challenge") { }

    bool OnGossipHello(Player* player, Creature* creature) override
    {
        if (!sDungeonChallengeMgr->IsEnabled())
        {
            player->PlayerTalkClass->SendCloseGossip();
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r The module is currently disabled.");
            return true;
        }

        ShowMainMenu(player, creature);
        return true;
    }

    bool OnGossipSelect(Player* player, Creature* creature, uint32 sender, uint32 action) override
    {
        player->PlayerTalkClass->ClearMenus();

        // A page of one of the dungeon lists
        if (action >= GOSSIP_DUNGEON_PAGE_OFFSET && action < GOSSIP_PAGE_OFFSET_END)
        {
            if (action >= GOSSIP_SNAPSHOT_PAGE_OFFSET)
                ShowSnapshotMenu(player, creature, action - GOSSIP_SNAPSHOT_PAGE_OFFSET);
            else if (action >= GOSSIP_LEADERBOARD_PAGE_OFFSET)
                ShowLeaderboardMenu(player, creature, action - GOSSIP_LEADERBOARD_PAGE_OFFSET);
            else
                ShowDungeonMenu(player, creature, action - GOSSIP_DUNGEON_PAGE_OFFSET);
            return true;
        }

        // Dungeon Selection
        if (action >= GOSSIP_DUNGEON_OFFSET && action < GOSSIP_DIFFICULTY_OFFSET)
        {
            uint32 dungeonIndex = action - GOSSIP_DUNGEON_OFFSET;
            auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
            if (dungeonIndex < dungeons.size())
            {
                auto& sel = _playerSelections[player->GetGUID()];
                sel.selectedDungeonId = dungeons[dungeonIndex].dungeonId;
                sel.selectedDungeonName = dungeons[dungeonIndex].name;
                ShowDifficultyMenu(player, creature);
            }
            return true;
        }

        // Difficulty Selection
        if (action >= GOSSIP_DIFFICULTY_OFFSET && action < GOSSIP_LEADERBOARD_OFFSET)
        {
            uint32 difficulty = action - GOSSIP_DIFFICULTY_OFFSET;
            auto& sel = _playerSelections[player->GetGUID()];
            sel.selectedDifficulty = difficulty;
            ShowConfirmMenu(player, creature);
            return true;
        }

        // Leaderboard Dungeon Selection
        if (action >= GOSSIP_LEADERBOARD_OFFSET && action < GOSSIP_SNAPSHOT_OFFSET)
        {
            uint32 dungeonIndex = action - GOSSIP_LEADERBOARD_OFFSET;
            auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
            if (dungeonIndex < dungeons.size())
                ShowLeaderboardForDungeon(player, creature, dungeons[dungeonIndex].dungeonId,
                    dungeons[dungeonIndex].name);
            return true;
        }

        // Snapshot Dungeon Selection
        if (action >= GOSSIP_SNAPSHOT_OFFSET && action < GOSSIP_DUNGEON_PAGE_OFFSET)
        {
            uint32 dungeonIndex = action - GOSSIP_SNAPSHOT_OFFSET;
            auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
            if (dungeonIndex < dungeons.size())
                ShowSnapshotsForDungeon(player, creature, dungeons[dungeonIndex].dungeonId,
                    dungeons[dungeonIndex].name);
            return true;
        }

        switch (action)
        {
            case GOSSIP_ACTION_MAIN_MENU:
                ShowMainMenu(player, creature);
                break;

            case GOSSIP_ACTION_SELECT_DUNGEON:
                ShowDungeonMenu(player, creature);
                break;

            case GOSSIP_ACTION_SELECT_DIFFICULTY:
                ShowDifficultyMenu(player, creature);
                break;

            case GOSSIP_ACTION_START_RUN:
                StartChallengeRun(player, creature);
                break;

            case GOSSIP_ACTION_LEADERBOARD:
                ShowLeaderboardMenu(player, creature);
                break;

            case GOSSIP_ACTION_MY_RUNS:
                ShowMyRuns(player, creature);
                break;

            case GOSSIP_ACTION_CURRENT_RUN_INFO:
                ShowCurrentRunInfo(player, creature);
                break;

            case GOSSIP_ACTION_ABANDON_RUN:
                AbandonCurrentRun(player, creature);
                break;

            case GOSSIP_ACTION_SNAPSHOTS:
                ShowSnapshotMenu(player, creature);
                break;

            default:
                ShowMainMenu(player, creature);
                break;
        }

        return true;
    }

private:
    // ========================================================================
    // Menu Builders
    // ========================================================================

    void ShowMainMenu(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->ClearMenus();

        AddGossipItemFor(player, GOSSIP_ICON_BATTLE, "|TInterface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster:30:30|t Start Dungeon Challenge",
            GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_SELECT_DUNGEON);

        AddGossipItemFor(player, GOSSIP_ICON_TABARD, "|TInterface\\Icons\\INV_Misc_Trophy_Argent:30:30|t Leaderboard",
            GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_LEADERBOARD);

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "|TInterface\\Icons\\Achievement_BG_KillXEnemies_GeneralsRoom:30:30|t My Best Runs",
            GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_MY_RUNS);

        // Snapshots menu
        AddGossipItemFor(player, GOSSIP_ICON_INTERACT_1, "|TInterface\\Icons\\INV_Misc_Book_09:30:30|t Boss Kill Records",
            GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_SNAPSHOTS);

        // Show current run info if active
        if (player->GetMap() && player->GetMap()->IsDungeon())
        {
            ChallengeRun* run = sDungeonChallengeMgr->GetChallengeRun(player->GetInstanceId());
            if (run && (run->state == CHALLENGE_STATE_RUNNING || run->state == CHALLENGE_STATE_PREPARING
                || run->state == CHALLENGE_STATE_COUNTDOWN))
            {
                AddGossipItemFor(player, GOSSIP_ICON_DOT, "|cff00ff00[ACTIVE]|r Current Run - Info",
                    GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_CURRENT_RUN_INFO);
                AddGossipItemFor(player, GOSSIP_ICON_DOT, "|cffff0000[CANCEL]|r Abandon Current Run",
                    GOSSIP_ACTION_MAIN_MENU, GOSSIP_ACTION_ABANDON_RUN);
            }
        }

        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    // The [first, last) dungeon indexes of a page, clamped to the last page.
    static std::pair<uint32, uint32> PageRange(uint32& page)
    {
        uint32 count = uint32(sDungeonChallengeMgr->GetAllDungeons().size());
        uint32 pages = std::max(1u, (count + DUNGEONS_PER_PAGE - 1) / DUNGEONS_PER_PAGE);
        page = std::min(page, pages - 1);
        uint32 first = page * DUNGEONS_PER_PAGE;
        return { first, std::min(count, first + DUNGEONS_PER_PAGE) };
    }

    // "Previous page" / "Next page" options of a paged dungeon list.
    static void AddPageOptions(Player* player, uint32 sender, uint32 pageOffset, uint32 page, uint32 last)
    {
        if (page > 0)
            AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Previous page", sender, pageOffset + page - 1);
        if (last < sDungeonChallengeMgr->GetAllDungeons().size())
            AddGossipItemFor(player, GOSSIP_ICON_CHAT, "Next page >>", sender, pageOffset + page + 1);
    }

    void ShowDungeonMenu(Player* player, Creature* creature, uint32 page = 0)
    {
        player->PlayerTalkClass->ClearMenus();

        auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
        auto [first, last] = PageRange(page);
        for (uint32 i = first; i < last; ++i)
        {
            std::string label = fmt::format("|TInterface\\Icons\\Spell_Shadow_SummonVoidwalker:20:20|t {} (Timer: {} Min)",
                dungeons[i].name, dungeons[i].timerMinutes);
            AddGossipItemFor(player, GOSSIP_ICON_BATTLE, label,
                GOSSIP_ACTION_SELECT_DUNGEON, GOSSIP_DUNGEON_OFFSET + i);
        }

        AddPageOptions(player, GOSSIP_ACTION_SELECT_DUNGEON, GOSSIP_DUNGEON_PAGE_OFFSET, page, last);
        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_SELECT_DUNGEON, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void ShowDifficultyMenu(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->ClearMenus();

        auto it = _playerSelections.find(player->GetGUID());
        if (it == _playerSelections.end())
        {
            ShowMainMenu(player, creature);
            return;
        }

        uint32 maxDiff = sDungeonChallengeMgr->GetMaxDifficulty();

        // A gossip menu holds at most GOSSIP_MAX_MENU_ITEMS (32) options and the
        // core ASSERTs past that (GossipDef.cpp:44): listing all 100 levels
        // crashed the worldserver. Above 30 levels the list steps - level 1,
        // then every `stride`-th level - so it stays at 31 levels plus "Back".
        // The stone's Lua UI still offers every level.
        uint32 const stride = std::max(1u, (maxDiff + 29) / 30);
        for (uint32 d = 1; d <= maxDiff; d = (d == 1 && stride > 1) ? stride : d + stride)
        {
            float hpMult = sDungeonChallengeMgr->GetHealthMultiplier(d);
            float dmgMult = sDungeonChallengeMgr->GetDamageMultiplier(d);
            auto affixes = sDungeonChallengeMgr->GetAffixesForDifficulty(d);

            std::string color;
            if (d <= 5)       color = "|cff00ff00"; // green
            else if (d <= 10) color = "|cffffff00"; // yellow
            else if (d <= 15) color = "|cffff8000"; // orange
            else              color = "|cffff0000"; // red

            std::string label = fmt::format("{0}Level {1}|r  |cffaaaaaa(HP: x{2:.1f}, DMG: x{3:.1f}, Affixes: {4})|r",
                color, d, hpMult, dmgMult, affixes.size());

            AddGossipItemFor(player, GOSSIP_ICON_BATTLE, label,
                GOSSIP_ACTION_SELECT_DIFFICULTY, GOSSIP_DIFFICULTY_OFFSET + d);
        }

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_SELECT_DIFFICULTY, GOSSIP_ACTION_SELECT_DUNGEON);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void ShowConfirmMenu(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->ClearMenus();

        auto it = _playerSelections.find(player->GetGUID());
        if (it == _playerSelections.end())
        {
            ShowMainMenu(player, creature);
            return;
        }

        auto& sel = it->second;
        float hpMult = sDungeonChallengeMgr->GetHealthMultiplier(sel.selectedDifficulty);
        float dmgMult = sDungeonChallengeMgr->GetDamageMultiplier(sel.selectedDifficulty);
        auto affixes = sDungeonChallengeMgr->GetAffixesForDifficulty(sel.selectedDifficulty);
        uint32 timer = sDungeonChallengeMgr->GetTimerForDungeon(sel.selectedDungeonId);

        // Build affix description
        std::string affixStr;
        for (auto affix : affixes)
        {
            AffixInfo const* info = sDungeonChallengeMgr->GetAffixInfo(affix);
            if (info)
            {
                if (!affixStr.empty())
                    affixStr += ", ";
                affixStr += info->name;
            }
        }
        if (affixStr.empty())
            affixStr = "None";

        std::string confirmText = fmt::format(
            "|cff00ff00Confirm:|r\n\n"
            "Dungeon: |cffff8000{}|r\n"
            "Level: |cffff8000{}|r\n"
            "HP: |cffff0000x{:.1f}|r\n"
            "Damage: |cffff0000x{:.1f}|r\n"
            "Timer: |cffffff00{} minutes|r\n"
            "Death Penalty: |cffff0000+{}s per death|r\n"
            "Affixes: |cffff8000{}|r\n\n"
            "About {}% of the enemies carry the affixes.",
            sel.selectedDungeonName, sel.selectedDifficulty, hpMult, dmgMult,
            timer / 60, sDungeonChallengeMgr->GetDeathPenalty(), affixStr, sDungeonChallengeMgr->GetAffixPercentage());

        ChatHandler(player->GetSession()).SendSysMessage(confirmText);

        AddGossipItemFor(player, GOSSIP_ICON_BATTLE,
            "|TInterface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster:30:30|t |cff00ff00GO! Start Challenge!|r",
            GOSSIP_ACTION_START_RUN, GOSSIP_ACTION_START_RUN);

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Change Difficulty",
            GOSSIP_ACTION_START_RUN, GOSSIP_ACTION_SELECT_DIFFICULTY);

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Change Dungeon",
            GOSSIP_ACTION_START_RUN, GOSSIP_ACTION_SELECT_DUNGEON);

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Main Menu",
            GOSSIP_ACTION_START_RUN, GOSSIP_ACTION_MAIN_MENU);

        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    // ========================================================================
    // Run Start
    // ========================================================================

    void StartChallengeRun(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->SendCloseGossip();

        auto it = _playerSelections.find(player->GetGUID());
        if (it == _playerSelections.end())
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r Error: No selection found. Please select again.");
            return;
        }

        auto& sel = it->second;

        // Validation: Group must be max 5 man (if in group)
        Group* group = player->GetGroup();
        if (group && group->GetMembersCount() > 5)
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r Maximum of 5 players allowed!");
            return;
        }

        // Get dungeon info
        DungeonInfo const* dungeonInfo = sDungeonChallengeMgr->GetDungeonInfo(sel.selectedDungeonId);
        if (!dungeonInfo)
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r Dungeon not found!");
            return;
        }

        // Force heroic difficulty for challenge runs
        if (group)
            group->SetDungeonDifficulty(DUNGEON_DIFFICULTY_HEROIC);
        else
            player->SetDungeonDifficulty(DUNGEON_DIFFICULTY_HEROIC);
        player->SendDungeonDifficulty(group != nullptr);
        uint32 const mapId = dungeonInfo->GetMapId();
        sDungeonChallengeMgr->ReleaseOldInstances(player, mapId);

        ChallengeStartScope const noRequirements(mapId);

        // Announce and teleport
        if (group)
        {
            for (GroupReference* ref = group->GetFirstMember(); ref; ref = ref->next())
            {
                if (Player* member = ref->GetSource())
                {
                    ChatHandler(member->GetSession()).PSendSysMessage(
                        "|cff00ff00[Dungeon Challenge]|r |cffff8000{}|r started a challenge: "
                        "|cff00ff00{}|r at Level |cffff8000{}|r! Teleporting...",
                        player->GetName(), dungeonInfo->name, sel.selectedDifficulty);
                    member->TeleportTo(mapId,
                        dungeonInfo->entranceX, dungeonInfo->entranceY,
                        dungeonInfo->entranceZ, dungeonInfo->entranceO);
                }
            }
        }
        else
        {
            // Solo mode
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cff00ff00[Dungeon Challenge]|r Challenge started: "
                "|cff00ff00{}|r at Level |cffff8000{}|r! Teleporting...",
                dungeonInfo->name, sel.selectedDifficulty);
            player->TeleportTo(mapId,
                dungeonInfo->entranceX, dungeonInfo->entranceY,
                dungeonInfo->entranceZ, dungeonInfo->entranceO);
        }

        // Store pending challenge info (will be picked up by OnPlayerMapChanged)
        sDungeonChallengePending->AddPending(player->GetGUID(),
            sel.selectedDungeonId, sel.selectedDifficulty);

        // Clean up selection
        _playerSelections.erase(player->GetGUID());
    }

    // ========================================================================
    // Leaderboard
    // ========================================================================

    void ShowLeaderboardMenu(Player* player, Creature* creature, uint32 page = 0)
    {
        player->PlayerTalkClass->ClearMenus();

        auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
        auto [first, last] = PageRange(page);
        for (uint32 i = first; i < last; ++i)
        {
            AddGossipItemFor(player, GOSSIP_ICON_TABARD, dungeons[i].name,
                GOSSIP_ACTION_LEADERBOARD, GOSSIP_LEADERBOARD_OFFSET + i);
        }

        AddPageOptions(player, GOSSIP_ACTION_LEADERBOARD, GOSSIP_LEADERBOARD_PAGE_OFFSET, page, last);
        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_LEADERBOARD, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void ShowLeaderboardForDungeon(Player* player, Creature* creature, uint32 dungeonId, std::string const& dungeonName)
    {
        player->PlayerTalkClass->ClearMenus();

        auto entries = sDungeonChallengeMgr->GetLeaderboard(dungeonId, 0, 10);

        ChatHandler(player->GetSession()).PSendSysMessage(
            "|cff00ff00[Dungeon Challenge]|r Leaderboard: |cffff8000{}|r", dungeonName);

        if (entries.empty())
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "  No entries yet.");
        }
        else
        {
            for (auto const& entry : entries)
            {
                uint32 min = entry.completionTime / 60;
                uint32 sec = entry.completionTime % 60;
                ChatHandler(player->GetSession()).PSendSysMessage(
                    "  |cffffcc00#{}|r Level |cffff8000{}|r - |cff00ff00{}:{:02}|r by |cff69ccf0{}|r ({} deaths)",
                    entry.rank, entry.difficulty, min, sec, entry.leaderName, entry.deathCount);
            }
        }

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back to Leaderboard",
            GOSSIP_ACTION_LEADERBOARD_DUNGEON, GOSSIP_ACTION_LEADERBOARD);
        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Main Menu",
            GOSSIP_ACTION_LEADERBOARD_DUNGEON, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void ShowMyRuns(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->ClearMenus();

        auto entries = sDungeonChallengeMgr->GetPlayerBestRuns(player->GetGUID(), 10);

        ChatHandler(player->GetSession()).PSendSysMessage(
            "|cff00ff00[Dungeon Challenge]|r Your best runs:");

        if (entries.empty())
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "  No completed challenges yet.");
        }
        else
        {
            for (auto const& entry : entries)
            {
                DungeonInfo const* info = sDungeonChallengeMgr->GetDungeonInfo(entry.dungeonId);
                std::string dungeonName = info ? info->name : "Unknown";
                uint32 min = entry.completionTime / 60;
                uint32 sec = entry.completionTime % 60;
                ChatHandler(player->GetSession()).PSendSysMessage(
                    "  |cffff8000{}|r Level |cffff8000{}|r - |cff00ff00{}:{:02}|r ({} deaths)",
                    dungeonName, entry.difficulty, min, sec, entry.deathCount);
            }
        }

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_MY_RUNS, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    // ========================================================================
    // Snapshots (Boss Kill Records)
    // ========================================================================

    void ShowSnapshotMenu(Player* player, Creature* creature, uint32 page = 0)
    {
        player->PlayerTalkClass->ClearMenus();

        auto const& dungeons = sDungeonChallengeMgr->GetAllDungeons();
        auto [first, last] = PageRange(page);
        for (uint32 i = first; i < last; ++i)
        {
            AddGossipItemFor(player, GOSSIP_ICON_INTERACT_1, dungeons[i].name,
                GOSSIP_ACTION_SNAPSHOTS, GOSSIP_SNAPSHOT_OFFSET + i);
        }

        AddPageOptions(player, GOSSIP_ACTION_SNAPSHOTS, GOSSIP_SNAPSHOT_PAGE_OFFSET, page, last);
        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_SNAPSHOTS, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void ShowSnapshotsForDungeon(Player* player, Creature* creature, uint32 dungeonId, std::string const& dungeonName)
    {
        player->PlayerTalkClass->ClearMenus();

        auto snapshots = sDungeonChallengeMgr->GetSnapshotsForDungeon(dungeonId, 0, 20);

        ChatHandler(player->GetSession()).PSendSysMessage(
            "|cff00ff00[Dungeon Challenge]|r Boss Kill Records: |cffff8000{}|r", dungeonName);

        if (snapshots.empty())
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "  No records yet.");
        }
        else
        {
            for (auto const& snap : snapshots)
            {
                uint32 min = snap.snapTime / 60;
                uint32 sec = snap.snapTime % 60;
                std::string finalStr = snap.isFinalBoss ? " |cff00ff00[FINAL BOSS]|r" : "";
                std::string rewardStr = snap.rewarded ? " |cffffcc00[REWARDED]|r" : "";

                ChatHandler(player->GetSession()).PSendSysMessage(
                    "  Level |cffff8000{}|r - |cffff8000{}|r at {}:{:02} | "
                    "{} deaths (+{}s) | {} {}{}",
                    snap.difficulty, snap.creatureName, min, sec,
                    snap.deaths, snap.penaltyTime, snap.playerName,
                    finalStr, rewardStr);
            }
        }

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_SNAPSHOT_DUNGEON, GOSSIP_ACTION_SNAPSHOTS);
        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Main Menu",
            GOSSIP_ACTION_SNAPSHOT_DUNGEON, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    // ========================================================================
    // Current Run Info & Abandon
    // ========================================================================

    void ShowCurrentRunInfo(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->ClearMenus();

        ChallengeRun* run = sDungeonChallengeMgr->GetChallengeRun(player->GetInstanceId());
        if (!run)
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r No active run found.");
            AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
                GOSSIP_ACTION_CURRENT_RUN_INFO, GOSSIP_ACTION_MAIN_MENU);
            SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
            return;
        }

        DungeonInfo const* info = sDungeonChallengeMgr->GetDungeonInfo(run->dungeonId);
        std::string dungeonName = info ? info->name : "Unknown";

        std::string stateStr;
        switch (run->state)
        {
            case CHALLENGE_STATE_PREPARING: stateStr = "|cffffff00Preparing (use Keystone!)|r"; break;
            case CHALLENGE_STATE_COUNTDOWN: stateStr = fmt::format("|cffff8000Countdown ({}s)|r", run->countdownTimer); break;
            case CHALLENGE_STATE_RUNNING:   stateStr = "|cff00ff00Running|r"; break;
            default:                        stateStr = "Unknown"; break;
        }

        uint32 effectiveElapsed = run->GetEffectiveElapsed();
        uint32 remaining = run->timerDuration > effectiveElapsed ? run->timerDuration - effectiveElapsed : 0;

        ChatHandler(player->GetSession()).PSendSysMessage(
            "|cff00ff00[Dungeon Challenge]|r Current Run:\n"
            "  Status: {}\n"
            "  Dungeon: |cffff8000{}|r\n"
            "  Level: |cffff8000{}|r\n"
            "  Bosses: |cff00ff00{}/{}|r\n"
            "  Deaths: |cffff0000{}|r (Penalty: +{}s)\n"
            "  Remaining: |cffffff00{}:{:02}|r",
            stateStr, dungeonName, run->difficulty, run->bossesKilled, run->totalBosses,
            run->deathCount, run->penaltyTime, remaining / 60, remaining % 60);

        AddGossipItemFor(player, GOSSIP_ICON_CHAT, "<< Back",
            GOSSIP_ACTION_CURRENT_RUN_INFO, GOSSIP_ACTION_MAIN_MENU);
        SendGossipMenuFor(player, creature->GetEntry(), creature->GetGUID());
    }

    void AbandonCurrentRun(Player* player, Creature* creature)
    {
        player->PlayerTalkClass->SendCloseGossip();

        ChallengeRun* run = sDungeonChallengeMgr->GetChallengeRun(player->GetInstanceId());
        if (!run)
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r No active run found.");
            return;
        }

        // Only leader can abandon
        if (run->leaderGuid != player->GetGUID())
        {
            ChatHandler(player->GetSession()).PSendSysMessage(
                "|cffff0000[Dungeon Challenge]|r Only the group leader can abandon the run!");
            return;
        }

        run->state = CHALLENGE_STATE_ABANDONED;
        sDungeonChallengeMgr->DeleteActiveRun(run->instanceId);

        // Notify all participants
        for (auto const& guid : run->participants)
        {
            if (Player* member = ObjectAccessor::FindPlayer(guid))
            {
                ChatHandler(member->GetSession()).PSendSysMessage(
                    "|cffff0000[Dungeon Challenge]|r The run has been abandoned by the group leader.");
            }
        }

        sDungeonChallengeMgr->RemoveChallengeRun(player->GetInstanceId());
    }
};

// ============================================================================
// Registration
// ============================================================================

void AddSC_npc_dungeon_challenge()
{
    new npc_dungeon_challenge();
}
