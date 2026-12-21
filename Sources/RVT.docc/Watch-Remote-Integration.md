# Connecting the Watch remote

Follow a timer request from the Watch to the host and back.

## Overview

The paired iPhone uses WatchConnectivity. A nearby iPad or Mac uses an encrypted Bluetooth channel managed by ``RiValT_BluetoothRemote``. Both transports feed requests to ``RiValT_WatchDelegate`` on the host.

### Pair with an iPad or Mac

1. Turn on **Watch Remote** in RVT's in-app settings on the iPad or Mac.
2. On the Watch, open **Timer device**, choose **Find iPads and Macs**, and select the host. The list can show the device’s Bluetooth name when its RVT name is absent from the advertisement.
3. Compare the codes on both devices. If they match, choose **Allow** on the iPad or Mac.
4. Close settings. On iPad, keep RVT in the foreground. On Mac, leave the RVT window open while you switch to another app.

A Mac and an iPad advertise distinct Bluetooth service identifiers and share the same encrypted control characteristic. After the host approves the connection, the Watch saves its Bluetooth identifier, device type and display name. Each host has its own complication data.

The Mac accepts commands from the approved Watch even when its timer window is covered. First-time approval requires an active window. Closing the window or presenting a dialog makes controls unavailable. Turning off **Watch Remote** clears the approval.

On Catalyst, dismissing a native alert can disconnect the alert's own scene. Only the timer window's ``RiValT_SceneDelegate`` starts and stops the Mac service. Dismissing the approval alert must leave the service and its subscriber intact.

When the Mac stops hosting, RVT stops advertising and releases the dedicated Bluetooth peripheral manager. Re-enabling Watch Remote creates a new session. A temporary radio reset keeps the manager available to observe when Bluetooth returns.

### Switch timer devices

From the Watch countdown, tap **…** and **Timer device**. Choose **iPhone** or tap a saved Mac or iPad directly below it. The list stays available after you switch to iPhone or reopen RVT. Keep RVT in the foreground on an iPhone or iPad.

Use **Find iPads and Macs** to add another device. Earlier versions stored only the last selected iPad or Mac. After updating, connect to each other host once to add it to the list.

Switching changes which timer the Watch controls. Each host keeps its own timer running or paused. The Watch discards pending controls for the previous device and waits for the selected device to report its state. You can switch devices without resetting pairing.

### Manage saved devices

- Swipe left on a saved device and confirm **Forget** to remove just that shortcut. Forgetting the current device switches the Watch to iPhone.
- Turning off **Watch Remote** on a host stops its service and clears its approval. Its shortcut stays on the Watch. Turn **Watch Remote** back on, select the saved device if necessary, and verify the matching codes again.
- If the selected host disconnects, the Watch hides its timer controls and retries for up to one minute. Check that RVT is open and **Watch Remote** is on. You can tap iPhone or another saved device directly on the recovery screen, even while the Watch retries.

### Recover from a failed pairing

- The time beside **Cancel** counts down from one minute when the Watch starts an attempt or detects a lost connection. Lowering your wrist and reopening RVT keep the same deadline. Tap **Cancel** to stop early. The Watch keeps the device selected for **Reconnect**.
- **Reconnect** starts a fresh Bluetooth session for the selected device. It drops cached peripherals from the previous session and preserves the saved list.
- To remove the selected device and return to iPhone, use **Reset Pairing** on the Watch connection screen or under **Timer device**. Other saved devices stay in the list. Choose **Find iPads and Macs** to add the device again.
- To require fresh approval on the Mac or iPad, choose **Reset Watch Remote** in RVT’s settings and confirm. The device resumes advertising under the same name.

These actions leave timer groups and system Bluetooth pairings intact.

If a previously paired Mac repeatedly fails to reconnect, check whether it appears as a separate accessory in **Settings → Bluetooth** on the Watch. As a last resort, use the information button next to that Mac to **Forget Device**, then reconnect from RVT and verify the new pairing prompts. This removes the system Bluetooth pairing for that Mac and may require reapproval for other connections to it. Keep the Watch paired with its iPhone.

### Follow the state exchange

``RiValT_AppDelegate`` samples the active screen and selected timer together. A ``RiValT_RemoteState/Snapshot`` carries the host's timer phase, deadline, and available commands. The Watch estimates the clock offset so it can update the display between host replies.

The open Watch app requests a fresh sample at the Warning and Final thresholds. It keeps the last confirmed color until the selected host replies. Pause is still available during this check. During a countdown the Watch also checks the host one second after each reply to catch missed notifications. The watch face uses its own timeline.

A command names the host session and the revision of the controls the wearer saw. The host checks that the revision and command are still valid, applies accepted actions through the same controls used on the host, and replies with a fresh snapshot. Changing the selection or control state can invalidate a command already in flight.

Complication samples can also arrive in the background. These samples support the watch face display. Interactive controls use a live response from the selected host.
