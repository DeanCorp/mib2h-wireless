# Wireless on other trains, and CarPlay

What is common, what differs per train, and how to add one. State 2026-12-24:
steps 2a and 2b work on the Golf (`MHI2_ER_VWG13_P4521`), the only car tested.

## The parts

| Part | File | Per train? |
|---|---|---|
| Bluetooth service, hand-over of the hotspot details | `aabt_probe.c` | no; only the addresses in `btstacks.h` |
| Virtual USB phone | `wlaa_usb.c`, `wlaa_ddk.h` | no; network name and port come as mount options |
| Facts of a train | `card/units/<train>.conf` | **yes**, one small file |
| Install, start, stop, status, uninstall | `card/*.sh` | no; they read the unit's `.conf` |
| Hotspot password, asked once and checked | `set_key.sh` | no (still needs a way without a computer) |

Why a virtual USB phone: the unit's own Android Auto and our cluster map hook
see a cable, so nothing in them should need changing for any train.

## Adding a train

1. Get its `btstack` (`/eso/bin/apps/btstack` in `app.img`) and `/sbin/io-usb` (stage 2). Never commit them.
2. `python3 -I tools/btstack_find.py <P4521 btstack> <new btstack>` prints the `btstacks.h` entry.
3. Write `card/units/<train>.conf`: both file sizes, `USB_NODE`, `AP_IF`, `AP_PORT`.
4. Check on that unit, read only:
   - `smartphone_integrator.json` lists `USB_NODE` under `usb.stacks`;
   - the hotspot's address is on `AP_IF`, and `/tmp/uaputl.cfg` has `SSID`, `PSK` and `AP_MAC`;
   - the firewall (`pf*.conf`) already lets hotspot devices reach `AP_PORT`. If not, stop and ask: the test changes no rule;
   - the SD cards don't run on that USB system (`pidin ar`, `devb-*`).
5. The driver interface: `wlaa_ddk.h` follows QNX 6.5's public header. The four private offsets (done 4,
   status 8, bytes 0x34, callback 0x58) were read in P4521's own driver. Check them again for another `io-usb`.
6. Opt-in, off by default, and car-tested on that train before anyone else gets it.

## How far it goes (71 trains unpacked here)

| | Different builds | Result |
|---|---|---|
| `btstack` | 67 | 55 solved by the finder (`tools/btstacks_found.txt`), 12 not |
| `io-usb` | 13 | P4521's exact build is in 5 trains; 26 more have the same size but another build |

- Not solved: K2129, K2153, K2156, K2158, K2161, K2162, K2569, K2570, K2588, K2589, P2104, P0040. `RF_SendData` and
  `RF_FrameSize` are built differently there, so the packet layout may differ too: read the code first.
- "Solved" means the same code was found in one place. It is not a car test.
- 4 of the 55 are MHI2Q units: other hardware, not planned here.

## Learned in the Golf

- The phone wants the hotspot's password. The unit's file has only the 64-digit key (status -11 in 0.1 s).
- With the hotspot off, `uap0` still has its address and the file still exists; the phone searches 36 s, then -11.
  The Bluetooth half then says "SWITCH ON THE HOTSPOT". The network driver's flag can't say it earlier: it only
  tells whether somebody has joined (status 1 with the hotspot on and empty, 3 with the phone).
- Switching the hotspot on dropped the car's own connection to another Wi-Fi; both can run together afterwards.
- The stock menu never starts a phone it doesn't know: it has to be picked by hand once, then it is remembered by
  the serial number (keep `WLAA0001` the same). So the virtual phone stays plugged in while the phone calls again.
- After a restart with the volume knob the unit had forgotten the phone each time, so it had to be picked again.
  A normal switch-off isn't tested yet.
- Ask for the 128 KB receive buffer: before it the owner called the picture very laggy, with it okay. The car being on
  another Wi-Fi at the same time made no difference.
- During a session the phone may open the Bluetooth channel again: offer it nothing, or it drops the working connection.
- 2.4 GHz is accepted by Android Auto. The phone joins by itself once it has the details.
- The unit's MirrorLink also connects to port 7501: only other devices on the hotspot count as the phone.
- The phone may remember the car as wireless, and then refuse the cable (README).

## CarPlay

Only for units whose own CarPlay is already active. Nothing here unlocks it.

| Can be used as it is | Needs its own work |
|---|---|
| the wrapper, `btstacks.h` and the finder | CarPlay's Bluetooth service and hand-shake (iAP2), with the unit's own Apple chip |
| hotspot details, password, the "hotspot is off" check | how the picture and sound arrive: CarPlay comes over the network by itself (AirPlay), so **the virtual USB phone is not used** |
| per-train `.conf`, install/start/stop/uninstall, tests | which receiver: the factory one (as emotional-lau does) or an own one (as chrzanowy does) |
| the rule that only a phone just handed over may connect | which ports the firewall lets through |

- Only one library can be loaded into `btstack`, so CarPlay's service goes into `aabt_probe.c`'s library as a second
  service with its own switch, never a second wrapper.
- Try the factory receiver first: less code, and our cluster map for CarPlay hooks into it already.
- More `btstack` functions will be needed; add them to `btstacks.h` and to the finder together.
- Projects to read, with licences: `REFERENCES.md`. Testing needs an iPhone.

## Before it can leave the test stage

- Switches in the green menu and the settings page, Android Auto and CarPlay as equals, both off by default.
- The password asked on the unit itself, not from a computer.
- Starting by itself after a restart, with a guard: if the unit restarted during the last start, stay off.
- Cable and wireless in turn, a phone that isn't the usual one, and Bluetooth calls during Android Auto.
