# HOT POTATO — Setup, Architecture & Online Deployment Guide

## 1. Free Online Deployment (No Personal Laptop Needed!)

This project includes a ready-to-deploy **Render.com Blueprint** ([render.yaml](file:///c:/Users/GOD/Downloads/code/render.yaml)) + **PostgreSQL schema** ([backend/schema.postgres.sql](file:///c:/Users/GOD/Downloads/code/backend/schema.postgres.sql)) so players can register, log in, create rooms, and play from anywhere on mobile data or Wi-Fi without entering any IP address.

### Step A — Create a Free PostgreSQL Database (2 minutes)
1. Go to **[Neon.tech](https://neon.tech)** (or **[Supabase](https://supabase.com)**) and sign up free.
2. Create a new project/database (e.g. `hot-potato`).
3. Copy the **PostgreSQL Connection String** (`postgresql://user:pass@host/db?sslmode=require`).

*(Note: Tables are created automatically on first server startup!)*

### Step B — Push Code to GitHub
```powershell
cd c:\Users\GOD\Downloads\code
git init
git add .
git commit -m "HOT POTATO online multiplayer with NFC + BLE tap-to-pass"
git branch -M main
git remote add origin https://github.com/<YOUR-USERNAME>/hot-potato.git
git push -u origin main
```

### Step C — Deploy Backend on Render.com (Free)
1. Go to **[render.com](https://render.com)** → **New → Blueprint**.
2. Select your `hot-potato` GitHub repository (Render reads `render.yaml` automatically).
3. When prompted for **`DATABASE_URL`**, paste your Neon/Supabase PostgreSQL connection string.
4. Click **Apply**.
5. Once live, copy your HTTPS URL (for example: `https://hot-potato-server.onrender.com`).
6. Test it in a browser: `https://hot-potato-server.onrender.com/api/health` → should show `"ok":true`.

### Step D — Build the Online Android APK (Zero IP Setup Required!)
Option 1 — **GitHub Actions (recommended, free):**
1. Open your GitHub repo → **Actions → Build HOT POTATO (Backend + Android APK) → Run workflow**.
2. Paste your Render HTTPS URL into `api_base_url` (e.g. `https://hot-potato-server.onrender.com`).
3. Download `hot-potato-debug-apk` or `hot-potato-release-apk` from **Artifacts**.

Option 2 — **Local Flutter build:**
```powershell
cd c:\Users\GOD\Downloads\code\flutter_app
flutter build apk --release --dart-define=API_BASE_URL=https://hot-potato-server.onrender.com
```

Everyone who installs that APK connects straight to your online server automatically — no laptop running, no IP address needed! *(The custom server box stays hidden under **Settings → Advanced / Custom Server**.)*

---

## 2. How Proximity Tap-to-Pass Works

- **Primary (NFC phones):** Silent Android **Host Card Emulation (HCE)** + **ReaderMode** (`AID F0484F54504F5441`, `FLAG_READER_NO_PLATFORM_SOUNDS`). Tapping two phones back-to-back exchanges only the opaque 8-byte `roomTag + playerTag` and transfers immediately (1 hit).
- **Fallback (non-NFC phones or NFC disabled):** Ultra-tight BLE advertising (`ADVERTISE_TX_POWER_LOW`) + server threshold **`-45 dBm`** + **`3` consecutive close readings** so merely standing nearby does NOT trigger a pass.
- **Anti-ping-pong:** **3-second** pass-back cooldown after every transfer.
- **Invisible Bomb secrecy:** Zero RF side-channels, zero platform NFC tap chimes, zero vibrations, zero public holder/transfer fields, and no 10s timer — instant silent tap transfer only.
- **Public Sound Effects:** Last **5 seconds** (`5, 4, 3, 2, 1`) play a countdown beep (higher final beep on `1`), and `00:00` plays a **bomb blast** explosion for all players identically (`SoundPool`, offline native WAV assets in `android/app/src/main/res/raw/`).

---

## 3. Environment Variables (`backend/src/config.js`)

| Variable | Default | Purpose |
|---|---|---|
| `HOST` | `0.0.0.0` | Bind interface |
| `PORT` | `8787` | HTTP & WebSocket port |
| `DATABASE_URL` | *(empty = SQLite)* | Set to Neon/Supabase PostgreSQL URI for cloud persistence |
| `DB_PATH` | `backend/data/hot_potato.sqlite` | Local SQLite file when `DATABASE_URL` is unset |
| `MAX_PLAYERS` | `32` | Configurable max players per room (`2`–`500`) |
| `APP_VERSION` | `1.0.0` | Enforced version match on room join |
| `COUNTDOWN_MS` | `3000` | Pre-match countdown duration |
| `PROXIMITY_RSSI_THRESHOLD` | `-45` | Ultra-tight BLE tap RSSI threshold |
| `PROXIMITY_COOLDOWN_MS` | `3000` | Pass-back cooldown to prevent instant ping-pong |
| `PROXIMITY_CONSECUTIVE_HITS` | `3` | Consecutive close BLE readings required |
| `PROXIMITY_REPORT_MAX_AGE_MS` | `2000` | Maximum age of a BLE sighting before pruning |
| `RECONNECT_GRACE_MS` | `20000` | Reconnect window before drop/host promotion |
| `CORS_ORIGINS` | `*` | Allowed CORS origins |

---

## 4. Verified Tests

- **Backend (`cd backend && npm test`):** **5/5 passed**
  1. Auth registration, salted `scrypt` hashing, duplicate/wrong password rejection, password change revoking old sessions, logout.
  2. Classic Bomb: manual pass blocked (`403`), nearby `-55 dBm` rejected, 3-hit `-45 dBm` BLE auto-pass, 3s cooldown blocking immediate NFC tap back, instant NFC tap after cooldown, explosion & history persistence.
  3. Double Bomb: NFC tap between two bomb holders blocked (no stacking), tap to free player transfers in 1 hit.
  4. Invisible Bomb: identical opaque tags, null public fields (even for host), instant silent NFC transfer, reveal only on explosion.
  5. Disconnect, reconnect, host promotion, and closed room rejection.
- **Flutter (`cd flutter_app && flutter test`):** formatters, `AppConfig`, anti-leak `MatchState`, `BleMatchConfig`, `ProximityReading`, `RssiSmoother`.
