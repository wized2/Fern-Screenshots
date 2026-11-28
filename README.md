# Fern Screenshots

GitHub Actions job that:

1. Builds the **Fern** `stableDebug` APK from [`wized2/Fern`](https://github.com/wized2/Fern)
2. Boots an Android emulator (Pixel-class, API 34)
3. Opens Home, Details, Apps, and Settings screens
4. Captures PNGs into `screenshots/` (raw + device-framed)
5. Commits them back to this repo

## Run

Actions → **Capture Fern screenshots** → **Run workflow**

## Output

| File | Screen |
|------|--------|
| `01_home.png` | Home / overview |
| `02_details.png` | Details tab |
| `03_apps.png` | Active apps tab |
| `04_settings.png` | Settings (via More) |

Used by [Fern](https://github.com/wized2/Fern) website and docs.
