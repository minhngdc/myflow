CREATE TABLE group_invites (
 id uuid PRIMARY KEY, group_id bigint NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
 token_hash text NOT NULL UNIQUE, created_by bigint NOT NULL REFERENCES users(id),
 created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL,
 revoked_at timestamptz, max_uses integer NOT NULL CHECK(max_uses > 0),
 use_count integer NOT NULL DEFAULT 0 CHECK(use_count >= 0)
);
CREATE TABLE group_join_requests (
 group_id bigint NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
 user_id bigint NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 status text NOT NULL CHECK(status IN ('pending','approved','rejected','blocked')),
 requested_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz,
 PRIMARY KEY(group_id,user_id)
);
CREATE TABLE availability_shares (
 group_id bigint NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
 user_id bigint NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 consent boolean NOT NULL DEFAULT false, version bigint NOT NULL DEFAULT 1,
 schema_version integer NOT NULL DEFAULT 1 CHECK(schema_version=1),
 window_start timestamptz, window_end timestamptz, resolution_min integer,
 bitmap text, captured_at timestamptz, updated_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz,
 PRIMARY KEY(group_id,user_id), CHECK(window_end > window_start),
 CHECK(resolution_min IN (15,30,60)), CHECK(bitmap IS NULL OR bitmap ~ '^[bf?]+$')
);
CREATE TABLE group_meetings (
 id uuid PRIMARY KEY, group_id bigint NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
 created_by bigint NOT NULL REFERENCES users(id), title text NOT NULL,
 start_at timestamptz NOT NULL, end_at timestamptz NOT NULL CHECK(end_at > start_at),
 timezone text NOT NULL, version bigint NOT NULL DEFAULT 1,
 status text NOT NULL DEFAULT 'confirmed' CHECK(status IN ('confirmed','cancelled')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE meeting_responses (
 meeting_id uuid NOT NULL REFERENCES group_meetings(id) ON DELETE CASCADE,
 user_id bigint NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 response text NOT NULL CHECK(response IN ('accepted','declined')),
 updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(meeting_id,user_id)
);
CREATE INDEX myflow_meetings_group_start ON group_meetings(group_id,start_at);
