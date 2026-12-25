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
| The car's own Wi-Fi paused or off | `wlaa_wifi.c` | no; its network name is `STA_IF` in the `.conf` |
| Hotspot switched on, password found and checked | `wlaa_hotspot.c` | no; the unit's own settings, see below |
| Section in the shared settings page | `page/mib2h-wireless.msd`, `card/page.sh`, `card/page_set.sh` | no; values in memory only |
| CarPlay's Bluetooth services, and the way to the helper | `wcp_bridge.h` (in the same library) | no; needs `bdaddr` in `btstacks.h` |
| CarPlay's talk with the iPhone, with the Apple chip | `wcp_bt.c`, `iap2/` | chip at `/dev/i2c8`, address 0x11 on P4521 |
| Start by itself, with its guard | `card/boot.sh` | no |

Why a virtual USB phone: the unit's own Android Auto and our cluster map hook
see a cable, so nothing in them should need changing for any train.

## Adding a train

1. Get its `btstack` (`/eso/bin/apps/btstack` in `app.img`) and `/sbin/io-usb` (stage 2). Never commit them.
2. `python3 -I tools/btstack_find.py <P4521 btstack> <new btstack>` prints the `btstacks.h` entry.
3. Write `card/units/<train>.conf`: both file sizes, `USB_NODE`, `AP_IF`, `AP_PORT`, and `STA_IF` (the client's name under `/var/run/wpa_supplicant`).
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
- **Starting by itself is the stock menu's own work, and it needs a clean unplug.** The unit's Android Auto gives up
  after 5 unanswered pings (`PING_TIMEOUT_OCCURRED`, about 5 s). If the virtual phone is still plugged in then, the unit
  tries again, ends in `FAILED_NO_GAL_DEVICE`, and the menu puts the phone on a saved blacklist: no more starting by
  itself until it is picked by hand. Unplugged before that it is `DISCONNECTED`, as with a cable, and started by itself
  within a second of coming back (run 7, 2026-12-24). So the driver unplugs after 4 s of silence; the longest silence a
  session survived was 3.0 s. No Java needed. The new limit itself is not car-tested yet.
- One radio for the hotspot and the car's own client: 53 sound gaps in 33 min with the client searching, 6 in 55 min
  without. When the client joined a network the hotspot restarted. `wlaa_wifi` stops the search during a session.
- The unit's USB system can drop an answer when its 2 s read timer has already run out, and cancels the read
  afterwards. The driver puts those bytes back; before, the stream was damaged.
- After a restart with the volume knob the unit had forgotten the phone each time, so it had to be picked again.
  A normal switch-off isn't tested yet.
- Ask for the 128 KB receive buffer: before it the owner called the picture very laggy, with it okay. The car being on
  another Wi-Fi at the same time made no difference.
- During a session the phone may open the Bluetooth channel again: offer it nothing, or it drops the working connection.
- 2.4 GHz is accepted by Android Auto. The phone joins by itself once it has the details.
- The unit's MirrorLink also connects to port 7501: only other devices on the hotspot count as the phone.
- The phone may remember the car as wireless, and then refuse the cable (README).

## The hotspot without typing (Golf, 2026-12-25: switching on and the password work)

- The unit's settings store, entries of `0x01b800e1`, as its engineering screen `mqb-wlan.esd` shows them: **41** the
  hotspot switch (whole number, 0 or 1), **39** the current password (text). `connectionmanager` watches 41 and calls its own
  `activateAP`, so writing 1 switches the hotspot on at once; it writes both itself when they change.
- Read and written with the unit's own `/eso/bin/apps/pc i:28836065:41 [1]` and `pc s:28836065:39`; it prints just the value.
- Second source: the stored hotspot itself, `pc s:1062713629:2` (as emotional-lau reads it from the database).
- Every candidate is checked against the running key (PBKDF2), so another train with other entries gives "not found",
  never a wrong password.
- **A new name and password** (`wlaa_hotspot new`): the stored hotspot, entry 2 of `1062713629` (0x3F57B91D), is a JSON text;
  its `WLANAP` has `SSID`, `KeyNumber` and `Key0`-`Key3`. It is stored as text: `pc s:1062713629:2 <text>` writes the whole of it (as a blob, `b:`, the unit gives nothing; Golf, 2026-12-25). We change those two
  values only, after checking them against the running hotspot, and read the block back. `connectionmanager` reads it at
  its start, so a restart is needed. Not car-tested: does it write its old one over ours at switch-off?
  At once, without a restart, would be `DSIWLAN.setProfile` from Java, as the VW menu does.
- **Channel** (read in the Golf's `connectionmanager`, `P4521`, 2026-12-25; not tried in a car): entry **3** of `1062713629`
  (0x3F57B91D), a whole number: 0 = automatic, 1-11 (the unit allows up to 13 in most countries). The engineering screen
  "WLAN Adaptation" has a slider for it. `connectionmanager` watches it: a new value rewrites `/tmp/uaputl.cfg` and restarts the
  hotspot at once, so a connected phone drops and must come back. No unit restart. Nothing stored = 11.
  - The hotspot is always **40 MHz wide**, about half of the 2.4 GHz band or more: channels 1-6 take the one 4 above as well, 7-13 the
    one 4 below (`Channel=11,4` in the Golf). Automatic picks from 1, 6 and 11. No stored entry for 20 MHz, so `wlaa_hotspot radio` sets it:
    `bss_stop`, `sys_cfg_channel N 0`, `bss_start`, the order of the unit's own start. `connectionmanager` writes 40 MHz again at
    its next hotspot start, so `watch` looks for a new `/tmp/uaputl.cfg` and sets it again. Not car-tested.
  - Which wins at the start of the unit, entry 3 or the `Channel` in the stored hotspot (entry 2), isn't known: so the choice is kept
    in `/mnt/app/eso/aabt/hotspot_channel` too, and the running channel is compared with it.
  - The tool `/mnt/app/armle/sbin/uaputl` comes in 10 builds over our trains; all answer `sys_cfg_channel` with the same texts.
  - `/eso/telephone/start-ap.sh`, the same file on all 64 trains, sets more: `ed_mac_ctrl.conf` (listen before talk, entry 5 of the
    same setting), deep sleep off, `coex.cfg` (radio time: Bluetooth 40, Wi-Fi 60 in its `acl_config`), and `aggrpriotbl` (no
    packet bundling for the video class of traffic). We change none of them.
  - One radio: when the car's own Wi-Fi joins a network, the hotspot has to follow that network's channel. A chosen channel
    is only sure to hold with the car's Wi-Fi paused or off.
  - Entry 4 is the transmit power in dBm (9 in the Golf). Leave it alone.
- **First connection:** if the phone knew the car before, forget the car in Bluetooth, in Android Auto and the saved hotspot,
  then pair again. The owner needed it on the Golf; congobg's guide asks for it from everybody.
- **Nothing stored:** `connectionmanager` makes a hotspot itself: WPA2, name visible, channel 11, 12 random characters.
- Never write entry **38** ("Set simple password"): it sets one password that is the same in every car.
- **Open (Golf, 2026-12-25):** hotspot switched on by us 26 s after power-up, driver loaded in the same second: the phone
  joined eleven times, no connection reached the port. Now Start waits 6 s after switching on and the port is opened anew.
- One hotspot only: `/etc/boot/startup.sh` loads the Wi-Fi driver with `drv_mode=3,max_uap_bss=1`.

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
- More `btstack` functions will be needed; add them to `btstacks.h` and to the finder together.
- **Step 1 is built** (services, link, identification, Apple chip, hotspot details), tested only against a made-up iPhone.
- **Step 2, the picture: chrzanowy's own receiver** (`airplayd`, `wlcpd`, `wlcp-bonjour`, GPL-3.0). Decided 2026-12-25:
  emotional-lau's route patches three factory programs at fixed places for Audi `P0916`, and none of its checksums match the
  Golf's files. chrzanowy's `MU1367` profile has the very same `btstack` as the Golf, though it hasn't run in a car.
- `card/cp/start.sh` starts the three programs and is tested in the simulator with stand-ins. **The programs aren't
  in this repo or on the card yet.** Without them the install leaves `cp/` out and CarPlay stays at step 1.
- No firewall change: the hotspot's rules already let phones reach TCP 7500, 7501, 49152 and UDP 49153-49162, and only
  those are used. There is no fourth TCP port, so none for a picture in the cockpit. That the car's name search
  (mDNS) gets through is still to be proven.
- One or the other: Android Auto uses port 7501 too. CarPlay refuses to start while wireless Android Auto is loaded,
  until the unit restarts. It also refuses while the cable's CarPlay runs or another wireless CarPlay is installed.
- First test: picture only. No sound, no touch. A train needs `CP_WIDTH` and `CP_HEIGHT` in its `.conf`.
- What must stay with the programs: "Based on LIVI by Lasse Heitgres", UxPlay's `timing.c` (LGPL-2.1), libsodium (ISC),
  opus (BSD), FAAD2 (GPL-2 or later).
- Projects to read, with licences: `REFERENCES.md`. Testing needs an iPhone.

## Before it can leave the test stage

- Switches in the green menu and the settings page, Android Auto and CarPlay as equals, both off by default.
- The automatic password and the start by itself (both built 2026-12-25) proven in a car.
- Cable and wireless in turn, a phone that isn't the usual one, and Bluetooth calls during Android Auto.
