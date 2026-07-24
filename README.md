# Gold To-Do — Offline Task Reminders

A Flutter to-do app with fully offline local reminders (no server, no push
service — everything is scheduled on-device with the OS alarm/notification
system), and a gold/black theme that supports light, dark, and system mode.

---

## 1. Project setup

This zip contains only the Dart source (`lib/`), `pubspec.yaml`, and an
Android manifest snippet. It is **not** a full `flutter create` scaffold
(icons, gradle files, iOS project, etc. are generated locally, per Flutter's
usual workflow). To turn it into a runnable app:

```bash
# 1. Create a fresh Flutter project shell
flutter create gold_todo
cd gold_todo

# 2. Copy this zip's contents in, overwriting the generated lib/ and pubspec.yaml
#    (keep the generated android/, ios/, etc. folders — just merge manifest changes below)
cp -r /path/to/extracted/todo_app/lib ./
cp /path/to/extracted/todo_app/pubspec.yaml ./

# 3. Fetch packages
flutter pub get
```

### Android manifest changes (required for background/offline/reboot alarms)

Open `android/app/src/main/AndroidManifest.xml` and merge in the permissions
and `<receiver>` entries from `android_manifest_snippet/AndroidManifest_additions.xml`
in this zip. These are what let a scheduled reminder:

- fire while the app is fully closed (the OS `AlarmManager`, not your app, wakes the device),
- fire while the phone is locked (`fullScreenIntent` + high-importance channel),
- fire with zero internet (everything here is on-device; no FCM/push is used),
- survive a device reboot (`ScheduledNotificationBootReceiver` re-registers all pending alarms from local storage after `BOOT_COMPLETED`).

Also set, in `android/app/build.gradle`:

```gradle
android {
    defaultConfig {
        minSdkVersion 23   // flutter_local_notifications requires >= 21; 23+ recommended for exact alarms
    }
}
```

### iOS notes

iOS schedules local notifications through `UNUserNotificationCenter`, which
is OS-managed and already persists across app terminations and device
reboots without any extra code — there's no iOS equivalent of the Android
boot-receiver step needed. `Info.plist` needs no extra keys for this
feature beyond what `flutter create` already generates. iOS does **not**
support arbitrary background "exact alarm" wake-ups the way Android's
`AlarmManager` does — a scheduled local notification will still alert
at the right time, locked or not, but true background code execution at
that instant isn't available on iOS (this only matters if you later want
the app to *do* something in the background, not for the reminder to fire).

---

## 2. How the offline reminder pipeline works

| Requirement | How it's implemented |
|---|---|
| Fully offline | `flutter_local_notifications` schedules directly with the OS; no network call anywhere in `NotificationService` or `StorageService`. |
| Title/date/time entry | `AddEditTaskScreen` — `showDatePicker` + `showTimePicker`. |
| Fires when app closed / phone locked / not in use | `AndroidScheduleMode.exactAllowWhileIdle` + `AndroidNotificationCategory.alarm` + `fullScreenIntent: true` + max-importance channel. |
| Fires with no internet | No network dependency in the scheduling or firing path. |
| Survives app restart | Tasks are persisted in `shared_preferences` (`StorageService`); on next launch, `HomeScreen` just re-reads them — alarms themselves stay registered with the OS regardless of app restarts. |
| Survives device reboot | Android clears `AlarmManager` entries on reboot; the `ScheduledNotificationBootReceiver` declared in the manifest re-schedules every pending notification automatically (built into `flutter_local_notifications`). iOS persists these natively. |
| Tap → open app → task screen | Each task's notification `payload` is its task id. `NotificationService` listens via `onDidReceiveNotificationResponse` (foreground/background) and `onDidReceiveBackgroundNotificationResponse` (terminated-app cold start), pushing the id onto `notificationTapStream`, which `main.dart` uses to navigate straight to `TaskDetailScreen`. |
| Notification permission handling | `NotificationService.requestPermissions()` is called on first app launch and again right before scheduling a reminder (in case it was revoked), covering Android 13+ `POST_NOTIFICATIONS` and iOS alert/badge/sound permissions. |
| Exact alarm permission handling | Same method calls `requestExactAlarmsPermission()` (Android 12+). `HomeScreen` also shows a dismissible banner with a "Fix" button if exact scheduling isn't currently allowed, since some OEMs let users silently revoke it later in system settings. |
| No changes to unrelated app behavior | This is a self-contained new app; when integrating into an existing project, only `NotificationService`, `StorageService`, the two new screens, and the manifest additions need to be added — nothing here touches other features. |

---

## 3. Testing on a physical device (required — emulators are unreliable for this)

1. **Install & grant permissions.** On first launch, accept the notification
   permission prompt. On Android 12+, if the exact-alarm banner appears on
   the home screen, tap **Fix** and allow "Alarms & reminders" for the app
   in system settings.
2. **Create a task** with a reminder ~2 minutes out.
3. **Background test:** press the home button (don't force-close) — confirm
   the notification fires on time.
4. **Force-close test:** swipe the app away from recents, then create
   another task 2 minutes out from a *different* device state — actually
   for this one, create the task, then force-close the app, then wait.
   Confirm the alarm still fires (this is the key "closed app" proof).
5. **Locked-screen test:** lock the phone screen right after scheduling.
   Confirm the reminder appears over the lock screen with sound/vibration.
6. **Offline test:** turn on Airplane Mode (keep Wi-Fi/Bluetooth off too),
   schedule a reminder, and confirm it still fires — this proves there's no
   hidden network dependency.
7. **Reboot test:** schedule a reminder 10+ minutes out, then reboot the
   phone before it fires. Confirm it still fires at the correct time after
   the reboot.
8. **Tap-to-navigate test:** tap a fired notification from (a) a backgrounded
   app and (b) a force-closed app. Confirm both open the app directly to
   that task's detail screen.
9. **Battery optimization check:** on aggressive OEMs (Xiaomi, Huawei,
   OnePlus, Samsung in some modes), also disable battery optimization /
   enable "autostart" for the app in system settings if step 4 or 7 fails —
   this is an OEM-level restriction outside what any app's code can control.

---

## 4. File map

```
lib/
  main.dart                     # app entry, theme mode state, notification-tap routing
  models/task.dart              # Task model (title, dateTime, notes, reminderEnabled)
  services/
    notification_service.dart   # permissions, scheduling, cancel, tap stream
    storage_service.dart        # offline task persistence (shared_preferences)
  screens/
    home_screen.dart            # task list, theme toggle, exact-alarm warning banner
    add_edit_task_screen.dart   # create/edit task, date & time pickers
    task_detail_screen.dart     # opened by tapping a task OR a notification
  theme/
    app_theme.dart              # gold/black light + dark ThemeData
android_manifest_snippet/
  AndroidManifest_additions.xml # permissions + receivers to merge in
```
