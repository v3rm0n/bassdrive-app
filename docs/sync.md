# Library sync

Choose **Generate words** once. Bassdrive picks three words independently from the 2,048-word English list using a secure random generator. Keep them private. Three words are easier to guess than the previous recovery codes. Anyone with the words can read and change your library.

After the first successful upload, enter the same three words in order on each other device and choose **Restore**. Capitalization and extra spaces are ignored. Only data that reached a relay can be restored.

Native builds keep the words in platform secure storage. Linux needs a running Secret Service keyring. Web builds use the secure storage plugin with Web Crypto and browser storage on HTTPS. Scripts running on the same origin can access the library. Clearing site data removes the local link. Use a trusted browser profile.

Disconnect removes the local credential, sync records and pending upload queue. It preserves local favourites, follows, playback positions and completion history. Other devices remain connected and relay data remains available to holders of the words. Saved moments and downloaded audio stay local.

## Devices already linked with a recovery code

Existing three-word libraries keep working. Devices linked with a recovery code can still sync with each other, but Restore accepts only three words. Keep at least one device connected until you have switched.

Sync all devices, then choose **Switch to three words** on one device with the latest data. This copies its local records into a separate library and queues them for upload. Save the three words and wait for sync to finish. Disconnect the other devices and restore with those words. The old code still grants access to the old relay history.

## Playback measurements

A local Flutter 3.47.8 test compared commit `0f149c5` and the new implementation. Each run seeded one in-memory relay with dated favourites and warmed the initial fetch. The simulated minute included twelve five-second position saves. The baseline synced every ten seconds and the new version synced once at the minute boundary. The app also requests an early sync on pause or source change.

| Seed records | Version | Event bytes read and sent | Preference writes | JSON encoding time |
| ---: | --- | ---: | ---: | ---: |
| 10 | Baseline | 53,606 | 30 | 722 µs |
| 10 | Updated | 1,496 | 13 | 111 µs |
| 1,000 | Baseline | 4,057,166 | 30 | 8,911 µs |
| 1,000 | Updated | 1,496 | 13 | 597 µs |

Counts include serialized signed event payloads in both directions, local checkpoints, sync snapshots and acknowledgements. They exclude transport framing, initial pairing, encryption time and disk latency. JSON time is a single stopwatch sample across the preference encodes. Recent edits on other devices increase the incremental payload.

Each checkpoint stores the record timestamp and device with the position. Restart replays newer checkpoints over the last snapshot. Each relay query overlaps the preceding successful read by two minutes and retains the existing whole-second page handling. Startup, restore and hourly full reads recover older delayed events. Offline changes remain queued until acknowledged by each relay or superseded.
