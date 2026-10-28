CREATE TABLE auth_sessions (
 id uuid PRIMARY KEY, user_id bigint NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL,
 revoked_at timestamptz, device_label text NOT NULL DEFAULT 'Android'
);
CREATE TABLE refresh_tokens (
 token_hash text PRIMARY KEY, session_id uuid NOT NULL REFERENCES auth_sessions(id) ON DELETE CASCADE,
 created_at timestamptz NOT NULL DEFAULT now(), used_at timestamptz
);
CREATE INDEX myflow_sessions_user ON auth_sessions(user_id);
CREATE TABLE auth_rate_limits (
 bucket_hash text NOT NULL, window_start timestamptz NOT NULL, attempts integer NOT NULL,
 PRIMARY KEY(bucket_hash, window_start)
);
