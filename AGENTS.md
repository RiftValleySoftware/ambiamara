# Localization

Use the following localizations for both the app and its App Store listing, in this order.

1. English
2. French
3. German
4. Italian
5. Brazilian Portuguese
6. Castilian Spanish (Spain)

# App Store captures

- Save finished media under `/Volumes/RedT5/Codex/YYYY-MM-DD/App Store/`.
- Capture each language-independent running timer screen once per device and reuse it for all six locales. Record the Watch and app preview together in each locale.
- Capture Watch screenshots separately in each locale on Screenshot 0 (Apple Watch Ultra). Include the group picker and the live Warning and Final complications in the middle slot of the Modular face. Set the watch face language as well as the app language so the date is localized.
- For a Watch–iPad preview, use the signed Debug simulator builds on Screenshot 0 (Apple Watch Ultra) and Screenshot 1 (iPad Pro). Launch both with the same fresh UUID in `SIMCTL_CHILD_RVT_SIM_REMOTE_TOKEN` and the same available loopback UDP port in `SIMCTL_CHILD_RVT_SIM_REMOTE_PORT`. Pass `-remote.iPadEnabled YES` to the iPad and `-remote.useIPad YES` to the Watch. Start the timer on the Watch and record both screens together in one continuous take.
- When capturing complications over that simulator connection, set `complication.source` in the Watch app group `group.rvs.ambiamara` to `ipad-unknown` if no physical iPad ID is selected. Check the exported face images for the yellow warning triangle and red final octagon beside the live countdown.
- Include a full-length silent stereo AAC track in every preview. For the iPhone Duo landscape preview, crop the live timer panel and place the Watch beside it to fill the 1920 × 886 frame edge to edge.
