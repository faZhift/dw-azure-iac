-- The review app's tables (stage 07, PR 07-8c1; design sections 5.1, 5.3,
-- 5.5 and decision D11). Applied by scripts/Update-ReviewDatabase.ps1, as
-- the pipeline identity (a member of the server's Entra admin group).
-- Idempotent: every statement checks first, so an interrupted run can
-- simply run again. "GO" lines separate the batches (the runner splits
-- on them), so nothing compiles against a table created in its batch.

-- Sessions: the hash of each session ID (never the ID itself), its
-- persona and its expiry. An ordinary table: sign-out and expiry delete.
IF OBJECT_ID(N'dbo.sessions', N'U') IS NULL
    CREATE TABLE dbo.sessions (
        id_hash    CHAR(64)     NOT NULL CONSTRAINT pk_sessions PRIMARY KEY,
        persona    VARCHAR(100) NOT NULL,
        created_at DATETIME2(3) NOT NULL CONSTRAINT df_sessions_created DEFAULT SYSUTCDATETIME(),
        expires_at DATETIME2(3) NOT NULL
    );
GO

-- Coding: every decision on a document, by whom and when. An APPEND-ONLY
-- LEDGER table: SQL itself refuses any UPDATE or DELETE, for everyone -
-- the database administrator included - and the database's ledger digest
-- shows any tampering with what was inserted. A change of mind is a new
-- row; the latest row is the current coding, the earlier ones its history.
IF OBJECT_ID(N'dbo.coding', N'U') IS NULL
    CREATE TABLE dbo.coding (
        id           BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_coding PRIMARY KEY,
        matter_id    VARCHAR(20)   NOT NULL,
        document_id  VARCHAR(20)   NOT NULL,
        responsive   VARCHAR(16)   NULL CONSTRAINT ck_coding_responsive CHECK (responsive IN ('responsive', 'not-responsive')),
        privileged   BIT           NOT NULL,
        confidential BIT           NOT NULL,
        hot          BIT           NOT NULL,
        note         NVARCHAR(500) NULL,
        persona      VARCHAR(100)  NOT NULL,
        session_ref  CHAR(12)      NOT NULL,
        coded_at     DATETIME2(3)  NOT NULL CONSTRAINT df_coding_at DEFAULT SYSUTCDATETIME()
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_coding_document' AND object_id = OBJECT_ID(N'dbo.coding'))
    CREATE INDEX ix_coding_document ON dbo.coding (matter_id, document_id, id);
GO

-- Audit events (section 5.5): the same events the app writes to its log,
-- kept tamper-evident in the database too. Append-only ledger as well.
IF OBJECT_ID(N'dbo.audit_events', N'U') IS NULL
    CREATE TABLE dbo.audit_events (
        id          BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT pk_audit_events PRIMARY KEY,
        at          DATETIME2(3)  NOT NULL CONSTRAINT df_audit_at DEFAULT SYSUTCDATETIME(),
        event       VARCHAR(40)   NOT NULL,
        persona     VARCHAR(100)  NULL,
        session_ref CHAR(12)      NULL,
        matter_id   VARCHAR(20)   NULL,
        document_id VARCHAR(20)   NULL,
        detail      NVARCHAR(400) NULL
    ) WITH (LEDGER = ON (APPEND_ONLY = ON));
GO
