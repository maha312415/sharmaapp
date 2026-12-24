-- =============================================================================
--  Varma & Sharma Caters - Event Management Database
--  Stage 1 : Database schema
--
--  Compatible with : MySQL 8.0.16+  /  MariaDB 10.4+   (CHECK constraints are
--                    enforced from those versions onward)
--  Engine / charset: InnoDB, utf8mb4 (required for Tamil text)
--  Time zone rule  : every DATETIME column is stored in UTC. The PHP API sets
--                    the session time zone to +00:00; the app converts to IST.
--                    event_date / event_time are NOT converted - they are the
--                    wall-clock date and time of the event as typed by staff.
--
--  IMPORTANT: this file deliberately contains NO users and NO sample data.
--  Create the first administrator with:   php backend/tools/create_admin.php
--  (delivered in Stage 2) so no password ever lives in this file.
--
--  Usage:
--    mysql -u root -p < database/schema.sql
--  The script creates the database `varma_sharma_caters` if it is missing.
--  On shared hosting, where you cannot CREATE DATABASE, create the database in
--  cPanel, delete the two lines "CREATE DATABASE ..." / "USE ..." and import
--  the rest into that database from phpMyAdmin.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS `varma_sharma_caters`
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE `varma_sharma_caters`;

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- -----------------------------------------------------------------------------
-- 0. schema_version  - lets later stages run safe, ordered migrations
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `schema_version` (
  `version`     INT UNSIGNED NOT NULL,
  `description` VARCHAR(255)  NOT NULL,
  `applied_at`  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`version`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 1. users  - administrators and staff
--    * password_hash holds a PHP password_hash() value (bcrypt/argon2id);
--      plain passwords are never stored.
--    * Users are deactivated (is_active = 0) or soft-deleted, never hard
--      deleted, so historical events always keep a valid creator.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `users` (
  `id`                   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `username`             VARCHAR(50)     NOT NULL,
  `password_hash`        VARCHAR(255)    NOT NULL,
  `full_name`            VARCHAR(120)    NOT NULL,
  `phone`                VARCHAR(15)     NULL,
  `role`                 ENUM('admin','staff') NOT NULL DEFAULT 'staff',
  `is_active`            TINYINT(1)      NOT NULL DEFAULT 1,
  `must_change_password` TINYINT(1)      NOT NULL DEFAULT 0,
  `failed_login_count`   SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  `locked_until`         DATETIME        NULL,
  `last_login_at`        DATETIME        NULL,
  `password_changed_at`  DATETIME        NULL,
  `created_by`           BIGINT UNSIGNED NULL,
  `created_at`           DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`           DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at`           DATETIME        NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_users_username` (`username`),
  KEY `idx_users_role_active` (`role`, `is_active`),
  CONSTRAINT `fk_users_created_by` FOREIGN KEY (`created_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_users_username` CHECK (`username` REGEXP '^[A-Za-z0-9._-]{3,50}$'),
  CONSTRAINT `chk_users_phone`    CHECK (`phone` IS NULL OR `phone` REGEXP '^[+]?[0-9]{10,14}$')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 2. user_sessions  - secure login sessions
--    The app receives a random opaque token; only its SHA-256 hash is stored,
--    so a database leak does not reveal usable tokens. Logout sets revoked_at.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `user_sessions` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`      BIGINT UNSIGNED NOT NULL,
  `token_hash`   CHAR(64)        NOT NULL,
  `device_label` VARCHAR(100)    NULL,
  `ip_address`   VARCHAR(45)     NULL,
  `user_agent`   VARCHAR(255)    NULL,
  `created_at`   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `last_used_at` DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `expires_at`   DATETIME        NOT NULL,
  `revoked_at`   DATETIME        NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_sessions_token` (`token_hash`),
  KEY `idx_sessions_user` (`user_id`, `revoked_at`),
  KEY `idx_sessions_expiry` (`expires_at`),
  CONSTRAINT `fk_sessions_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 3. login_attempts  - brute-force throttling (per IP and per username)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `login_attempts` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `username`     VARCHAR(50)     NOT NULL,
  `ip_address`   VARCHAR(45)     NOT NULL,
  `was_success`  TINYINT(1)      NOT NULL DEFAULT 0,
  `attempted_at` DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_attempts_ip_time`   (`ip_address`, `attempted_at`),
  KEY `idx_attempts_user_time` (`username`, `attempted_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 4. password_reset_requests  - "Forgot Password?" flow
--    Users have no e-mail address, so a staff member submits a request, an
--    administrator sees it in User Management and issues a temporary password
--    (users.must_change_password = 1). Administrators who forget their own
--    password use backend/tools/reset_admin_password.php on the server.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `password_reset_requests` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`      BIGINT UNSIGNED NOT NULL,
  `status`       ENUM('pending','completed','rejected') NOT NULL DEFAULT 'pending',
  `requested_ip` VARCHAR(45)     NULL,
  `requested_at` DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `handled_by`   BIGINT UNSIGNED NULL,
  `handled_at`   DATETIME        NULL,
  PRIMARY KEY (`id`),
  KEY `idx_reset_status` (`status`, `requested_at`),
  KEY `idx_reset_user`   (`user_id`),
  CONSTRAINT `fk_reset_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_reset_handler` FOREIGN KEY (`handled_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 5. food_catalog  - admin-managed list of food items
--    Requirement: "Allow the administrator to add or edit food items".
--    The original app shipped a built-in ingredient/product list
--    (items_data.dart). It lives here instead so the administrator can edit it.
--    The catalog starts EMPTY; see docs/02_DATABASE_ARCHITECTURE.md for the
--    optional import of the items recovered from the original APK.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `food_catalog` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `name`         VARCHAR(150)    NOT NULL,
  `default_unit` VARCHAR(30)     NULL,
  `is_active`    TINYINT(1)      NOT NULL DEFAULT 1,
  `created_by`   BIGINT UNSIGNED NULL,
  `updated_by`   BIGINT UNSIGNED NULL,
  `created_at`   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_catalog_name` (`name`),
  KEY `idx_catalog_active` (`is_active`, `name`),
  CONSTRAINT `fk_catalog_created_by` FOREIGN KEY (`created_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_catalog_updated_by` FOREIGN KEY (`updated_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_catalog_name` CHECK (CHAR_LENGTH(TRIM(`name`)) > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 6. events  - one row per catering event (the "நிகழ்ச்சி விவரம்" section)
--    * id         : internal numeric key used by foreign keys.
--    * event_uid  : random UUID, safe to expose in API URLs and PDFs.
--    * event_code : human readable unique number, e.g. VS-2026-000042.
--    * event_date : the date OF THE EVENT. All daily / weekly / monthly history
--                   filters use this column, never created_at.
--    * deleted_at : soft delete. Only an administrator can set it.
--    * row_version: incremented on every update; the API rejects an edit made
--                   from a stale copy (two people editing the same event).
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `events` (
  `id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_uid`      CHAR(36)        NOT NULL,
  `event_code`     VARCHAR(24)     NOT NULL,
  `customer_name`  VARCHAR(120)    NOT NULL,
  `customer_phone` VARCHAR(15)     NOT NULL,
  `event_location` VARCHAR(255)    NOT NULL,
  `event_date`     DATE            NOT NULL,
  `event_time`     TIME            NOT NULL,
  `notes`          TEXT            NULL,
  `veg_count`      INT UNSIGNED    NULL,
  `non_veg_count`  INT UNSIGNED    NULL,
  `row_version`    INT UNSIGNED    NOT NULL DEFAULT 1,
  `created_by`     BIGINT UNSIGNED NOT NULL,
  `updated_by`     BIGINT UNSIGNED NULL,
  `created_at`     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at`     DATETIME        NULL,
  `deleted_by`     BIGINT UNSIGNED NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_events_uid`  (`event_uid`),
  UNIQUE KEY `uq_events_code` (`event_code`),
  -- history screens: WHERE deleted_at IS NULL AND event_date BETWEEN ? AND ?
  KEY `idx_events_date`     (`deleted_at`, `event_date`, `event_time`),
  KEY `idx_events_phone`    (`customer_phone`),
  KEY `idx_events_customer` (`customer_name`),
  KEY `idx_events_creator`  (`created_by`),
  CONSTRAINT `fk_events_created_by` FOREIGN KEY (`created_by`)
    REFERENCES `users` (`id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_events_updated_by` FOREIGN KEY (`updated_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_events_deleted_by` FOREIGN KEY (`deleted_by`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_events_veg`      CHECK (`veg_count` IS NULL OR `veg_count` BETWEEN 1 AND 100000),
  CONSTRAINT `chk_events_non_veg`  CHECK (`non_veg_count` IS NULL OR `non_veg_count` BETWEEN 1 AND 100000),
  CONSTRAINT `chk_events_customer` CHECK (CHAR_LENGTH(TRIM(`customer_name`)) > 0),
  CONSTRAINT `chk_events_location` CHECK (CHAR_LENGTH(TRIM(`event_location`)) > 0),
  CONSTRAINT `chk_events_phone`    CHECK (`customer_phone` REGEXP '^[+]?[0-9]{10,14}$')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 7. event_food_items  - the 20-row food table ("உணவு விவரங்கள்")
--    Only rows that contain an item are stored. row_no (1-20) preserves the
--    position on the printed form. quantity is text because the form holds
--    values such as "50 kg", "200 pcs" or "2 cans".
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `event_food_items` (
  `id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_id`        BIGINT UNSIGNED NOT NULL,
  `row_no`          TINYINT UNSIGNED NOT NULL,
  `catalog_item_id` BIGINT UNSIGNED NULL,
  `item_name`       VARCHAR(150)    NOT NULL,
  `quantity`        VARCHAR(50)     NULL,
  `notes`           VARCHAR(255)    NULL,
  `created_at`      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_food_event_row` (`event_id`, `row_no`),
  KEY `idx_food_catalog` (`catalog_item_id`),
  CONSTRAINT `fk_food_event` FOREIGN KEY (`event_id`)
    REFERENCES `events` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_food_catalog` FOREIGN KEY (`catalog_item_id`)
    REFERENCES `food_catalog` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `chk_food_row_no` CHECK (`row_no` BETWEEN 1 AND 20),
  CONSTRAINT `chk_food_name`   CHECK (CHAR_LENGTH(TRIM(`item_name`)) > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 8. event_staff  - the staff block ("உணவு மற்றும் பணியாளர்கள் விவரம்")
--    Active types are service_students and cleaning. persons, ladies,
--    management and driver are retired: the values stay in the ENUM so that
--    old records are kept, but the API no longer accepts them.
--    The original printed form had six fixed staff types. Each has a count-or-name
--    field and a contact number, so there is at most one row per type per event.
--      persons          = நபர்கள்
--      service_students = சர்வீஸ் ஸ்டுடென்ட்ஸ்
--      cleaning         = கிளீனிங்
--      ladies           = லேடிஸ்
--      management       = மேனேஜ்மென்ட்
--      driver           = டிரைவர்
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `event_staff` (
  `id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_id`       BIGINT UNSIGNED NOT NULL,
  `staff_type`     ENUM('persons','service_students','cleaning','ladies','management','driver') NOT NULL,
  `name_or_count`  VARCHAR(100)    NULL,
  `contact_number` VARCHAR(15)     NULL,
  `created_at`     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_staff_event_type` (`event_id`, `staff_type`),
  CONSTRAINT `fk_staff_event` FOREIGN KEY (`event_id`)
    REFERENCES `events` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `chk_staff_contact` CHECK (`contact_number` IS NULL OR `contact_number` REGEXP '^[+]?[0-9]{10,14}$')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 9. event_pdfs  - PDF reference for every saved event
--    The PDF file itself is stored on the server OUTSIDE the web root
--    (backend/storage/pdfs/) and is only served through an authenticated API
--    endpoint. This table holds the reference. Each regeneration after an edit
--    creates a new version; exactly one row per event has is_current = 1.
--    (Daily / weekly / monthly reports are generated on demand from the
--    database and are not stored.)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `event_pdfs` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_id`     BIGINT UNSIGNED NOT NULL,
  `version`      INT UNSIGNED    NOT NULL DEFAULT 1,
  `file_path`    VARCHAR(255)    NOT NULL,
  `file_name`    VARCHAR(150)    NOT NULL,
  `file_size`    INT UNSIGNED    NOT NULL,
  `sha256`       CHAR(64)        NOT NULL,
  `is_current`   TINYINT(1)      NOT NULL DEFAULT 1,
  `generated_by` BIGINT UNSIGNED NOT NULL,
  `created_at`   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_pdf_event_version` (`event_id`, `version`),
  UNIQUE KEY `uq_pdf_path` (`file_path`),
  KEY `idx_pdf_current` (`event_id`, `is_current`),
  CONSTRAINT `fk_pdf_event` FOREIGN KEY (`event_id`)
    REFERENCES `events` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_pdf_user` FOREIGN KEY (`generated_by`)
    REFERENCES `users` (`id`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `chk_pdf_size` CHECK (`file_size` > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 10. activity_logs  - append-only audit trail
--     Logs logins, logouts, failed logins, event create / edit / delete, PDF
--     generation, report printing and user management. The API's database
--     account should have INSERT and SELECT only on this table (see docs).
--     username is copied into the row so the log stays readable if the user
--     is later removed.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `activity_logs` (
  `id`          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`     BIGINT UNSIGNED NULL,
  `username`    VARCHAR(50)     NULL,
  `action`      VARCHAR(40)     NOT NULL,
  `entity_type` VARCHAR(30)     NULL,
  `entity_id`   BIGINT UNSIGNED NULL,
  `details`     JSON            NULL,
  `ip_address`  VARCHAR(45)     NULL,
  `user_agent`  VARCHAR(255)    NULL,
  `created_at`  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_logs_user_time`   (`user_id`, `created_at`),
  KEY `idx_logs_action_time` (`action`, `created_at`),
  KEY `idx_logs_entity`      (`entity_type`, `entity_id`),
  KEY `idx_logs_time`        (`created_at`),
  CONSTRAINT `fk_logs_user` FOREIGN KEY (`user_id`)
    REFERENCES `users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 11. Convenience view used by the history lists (non-deleted events only,
--     with the number of food rows and the current PDF id).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW `v_event_list` AS
SELECT
  e.`id`, e.`event_uid`, e.`event_code`,
  e.`customer_name`, e.`customer_phone`, e.`event_location`,
  e.`event_date`, e.`event_time`,
  e.`created_by`, u.`full_name` AS `created_by_name`,
  e.`created_at`, e.`updated_at`,
  (SELECT COUNT(*) FROM `event_food_items` f WHERE f.`event_id` = e.`id`) AS `food_item_count`,
  (SELECT p.`id` FROM `event_pdfs` p WHERE p.`event_id` = e.`id` AND p.`is_current` = 1 LIMIT 1) AS `current_pdf_id`
FROM `events` e
JOIN `users` u ON u.`id` = e.`created_by`
WHERE e.`deleted_at` IS NULL;

SET FOREIGN_KEY_CHECKS = 1;

INSERT IGNORE INTO `schema_version` (`version`, `description`)
VALUES (1, 'Initial schema: users, sessions, events, food items, staff, PDFs, activity logs'),
       (2, 'Veg and Non-Veg person counts on events');
