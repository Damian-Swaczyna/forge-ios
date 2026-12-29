# FORGE 0.4.2 audit

Date: 2026-12-29. Audited code: branch `claude/exercise-animations`, commit `9ce8d19` (version 0.5.0, the newest FORGE).
Status: every defect below is fixed on the branch `forge-0.4.2-stabilization`.
Method: every Swift file of the iPhone app, the watch app and `ForgeCore` was read, together with the project settings, entitlements, CI and tests.

**Confirmed** means that the defect follows directly from the code, with the exact path described. **Risk** means that nothing is known to be broken, but it could break under stated conditions.
The last column of each table says how the fix was checked. `FORGE_0.4.2_CHANGELOG.md` lists what changed.

## 1. Confirmed defects

### Critical

| ID | Problem and root cause | Files | Fix | Verification |
|---|---|---|---|---|
| C1 | **Adding a body measurement overwrote or deleted other ones.** `(try? fetch) ?? [].filter { same day }` filters only the empty fallback list, so "same day" was every measurement of that kind. A second weight on another day replaced the value of the oldest one, and all values of that kind imported from Apple Health were deleted (they came back with the next sync, the overwritten value did not). | `ProgressScreen.swift` | The save moved to `MeasurementStore`, which filters the fetched rows | `measurementsOfOtherDaysAreKept` |
| C2 | **Backups were readable by anyone.** Health and training data were exported as plain JSON. | `BackupService.swift`, `ProfileView.swift` | Password-encrypted format, see section 3 | `BackupTests` |

### High

| ID | Problem and root cause | Files | Fix | Verification |
|---|---|---|---|---|
| H1 | **Progress photos were not in the backup**, although FORGE holds the only copy. | `BackupService.swift` | Photos with date, pose and note are part of the encrypted file | `photosComeBackUnchanged` |
| H2 | **The backup left out user data:** favourite exercises, pictures of own exercises, where a product came from and how often it was used, settings, the running workout. | `BackupService.swift` | Format 2 holds all of them | `everythingComesBack` |
| H3 | **Restoring silently skipped data.** If a supplement or meal already existed, its missing doses or entries were not added. | `BackupService.swift` | Doses and entries are merged | `restoreAddsWhatIsMissingInsideExistingItems` |
| H4 | **Meals disappeared after a time zone change.** A meal was tied to the exact moment of local midnight and searched by equality, so in another time zone no day matched. Restoring in another zone could move meals to the day before. | `NutritionModels.swift`, `NutritionStore.swift`, all screens with meals | Database version 3 stores the calendar day as a number (20261229) | `DayKeyTests`, `mealsStayOnTheirDay` |
| H5 | **Missing nutrition values became zero.** A product without protein data counted as 0 g of protein, with no sign that the total was incomplete. | `NutritionModels.swift`, `ProductViews.swift`, `AddFoodView.swift`, `NutritionView.swift` | Unknown values are stored as unknown, shown as "brak danych", and totals say that they are incomplete | `unknownIsNotZero` |
| H6 | **A failed Apple Health sync or restore threw away unsaved typing.** The error path rolled back the shared database context, together with sets typed a moment earlier. | `HealthSync.swift`, `BackupService.swift` | Pending edits are saved first; reading errors no longer touch the database | `aFailedSyncKeepsWhatWasTyped` |

### Medium

