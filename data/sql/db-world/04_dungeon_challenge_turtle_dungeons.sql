-- ============================================================================
-- mod-dungeon-challenge: the last five Turtle dungeons (Chris 2026-12-29: all
-- dungeons, wings as challenges of their own, a Turtle challenge's level 1 is
-- as hard as the heroic version). Idempotent.
--
-- The strength comes from mod-turtle-content's heroic versions (world_tier_*):
-- a run uses that version, so every factor here is 1. uplift_level only counts
-- on a server without them.
-- Stormwrought Ruins has two entrances with a locked gate between them and
-- thirteen bosses: two challenges, 10818 the castle, 20818 what lies below.
-- ============================================================================

DELETE FROM `dungeon_challenge_dungeons` WHERE `map_id` IN (816, 10818, 20818, 820, 822, 828);
INSERT INTO `dungeon_challenge_dungeons` (`map_id`, `name`, `entrance_x`, `entrance_y`, `entrance_z`, `entrance_o`, `timer_minutes`, `boss_count`, `raid_difficulty`, `enabled`, `category`, `picture`, `icon`, `listed_bosses`) VALUES
(816, 'Dragonmaw Retreat', -6105.44, -3629.89, 242.478, 3.235, 60, 10, 0, 1, 5, 'Interface\\Glues\\LoadingScreens\\LoadScreenDragonmaw', '', 1),
(10818, 'Stormwrought Ruins: Castle', -5636.5, -4392, 249.982, 1.571, 30, 5, 0, 1, 5, 'Interface\\Glues\\LoadingScreens\\LoadScreenBalor', '', 1),
(20818, 'Stormwrought Ruins: Caves and Temple', -6391.75, -3834, 218.569, 1.59, 50, 7, 0, 1, 5, 'Interface\\Glues\\LoadingScreens\\LoadScreenBalor', '', 1),
(820, 'Windhorn Canyon', -8025.66, -3510.34, 158.096, 0.485, 50, 7, 0, 1, 5, 'Interface\\Glues\\LoadingScreens\\LoadScreenWindhorn', '', 1),
(822, 'Frostmane Hollow', -7522.73, -3588.76, 199.981, 2.202, 30, 4, 0, 1, 5, 'Interface\\Glues\\LoadingScreens\\LoadScreenFrostmane', '', 1),
(828, 'The Black Morass (Turtle)', -2002.5, 6575.3, -154.9, 5.7, 50, 7, 0, 1, 5, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CavernsOfTime', 'Interface\\LFGFrame\\LFGIcon-CavernsOfTime', 1);

-- Two creatures at one position are one encounter: it counts when both are dead.
-- Position 0 = takes part as a boss (no affix), but does not count.
DELETE FROM `dungeon_challenge_boss` WHERE `map_id` IN (816, 10818, 20818, 820, 822, 828);
INSERT INTO `dungeon_challenge_boss` (`map_id`, `creature_entry`, `position`, `end_boss`, `name`) VALUES
(816, 930687, 1, 0, 'Gowlfang & Bogpaw Truthsay'),
(816, 930686, 1, 0, ''),
(816, 930688, 2, 0, 'Cavernweb Broodmother'),
(816, 930689, 3, 0, 'Web Master Torkon'),
(816, 930690, 4, 0, 'Slagfist Destroyer'),
(816, 930691, 5, 0, 'Halgan Redbrand'),
(816, 930692, 6, 0, 'Overlord Blackheart'),
(816, 930693, 7, 0, 'Garlok Flamekeeper'),
(816, 930673, 8, 0, 'Elder Hollowblood'),
(816, 930694, 9, 0, 'Searistrasz'),
(816, 930672, 10, 1, 'Zuluhed the Whacked'),
(10818, 930616, 1, 0, 'Dagar the Glutton'),
(10818, 930617, 2, 0, 'Oronok Torn-Heart'),
(10818, 930621, 3, 0, 'Librarian Theodorus'),
(10818, 930618, 4, 0, 'Duke Balor the IV'),
(10818, 930620, 5, 1, 'Chieftain Stormsong'),
(20818, 930619, 1, 0, 'Deathlord Tidebane'),
(20818, 930629, 2, 0, 'Subjugator Halthas Shadecrest'),
(20818, 930641, 3, 0, 'Mycellakos'),
(20818, 930638, 4, 0, 'Eldermaw the Primordial'),
(20818, 930642, 5, 0, 'Lady Drazare'),
(20818, 930647, 6, 0, 'Remains of the Innocent'),
(20818, 930650, 7, 1, 'Ighal''for & Mergothid'),
(20818, 930648, 7, 0, ''),
(820, 930741, 1, 0, 'Ahgk''tos the Pure'),
(820, 930742, 2, 0, 'Pathun Duskhide'),
(820, 930745, 3, 0, 'Ambassador Vortalus'),
(820, 930746, 4, 0, 'Walgan Bloodcaller'),
(820, 930743, 5, 0, 'Bonespeaker Narlgom'),
(820, 930723, 0, 0, ''),
(820, 930709, 6, 0, 'Prophet Stormhoof'),
(820, 930744, 7, 1, 'Chieftain Shalk Blackwind'),
(822, 930757, 1, 0, 'Kan''za the Seer'),
(822, 930714, 2, 0, 'Tan''sha the Sleek & Handler Oboka'),
(822, 930759, 2, 0, ''),
(822, 930713, 3, 0, 'Battlemaster Ubukaz'),
(822, 930758, 4, 1, 'Hailar the Frigid'),
(828, 930573, 1, 0, 'Chronar'),
(828, 930568, 2, 0, 'Epidamu'),
(828, 930567, 3, 0, 'Drifting Avatar of Sand'),
(828, 930574, 4, 0, 'Time-Lord Epochronos'),
(828, 930578, 5, 0, 'Rotmaw'),
(828, 930579, 6, 0, 'Mossheart'),
(828, 930580, 7, 1, 'Antnormi');

-- Gates whose key a group may not have: the ruins' key lies on the castle's
-- last boss, the reserve's key is a quest reward.
DELETE FROM `dungeon_challenge_door` WHERE `map_id` IN (816, 10818, 20818, 820, 822, 828);
INSERT INTO `dungeon_challenge_door` (`map_id`, `gameobject_entry`, `comment`) VALUES
(816, 940547, 'Lower Reserve Gate'),
(20818, 940512, 'Stormwrought Castle Gate');

DELETE FROM `dungeon_challenge_scale` WHERE `map_id` IN (816, 818, 820, 822, 828);
INSERT INTO `dungeon_challenge_scale` (`map_id`, `trash_health`, `trash_damage`, `boss_health`, `boss_damage`, `uplift_level`, `trash_melee`, `boss_melee`, `comment`) VALUES
(816, 1, 1, 1, 1, 80, 1, 1, 'Turtle Dragonmaw Retreat (levels 25-32)'),
(818, 1, 1, 1, 1, 80, 1, 1, 'Turtle Stormwrought Ruins (levels 33-38)'),
(820, 1, 1, 1, 1, 80, 1, 1, 'Turtle Windhorn Canyon (levels 24-29)'),
(822, 1, 1, 1, 1, 80, 1, 1, 'Turtle Frostmane Hollow (levels 14-16)'),
(828, 1, 1, 1, 1, 80, 1, 1, 'Turtle Black Morass (levels 60-62)');

-- ----------------------------------------------------------------------------
-- The five older Turtle rows. Their time limits were set before level 1 was as
-- hard as the heroic version, and two bosses did not count: High Priestess
-- A'lathea and Corrosis. Both dungeons are listed now, like the new ones.
-- ----------------------------------------------------------------------------

UPDATE `dungeon_challenge_dungeons` SET `timer_minutes` = 35 WHERE `map_id` = 800;
UPDATE `dungeon_challenge_dungeons` SET `timer_minutes` = 50, `boss_count` = 5, `listed_bosses` = 1 WHERE `map_id` = 802;
UPDATE `dungeon_challenge_dungeons` SET `timer_minutes` = 45, `boss_count` = 5, `listed_bosses` = 1 WHERE `map_id` = 808;
UPDATE `dungeon_challenge_dungeons` SET `timer_minutes` = 45 WHERE `map_id` = 815;

DELETE FROM `dungeon_challenge_boss` WHERE `map_id` IN (802, 808);
INSERT INTO `dungeon_challenge_boss` (`map_id`, `creature_entry`, `position`, `end_boss`, `name`) VALUES
(802, 930036, 1, 0, 'Grovetender Engryss'),
(802, 930038, 2, 0, 'Keeper Ranathos'),
(802, 930037, 3, 0, 'High Priestess A''lathea'),
(802, 930040, 4, 0, 'Fenektis the Deceiver'),
(802, 930039, 5, 1, 'Master Raxxieth'),
(808, 930097, 1, 0, 'Engineer Figgles'),
(808, 930096, 2, 0, 'High Foreman Bargul Blackhammer'),
(808, 930100, 3, 0, 'Corrosis'),
(808, 930095, 4, 0, 'Hatereaver Annihilator'),
(808, 930098, 5, 1, 'Har''gesh Doomcaller');

-- Karazhan Crypt's last boss is Alarus, whom the rune event calls. The window
-- showed the event's invisible helper instead.
DELETE FROM `dungeon_challenge_boss` WHERE `map_id` = 800 AND `creature_entry` IN (930016, 930019);
INSERT INTO `dungeon_challenge_boss` (`map_id`, `creature_entry`, `position`, `end_boss`, `name`) VALUES
(800, 930016, 7, 1, 'Alarus');
