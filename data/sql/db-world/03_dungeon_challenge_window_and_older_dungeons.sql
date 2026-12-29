-- ============================================================================
-- mod-dungeon-challenge: categories, pictures and boss names for the window,
-- several challenges on one map, and the Burning Crusade and Classic dungeons
-- (Chris 2026-12-29: "2. alle dungeons"). Idempotent.
--
-- `map_id` in this module's tables is a DUNGEON id: the map id, plus 10000 per
-- wing. 34 = the whole map 34, 10189 = the first wing of map 189, 20189 = its
-- second. dungeon_challenge_spell_override alone holds a real map id.
-- ============================================================================

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_dungeons' AND `COLUMN_NAME` = 'category') = 0,
    'ALTER TABLE `dungeon_challenge_dungeons` ADD COLUMN `category` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT ''1 Wrath, 2 Burning Crusade, 3 Classic, 4 Forgotten Land, 5 Turtle, 6 Delve''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_dungeons' AND `COLUMN_NAME` = 'picture') = 0,
    'ALTER TABLE `dungeon_challenge_dungeons` ADD COLUMN `picture` VARCHAR(100) NOT NULL DEFAULT '''' COMMENT ''client texture of the detail page''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_dungeons' AND `COLUMN_NAME` = 'icon') = 0,
    'ALTER TABLE `dungeon_challenge_dungeons` ADD COLUMN `icon` VARCHAR(100) NOT NULL DEFAULT '''' COMMENT ''client texture of the list row; empty = cut out of the picture''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_dungeons' AND `COLUMN_NAME` = 'listed_bosses') = 0,
    'ALTER TABLE `dungeon_challenge_dungeons` ADD COLUMN `listed_bosses` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT ''1 = exactly the bosses of dungeon_challenge_boss count''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_scale' AND `COLUMN_NAME` = 'trash_melee') = 0,
    'ALTER TABLE `dungeon_challenge_scale` ADD COLUMN `trash_melee` FLOAT NOT NULL DEFAULT 1 COMMENT ''melee hits only, on top of trash_damage''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_scale' AND `COLUMN_NAME` = 'boss_melee') = 0,
    'ALTER TABLE `dungeon_challenge_scale` ADD COLUMN `boss_melee` FLOAT NOT NULL DEFAULT 1 COMMENT ''melee hits only, on top of boss_damage''', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- The bosses of a dungeon in order. Rows with the same position are one