| ID | Problem and root cause | Files | Fix | Verification |
|---|---|---|---|---|
| M1 | Restoring a workout with an unknown exercise created a loose, nameless copy of the exercise for every use. | `BackupService.swift` | One archived exercise per unknown id | `unknownExercisesAreCreatedOnce` |
| M2 | Exported files stayed in the temporary folder. | `BackupService.swift` | The folder is emptied after saving and at launch | code review |
| M3 | The previous result and the prefilled weight ignored how the exercise was logged (weight, assistance, time), and used only the first entry when an exercise appeared twice in a workout. | `WorkoutStore.swift` | Same exercise and same kind only, all entries of the workout | `previousResultMatchesTheKind` |
| M4 | The workout list showed a smaller volume than the workout itself when body weight was needed and not stored with the workout. | `TrainingView.swift` | Both use the same record | `listAndDetailsShareOneRecord` |
| M5 | The finished workout numbered warm-ups as sets ("Seria 1" was a warm-up in the editor and the first set in the summary). | `WorkoutDetailView.swift` | Same numbering as in the editor | code review |
| M6 | Unticking every set of a finished workout left an empty workout in the history. | `WorkoutStore.swift` | Such an edit is undone and explained; deleting is a separate action | `aFinishedWorkoutCannotBecomeEmpty` |
| M7 | A workout that was never ended lasted all night. | `WorkoutStore.swift` | If the last set is over 3 hours old, the workout ends at that set | `aForgottenWorkoutEndsAtItsLastSet` |
| M8 | The rest timer was lost when iOS closed the app. | `WorkoutStore.swift` | It is rebuilt from the last ticked set | `restSurvivesARelaunch` |
| M9 | A product with macros but no calories was logged as 0 kcal, and a real 0 kcal product (water, zero drinks) could not be saved. | `ProductViews.swift` | Calories come from complete macros; a typed 0 is a valid value | `unknownIsNotZero`, UI test |
| M10 | Incline presses counted front delts as a main muscle, so four sets of incline press filled the front delts as much as four overhead presses. | `ExerciseCatalog.swift` | Front delts are secondary in all chest presses | `everyMappingIsReviewed` |
| M11 | Editing an own exercise, or creating it from a suggestion, reset how strongly each secondary muscle works, and turned "64% of body weight" into 100%. | `ExerciseLibraryView.swift` | Both values are kept | `suggestionsKeepTheirWeights`, code review |
| M12 | Two reminder updates at the same time could bring back a removed reminder. | `NotificationService.swift` | Updates run one after another, only the newest counts | `remindersAreReplacedNotAdded` |
| M13 | Failed saves in nutrition, supplements, photos and profile were ignored. | `NutritionStore.swift`, `SupplementStore.swift` and others | Every save reports its error | code review |
| M14 | With FORGE left open past midnight, the start screen and the nutrition tab stayed on yesterday, so food was logged to the wrong day. | `RootView.swift`, `HomeView.swift`, `NutritionView.swift` | Both follow the current day | code review |
| M15 | "Low protein" advice ignored that protein was unknown for some of the food. | `Coach.swift` | No advice from incomplete data | `incompleteProteinGivesNoAdvice` |
| M16 | Restoring could create two meals of the same name, or two measurements, on one day. | `BackupService.swift` | Merged by day | `BackupTests` |
| M17 | Deleting an exercise with ticked sets from a workout happened at once, without a question. | `WorkoutSessionView.swift` | It asks first when sets are ticked | code review |

### Low

| ID | Problem and root cause | Files | Fix | Verification |
|---|---|---|---|---|
| L1 | Every change of the watch connection added one more observer that did the same work again. | `WatchLink.swift` | Only the newest observer stays active | code review |
| L2 | If the iPhone did not answer, the "Gotowe" button on the watch stayed off. | `PhoneLink.swift` | It comes back after 8 seconds; a set reported twice is ticked once | **needs a real watch** |
| L3 | Backup dates were cut to full seconds, which could swap entries logged within one second. | `BackupService.swift` | Full precision | `everythingComesBack` |
| L4 | Chin-ups had no rear delts, unlike every other pull. | `ExerciseCatalog.swift` | Added with a small share | `everyMappingIsReviewed` |
| L5 | Every backup was offered under the name "kopia", so a new one could replace the last one. Found while testing the save panel. | `DataView.swift` | The name contains the date | UI test `testBackup` |
| L6 | The rest timer buttons reacted only on their small text; the plus and menu buttons were 36 points high and the filter chips 38. | `WorkoutSessionView.swift`, `ProgressScreen.swift`, `BodyCompositionCard.swift`, `Components.swift` | 44 points everywhere | code review |

