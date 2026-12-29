# FORGE 0.4.2

Stabilization release, built on 0.5.0: everything from 0.5.0 is still there, including the exercise animations. The build number is 6, so 0.4.2 (6) is newer than 0.5.0 (1).
IDs refer to `FORGE_0.4.2_AUDIT.md`.

## Fixed bugs
- A new body measurement no longer overwrites older ones or deletes values from Apple Health (C1).
- Meals stay on their day after a change of time zone (H4), and screens left open past midnight move on to the new day (M14).
- Missing nutrition values are shown as "brak danych" and never counted as a known zero. Totals say when they are incomplete (H5, M15).
- Products with macros but no calories get their calories from the macros. Products with a real 0 kcal can be saved (M9).
- Previous results and suggested weights only come from the same exercise logged in the same way, with all its sets of that workout (M3).
- Volume in the workout list matches the workout itself (M4). Warm-ups are no longer numbered as sets (M5).
- A finished workout can't be emptied by accident (M6). A forgotten workout ends at its last set (M7). The rest timer survives a restart (M8).
- Removing an exercise with ticked sets asks first (M17).
- Incline presses treat front delts as a helping muscle, and chin-ups include rear delts (M10, L4). This also changes the map of past workouts.
- The rest timer, plus and menu buttons and the filter chips are easier to hit: 44 points (L6).
- Own exercises keep how strongly each muscle works (M11).

## Security
- Backups are encrypted with a password: AES-256-GCM, key from PBKDF2-HMAC-SHA256 with 600,000 iterations, a random salt for each backup and a new nonce for each part (C2).
- The password is never stored. A lost password can't be recovered.
- Backup files are named by date (L5).
- Exported files are removed from the temporary folder after use (M2).

## Backup
- Now included: progress photos with date, pose and note, pictures of own exercises, favourites, product details, settings, the running workout (H1, H2).
- Restoring checks the whole file first and then writes everything in one step. If anything is wrong, nothing changes.
- Restoring fills in missing doses and entries (H3) and doesn't create duplicates (M1, M16).
- Old readable backups can still be restored.

## Database
- Version 3 adds the calendar day of a meal and the list of unknown nutrition values. Older databases are updated at the first start; nothing is removed.
- A failed sync or restore no longer discards unsaved typing (H6). Failed saves are reported (M13).

## Apple Health and Apple Watch
- Fewer repeated updates to the watch (L1). The button on the watch comes back when the iPhone doesn't answer (L2).

## Reminders
- Fast changes can't bring back a removed reminder (M12).

## New tests
- 12 backup tests, including a wrong password, damaged files, missing pictures, an empty database, 40 MB of photos and an old format.
- A database and a backup written by the real 0.5.0 code have to open completely.
- 10 tests for the fixed defects, 1 for Apple Health, 11 for calculations, days, food values and muscles, with all 55 exercise mappings, and 1 screen test that saves a backup in Files, refuses a wrong password and restores it.

## Known limitations
- Nothing has been tried on a real iPhone or Apple Watch yet. See `FORGE_DEVICE_TEST_CHECKLIST.md`.
- Reminders are planned for up to 28 days (fewer with several supplements) and are renewed whenever FORGE is opened.
- Old products with 0 g of fibre are treated as "fibre unknown", because older versions didn't store the difference. Other old zeros stay zeros.
- Restoring adds data and never deletes. What you removed after making the backup comes back.
- Data from Apple Health isn't in the backup. It returns after connecting again.
- The CSV export isn't encrypted.
