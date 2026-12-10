-- Six-digit email verification codes.
--
-- Only an Argon2id hash of the code is stored. A challenge is single-use, expires
-- after a short window, and is invalidated when a newer code is issued or when
-- too many attempts have failed. The raw code never reaches the database or logs.

CREATE TABLE email_otp_challenges (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code_hash text NOT NULL,
    attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    max_attempts integer NOT NULL DEFAULT 5 CHECK (max_attempts > 0),
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    consumed_at timestamptz,
    invalidated_at timestamptz
);

CREATE INDEX email_otp_challenges_user_created_idx
    ON email_otp_challenges (user_id, created_at DESC);

-- At most one live code per account. Issuing a new code invalidates the old one
-- in the same transaction, so a user cannot have two valid six-digit codes.
CREATE UNIQUE INDEX email_otp_challenges_one_active
    ON email_otp_challenges (user_id)
    WHERE consumed_at IS NULL AND invalidated_at IS NULL;
