# RVT Remote

The Watch app displays and controls the timer on a paired iPhone, nearby iPad, or Mac. WatchConnectivity carries requests to the iPhone. The Bluetooth transport discovers iPads and Macs, confirms pairing, and exchanges timer requests and replies. An approved Watch can control a Mac timer while another app has focus.

The selected host runs the timer and advances its group. The Watch uses the host’s countdown deadline to display the remaining time and sends actions against the state the wearer saw. The open Watch app waits for the host to confirm Warning, Final, and alarm transitions.

Open **… → Timer device** to switch between iPhone and saved Macs and iPads. Use **Find iPads and Macs** to add another host. RVT saves a shortcut when the host approves the connection. On upgrade, the Watch keeps the last Mac or iPad selected in the older version. Connect to each of the others once to save it.

If pairing stalls, tap **Cancel** and then **Reconnect**. The time beside **Cancel** counts down from one minute, including time with your wrist lowered. After a lost connection, tap iPhone or another saved device on the recovery screen to switch immediately.

In **Timer device**, swipe left on a saved device and confirm **Forget** to remove it. **Reset Pairing** removes only the selected device. Removing the current host switches the Watch to iPhone.

Both **Reset Watch Remote** and turning off **Watch Remote** in the host’s RVT settings clear its approval. The shortcut stays on the Watch. With the service enabled again, verify the codes when reconnecting.

[All RVT code documentation](https://riftvalleysoftware.github.io/ambiamara/)
