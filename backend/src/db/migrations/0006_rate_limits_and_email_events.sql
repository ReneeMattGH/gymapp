-- Shared HTTP rate-limit counters. Keeping them in PostgreSQL means every
-- backend instance enforces the same limits without adding Redis.
CREATE TABLE rate_limit_counters (
    bucket text NOT NULL,
    key text NOT NULL,
    hits integer NOT NULL CHECK (hits >= 0),
    reset_at timestamptz NOT NULL,
    PRIMARY KEY (bucket, key)
);

CREATE INDEX rate_limit_counters_reset_idx ON rate_limit_counters (reset_at);

-- Delivery status events forwarded by the email provider's webhook (Resend
-- via Svix). Only provider identifiers and event types are stored; never the
-- recipient address, subject, body or any code/token.
CREATE TABLE email_delivery_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    provider text NOT NULL,
    provider_message_id text NOT NULL,
    event_type text NOT NULL,
    occurred_at timestamptz NOT NULL DEFAULT now(),
    received_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_message_id, event_type)
);

CREATE INDEX email_delivery_events_message_idx
    ON email_delivery_events (provider, provider_message_id);
