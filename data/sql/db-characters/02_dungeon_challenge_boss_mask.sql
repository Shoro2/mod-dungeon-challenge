-- mod-dungeon-challenge: which encounters of a dungeon with listed bosses are
-- already credited (bit = position - 1), so that a restored run counts none twice.
SET @ddl := IF((SELECT COUNT(*) FROM `information_schema`.`COLUMNS`
    WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'dungeon_challenge_active' AND `COLUMN_NAME` = 'boss_mask') = 0,
    'ALTER TABLE `dungeon_challenge_active` ADD COLUMN `boss_mask` BIGINT UNSIGNED NOT NULL DEFAULT 0', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;
