# Connecting the Watch remote

Follow a timer request from the Watch to the host and back.

## Overview

The paired iPhone uses WatchConnectivity. A nearby iPad or Mac uses an encrypted Bluetooth channel managed by ``RiValT_BluetoothRemote``. Both transports feed requests to ``RiValT_WatchDelegate`` on the host.

### Pair with an iPad or Mac

1. Turn on **Watch Remote** in RVT's in-app settings on the iPad or Mac.
2. On the Watch, open **Timer device**, choose **Find iPads and Macs**, and select the name shown in settings.
3. Compare the codes on both devices. If they match, choose **Allow** on the iPad or Mac.
4. Close settings. On iPad, keep RVT in the foreground. On Mac, leave the RVT window open while you switch to another app.

A Mac and an iPad advertise distinct Bluetooth service identifiers and share the same encrypted control characteristic. The Watch remembers the selected device and keeps its complication data separate from other hosts.

The Mac accepts commands from the approved Watch even when its timer window is covered. First-time approval requires an active window. Closing the window or presenting a dialog makes controls unavailable. Turning off **Watch Remote** clears the approval.

### Follow the state exchange

``RiValT_AppDelegate`` samples the active screen and selected timer together. A ``RiValT_RemoteState/Snapshot`` carries the host's timer phase, deadline, and available commands. The Watch estimates the clock offset so it can update the display between host replies.

A command names the host session and the revision of the controls the wearer saw. The host checks that the revision and command are still valid, applies accepted actions through the same controls used on the host, and replies with a fresh snapshot. Changing the selection or control state can invalidate a command already in flight.

Complication samples can also arrive in the background. These samples support the watch face display. Interactive controls use a live response from the selected host.