-- encounter: it counts when none of its creatures is left alive. `name` is what
-- the window shows (empty = part of the encounter above).
CREATE TABLE IF NOT EXISTS `dungeon_challenge_boss` (
    `map_id` INT UNSIGNED NOT NULL,
    `creature_entry` INT UNSIGNED NOT NULL,
    `position` TINYINT UNSIGNED NOT NULL COMMENT '1-64; 0 = scaled as a boss, not counted',
    `end_boss` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    `name` VARCHAR(100) NOT NULL DEFAULT '',
    PRIMARY KEY (`map_id`, `creature_entry`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='mod-dungeon-challenge: boss lists (window, and the count where listed_bosses = 1)';

-- Doors opened when a run starts, because their key lies outside the challenge.
CREATE TABLE IF NOT EXISTS `dungeon_challenge_door` (
    `map_id` INT UNSIGNED NOT NULL,
    `gameobject_entry` INT UNSIGNED NOT NULL,
    `comment` VARCHAR(255) NOT NULL DEFAULT '',
    PRIMARY KEY (`map_id`, `gameobject_entry`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='mod-dungeon-challenge: doors opened at the start of a run';

-- ----------------------------------------------------------------------------
-- The dungeons that are already in the list
-- ----------------------------------------------------------------------------
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Utgarde Keep', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Utgarde', `icon` = 'Interface\\LFGFrame\\LFGIcon-Utgarde' WHERE `map_id` = 574;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Utgarde Pinnacle', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-UtgardePinnacle', `icon` = 'Interface\\LFGFrame\\LFGIcon-UtgardePinnacle' WHERE `map_id` = 575;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'The Nexus', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TheNexus', `icon` = 'Interface\\LFGFrame\\LFGIcon-TheNexus' WHERE `map_id` = 576;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'The Oculus', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TheOculus', `icon` = 'Interface\\LFGFrame\\LFGIcon-TheOculus' WHERE `map_id` = 578;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Culling of Stratholme', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HyjalPast', `icon` = 'Interface\\LFGFrame\\LFGIcon-OldStratholme' WHERE `map_id` = 595;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Halls of Stone', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HallsofStone', `icon` = 'Interface\\LFGFrame\\LFGIcon-HallsofStone' WHERE `map_id` = 599;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Drak''Tharon Keep', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-DrakTharon', `icon` = 'Interface\\LFGFrame\\LFGIcon-DrakTharon' WHERE `map_id` = 600;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Azjol-Nerub', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-AzjolNerub', `icon` = 'Interface\\LFGFrame\\LFGIcon-AzjolNerub' WHERE `map_id` = 601;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Halls of Lightning', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HallsofLightning', `icon` = 'Interface\\LFGFrame\\LFGIcon-HallsofLightning' WHERE `map_id` = 602;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Gundrak', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Gundrak', `icon` = 'Interface\\LFGFrame\\LFGIcon-Gundrak' WHERE `map_id` = 604;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Violet Hold', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TheVioletHold', `icon` = 'Interface\\LFGFrame\\LFGIcon-TheVioletHold' WHERE `map_id` = 608;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Ahn''kahet: The Old Kingdom', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Ahnkalet', `icon` = 'Interface\\LFGFrame\\LFGIcon-Ahnkalet' WHERE `map_id` = 619;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'The Forge of Souls', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TheForgeofSouls', `icon` = 'Interface\\LFGFrame\\LFGIcon-TheForgeofSouls' WHERE `map_id` = 632;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Trial of the Champion', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ArgentDungeon', `icon` = 'Interface\\LFGFrame\\LFGIcon-ArgentDungeon' WHERE `map_id` = 650;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Pit of Saron', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-PitofSaron', `icon` = 'Interface\\LFGFrame\\LFGIcon-PitofSaron' WHERE `map_id` = 658;
UPDATE `dungeon_challenge_dungeons` SET `category` = 1, `name` = 'Halls of Reflection', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HallsofReflection', `icon` = 'Interface\\LFGFrame\\LFGIcon-HallsofReflection' WHERE `map_id` = 668;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Nak''talim', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenForgotten', `icon` = '' WHERE `map_id` = 738;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Xala', `picture` = 'Interface\\Glues\\LoadingScreens\\Xalabath', `icon` = '' WHERE `map_id` = 739;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Ak''Tazia', `picture` = 'Interface\\Glues\\LoadingScreens\\aktazia', `icon` = '' WHERE `map_id` = 740;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Conclave', `picture` = 'Interface\\Glues\\LoadingScreens\\Icedragonslair', `icon` = '' WHERE `map_id` = 742;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Hoto', `picture` = 'Interface\\Glues\\LoadingScreens\\HeartOceandungeon', `icon` = '' WHERE `map_id` = 743;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Genetic', `picture` = 'Interface\\Glues\\LoadingScreens\\geneticarchive', `icon` = '' WHERE `map_id` = 744;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Murloc City', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenMurloc', `icon` = '' WHERE `map_id` = 745;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Trondam', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenAzalan', `icon` = '' WHERE `map_id` = 746;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Akleia', `picture` = 'Interface\\Glues\\LoadingScreens\\akleia', `icon` = '' WHERE `map_id` = 747;
UPDATE `dungeon_challenge_dungeons` SET `category` = 4, `name` = 'Yelma', `picture` = 'Interface\\Glues\\LoadingScreens\\Yelma', `icon` = '' WHERE `map_id` = 748;
UPDATE `dungeon_challenge_dungeons` SET `category` = 5, `name` = 'Stormwind Vault', `picture` = 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-StormwindStockades', `icon` = 'Interface\\LFGFrame\\LFGIcon-StormwindStockades' WHERE `map_id` = 35;
UPDATE `dungeon_challenge_dungeons` SET `category` = 5, `name` = 'Karazhan Crypt', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenKarazhanCrypt', `icon` = '' WHERE `map_id` = 800;
UPDATE `dungeon_challenge_dungeons` SET `category` = 5, `name` = 'Crescent Grove', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenTwistedbranchGrove', `icon` = '' WHERE `map_id` = 802;
UPDATE `dungeon_challenge_dungeons` SET `category` = 5, `name` = 'Hateforge Quarry', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenHateforge', `icon` = '' WHERE `map_id` = 808;
UPDATE `dungeon_challenge_dungeons` SET `category` = 5, `name` = 'Gilneas City', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenGilneasCity', `icon` = '' WHERE `map_id` = 815;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Stonetalon Ruins', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenStonetalonRuins', `icon` = '' WHERE `map_id` = 900;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Stonetalon Logging Camp', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenStonetalonLoggingCamp', `icon` = '' WHERE `map_id` = 902;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Blackchar Cave', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenBlackcharCave', `icon` = '' WHERE `map_id` = 904;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Sandfury Delve', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenSandfury', `icon` = '' WHERE `map_id` = 905;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Arathi Highlands Farm', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenArathiFarm', `icon` = '' WHERE `map_id` = 906;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Elwynn Falls', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenElwynnFalls', `icon` = '' WHERE `map_id` = 907;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Quel''Thalas Island', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenQuelthalasIsland', `icon` = '' WHERE `map_id` = 908;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Forgotten Gnome Camp', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenForgottenGnomeCamp', `icon` = '' WHERE `map_id` = 909;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Newman''s Landing', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenNewmansLanding', `icon` = '' WHERE `map_id` = 910;
UPDATE `dungeon_challenge_dungeons` SET `category` = 6, `name` = 'Altar of Storms', `picture` = 'Interface\\Glues\\LoadingScreens\\LoadScreenAltarofStorms', `icon` = '' WHERE `map_id` = 911;

-- ----------------------------------------------------------------------------
-- The Burning Crusade and Classic dungeons. Entrances = their
-- areatrigger_teleport targets. boss_count is only a note here: the list in
-- dungeon_challenge_boss decides.
-- ----------------------------------------------------------------------------
DELETE FROM `dungeon_challenge_dungeons` WHERE `map_id` IN (543, 542, 540, 547, 546, 545, 557, 558, 556, 555, 554, 553, 552, 560, 269, 585, 389, 36, 43, 33, 48, 34, 90, 47, 129, 70, 209, 349, 109, 289, 10189, 20189, 30189, 40189, 10429, 20429, 30429, 10329, 20329, 10229, 20229, 10230, 20230);
INSERT INTO `dungeon_challenge_dungeons` (`map_id`, `name`, `entrance_x`, `entrance_y`, `entrance_z`, `entrance_o`, `timer_minutes`, `boss_count`, `raid_difficulty`, `enabled`, `category`, `picture`, `icon`, `listed_bosses`) VALUES
(543, 'Hellfire Ramparts', -1355.24, 1641.12, 68.25, 0.669, 20, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HellfireCitadel', 'Interface\\LFGFrame\\LFGIcon-HellfireCitadel5Man', 1),
(542, 'The Blood Furnace', -4, 14.64, -44.8, 4.887, 25, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HellfireCitadel', 'Interface\\LFGFrame\\LFGIcon-HellfireCitadel', 1),
(540, 'The Shattered Halls', -40.87, -19.75, -13.81, 1.111, 30, 4, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-HellfireCitadel', 'Interface\\LFGFrame\\LFGIcon-HellfireCitadel5Man', 1),
(547, 'The Slave Pens', 120.1, -131.96, -0.8, 1.476, 25, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CoilFang', 'Interface\\LFGFrame\\LFGIcon-Coilfang', 1),
(546, 'The Underbog', 9.71, -16.2, -2.75, 5.571, 28, 4, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CoilFang', 'Interface\\LFGFrame\\LFGIcon-Coilfang', 1),
(545, 'The Steamvault', -13.84, 6.75, -4.26, 0, 28, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CoilFang', 'Interface\\LFGFrame\\LFGIcon-Coilfang', 1),
(557, 'Mana-Tombs', 0.02, 0.95, -0.95, 3.032, 25, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Auchindoun', 'Interface\\LFGFrame\\LFGIcon-Auchindoun', 1),
(558, 'Auchenai Crypts', -21.9, 0.16, -0.12, 0.035, 25, 2, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Auchindoun', 'Interface\\LFGFrame\\LFGIcon-Auchindoun', 1),
(556, 'Sethekk Halls', -4.68, -0.09, 0.01, 0.035, 25, 2, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Auchindoun', 'Interface\\LFGFrame\\LFGIcon-Auchindoun', 1),
(555, 'Shadow Labyrinth', 0.49, -0.22, -1.13, 3.159, 32, 4, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Auchindoun', 'Interface\\LFGFrame\\LFGIcon-Auchindoun', 1),
(554, 'The Mechanar', -28.91, 0.68, -1.81, 0.035, 25, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TempestKeep', 'Interface\\LFGFrame\\LFGIcon-TempestKeep', 1),
(553, 'The Botanica', 40.04, -28.61, -1.12, 2.359, 30, 5, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TempestKeep', 'Interface\\LFGFrame\\LFGIcon-TempestKeep', 1),
(552, 'The Arcatraz', -1.23, 0.01, -0.2, 0.016, 30, 4, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-TempestKeep', 'Interface\\LFGFrame\\LFGIcon-TempestKeep', 1),
(560, 'Old Hillsbrad Foothills', 2741.87, 1315.25, 14.04, 2.96, 40, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CavernsOfTime', 'Interface\\LFGFrame\\LFGIcon-CavernsOfTime', 1),
(269, 'The Black Morass', -1496.24, 7034.7, 32.56, 1.757, 40, 3, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-CavernsOfTime', 'Interface\\LFGFrame\\LFGIcon-CavernsOfTime', 1),
(585, 'Magisters'' Terrace', 7.09, -0.45, -2.8, 0.05, 28, 4, 0, 1, 2, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-MagistersTerrace', 'Interface\\LFGFrame\\LFGIcon-MagistersTerrace', 1),
(389, 'Ragefire Chasm', 3.81, -14.82, -17.84, 4.39, 20, 4, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-RagefireChasm', 'Interface\\LFGFrame\\LFGIcon-RagefireChasm', 1),
(36, 'The Deadmines', -16.4, -383.07, 61.78, 1.86, 30, 7, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Deadmines', 'Interface\\LFGFrame\\LFGIcon-Deadmines', 1),
(43, 'Wailing Caverns', -163.49, 132.9, -73.66, 5.83, 40, 7, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-WailingCaverns', 'Interface\\LFGFrame\\LFGIcon-WailingCaverns', 1),
(33, 'Shadowfang Keep', -229.13, 2109.18, 76.89, 1.267, 30, 8, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ShadowFangKeep', 'Interface\\LFGFrame\\LFGIcon-ShadowfangKeep', 1),
(48, 'Blackfathom Deeps', -151.89, 106.96, -39.87, 4.53, 35, 7, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-BlackfathomDeeps', 'Interface\\LFGFrame\\LFGIcon-BlackfathomDeeps', 1),
(34, 'The Stockade', 54.23, 0.28, -18.34, 6.26, 20, 5, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-StormwindStockades', 'Interface\\LFGFrame\\LFGIcon-StormwindStockades', 1),
(90, 'Gnomeregan', -332.22, -2.28, -150.86, 2.77, 35, 4, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Gnomeregan', 'Interface\\LFGFrame\\LFGIcon-Gnomeregan', 1),
(47, 'Razorfen Kraul', 1943, 1544.63, 82, 1.38, 30, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-RazorfenKraul', 'Interface\\LFGFrame\\LFGIcon-RazorfenKraul', 1),
(129, 'Razorfen Downs', 2592.55, 1107.5, 51.29, 4.74, 30, 4, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-RazorfenDowns', 'Interface\\LFGFrame\\LFGIcon-RazorfenDowns', 1),
(70, 'Uldaman', -226.8, 49.09, -46.03, 1.39, 40, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Uldaman', 'Interface\\LFGFrame\\LFGIcon-Uldaman', 1),
(209, 'Zul''Farrak', 1213.52, 841.59, 8.93, 6.09, 40, 7, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ZulFarak', 'Interface\\LFGFrame\\LFGIcon-ZulFarak', 1),
(349, 'Maraudon', 1019.69, -458.31, -43.43, 0.31, 50, 8, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Maraudon', 'Interface\\LFGFrame\\LFGIcon-Maraudon', 1),
(109, 'Sunken Temple', -319.24, 99.9, -131.85, 3.19, 45, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-SunkenTemple', 'Interface\\LFGFrame\\LFGIcon-SunkenTemple', 1),
(289, 'Scholomance', 196.37, 127.05, 134.91, 6.09, 45, 10, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Scholomance', 'Interface\\LFGFrame\\LFGIcon-Scholomance', 1),
(10189, 'Scarlet Monastery: Graveyard', 1688.99, 1053.48, 18.68, 0.001, 15, 2, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ScarletMonastery', 'Interface\\LFGFrame\\LFGIcon-ScarletMonastery', 1),
(20189, 'Scarlet Monastery: Library', 255.35, -209.09, 18.68, 6.267, 20, 2, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ScarletMonastery', 'Interface\\LFGFrame\\LFGIcon-ScarletMonastery', 1),
(30189, 'Scarlet Monastery: Armory', 1610.83, -323.43, 18.67, 6.28, 20, 1, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ScarletMonastery', 'Interface\\LFGFrame\\LFGIcon-ScarletMonastery', 1),
(40189, 'Scarlet Monastery: Cathedral', 855.68, 1321.5, 18.67, 0.002, 20, 2, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-ScarletMonastery', 'Interface\\LFGFrame\\LFGIcon-ScarletMonastery', 1),
(10429, 'Dire Maul: East', 44.45, -154.82, -2.71, 0, 30, 4, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-DireMaul', 'Interface\\LFGFrame\\LFGIcon-DireMaul', 1),
(20429, 'Dire Maul: West', -62.97, 159.87, -3.46, 3.148, 40, 5, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-DireMaul', 'Interface\\LFGFrame\\LFGIcon-DireMaul', 1),
(30429, 'Dire Maul: North', 255.25, -16.06, -2.59, 4.7, 30, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-DireMaul', 'Interface\\LFGFrame\\LFGIcon-DireMaul', 1),
(10329, 'Stratholme: Main Gate', 3395.09, -3380.25, 142.7, 0.1, 35, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Stratholme', 'Interface\\LFGFrame\\LFGIcon-Stratholme', 1),
(20329, 'Stratholme: Service Entrance', 3593.15, -3646.56, 138.5, 5.33, 35, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-Stratholme', 'Interface\\LFGFrame\\LFGIcon-Stratholme', 1),
(10229, 'Lower Blackrock Spire', 78.51, -225.04, 49.84, 5.1, 45, 8, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-BlackrockSpire', 'Interface\\LFGFrame\\LFGIcon-BlackrockSpire', 1),
(20229, 'Upper Blackrock Spire', 78.51, -225.04, 49.84, 5.1, 40, 4, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-BlackrockSpire', 'Interface\\LFGFrame\\LFGIcon-BlackrockSpire', 1),
(10230, 'Blackrock Depths: Prison', 456.93, 34.09, -68.09, 4.712, 45, 9, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-BlackrockDepths', 'Interface\\LFGFrame\\LFGIcon-BlackrockDepths', 1),
(20230, 'Blackrock Depths: Upper City', 456.93, 34.09, -68.09, 4.712, 50, 6, 0, 1, 3, 'Interface\\LFGFrame\\UI-LFG-BACKGROUND-BlackrockDepths', 'Interface\\LFGFrame\\LFGIcon-BlackrockDepths', 1);

DELETE FROM `dungeon_challenge_boss` WHERE `map_id` IN (574, 575, 576, 578, 595, 599, 600, 601, 602, 604, 608, 619, 632, 650, 658, 668, 738, 739, 740, 742, 743, 744, 745, 746, 747, 748, 35, 800, 802, 808, 815, 900, 902, 904, 905, 906, 907, 908, 909, 910, 911, 543, 542, 540, 547, 546, 545, 557, 558, 556, 555, 554, 553, 552, 560, 269, 585, 389, 36, 43, 33, 48, 34, 90, 47, 129, 70, 209, 349, 109, 289, 10189, 20189, 30189, 40189, 10429, 20429, 30429, 10329, 20329, 10229, 20229, 10230, 20230);
INSERT INTO `dungeon_challenge_boss` (`map_id`, `creature_entry`, `position`, `end_boss`, `name`) VALUES
(574, 23953, 1, 0, 'Prince Keleseth'),
(574, 24200, 2, 0, 'Skarvald & Dalronn'),
(574, 24201, 2, 0, ''),
(574, 23954, 3, 1, 'Ingvar the Plunderer'),
(575, 26668, 1, 0, 'Svala Sorrowgrave'),
(575, 26687, 2, 0, 'Gortok Palehoof'),
(575, 26693, 3, 0, 'Skadi the Ruthless'),
(575, 26861, 4, 1, 'King Ymiron'),
(576, 26731, 1, 0, 'Grand Magus Telestra'),
(576, 26763, 2, 0, 'Anomalus'),
(576, 26794, 3, 0, 'Ormorok the Tree-Shaper'),
(576, 26723, 4, 1, 'Keristrasza'),
(578, 27654, 1, 0, 'Drakos the Interrogator'),
(578, 27447, 2, 0, 'Varos Cloudstrider'),
(578, 27655, 3, 0, 'Mage-Lord Urom'),
(578, 27656, 4, 1, 'Ley-Guardian Eregos'),
(595, 26529, 1, 0, 'Meathook'),
(595, 26530, 2, 0, 'Salramm the Fleshcrafter'),
(595, 26532, 3, 0, 'Chrono-Lord Epoch'),
(595, 32273, 4, 0, 'Infinite Corruptor'),
(595, 26533, 5, 1, 'Mal''Ganis'),
(599, 27977, 1, 0, 'Krystallus'),
(599, 27975, 2, 0, 'Maiden of Grief'),
(599, 27978, 3, 1, 'Sjonnir The Ironshaper'),
(600, 26630, 1, 0, 'Trollgore'),
(600, 26631, 2, 0, 'Novos the Summoner'),
(600, 27483, 3, 0, 'King Dred'),
(600, 26632, 4, 1, 'The Prophet Tharon''ja'),
(601, 28684, 1, 0, 'Krik''thir the Gatewatcher'),
(601, 28921, 2, 0, 'Hadronox'),
(601, 29120, 3, 1, 'Anub''arak'),
(602, 28586, 1, 0, 'General Bjarngrim'),
(602, 28587, 2, 0, 'Volkhan'),
(602, 28546, 3, 0, 'Ionar'),
(602, 28923, 4, 1, 'Loken'),
(604, 29304, 1, 0, 'Slad''ran'),
(604, 29307, 2, 0, 'Drakkari Colossus'),
(604, 29305, 3, 0, 'Moorabi'),
(604, 29306, 4, 1, 'Gal''darah'),
(608, 29315, 1, 0, 'Two random prisoners'),
(608, 31134, 2, 1, 'Cyanigosa'),
(619, 29309, 1, 0, 'Elder Nadox'),
(619, 29308, 2, 0, 'Prince Taldaram'),
(619, 29310, 3, 0, 'Jedoga Shadowseeker'),
(619, 30258, 4, 0, 'Amanitar'),
(619, 29311, 5, 1, 'Herald Volazj'),
(632, 36497, 1, 0, 'Bronjahm'),
(632, 36502, 2, 1, 'Devourer of Souls'),
(650, 34705, 1, 0, 'Grand Champions'),
(650, 35119, 2, 0, 'Eadric or Paletress'),
(650, 35451, 3, 1, 'The Black Knight'),
(658, 36494, 1, 0, 'Forgemaster Garfrost'),
(658, 36476, 2, 0, 'Ick & Krick'),
(658, 36658, 3, 1, 'Scourgelord Tyrannus'),
(668, 38112, 1, 0, 'Falric'),
(668, 38113, 2, 1, 'Marwyn'),
(739, 9000002, 1, 0, 'Razen'),
(739, 9000006, 2, 1, 'Xala''bath'),
(740, 80260, 1, 0, 'Malachar the Mixer'),
(740, 80261, 1, 0, ''),
(740, 80262, 1, 0, ''),
(740, 80223, 2, 1, 'Ak''Tazia'),
(742, 80183, 1, 0, 'Iceblood'),
(742, 200163, 2, 1, 'Vecna'),
(743, 200078, 1, 0, 'Aliazia'),
(743, 200075, 2, 0, 'Crolak'),
(743, 200076, 3, 1, 'High Warlord Matlanas'),
(744, 86130, 1, 0, 'Xon''ta'),
(744, 86160, 2, 0, 'Xameth'),
(744, 86122, 3, 0, 'Xel''oth'),
(744, 200183, 4, 1, 'Corrupted Quantum Brain Data'),
(745, 80112, 1, 0, 'Xargh'),
(745, 80113, 2, 0, 'Nuz''olok'),
(745, 80114, 3, 1, 'Zarn''kil'),
(746, 80060, 1, 0, 'Nazkatran'),
(746, 9000017, 2, 1, 'Greater Exobeast Azakian'),
(747, 81332, 1, 1, 'Scaleburn'),
(748, 200143, 1, 0, 'Zali'),
(748, 200146, 2, 1, 'Serus'),
(35, 930073, 1, 0, 'Black Bride'),
(35, 930074, 2, 0, 'Volkan Cruelblade'),
(35, 930075, 3, 0, 'Tham''Grarr'),
(35, 930076, 4, 0, 'Aszosh Grimflame'),
(35, 930077, 5, 0, 'Damian'),
(35, 930080, 6, 1, 'Arc''tiras'),
(800, 930005, 1, 0, 'Archlich Enkhraz'),
(800, 930009, 2, 0, 'Marrowspike'),
(800, 930021, 3, 0, 'Guard Captain Gort'),
(800, 930017, 4, 0, 'Hivaxxis'),
(800, 930008, 5, 0, 'Commander Andreon'),
(800, 930006, 6, 0, 'Corpsemuncher'),
(800, 930019, 7, 0, 'Crypt Watcher'),
(802, 930036, 1, 0, 'Grovetender Engryss'),
(802, 930038, 2, 0, 'Keeper Ranathos'),
(802, 930040, 3, 0, 'Fenektis the Deceiver'),
(802, 930039, 4, 1, 'Master Raxxieth'),
(808, 930097, 1, 0, 'Engineer Figgles'),
(808, 930096, 2, 0, 'High Foreman Bargul Blackhammer'),
(808, 930095, 3, 0, 'Hatereaver Annihilator'),
(808, 930098, 4, 1, 'Har''gesh Doomcaller'),
(815, 930125, 1, 0, 'Matthias Holtz'),
(815, 930126, 2, 0, 'Packmaster Ragetooth'),
(815, 930127, 3, 0, 'Judge Sutherland'),
(815, 930128, 4, 0, 'Dustivan Blackcowl'),
(815, 930129, 5, 0, 'Marshal Magnus Greystone'),
(815, 930134, 6, 0, 'Horsemaster Levvin'),
(815, 930114, 7, 0, 'Celia & Mortimer Harlow'),
(815, 930115, 7, 0, ''),
(815, 930124, 8, 1, 'Genn Greymane'),
(900, 600662, 1, 0, 'Nessie'),
(900, 600663, 2, 0, 'Ruin Smasher X-98'),
(900, 600664, 3, 0, 'Foreman Glitzbolt'),
(902, 600701, 1, 0, 'Overlord Snivey'),
(902, 600702, 2, 0, 'Overlord Moosh'),
(904, 600636, 1, 0, 'Favargair Ogre-Keeper'),
(905, 600621, 1, 0, 'Souse''San Rhazon'),
(905, 600622, 2, 0, 'Xan''tosh'),
(905, 600623, 3, 0, 'Chief Runetusk'),
(906, 600698, 1, 0, 'Ghubo'),
(906, 600699, 2, 0, 'Rhulk The Diseased'),
(906, 600700, 3, 0, 'Savathûn, The Redeemer'),
(907, 600633, 1, 0, 'Lord Mwargadon'),
(907, 600634, 2, 0, 'Gurlgles'),
(907, 600635, 3, 0, 'Aguaspawn'),
(908, 600648, 1, 0, 'Fleet Master Skaldron'),
(908, 600649, 2, 0, 'Lithianawan'),
(909, 600679, 1, 0, 'Grurvuch'),
(909, 600680, 2, 0, 'Scervig'),
(910, 600655, 1, 0, 'Chieftain Coldpaw'),
(910, 600656, 2, 0, 'Overlord Rigto'),
(911, 600671, 1, 0, 'Lord Zul''etekk'),
(911, 600672, 2, 0, 'Rugoldt The Corrupt'),
(543, 17306, 1, 0, 'Watchkeeper Gargolmar'),
(543, 17308, 2, 0, 'Omor the Unscarred'),
(543, 17537, 3, 1, 'Vazruden & Nazan'),
(543, 17536, 3, 0, ''),
(542, 17381, 1, 0, 'The Maker'),
(542, 17380, 2, 0, 'Broggok'),
(542, 17377, 3, 1, 'Keli''dan the Breaker'),
(540, 16807, 1, 0, 'Grand Warlock Nethekurse'),
(540, 20923, 2, 0, 'Blood Guard Porung'),
(540, 16809, 3, 0, 'Warbringer O''mrogg'),
(540, 16808, 4, 1, 'Warchief Kargath Bladefist'),
(547, 17941, 1, 0, 'Mennu the Betrayer'),
(547, 17991, 2, 0, 'Rokmar the Crackler'),
(547, 17942, 3, 1, 'Quagmirran'),
(546, 17770, 1, 0, 'Hungarfen'),
(546, 18105, 2, 0, 'Ghaz''an'),
(546, 17826, 3, 0, 'Swamplord Musel''ek'),
(546, 17882, 4, 1, 'The Black Stalker'),
(545, 17797, 1, 0, 'Hydromancer Thespia'),
(545, 17796, 2, 0, 'Mekgineer Steamrigger'),
(545, 17798, 3, 1, 'Warlord Kalithresh'),
(557, 18341, 1, 0, 'Pandemonius'),
(557, 18343, 2, 0, 'Tavarok'),
(557, 18344, 3, 1, 'Nexus-Prince Shaffar'),
(558, 18371, 1, 0, 'Shirrak the Dead Watcher'),
(558, 18373, 2, 1, 'Exarch Maladaar'),
(556, 18472, 1, 0, 'Darkweaver Syth'),
(556, 18473, 2, 1, 'Talon King Ikiss'),
(555, 18731, 1, 0, 'Ambassador Hellmaw'),
(555, 18667, 2, 0, 'Blackheart the Inciter'),
(555, 18732, 3, 0, 'Grandmaster Vorpil'),
(555, 18708, 4, 1, 'Murmur'),
(554, 19219, 1, 0, 'Mechano-Lord Capacitus'),
(554, 19221, 2, 0, 'Nethermancer Sepethrea'),
(554, 19220, 3, 1, 'Pathaleon the Calculator'),
(553, 17976, 1, 0, 'Commander Sarannis'),
(553, 17975, 2, 0, 'High Botanist Freywinn'),
(553, 17978, 3, 0, 'Thorngrin the Tender'),
(553, 17980, 4, 0, 'Laj'),
(553, 17977, 5, 1, 'Warp Splinter'),
(552, 20870, 1, 0, 'Zereketh the Unbound'),
(552, 20885, 2, 0, 'Dalliah the Doomsayer'),
(552, 20886, 3, 0, 'Wrath-Scryer Soccothrates'),
(552, 20912, 4, 1, 'Harbinger Skyriss'),
(560, 17848, 1, 0, 'Lieutenant Drake'),
(560, 17862, 2, 0, 'Captain Skarloc'),
(560, 18096, 3, 1, 'Epoch Hunter'),
(269, 17879, 1, 0, 'Chrono Lord Deja'),
(269, 17880, 2, 0, 'Temporus'),
(269, 17881, 3, 1, 'Aeonus'),
(585, 24723, 1, 0, 'Selin Fireheart'),
(585, 24744, 2, 0, 'Vexallus'),
(585, 24560, 3, 0, 'Priestess Delrissa'),
(585, 24664, 4, 1, 'Kael''thas Sunstrider'),
(389, 11517, 1, 0, 'Oggleflint'),
(389, 11520, 2, 0, 'Taragaman the Hungerer'),
(389, 11518, 3, 0, 'Jergosh the Invoker'),
(389, 11519, 4, 1, 'Bazzalan'),
(36, 644, 1, 0, 'Rhahk''Zor'),
(36, 643, 2, 0, 'Sneed'),
(36, 1763, 3, 0, 'Gilnid'),
(36, 646, 4, 0, 'Mr. Smite'),
(36, 647, 5, 0, 'Captain Greenskin'),
(36, 645, 6, 0, 'Cookie'),
(36, 639, 7, 1, 'Edwin VanCleef'),
(43, 3671, 1, 0, 'Lady Anacondra'),
(43, 3669, 2, 0, 'Lord Cobrahn'),
(43, 3653, 3, 0, 'Kresh'),
(43, 3670, 4, 0, 'Lord Pythas'),
(43, 3674, 5, 0, 'Skum'),
(43, 3673, 6, 0, 'Lord Serpentis'),
(43, 5775, 7, 1, 'Verdan the Everliving'),
(33, 3914, 1, 0, 'Rethilgore'),
(33, 3886, 2, 0, 'Razorclaw the Butcher'),
(33, 3887, 3, 0, 'Baron Silverlaine'),
(33, 4278, 4, 0, 'Commander Springvale'),
(33, 4279, 5, 0, 'Odo the Blindwatcher'),
(33, 4274, 6, 0, 'Fenrus the Devourer'),
(33, 3927, 7, 0, 'Wolf Master Nandos'),
(33, 4275, 8, 1, 'Archmage Arugal'),
(48, 4887, 1, 0, 'Ghamoo-ra'),
(48, 4831, 2, 0, 'Lady Sarevess'),
(48, 6243, 3, 0, 'Gelihast'),
(48, 12902, 4, 0, 'Lorgus Jett'),
(48, 4830, 5, 0, 'Old Serra''kis'),
(48, 4832, 6, 0, 'Twilight Lord Kelris'),
(48, 4829, 7, 1, 'Aku''mai'),
(34, 1696, 1, 0, 'Targorr the Dread'),
(34, 1666, 2, 0, 'Kam Deepfury'),
(34, 1717, 3, 0, 'Hamhock'),
(34, 1663, 4, 0, 'Dextren Ward'),
(34, 1716, 5, 1, 'Bazil Thredd'),
(90, 7079, 1, 0, 'Viscous Fallout'),
(90, 6235, 2, 0, 'Electrocutioner 6000'),
(90, 6229, 3, 0, 'Crowd Pummeler 9-60'),
(90, 7800, 4, 1, 'Mekgineer Thermaplugg'),
(47, 6168, 1, 0, 'Roogug'),
(47, 4424, 2, 0, 'Aggem Thorncurse'),
(47, 4420, 3, 0, 'Overlord Ramtusk'),
(47, 4422, 4, 0, 'Agathelos the Raging'),
(47, 4428, 5, 0, 'Death Speaker Jargba'),
(47, 4421, 6, 1, 'Charlga Razorflank'),
(129, 7355, 1, 0, 'Tuten''kash'),
(129, 7357, 2, 0, 'Mordresh Fire Eye'),
(129, 8567, 3, 0, 'Glutton'),
(129, 7358, 4, 1, 'Amnennar the Coldbringer'),
(70, 6910, 1, 0, 'Revelosh'),
(70, 7228, 2, 0, 'Ironaya'),
(70, 7206, 3, 0, 'Ancient Stone Keeper'),
(70, 7291, 4, 0, 'Galgann Firehammer'),
(70, 4854, 5, 0, 'Grimlok'),
(70, 2748, 6, 1, 'Archaedas'),
(209, 7795, 1, 0, 'Hydromancer Velratha'),
(209, 8127, 2, 0, 'Antu''sul'),
(209, 7272, 3, 0, 'Theka the Martyr'),
(209, 7271, 4, 0, 'Witch Doctor Zum''rah'),
(209, 7796, 5, 0, 'Nekrum Gutchewer'),
(209, 7275, 6, 0, 'Shadowpriest Sezz''ziz'),
(209, 7267, 7, 1, 'Chief Ukorz Sandscalp'),
(349, 13282, 1, 0, 'Noxxion'),
(349, 12258, 2, 0, 'Razorlash'),
(349, 12236, 3, 0, 'Lord Vyletongue'),
(349, 12225, 4, 0, 'Celebras the Cursed'),
(349, 12203, 5, 0, 'Landslide'),
(349, 13601, 6, 0, 'Tinkerer Gizlock'),
(349, 13596, 7, 0, 'Rotgrip'),
(349, 12201, 8, 1, 'Princess Theradras'),
(109, 5721, 1, 0, 'Dreamscythe'),
(109, 5720, 2, 0, 'Weaver'),
(109, 5710, 3, 0, 'Jammal''an the Prophet'),
(109, 5719, 4, 0, 'Morphaz'),
(109, 5722, 5, 0, 'Hazzas'),
(109, 5709, 6, 1, 'Shade of Eranikus'),
(289, 10503, 1, 0, 'Jandice Barov'),
(289, 11622, 2, 0, 'Rattlegore'),
(289, 10508, 3, 0, 'Ras Frostwhisper'),
(289, 10505, 4, 0, 'Instructor Malicia'),
(289, 11261, 5, 0, 'Doctor Theolen Krastinov'),
(289, 10901, 6, 0, 'Lorekeeper Polkelt'),
(289, 10507, 7, 0, 'The Ravenian'),
(289, 10504, 8, 0, 'Lord Alexei Barov'),
(289, 10502, 9, 0, 'Lady Illucia Barov'),
(289, 1853, 10, 1, 'Darkmaster Gandling'),
(10189, 3983, 1, 0, 'Interrogator Vishas'),
(10189, 4543, 2, 1, 'Bloodmage Thalnos'),
(20189, 3974, 1, 0, 'Houndmaster Loksey'),
(20189, 6487, 2, 1, 'Arcanist Doan'),
(30189, 3975, 1, 1, 'Herod'),
(40189, 4542, 1, 0, 'High Inquisitor Fairbanks'),
(40189, 3976, 2, 1, 'Mograine & Whitemane'),
(40189, 3977, 2, 0, ''),
(10429, 11490, 1, 0, 'Zevrim Thornhoof'),
(10429, 13280, 2, 0, 'Hydrospawn'),
(10429, 14327, 3, 0, 'Lethtendris'),
(10429, 11492, 4, 1, 'Alzzin the Wildshaper'),
(20429, 11489, 1, 0, 'Tendris Warpwood'),
(20429, 11488, 2, 0, 'Illyanna Ravenoak'),
(20429, 11487, 3, 0, 'Magister Kalendris'),
(20429, 11496, 4, 0, 'Immol''thar'),
(20429, 11486, 5, 1, 'Prince Tortheldrin'),
(30429, 14326, 1, 0, 'Guard Mol''dar'),
(30429, 14322, 2, 0, 'Stomper Kreeg'),
(30429, 14321, 3, 0, 'Guard Fengus'),
(30429, 14323, 4, 0, 'Guard Slip''kik'),
(30429, 14325, 5, 0, 'Captain Kromcrush'),
(30429, 11501, 6, 1, 'King Gordok'),
(10329, 10558, 1, 0, 'Hearthsinger Forresten'),
(10329, 10808, 2, 0, 'Timmy the Cruel'),
(10329, 10997, 3, 0, 'Cannon Master Willey'),
(10329, 11032, 4, 0, 'Malor the Zealous'),
(10329, 10811, 5, 0, 'Archivist Galford'),
(10329, 10812, 6, 1, 'Balnazzar'),
(10329, 10813, 6, 0, ''),
(20329, 10436, 1, 0, 'Baroness Anastari'),
(20329, 10437, 2, 0, 'Nerub''enkan'),
(20329, 10438, 3, 0, 'Maleki the Pallid'),
(20329, 10435, 4, 0, 'Magistrate Barthilas'),
(20329, 10439, 5, 0, 'Ramstein the Gorger'),
(20329, 10440, 6, 1, 'Baron Rivendare'),
(10229, 9196, 1, 0, 'Highlord Omokk'),
(10229, 9236, 2, 0, 'Shadow Hunter Vosh''gajin'),
(10229, 9237, 3, 0, 'War Master Voone'),
(10229, 10596, 4, 0, 'Mother Smolderweb'),
(10229, 9736, 5, 0, 'Quartermaster Zigris'),
(10229, 10220, 6, 0, 'Halycon'),
(10229, 10268, 7, 0, 'Gizrul the Slavener'),
(10229, 9568, 8, 1, 'Overlord Wyrmthalak'),
(20229, 9816, 1, 0, 'Pyroguard Emberseer'),
(20229, 10429, 2, 0, 'Warchief Rend Blackhand'),
(20229, 10430, 3, 0, 'The Beast'),
(20229, 10363, 4, 1, 'General Drakkisath'),
(10230, 9018, 1, 0, 'High Interrogator Gerstahn'),
(10230, 9025, 2, 0, 'Lord Roccor'),
(10230, 9319, 3, 0, 'Houndmaster Grebmar'),
(10230, 9027, 4, 0, 'Ring of Law'),
(10230, 9028, 4, 0, ''),
(10230, 9029, 4, 0, ''),
(10230, 9030, 4, 0, ''),
(10230, 9031, 4, 0, ''),
(10230, 9032, 4, 0, ''),
(10230, 16059, 4, 0, ''),
(10230, 9024, 5, 0, 'Pyromancer Loregrain'),
(10230, 9017, 6, 0, 'Lord Incendius'),
(10230, 9041, 7, 0, 'Warder Stilgiss'),
(10230, 9056, 8, 0, 'Fineous Darkvire'),
(10230, 9016, 9, 1, 'Bael''Gar'),
(20230, 9033, 1, 0, 'General Angerforge'),
(20230, 8983, 2, 0, 'Golem Lord Argelmach'),
(20230, 9156, 3, 0, 'Ambassador Flamelash'),
(20230, 9035, 4, 0, 'The Seven'),
(20230, 9034, 4, 0, ''),
(20230, 9036, 4, 0, ''),
(20230, 9037, 4, 0, ''),
(20230, 9038, 4, 0, ''),
(20230, 9039, 4, 0, ''),
(20230, 9040, 4, 0, ''),
(20230, 9938, 5, 0, 'Magmus'),
(20230, 9019, 6, 1, 'Emperor Dagran Thaurissan');

DELETE FROM `dungeon_challenge_door` WHERE `map_id` IN (543, 542, 540, 547, 546, 545, 557, 558, 556, 555, 554, 553, 552, 560, 269, 585, 389, 36, 43, 33, 48, 34, 90, 47, 129, 70, 209, 349, 109, 289, 10189, 20189, 30189, 40189, 10429, 20429, 30429, 10329, 20329, 10229, 20229, 10230, 20230);
INSERT INTO `dungeon_challenge_door` (`map_id`, `gameobject_entry`, `comment`) VALUES
(30189, 101854, 'Herod''s Door'),
(40189, 104591, 'Chapel Door'),
(20429, 177221, 'Door'),
(20429, 179550, 'Door'),
(30429, 179549, 'Door'),
(10329, 175368, 'Service Entrance Gate'),
(10329, 175352, 'King''s Square Gate'),
(10329, 175353, 'King''s Square Gate'),
(10329, 175356, 'Gauntlet Gate'),
(10329, 175357, 'Gauntlet Gate'),
(20329, 175368, 'Service Entrance Gate'),
(20329, 175352, 'King''s Square Gate'),
(20329, 175353, 'King''s Square Gate'),
(20329, 175356, 'Gauntlet Gate'),
(20329, 175357, 'Gauntlet Gate'),
(10230, 170559, 'Shadowforge Gate'),
(10230, 170560, 'Shadowforge Gate'),
(10230, 170570, 'East Garrison Door'),
(20230, 170559, 'Shadowforge Gate'),
(20230, 170560, 'Shadowforge Gate'),
(20230, 170570, 'East Garrison Door'),
(20230, 170558, 'The Lyceum'),
(20230, 170571, 'Bar Door'),
(20230, 161460, 'The Shadowforge Lock'),
(20230, 161461, 'Giant Door Mechanism'),
(20230, 161462, 'Giant Door Fake Collision'),
(20230, 161516, 'BigDoorDummyCollision02'),
(20230, 157923, 'Giant Doors');

-- ----------------------------------------------------------------------------
-- Strength: every older dungeon is lifted to level 80 and brought to the level
-- of a Wrath heroic (elites 5 x health and 13 x melee damage, bosses 32 and 13
-- in creature_template). The factors come from the medians of each map's own
-- templates; spells already grow with the level lift, so melee has a factor of
-- its own. A wing uses the row of its map. Tune with .dchallenge scale.
-- ----------------------------------------------------------------------------
-- Ten dungeons pull about twice as many enemies as a WotLK heroic (creatures within 15 yards); their trash damage is lowered
-- by the square root of that: 36, 129, 229, 230, 289, 329, 349, 553, 555, 585.
DELETE FROM `dungeon_challenge_scale` WHERE `map_id` IN (269, 540, 542, 543, 545, 546, 547, 552, 553, 554, 555, 556, 557, 558, 560, 585, 33, 34, 36, 43, 47, 48, 70, 90, 109, 129, 189, 209, 229, 230, 289, 329, 349, 389, 429);
INSERT INTO `dungeon_challenge_scale` (`map_id`, `trash_health`, `trash_damage`, `boss_health`, `boss_damage`, `uplift_level`, `trash_melee`, `boss_melee`, `comment`) VALUES
(269, 1.3, 2.4, 1.2, 0.75, 80, 1.15, 1.1, 'The Black Morass (levels 68-72)'),
(540, 1.3, 1.45, 1.15, 0.85, 80, 1.1, 1.25, 'The Shattered Halls (levels 70-71)'),
(542, 1.3, 1.35, 1.9, 1.45, 80, 0.95, 1, 'The Blood Furnace (levels 69-71)'),
(543, 1.3, 0.85, 2.3, 1.3, 80, 1, 1.3, 'Hellfire Ramparts (levels 69-72)'),
(545, 1.3, 1.7, 1.25, 1, 80, 1.15, 1.3, 'The Steamvault (levels 70-72)'),
(546, 1.3, 1.45, 2, 0.75, 80, 1.45, 1, 'The Underbog (levels 70-72)'),
(547, 1.3, 1.05, 1.3, 0.8, 80, 1.3, 1, 'The Slave Pens (levels 70-80)'),
(552, 1, 1.1, 1.2, 1.05, 80, 1.1, 1.4, 'The Arcatraz (levels 70-72)'),
(553, 1.3, 0.8, 1.4, 0.95, 80, 1, 1, 'The Botanica (levels 70-72)'),
(554, 1.25, 1.1, 1.3, 1.15, 80, 1.1, 1.6, 'The Mechanar (levels 69-72)'),
(555, 1.25, 1.05, 1.2, 0.95, 80, 1.15, 1.6, 'Shadow Labyrinth (levels 69-71)'),
(556, 1.3, 1.6, 1.8, 1.4, 80, 1.15, 1, 'Sethekk Halls (levels 69-72)'),
(557, 1.35, 1.4, 1.5, 0.75, 80, 2.75, 1, 'Mana-Tombs (levels 70-72)'),
(558, 1.3, 2.4, 1.4, 0.95, 80, 1.3, 1.2, 'Auchenai Crypts (levels 69-72)'),
(560, 1.3, 1.4, 1.85, 0.75, 80, 1.6, 1, 'Old Hillsbrad Foothills (levels 67-72)'),
(585, 1.25, 1.25, 1, 1.15, 80, 1.05, 1, 'Magisters'' Terrace (levels 69-72)'),
(33, 1.65, 1.75, 5.2, 1.9, 80, 4.65, 3, 'Shadowfang Keep (levels 18-21)'),
(34, 1.65, 1.6, 10.65, 1.3, 80, 4.7, 5, 'The Stockade (levels 23-24)'),
(36, 1.65, 1.75, 4.35, 1.8, 80, 4.7, 3.25, 'The Deadmines (levels 17-20)'),
(43, 1.65, 1.85, 5.2, 0.95, 80, 4.7, 3.5, 'Wailing Caverns (levels 17-19)'),
(47, 1.65, 1.7, 4.35, 1.9, 80, 4.6, 4.4, 'Razorfen Kraul (levels 24-27)'),
(48, 1.65, 2, 4.35, 1.9, 80, 4.1, 4.95, 'Blackfathom Deeps (levels 22-23)'),
(70, 1.65, 2, 5, 1.9, 80, 3.35, 2.95, 'Uldaman (levels 37-40)'),
(90, 1.65, 2.1, 5.2, 1.9, 80, 4, 4.95, 'Gnomeregan (levels 24-27)'),
(109, 1.65, 2.1, 5.2, 1.85, 80, 3.35, 3.2, 'Sunken Temple (levels 47-49)'),
(129, 1.65, 1.25, 4.4, 1.25, 80, 4.65, 5, 'Razorfen Downs (levels 34-37)'),
(189, 1.65, 1.75, 3.7, 1.55, 80, 4.2, 3.65, 'Scarlet Monastery (levels 30-39)'),
(209, 1.65, 1.9, 4.25, 1.9, 80, 2.95, 3.55, 'Zul''Farrak (levels 30-46)'),
(229, 1.65, 1.25, 2.75, 1.45, 80, 2.3, 2.5, 'Blackrock Spire (levels 54-62)'),
(230, 1.65, 1.5, 4.35, 1.65, 80, 1.95, 2.3, 'Blackrock Depths (levels 48-60)'),
(289, 1.65, 1.1, 2.9, 1.6, 80, 2.3, 2.5, 'Scholomance (levels 57-61)'),
(329, 1.65, 1.35, 2.6, 1.6, 80, 2.2, 2.5, 'Stratholme (levels 55-61)'),
(349, 1.65, 1.2, 3.6, 1.6, 80, 3.35, 3.65, 'Maraudon (levels 42-47)'),
(389, 1.65, 1.9, 5.95, 1.65, 80, 4.25, 3.85, 'Ragefire Chasm (levels 13-15)'),
(429, 1.65, 2.1, 3.05, 1.5, 80, 1.6, 1.75, 'Dire Maul (levels 52-60)');

-- ----------------------------------------------------------------------------
-- Old Hillsbrad: Erozion hands out the incendiary bombs only on the quest
-- "Taretha's Diversion". A challenge group has no quest, so a level 80
-- character gets them too.
-- ----------------------------------------------------------------------------
DELETE FROM `conditions` WHERE `SourceTypeOrReferenceId` = 15 AND `SourceGroup` = 7769 AND `SourceEntry` = 0 AND `ElseGroup` = 80;
INSERT INTO `conditions` (`SourceTypeOrReferenceId`, `SourceGroup`, `SourceEntry`, `SourceId`, `ElseGroup`, `ConditionTypeOrReference`, `ConditionTarget`, `ConditionValue1`, `ConditionValue2`, `ConditionValue3`, `NegativeCondition`, `ErrorType`, `ErrorTextId`, `ScriptName`, `Comment`) VALUES
(15, 7769, 0, 0, 80, 2,  0, 25853, 1, 0, 1, 0, 0, '', 'Erozion - bombs for a level 80 player without them (Dungeon Challenge)'),
(15, 7769, 0, 0, 80, 27, 0, 80,    3, 0, 0, 0, 0, '', 'Erozion - bombs for a level 80 player without them (Dungeon Challenge)');

UPDATE `command` SET `help` = 'Syntax: .dchallenge start $dungeonId $level\r\nStarts a Dungeon Challenge run for you and your group, as the NPC does. The dungeon id is the map id, plus 10000 per wing.' WHERE `name` = 'dchallenge start';
UPDATE `command` SET `help` = 'Syntax: .dchallenge scale $dungeonId $trashHealth $trashDamage $bossHealth $bossDamage [$trashMelee $bossMelee]\r\nSets a dungeon''s factors until the next reload or restart (new runs and newly scaled creatures).' WHERE `name` = 'dchallenge scale';
