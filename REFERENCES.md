# Reference projects for native wireless (checked 2026-12-24)

## Android Auto (what this branch is for)

**[korhojoa/mib2-extenders](https://github.com/korhojoa/mib2-extenders)** v0.2.0, GPL-3.0. Reports native
wireless Android Auto working on `MHI2_ER_VWG13_P4512_2` (2026-10-30), Bluetooth calls included. The source is in
its component repos:

| Repo | Licence | What we need from it |
|---|---|---|
| [gal-extender](https://github.com/korhojoa/gal-extender) | GPL-3.0 | `crates/gal-btshim`: the Android Auto service inside `btstack` and the whole Wi-Fi handshake. `crates/aawg-creds*`: reads the hotspot's name, key and address from the unit |
| [lsd-extender](https://github.com/korhojoa/lsd-extender) | GPL-3.0 | `bootstrap/native-aa-kit`: the Bluetooth wrapper and its install/remove. `src/wirelessaa`: which phone may connect |
| [qnx650-rpi-drivers](https://github.com/korhojoa/qnx650-rpi-drivers) | Apache-2.0 | `rust/vchiq/vusb`: `devu-vaa`, a virtual USB device that carries the phone's Wi-Fi stream |
| [mib2-shared-crates](https://github.com/korhojoa/mib2-shared-crates), [qnx650-crates](https://github.com/korhojoa/qnx650-crates) | see each crate | libraries the above use |

- **It fits the Golf's Bluetooth program.** Its accepted list has two `btstack` files; the one it calls `K4525`
  (sha256 `dd80ce8f...`) is byte for byte the `P4521` one. It doesn't report a car test on that one.
- **Our step 1 agrees with it:** same service UUID and function addresses, same register, accept and credit values,
  event numbers and packet offsets. Small differences: we wait a fixed 30 s for Bluetooth (it checks that the stack is
  ready), it takes the stack's lock around its calls, and it sets no packet flags (we set 1).
- **The virtual USB device is the key idea:** Android Auto on the unit sees an ordinary cable, so our cluster map hook
  should be able to stay as it is. To be tested.
- **Don't install its package beside ours.** Its Android Auto loader and cluster map would clash with ours, and it is
  installed by hand (shell commands, edits to `lsd.sh` and `smartphone_integrator.json`).

[congobg/MHI2Q_WiFi_CarPlay](https://github.com/congobg/MHI2Q_WiFi_CarPlay) lists wireless Android Auto too, but for
the Qualcomm units (MHI2Q), under PolyForm Noncommercial, which doesn't mix with our GPL-3.0: ideas only, no code.

## CarPlay only (need an iPhone to test)

| Project | Licence | Useful for |
|---|---|---|
| [emotional-lau/Audi-MHI2-Wireless-CarPlay](https://github.com/emotional-lau/Audi-MHI2-Wireless-CarPlay) | GPL-3.0 | long drives over the car's own hotspot on an Audi `P0916`; hotspot details read live; falls back to stock when `/dev/ooc/startup` isn't normal |
| [chrzanowy/mhi2-wireless-carplay](https://github.com/chrzanowy/mhi2-wireless-carplay) | GPL-3.0 | VW `MU1161`; `MU1367` (ours) is experimental there |
| [tayler-king/r8-wireless-carplay](https://github.com/tayler-king/r8-wireless-carplay) | GPL-3.0 | Audi R8 `P5099`: hotspot and Bluetooth hand-off |

## Plan for step 2

1. Port the handshake, the hotspot details and the virtual USB device, keeping our cluster map hook.
2. **Install, switch off and remove from the green menu, like step 1** (owner, 2026-12-24): no shell, no editing files
   on a computer. The installer makes the edits itself, checks file system and backup first, and undoes them.
3. Put the wrapper in `/eso/bin/PhoneCustomer/btstack`, as they do, so the factory `btstack` is never replaced.
4. Credit them in the source files and keep GPL-3.0 notices. The hotspot key is never logged.
