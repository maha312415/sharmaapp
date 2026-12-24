-- Migration 002: Veg / Non-Veg person counts.
-- Adds two nullable columns and their range checks to `events`. Each of the four
-- is checked separately and only the missing ones are added, so it can be run
-- again, or after a partly applied attempt. It deletes and rewrites no records.
-- Works on MySQL 8.0.16+ and MariaDB 10.4+.
-- A range check is skipped (not an error) while stored values would violate it;
-- correct those rows and run this file again.
-- Back up the database first, select the application database, then import this
-- file BEFORE uploading the new PHP code.

SET @ddl := IF((SELECT COUNT(*) FROM information_schema.columns
      WHERE table_schema = DATABASE() AND table_name = 'events' AND column_name = 'veg_count') = 0,
  'ALTER TABLE `events` ADD COLUMN `veg_count` INT UNSIGNED NULL AFTER `notes`',
  'DO 0');
PREPARE migration_002 FROM @ddl;
EXECUTE migration_002;
DEALLOCATE PREPARE migration_002;

SET @ddl := IF((SELECT COUNT(*) FROM information_schema.columns
      WHERE table_schema = DATABASE() AND table_name = 'events' AND column_name = 'non_veg_count') = 0,
  'ALTER TABLE `events` ADD COLUMN `non_veg_count` INT UNSIGNED NULL AFTER `veg_count`',
  'DO 0');
PREPARE migration_002 FROM @ddl;
EXECUTE migration_002;
DEALLOCATE PREPARE migration_002;

SET @ddl := IF((SELECT COUNT(*) FROM information_schema.table_constraints
      WHERE table_schema = DATABASE() AND table_name = 'events' AND constraint_name = 'chk_events_veg') = 0
  AND (SELECT COUNT(*) FROM `events` WHERE `veg_count` NOT BETWEEN 1 AND 100000) = 0,
  'ALTER TABLE `events` ADD CONSTRAINT `chk_events_veg` CHECK (`veg_count` IS NULL OR `veg_count` BETWEEN 1 AND 100000)',
  'DO 0');
PREPARE migration_002 FROM @ddl;
EXECUTE migration_002;
DEALLOCATE PREPARE migration_002;

SET @ddl := IF((SELECT COUNT(*) FROM information_schema.table_constraints
      WHERE table_schema = DATABASE() AND table_name = 'events' AND constraint_name = 'chk_events_non_veg') = 0
  AND (SELECT COUNT(*) FROM `events` WHERE `non_veg_count` NOT BETWEEN 1 AND 100000) = 0,
  'ALTER TABLE `events` ADD CONSTRAINT `chk_events_non_veg` CHECK (`non_veg_count` IS NULL OR `non_veg_count` BETWEEN 1 AND 100000)',
  'DO 0');
PREPARE migration_002 FROM @ddl;
EXECUTE migration_002;
DEALLOCATE PREPARE migration_002;

INSERT IGNORE INTO `schema_version` (`version`, `description`)
VALUES (2, 'Veg and Non-Veg person counts on events');
