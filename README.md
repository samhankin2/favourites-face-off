# Cadbury Favourites Face-Off

An office activity: everybody scans one QR code with their phone, scores the 11
chocolates in a box of Cadbury Favourites from 1 to 10, and watches the live
leaderboard. Afterwards `present.html` turns the votes into a results deck.

Forked from [biscuit-arena](https://github.com/samhankin2/biscuit-arena) and
runs **next to it on the same VPS**. The database and API still call the
things being rated `biscuits`; only the names changed.

| Piece | Where |
| --- | --- |
| Phone page (QR points here) | `https://samhankin2.github.io/favourites-face-off/` |
| Results deck | `https://samhankin2.github.io/favourites-face-off/present.html` (press N and enter the admin password to show names) |
| Admin | `https://samhankin2.github.io/favourites-face-off/admin.html` |
| API | `https://favourites.152.69.178.242.sslip.io` (port 3001 on the arena VPS) |

```
public/              static frontend (no build step) — what GitHub Pages publishes
public/chocolates/   wrapper art per chocolate (drawn SVGs, or photos via the script below)
server.js            API + static server (node:http + node:sqlite, zero deps)
data/config.json     the chocolates, the title, the 1–10 scale, the two groups
deploy/              VPS install script, deploy script, systemd unit, Caddy block
scripts/             prepare-photos.py
```

## Run it locally

Node 22.5+, no `npm install`:

```bash
node server.js            # http://localhost:3000
```

## First-time setup (once)

1. **Make the repo public** (Settings → General → Danger zone). Free GitHub
   Pages needs it, and the VPS clones it without credentials.
2. **Enable Pages**: Settings → Pages → Source: **GitHub Actions**. Re-run the
   "Deploy frontend to GitHub Pages" workflow (Actions tab) if it already ran.
3. **Install on the VPS** (adds a second service; the arena is untouched):

   ```bash
   ssh -i ~/.ssh/biscuit_arena_oracle ubuntu@152.69.178.242 \
     "curl -fsSL https://raw.githubusercontent.com/samhankin2/favourites-face-off/main/deploy/install-on-vps.sh | sudo bash"
   ```

4. **Add the CI deploy key**: Settings → Secrets and variables → Actions →
   New secret `ARENA_SSH_KEY` = the same private key as the biscuit-arena repo
   (`C:\Users\hanki\.oci\arena_ci_key`). Without it the deploy workflow skips
   with a warning instead of failing.
5. Optional: set the admin password on the VPS —
   `echo 'ADMIN_PASSWORD=...' | sudo tee /etc/favourites-face-off.env && sudo systemctl restart favourites`
   (the default is `shinechoccomp`).

The workflows default to `ARENA_HOST=152.69.178.242` and
`API_BASE_URL=https://favourites.152.69.178.242.sslip.io`; set those repository
variables only to override them.

## Deploying changes

Push to `main`. The Pages workflow publishes `public/`; the deploy workflow
SSHes to the VPS and runs `/usr/local/bin/favourites-deploy`, which
fast-forwards, restarts `favourites`, health-checks `127.0.0.1:3001` and rolls
back if it fails. Check what's live:

```bash
curl https://favourites.152.69.178.242.sslip.io/api/health
# {"ok":true,"submissions":0,"commit":"<sha>"}
```

## Day-of operations

```bash
systemctl status favourites         journalctl -u favourites -f
sudo cp /var/lib/favourites-face-off/arena.db ~/favourites-$(date +%F).db   # backup
```

**Change the chocolates** — edit `data/config.json` and push. Each item has an
`id` (the join key for ratings — don't rename once people have voted), `name`,
`image` (path relative to the page), `emoji` fallback, and `pack` (which of the
two `groups` the results deck pits against each other). `scale` is the top
score.

**Swap in real photos** — name each photo after the chocolate's id
(`cherry-ripe.jpg`, …) and run `python scripts/prepare-photos.py <photos>`
(needs `pip install pillow`). It trims the background, scales to 360 px wide,
writes `public/chocolates/<id>.webp` and repoints the config.

**Clear all submissions** — set `"resetSubmissions"` in `data/config.json` to a
new value (e.g. today's date) and push. On restart the database is backed up
next to itself, then emptied. Runs once per value.

**Print the QR** — point any QR generator at the Pages URL; line on the
printout: *"Scan, score every chocolate out of 10, submit."*

## API

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/api/config` | Title, scale, groups, the chocolates |
| GET | `/api/results` | Leaderboard: averages, votes, leader |
| GET | `/api/health` | Liveness, submission count, deployed commit |
| GET | `/api/show` | Anonymised scores + comments for the results deck |
| GET | `/api/my-submission?device=` | This device's earlier submission, for editing |
| POST | `/api/submissions` | `{ name, comment?, deviceId, ratings:[{ id, score, comment? }] }` |
| * | `/api/admin/...` | Needs `x-admin-password` |

`score` is an integer from 1 to `scale` (10). One submission per device; a
resubmission replaces it. No authentication beyond the admin password — fine
for an office event.
