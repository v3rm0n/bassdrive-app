# Library sync

New libraries use 16 bytes from Dart's secure random generator, formatted as a recovery code with a checksum. The QR contains that same code. Keep a private copy and avoid screenshots or shared clipboards. The app can only recover data that reached a relay.

Native builds keep the code in platform secure storage. Linux needs a running Secret Service keyring. Web builds use the secure storage plugin with Web Crypto and browser storage on HTTPS. Scripts running on the same origin can access the library. Clearing site data removes the local link. Use a trusted browser profile.

Disconnect removes the local credential, sync records and pending upload queue. It preserves local favourites, follows, playback positions and completion history. Other devices remain connected and relay data remains available to holders of the code. Saved moments and downloaded audio stay local.

## Upgrade a three-word library

1. Sync the old devices and check that your chosen device has the latest data. This version moves the existing words out of ordinary preferences when the secure store is available.
2. On one device choose **Upgrade three-word library**. Save the new code. The app retains local edits, removals, positions and completions, then queues the current records for publication under new keys. Leave the app running until sync finishes.
3. Disconnect the other devices and pair them with the new code. The old words still open the old relay history. They cannot decrypt new writes. Edits subsequently made with the old words stay in that separate library.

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
