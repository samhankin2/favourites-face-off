# AGENTS.md

Working notes for any agent (or human) picking up this repository.

## What this is

"Cadbury Favourites Face-Off" — an office activity. Staff open one web page,
score the 11 chocolates in a box of Cadbury Favourites from 1 to 10, and submit.
Results go to SQLite on the Oracle VPS and show on a live leaderboard and a
results deck (`present.html`).

It is a fork of `samhankin2/biscuit-arena` and **shares that app's VPS**. The
two run side by side and must not touch each other:

| | Biscuit arena | This app |
| --- | --- | --- |
| Code | `/opt/biscuit-arena` | `/opt/favourites-face-off` |
| Data | `/var/lib/biscuit-arena` | `/var/lib/favourites-face-off` |
| Service | `arena` on :3000 | `favourites` on :3001 |
| Deploy script | `/usr/local/bin/arena-deploy` | `/usr/local/bin/favourites-deploy` |
| Hostname | `arena.152.69.178.242.sslip.io` | `favourites.152.69.178.242.sslip.io` |
| Frontend | `samhankin2.github.io/biscuit-arena/` | `samhankin2.github.io/favourites-face-off/` |

Both Caddy site blocks live in the one `/etc/caddy/Caddyfile`. Never replace
that file — append or edit this app's block only.

## Read this first

**`docs/DEPLOYMENT.md`** — the playbook from the biscuit arena (Oracle quirks,
iptables, sslip.io + Let's Encrypt, the CI→SSH pipeline, verification). Its
top section describes how this app slots in.

## Ground rules

- **No secrets in the repo.** CI uses the secret `ARENA_SSH_KEY` (same key as
  biscuit-arena). The admin password goes in `/etc/favourites-face-off.env` on
  the VPS.
- **The database is not in the repo** and deploys never touch it.
- **Relative asset paths** in `public/` — Pages serves from `/favourites-face-off/`.
- **The API origin is injected at deploy time** by the Pages workflow (default
  `https://favourites.152.69.178.242.sslip.io`, override with the
  `API_BASE_URL` variable). Don't edit `public/api-config.js` for production.
- **Push to `main` deploys everything.** Check the Actions tab after pushing.
- Internals still say `biscuits` (table, API field). Don't rename them: the ids
  are the join key and the deck/admin read those fields.

## Commands

```bash
node server.js                       # run locally on :3000
node --check public/app.js           # syntax check
python scripts/prepare-photos.py *.jpg   # real photos -> public/chocolates/<id>.webp
```

## Verifying a change

- `curl https://favourites.152.69.178.242.sslip.io/api/health` →
  `{"ok":true,"submissions":N,"commit":"<sha>"}` — `commit` is what's live.
- `curl https://samhankin2.github.io/favourites-face-off/api-config.js` shows
  the API origin the frontend uses.
- For UI work, drive the live Pages URL in a headless browser at phone widths
  (320–430 px): no console errors, no horizontal overflow.
