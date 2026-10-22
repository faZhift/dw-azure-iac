-- Productions and expiring links (stage 07, PR 07-8d2; design section
-- 5.4, decision D7). Every table is an APPEND-ONLY LEDGER table, like
-- coding and audit_events: nothing about a production, its approval, its
-- links or their downloads can be changed or deleted afterwards - by the
-- app, the pipeline or the database administrator. State changes are new
-- rows: a revocation is a row, the download count is a count of rows.
-- Idempotent, batches separated by "GO" (see 001-review-core.sql).

-- A production: one matter's documents coded responsive and not
-- privileged, numbered DW000001 onwards per matter. Two builds of the same
-- matter at the same moment would take the same first number: the unique
-- (matter_id, bates_first) refuses the second.
IF OBJECT_ID(N'dbo.productions', N'U') IS NULL
    CREATE TABLE dbo.productions (
        id              BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_productions PRIMARY KEY,
        production_id   VARCHAR(30)  NOT NULL CONSTRAINT uq_productions_id UNIQUE,
        matter_id       VARCHAR(20)  NOT NULL,
        bates_first     INT          NOT NULL,
        bates_last      INT          NOT NULL,
        documents       INT          NOT NULL,
        withheld        INT          NOT NULL,
        manifest_sha256 CHAR(64)     NOT NULL,
        built_by        VARCHAR(100) NOT NULL,
        session_ref     CHAR(12)     NOT NULL,
        built_at        DATETIME2(3) NOT NULL CONSTRAINT df_productions_at DEFAULT SYSUTCDATETIME(),
        CONSTRAINT uq_productions_bates UNIQUE (matter_id, bates_first),
        CONSTRAINT ck_productions_range CHECK (bates_first >= 1 AND bates_last >= bates_first)
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

-- Each file written to productions/<production id>/ in the matter's
-- container, with its SHA-256: a download is checked against it.
IF OBJECT_ID(N'dbo.production_files', N'U') IS NULL
    CREATE TABLE dbo.production_files (
        id            BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_production_files PRIMARY KEY,
        production_id VARCHAR(30) NOT NULL,
        file_name     VARCHAR(60) NOT NULL,
        document_id   VARCHAR(20) NULL, -- NULL for the privilege log and the manifest
        bates         VARCHAR(12) NULL,
        sha256        CHAR(64)    NOT NULL,
        bytes         INT         NOT NULL,
        CONSTRAINT uq_production_files UNIQUE (production_id, file_name)
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

-- The client's approval before anything is issued (SOD-06): a client
-- attorney approves one exact production - the SHA-256 of its manifest.
IF OBJECT_ID(N'dbo.production_approvals', N'U') IS NULL
    CREATE TABLE dbo.production_approvals (
        id              BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_production_approvals PRIMARY KEY,
        production_id   VARCHAR(30)  NOT NULL,
        manifest_sha256 CHAR(64)     NOT NULL,
        approved_by     VARCHAR(100) NOT NULL,
        session_ref     CHAR(12)     NOT NULL,
        approved_at     DATETIME2(3) NOT NULL CONSTRAINT df_production_approvals_at DEFAULT SYSUTCDATETIME()
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

-- Links: only the SHA-256 of the access code is stored; the code itself
-- is shown once and never logged (decision D7: 7 days by default, 14 at
-- most - the app refuses more).
IF OBJECT_ID(N'dbo.production_links', N'U') IS NULL
    CREATE TABLE dbo.production_links (
        id            BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_production_links PRIMARY KEY,
        link_id       CHAR(16)     NOT NULL CONSTRAINT uq_production_links_id UNIQUE,
        production_id VARCHAR(30)  NOT NULL,
        code_sha256   CHAR(64)     NOT NULL,
        expires_at    DATETIME2(3) NOT NULL,
        issued_by     VARCHAR(100) NOT NULL,
        session_ref   CHAR(12)     NOT NULL,
        issued_at     DATETIME2(3) NOT NULL CONSTRAINT df_production_links_at DEFAULT SYSUTCDATETIME()
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

IF OBJECT_ID(N'dbo.link_revocations', N'U') IS NULL
    CREATE TABLE dbo.link_revocations (
        id          BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_link_revocations PRIMARY KEY,
        link_id     CHAR(16)     NOT NULL,
        revoked_by  VARCHAR(100) NOT NULL,
        session_ref CHAR(12)     NOT NULL,
        revoked_at  DATETIME2(3) NOT NULL CONSTRAINT df_link_revocations_at DEFAULT SYSUTCDATETIME()
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

-- Every download: which file, its hash, and the address it went to.
IF OBJECT_ID(N'dbo.link_downloads', N'U') IS NULL
    CREATE TABLE dbo.link_downloads (
        id             BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_link_downloads PRIMARY KEY,
        link_id        CHAR(16)     NOT NULL,
        file_name      VARCHAR(60)  NOT NULL,
        sha256         CHAR(64)     NOT NULL,
        client_address VARCHAR(64)  NULL,
        downloaded_at  DATETIME2(3) NOT NULL CONSTRAINT df_link_downloads_at DEFAULT SYSUTCDATETIME()
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_production_links_production' AND object_id = OBJECT_ID(N'dbo.production_links'))
    CREATE INDEX ix_production_links_production ON dbo.production_links (production_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_link_revocations_link' AND object_id = OBJECT_ID(N'dbo.link_revocations'))
    CREATE INDEX ix_link_revocations_link ON dbo.link_revocations (link_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_link_downloads_link' AND object_id = OBJECT_ID(N'dbo.link_downloads'))
    CREATE INDEX ix_link_downloads_link ON dbo.link_downloads (link_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_production_approvals_production' AND object_id = OBJECT_ID(N'dbo.production_approvals'))
    CREATE INDEX ix_production_approvals_production ON dbo.production_approvals (production_id);
GO
