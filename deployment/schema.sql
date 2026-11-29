PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS scs_match_meta(key TEXT PRIMARY KEY,value TEXT NOT NULL) STRICT;
INSERT OR IGNORE INTO scs_match_meta VALUES('schema_version','2');
CREATE TABLE IF NOT EXISTS scs_match_clock(id INTEGER PRIMARY KEY CHECK(id=1),value INTEGER NOT NULL CHECK(value>=0)) STRICT;
INSERT OR IGNORE INTO scs_match_clock VALUES(1,0);
CREATE TABLE IF NOT EXISTS tournament_live_matches(
 id TEXT PRIMARY KEY,tournament_id TEXT NOT NULL,club_id TEXT NOT NULL,match_key TEXT NOT NULL,parent_key TEXT NOT NULL,
 source_session_id TEXT,source_round INTEGER,event TEXT NOT NULL DEFAULT '{}' CHECK(json_valid(event)),data TEXT NOT NULL DEFAULT '{}' CHECK(json_valid(data)),
 status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN('pending','assigned','playing','submitted','approved','removed')),court INTEGER CHECK(court IS NULL OR court BETWEEN 1 AND 64),
 revision INTEGER NOT NULL UNIQUE,updated_at TEXT NOT NULL,direct_publication INTEGER NOT NULL DEFAULT 1 CHECK(direct_publication=1),last_operation TEXT,
 UNIQUE(tournament_id,match_key)
) STRICT;
CREATE UNIQUE INDEX IF NOT EXISTS scs_d1_occupied_court ON tournament_live_matches(club_id,parent_key,court) WHERE court IS NOT NULL AND status IN('assigned','playing','submitted');
CREATE INDEX IF NOT EXISTS scs_d1_club_feed ON tournament_live_matches(club_id,revision);
CREATE INDEX IF NOT EXISTS scs_d1_active_club ON tournament_live_matches(club_id,status,court);
CREATE TABLE IF NOT EXISTS scs_match_passwords(match_id TEXT PRIMARY KEY REFERENCES tournament_live_matches(id) ON DELETE CASCADE,secret_ciphertext TEXT NOT NULL) STRICT;
CREATE TABLE IF NOT EXISTS scs_match_receipts(match_id TEXT NOT NULL REFERENCES tournament_live_matches(id),request_id TEXT NOT NULL,operation TEXT NOT NULL,revision INTEGER NOT NULL,PRIMARY KEY(match_id,request_id)) STRICT;
CREATE TRIGGER IF NOT EXISTS scs_d1_approved_lock BEFORE UPDATE ON tournament_live_matches WHEN OLD.status='approved' BEGIN SELECT RAISE(ABORT,'MATCH_APPROVED'); END;
CREATE TRIGGER IF NOT EXISTS scs_d1_approved_delete_lock BEFORE DELETE ON tournament_live_matches WHEN OLD.status='approved' BEGIN SELECT RAISE(ABORT,'MATCH_APPROVED'); END;
CREATE TRIGGER IF NOT EXISTS scs_d1_password_approved_lock BEFORE UPDATE ON scs_match_passwords WHEN EXISTS(SELECT 1 FROM tournament_live_matches WHERE id=OLD.match_id AND status='approved') BEGIN SELECT RAISE(ABORT,'MATCH_APPROVED'); END;
