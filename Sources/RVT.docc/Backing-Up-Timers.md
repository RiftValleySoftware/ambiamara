# Back up and restore timers

Move a timer setup between installations or keep a copy for later.

## Open a saved file

Tap a group or backup in Files on iPhone or iPad, or double-click it in Finder on Mac. You can also drag either file onto any RVT screen, even while a countdown is running or an alarm is sounding. To replace a group, select it before you drag. The location where you drop the file doesn't change the selection.

RVT validates each file and presents the same choices as the in-app picker. A countdown or alarm continues while you decide. **Cancel** leaves it alone. Confirming an import or restore stops the countdown or alarm and returns to the Group Editor.

## Move a single group

In the Group Editor, select a group and open the arrows menu beside Settings. Choose **Export Selected Group** and save the `.rvtgroup` file using Files on iPhone or iPad, or the Save dialog on Mac. It includes the timers in order, their warning and final thresholds, and the group's display, alarm, and transition sound settings.

You can also drag a group straight into a folder in Files or Finder. On a touch screen, touch and hold the space beside the timers until the row lifts. On Mac, click and drag that space. Dropping the row into a folder saves a copy and leaves the group in its original position. This also works when you have just one group. The filename includes the group number and the local date and time so you can keep successive copies together.

Dropping a row inside the Group Editor changes the order of the groups. To move an individual timer, drag the timer itself.

Choose **Import Group** from the same menu and select a `.rvtgroup` file. Check the durations, then choose **Add to End** or **Replace Group** with the number of the selected group. Replacement removes all timers in that group. **Cancel** leaves the setup unchanged.

The imported group starts with its first timer selected and all timers stopped. Each import creates an independent copy. Other groups and app-wide preferences stay intact.

## Back up the entire setup

Open **About This App** from RVT's settings. Choose **Export Backup** to save a dated `.rvtbackup` file through the system document picker. A location such as iCloud Drive keeps the file available after the app is removed from the device.

Choose **Restore Backup** and select a `.rvtbackup` or earlier `.rivaltbackup` file. RVT validates the file and shows the number of timers and groups before asking for confirmation. Confirming replaces the current timers and settings. Restored presets begin stopped.

## What a full backup contains

``RiValT_TimerBackup`` stores all groups in order and remembers the selected timer. The backup includes Start Timer Immediately, the toolbar and auto-hide options, one-tap editing, and Combine Timers. A Mac keeps the saved mobile toolbar preferences when exporting a restored backup.

On iPad and Mac, a backup also records the Watch Remote switch. RVT explains any change to that switch before restoring. Turning it off removes the current Watch approval. Device identifiers and pairing approvals stay on the device. Older backups without the switch leave it unchanged.

Both file types preserve the alarm mode (silent, vibration, sound, or sound with vibration), the selected alarm sound, and the transition sound. They identify bundled sounds by filename so RVT can find them on another device.

``RiValT_Settings`` persists the restored model and preferences. A successful restore stops the existing timers, replaces the live model, and publishes the updated state to the Watch remote.

## Backup controls at larger text sizes

``RiValT_About_ViewController`` measures the localized action titles at the preferred text size and gives each button the full available width when two columns would be too narrow. The About screen scrolls when the backup section needs more height. Each button uses its localized title as its accessible name and provides a localized hint about the document picker.
