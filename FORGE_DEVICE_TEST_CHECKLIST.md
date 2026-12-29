# FORGE 0.4.2 device test checklist

The current list, for 0.5.0, is in Polish: `FORGE_TESTY_NA_TELEFONIE.md`.

These things can't be proven in the simulator. Tick them on a real iPhone, and on an Apple Watch where noted. Names in quotes are the Polish labels in the app.
If something fails, write down the step and take a screenshot.

## 1. Installation
- [ ] **Before updating:** if FORGE is already on the iPhone, open "Profil", then "Eksport i kopia danych", and save a backup.
- [ ] Install `FORGE-0.4.2.ipa` with Sideloadly and the same Apple account as before. Don't delete the old app first, because that deletes the data.
- [ ] Trust the developer in Settings, General, VPN & Device Management. iOS 16 and newer also need Developer Mode.
- [ ] "Profil", "O aplikacji" shows version 0.4.2, build 6.

## 2. First launch
- [ ] An update shows all earlier workouts, measurements, photos and meals.
- [ ] A fresh install shows the welcome screen and then an empty start screen.
- [ ] Close FORGE from the app switcher, open it again: everything is still there. The same after restarting the iPhone.

## 3. Apple Health
- [ ] "Profil", "Apple Zdrowie", "Połącz z Apple Zdrowiem" shows the permission sheet. If it doesn't appear, the free Apple account may not allow Health access.
- [ ] After allowing: steps, active calories, weight and earlier workouts match the Health app.
- [ ] With everything switched off: the app says that there is no data and explains where to change it.
- [ ] A run recorded by two apps appears once.

## 4. Workout
- [ ] Log three exercises with the phone in one hand. Can you hit the tick, the weight and the repetitions easily?
- [ ] The next workout shows the previous result for the same exercise.
- [ ] Lock the phone during a break: a notification with sound arrives at the end, and the timer is right when you come back.
- [ ] Close FORGE in the middle of a workout and open it again: the workout and the timer go on.
- [ ] Change a set in an old workout: volume and records follow.

## 5. Muscle map and animations
- [ ] Tapping a muscle opens the right one, also with a thumb.
- [ ] Turning and zooming the 3D figure is smooth, and a tap doesn't turn it.
- [ ] An exercise animation runs smoothly and the phone doesn't get hot within a minute.

## 6. Food
- [ ] Scan three products from the kitchen. Compare the values with the labels.
- [ ] 150 g of a product with 20 g of protein in 100 g gives 30 g.
- [ ] In flight mode: saved products work, and the online search explains the problem.

## 7. Reminders
- [ ] Add a supplement with a reminder two minutes ahead and lock the phone. One notification arrives.
- [ ] Change the time: only the new one arrives.
- [ ] Tick the dose: today's reminder doesn't arrive.
- [ ] Switch off notifications for FORGE in Settings and turn a reminder on: FORGE says that they are off and where to change it.

## 8. Backup and restore
- [ ] Create a backup with a password and save it in Files, on "Mój iPhone" and once in iCloud Drive.
- [ ] Try to restore it with a wrong password: the app refuses and nothing changes.
- [ ] Copy the file to the computer. Delete FORGE, install it again and restore the backup: workouts, photos, meals, supplements and settings are back.
- [ ] Reminders ask for permission again and then arrive.

## 9. Progress photos
- [ ] Take a photo with the camera and add one from the library. Neither appears as a new picture in the Photos app.
- [ ] Compare two photos with the slider.

## 10. Apple Watch (`FORGE-0.4.2-watch.ipa`)
- [ ] The app appears on the watch. A free Apple account may not allow this.
- [ ] Start a workout on the iPhone: the watch shows the next set within a few seconds.
- [ ] Tick a set on the watch: it is ticked on the iPhone once, with the same number of repetitions.
- [ ] Record 10 minutes: heart rate and calories move, pause works, and the end screen shows sensible values.
- [ ] After the end, the recording appears in the Health app and is linked with the FORGE workout, not listed twice.
- [ ] Leave the iPhone in another room, tick a set, come back: the set arrives.
- [ ] Restart the watch during a recording: the recording continues, or its loss is noticed.