## 2. Risks

| ID | Severity | Risk | What was done |
|---|---|---|---|
| R1 | High | A database migration could fail on a phone with real data. | A database file written by the real 0.5.0 code is part of the tests and has to open in the new version |
| R2 | High | A forgotten backup password cannot be recovered. | The app says so before the backup is made |
| R3 | Medium | Installing with a free Apple account may refuse the HealthKit entitlement. | First device test, 2026-12-29 (Sideloadly, free account): the app installs and runs, connecting Apple Health fails with an authorization error. The cause is most likely a signature without HealthKit; not yet confirmed |
| R4 | Medium | Reminders are planned for at most 28 days, because iOS keeps only 64. They stop if FORGE is not opened for that long. | Known limit, described in the changelog |
| R5 | Medium | iOS never says that reading Apple Health was refused; it only returns nothing. | The app names both possible reasons |
| R6 | Medium | FORGE has no copy in the cloud. Deleting the app deletes the data. | The backup screen shows when the last backup was made |
| R7 | Low | The CSV export is readable by design. | The screen says that it is not encrypted |
| R8 | Low | Progress photos are made smaller (at most 1800 pixels) and lose their metadata, also the place, when they are added. | Intended for privacy and space. The backup keeps the stored picture bit for bit |
| R9 | Low | Open Food Facts is filled in by volunteers and is incomplete. | Impossible and missing values have to be reviewed |

## 3. Backup security

- Key: PBKDF2-HMAC-SHA256, 600,000 iterations, random 16-byte salt for every backup. Cipher: AES-256-GCM (CryptoKit), new random nonce for every part.
- The password is never stored, logged or written to the file. Without it the file cannot be opened.
- The header (format version, key settings, salt) is authenticated, and so are the order and number of parts, so a cut or rearranged file is refused.
- Restoring first decrypts and checks the whole file, and only then writes everything in one database save. An error at any point leaves the database as it was.
- Old readable backups (format 1) can still be restored.

## 4. Checked and found correct

Warm-ups are left out of volume, sets, records and muscle load. 1RM uses Epley and stops at 12 repetitions. Records are separate for each exercise, kind and measure, and are rebuilt from history after each change. A secondary muscle counts for half of a main one, times its share. The same exercise twice in one workout is counted once per set. Unit conversion, comma and dot in numbers, barcode check digits, scaling of portions (20 g per 100 g × 150 g = 30 g), merging of iPhone and Watch steps, hiding of repeated imported workouts, linking of Watch recordings with FORGE workouts.
No keys, passwords or personal data were found in the repository or its history. The app contacts only Open Food Facts, with the searched text or barcode.

## 5. Tests that were missing

Backup encryption and every failure of it, photos in backups, opening a database of an older version, measurements, days in other time zones, unknown nutrition values, previous results for repeated exercises, repeating and editing workouts, each of the 55 muscle mappings, replacing of reminders. All were added.

## 6. Result of the last run

Commit `66cbb23`, cloud Mac, Xcode 26, iPhone 17 Pro simulator, 2026-12-29. All 131 passed, none was removed or switched off.

- 72 tests of calculations, days, food values, muscles and the anatomy model. One of them asks the real Open Food Facts; it runs only on request and passed in a separate run
- 49 tests of the database, backups, Apple Health import, reminders and the workout logic, and 1 that draws the animation of all 55 exercises
- 9 screen tests, among them saving a backup in Files, a refused wrong password and restoring it

**Not covered by any test**, because it needs hardware or a signature from Apple: installation, camera and scanner, delivery and sound of notifications, vibration, Apple Health with a free account, recording on a real watch and its connection with the iPhone, smoothness and battery use. The steps are in `FORGE_DEVICE_TEST_CHECKLIST.md`.
"Code review" in the tables means that the fix was read again but no test proves it.
