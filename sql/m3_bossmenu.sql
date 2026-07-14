CREATE TABLE IF NOT EXISTS `m3_bossmenu_payroll` (
    `group`       VARCHAR(50) NOT NULL,
    `enabled`     TINYINT(1)  NOT NULL DEFAULT 0,
    `intervalMin` INT         NOT NULL DEFAULT 60,
    `lastPaid`    TIMESTAMP   NULL DEFAULT NULL,
    PRIMARY KEY (`group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `m3_bossmenu_salaries` (
    `group`  VARCHAR(50) NOT NULL,
    `grade`  INT         NOT NULL,
    `amount` INT         NOT NULL DEFAULT 0,
    PRIMARY KEY (`group`, `grade`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `m3_bossmenu_accounts` (
    `group`     VARCHAR(50) NOT NULL,
    `charId`    INT         NOT NULL,
    `accountId` INT         NOT NULL,
    PRIMARY KEY (`group`, `charId`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `m3_bossmenu_locations` (
    `group` VARCHAR(50) NOT NULL,
    `x`     DOUBLE      NOT NULL,
    `y`     DOUBLE      NOT NULL,
    `z`     DOUBLE      NOT NULL,
    `label` VARCHAR(64) DEFAULT 'Open bossmenu',
    PRIMARY KEY (`group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
