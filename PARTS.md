# CarPlay: the best part from each project

Read 2026-12-26. Built at the desk the same day: chrzanowy's three programs (see Order, 1). Nothing has been in a car. Projects and licences: `REFERENCES.md`.
The copies we read are kept locally in `mibtoolbox/research/wireless-refs/`, never in this repo.

**How to combine them:** one base, with better parts put into it. The projects can't be installed side by side: each
wants to own the Bluetooth program, the hotspot and the picture. Base: chrzanowy's receiver, because it is the only one
of these with full source that others have already moved to a second and third firmware, and that ran in cars there.

| Part | Take from | Why | Trains |
|---|---|---|---|
| Bluetooth service | **ours** (`wcp_bt.c`, `btstacks_auto.h`) | the addresses are already found for all our trains; the others cover one to three firmwares each | 49 |
| Bluetooth talk, Apple chip, Wi-Fi hand-over | chrzanowy `wlcpd` (we have its core in `iap2/`) | checks that the phone joined, sends the start again, waits for a stable channel | 49 |
| Finding the car on Wi-Fi | chrzanowy `wlcp-bonjour` | small, uses the unit's own service | 49 |
| Pairing, encrypted control, session | chrzanowy `airplayd` | most complete: recovery after a drop, cable goes first, refuses reused keys | 49 |
| Picture | chrzanowy `video_nvss.c`; second output after devkapa `media.c` | first talks to the video chip directly, second goes through the factory CarPlay library. `video_sink.h` is made for swapping them | 49 by name |
| Sound, Siri, calls | chrzanowy `audio/`; devkapa's factory sound output as the spare; its `cushion.h` against gaps | same choice as for the picture | 49 by name |
| Prompts over music | chrzanowy (soft ducking) | tried in a car with Waze and Apple Maps | 49 |
| Menu, VW group | chrzanowy `hmi/` | its hook class and both sets of method names cover all our VW, Skoda and SEAT trains | 17 |
| Menu, Audi and Porsche | luka-dev / CorsairCat (`smartphone_integrator` adapter); emotional-lau to compare | chrzanowy's hook class isn't in those trains. Largest open job | 32 |
| Two iPhones | elibosley `port/hmi.py` | the phone in use, or the one with the hands-free link, goes first | 17 |
| Tap taken as a long press; Bluetooth links dropped during a session | tomasz-twardzicki v1.7.1-e as the idea | the receiver source for the tap guard isn't in its public repo: write our own | 49 |
| Turn arrows without a digital cockpit | elibosley | runs on `K3342` | later |
| Cluster map | our own cluster map project | already ours; needs one more TCP port | later |
| Hotspot channel and 20 MHz | **ours** | already in the menu; devkapa's extra transmit power isn't measured | 49 |
| Install, undo, settings page, checks | **ours** | already there for Android Auto; CarPlay is an equal row | 49 |
| Test phone | chrzanowy `phone_sim.py`, devkapa's simulated phone and emulator | two independent phones catch more than one | desk |

"49 by name": every factory function the part calls is named in that train's factory CarPlay library. That it behaves the
same is only known where a car ran it: `P4512_1`, `K4525`, `K3342_1` for chrzanowy's, `K4525` for devkapa's.

## Left out

- luka-dev's `wireless/vendor/carplay/sdk/` (Apple's files, MFi terms), any software Apple identity, omonob's binaries.
- chefranov (own terms, no derived versions), congobg and nbt-wireless (PolyForm Noncommercial): ideas only.
- Replacing the Wi-Fi driver or patching `btstack` on disk.

## Ports

chrzanowy wants 5 TCP and 9 UDP ports. The 10 trains that open TCP 7500, 7501, 49152 and UDP 49153-49162 have room for
control, events, picture (TCP) and for sound, timing and keep-alive (8 UDP). Sound also needs the menu part: the unit keeps a
sound connection silent until its menu software has granted it (`airplayd/IPC.md`, "Audio source"). So does touch. mDNS uses its own port: not proven yet. No room for the
data link (4th TCP: song, route) or the cluster map (5th). The other 39 have one TCP port. Two ways out:

1. open the ports on the hotspot until the next restart, as chrzanowy and devkapa do. Works for all 49. Needs the owner's yes (rule 6);
2. all connections over one port. No project does this; it would be new code in the most delicate place.

## Order

1. **Built 2026-12-26** from a1b9937, unchanged, without network: `airplayd`, `wlcpd`, `wlcp-bonjour` are byte for byte the ones
   chrzanowy publishes. All three accept the settings our `card/cp/start.sh` writes, `airplayd` also with sound switched on.
   Its tests at the desk (Linux container, no network): `wlcpd` 3199 checks, pairing 512, shared code 77, `wlcp-bonjour` 97, the
   Bluetooth library: 0 failed. `airplayd`: 15 suites passed, 2 skipped (they need harbour-sailplay); sound relay 7266 checks passed;
   cluster producer 45 of 46. The two that fail, `test_media` and `test_cluster`, stop at one remark of the strict checker:
   `pairing/src/screen.c:53` copies 0 bytes from an empty pointer. Harmless in practice; worth telling chrzanowy. His unit scripts: 810 checks passed, 70 failed. Part of that is our container (a helper not
   built, no git); the rest is not explained. We use our own scripts, so run his tests on a Mac before taking any script from him.
2. **Done 2026-12-26:** our ports and `.conf` files, `card/cp/start.sh`, and the real `wlcpd` behind our Bluetooth bridge with a made-up
   iPhone (`wcp_receiver_test.sh`): identification, sign-in, hotspot, waits for the receiver, start message; twice in a row.
   The menu part is built and tested for 17 trains and on the card for 10 ([menu/README.md](menu/README.md)). Sound and microphone are on.
3. Add the factory-library output for picture and sound as a second choice, one switch, off.
4. First car: `P4521` with an iPhone. Any of the 10 trains with room for the picture will do.
5. Tap guard, two iPhones, 20 MHz comparison.
6. Audi and Porsche menu part, then their first cars.
