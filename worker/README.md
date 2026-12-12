# EyeGram Control Worker

Cloudflare Worker + D1 control plane for EyeGram/TGhost. It provides a protected admin UI, bans/restrictions, per-user feature policy, expiring overrides, session revocation and an audit log.

## Deploy

1. Create D1: `wrangler d1 create eyegram-control` and copy its ID into `wrangler.toml`.
2. Apply schema: `wrangler d1 execute eyegram-control --remote --file schema.sql`.
3. Generate an admin password hash locally with `node scripts/hash-password.mjs "a-long-password"`.
4. Add `ADMIN_PASSWORD_HASH`, `SESSION_SECRET` and optionally `TELEGRAM_BOT_TOKEN` using `wrangler secret put`.
5. Run `wrangler deploy` and open `/admin`.

Never commit plaintext passwords, bot tokens, Cloudflare tokens or generated hashes. The administrator row for `+79933234320` is created only after the first valid login.

## Security model

- Admin identity is the configured E.164 phone plus a PBKDF2-protected password; cookies are Secure, HttpOnly and SameSite=Strict.
- App identities use Telegram Login data verified with Telegram's HMAC algorithm and a five-minute replay window.
- Server policy is authoritative only for EyeGram-controlled functionality. It cannot revoke core Telegram account capabilities that are executed directly by TDLib.
- Every administrative mutation is written to `audit_log`; banning revokes active server sessions.


