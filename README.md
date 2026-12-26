# mib2h-wireless: wireless Android Auto and CarPlay for MIB2 High

**TEST STAGE.** Wireless Android Auto works in one car. Wireless CarPlay with picture and sound is built for 10 trains, but **has never run in a car**.

**For MIB2 High / MIB2.5 High only (Harman).** The firmware name must start with `MHI2_`. Not for
MIB1, MIB2 Standard, MIB3 or `MHI2Q_`. It activates nothing: Android Auto or CarPlay must already
work with a cable.

No dongle: it uses the car's own Bluetooth and hotspot. It works beside
[mib2h-cluster-map](https://github.com/mib2h/mib2h-cluster-map) or without it, and adds a section to the shared page of
[mib2h-settings](https://github.com/mib2h/mib2h-settings).

[Where it stands](#where-it-stands) · [Which cars](#which-cars) · [Install and first start](#install-and-first-start) ·
[Known problems](#known-problems) · [Settings](#settings) · [The hotspot](#the-hotspot) · [How it works](#how-it-works) ·
[Reading the log](#reading-the-log) · [Undo](#undo)

## Where it stands

State 2026-12-26. "Golf" is the only car so far, `MHI2_ER_VWG13_P4521`.

| | State |
|---|---|
| Wireless Android Auto, with the cluster map | **works in the Golf**: one drive of 55 minutes without a drop, with the car's own Wi-Fi off |
| Hotspot switched on and its password found by itself | works in the Golf |
| Start by itself after a restart | starts in the Golf; in that test the phone joined, but Android Auto did not come up. Not repeated since the fix |
| Coming back after a drop | not reliable: see [Known problems](#known-problems) |
| Pausing the car's own Wi-Fi, new hotspot name and password, channel and width | built, not proven in a car |
| 48 other trains | prepared from their firmware, no car yet |
| Wireless CarPlay: picture, sound, touch | built for 10 trains from [chrzanowy's project](https://github.com/chrzanowy/mhi2-wireless-carplay), **no car yet**. Tested only on a computer, with a made-up iPhone. In the Golf the unit's Apple chip answers |
| Wireless CarPlay on the other 39 trains | only the talk over Bluetooth: no picture |

## Which cars

49 trains are on the card; the install refuses every other one. **Only the Golf has run it.** The other 48
were compared with the Golf's firmware file by file (`tools/make_units.py`). There, Android Auto and CarPlay are
switched off after installing, and testers switch them on by hand. A train is the firmware name without the last `_1` or `_2`.

| Make | Trains (`MHI2_...`) |
|---|---|
| VW | `ER_VWG13_P4521` (**tested**), `ER_VWG11_` K3332, K3342, P3301, `US_VWG13_P3659`, `CN_VW48x_` P0627, P0841, P1102 |
| Skoda | `ER_SKG13_` P4518, P4526, `ER_SKG11_` K3333, K3343 |
| SEAT | `ER_SEG11_` K4522, P3302, P4193, P4517, P4709 |
| Audi (Europe) | `AU37x_` P4203, P5089, `AU276_P5088`, `AU43x_P5098`, `AU57x_` K3663, P3634, `AU62x_` K3331, P5099, `AUG22_` K3346, P3241 |
| Audi (USA) | `AU276_P5083`, `AU37x_` K5512, P4219, P5107, `AU43x_` P5124, P5180, `AU57x_` K3324, K3341, `AU62x_` P5125, P5181, `AUG22_` K3345, K3347 |
| Audi (China) | `AU57x_K1006`, `AUG22_K0730` |
| Porsche | `ER_POG11_` K4185, K5126, `ER_POG24_` K4196, K4224, K5137, `US_POG11_K5186`, `US_POG24_K5136`, `CN_POG11_K0816` |

Not listed? [PORTING.md](PORTING.md) says which trains can't work, which may later, and how to add one.

## Install and first start

There is no release yet. Test cards go to testers directly; developers build one with `bash build.sh`
([CONTRIBUTING.md](CONTRIBUTING.md)). For CarPlay, see [Testing CarPlay](#testing-carplay) after step 2.

1. **Card.** Copy everything in the zip to the root of a FAT32 card that has no other package's `metainfo2.txt`.
   Put it in the car: the update starts by itself (`aabt/update_result.txt` ends with "AABT_OK").
   **Keep the card**: it holds the backup.
2. **Restart the unit** (hold the volume knob).
3. **Not the Golf?** Green menu > Wireless > WirelessSettings > "2. Android Auto: on / off", then restart the unit once more.
4. **Phone.** If it has known this car before, forget the car everywhere first: in Bluetooth, in Android Auto
   ("Previously connected cars") and the saved hotspot in Wi-Fi. Then pair it again. Without this the first connection
   is hard to get. Then: cable out, phone unlocked, Bluetooth and Wi-Fi on, "Wireless Android Auto" on in Android Auto's settings.
5. **Start:** green menu > Wireless > "2. Start" (or "Start now" on the settings page). Wait up to a minute.
6. **The first time only:** open the App (phone) menu on the unit and pick "Android Auto wireless" by hand. The unit
   never starts a phone it doesn't know. You have 5 minutes.
7. Afterwards: green menu > Wireless > "1. Status and log to card".

After every restart of the unit press Start again, unless you switched on "Start by itself".

## Testing CarPlay

**It has never run in a car.** Test only while parked, and keep the card: it can undo everything.

You need an iPhone, CarPlay that already works with a cable, and one of these trains: VW `P4521`, `P3659` (USA), `P0841`,
`P1102` (China); Skoda `P4518`, `P4526`; SEAT `K4522`, `P4193`, `P4517`, `P4709`. No other wireless CarPlay may be installed.

1. Do steps 1 and 2 above.
2. Green menu > Wireless > WirelessSettings > "2. Android Auto": **off**. Only one of the two can run for now.
3. Same menu, "3. CarPlay (test)": **on**. This also adds CarPlay's part to the unit's menu software.
4. Restart the unit (hold the volume knob).
5. iPhone: unplug the cable. Settings > General > CarPlay: forget this car. Settings > Bluetooth: forget the car. Then pair it again.
   Bluetooth and Wi-Fi on, phone unlocked.
6. Green menu > Wireless > "2. Start". It should end with "The receiver listens, waiting for an iPhone".
7. Say yes to questions about CarPlay on the iPhone and on the unit. Wait two minutes.
8. Whatever happens: green menu > Wireless > "1. Status and log to card".

Please report: train, iPhone model and iOS version, and for each of these yes or no: picture, touch, music, navigation voice, Siri, a call,
and does it come back after a restart. Send the files `aabt/*.log` and `aabt/install.log`. They hold no password. They may hold
addresses of your phone or car, so send them privately, not in a public post. Never send the folder `backup`.

If the unit's screen is odd after step 4: switch "3. CarPlay (test)" off and restart. If its menus don't come up at all, tell us before you
try anything else: then it has to be undone over SSH. Its author reports using this part daily, on another
firmware.

## Known problems

- **Black screen, or it doesn't come back after a drop.** Give it a minute, then pick "Android Auto wireless" in the App menu
  again: a session that ended badly makes the unit stop starting that phone. Seen in the Golf after the hotspot
  was switched off and on during a session. A quicker unplug is built, not proven in a car.
- **After a restart with the volume knob** the Golf had forgotten the phone: pick it by hand once.
- **"Connected" on the unit's screen** only means that the virtual phone is plugged in. Status says whether Android Auto runs.
- **Stutters, or a drop while driving: the car's own Wi-Fi.** It shares one radio with the hotspot. While it searches for
  networks, sound stutters; when it joins one, the hotspot restarts and the phone drops out. Leave "Car's own Wi-Fi" on paused, or set it to off.
- **Stutters where there is much other Wi-Fi:** try another [channel or 20 MHz](#channel-and-width). The hotspot is 2.4 GHz only.
- **Android Auto over the cable may stop working**, also afterwards ("Please check whether the mobile device supports AA"):
  the phone seems to remember the car as wireless. To fix it: "9. Everything here: off / on", restart the unit, turn Wireless Android
  Auto off on the phone, forget the car in Android Auto and in Bluetooth, then plug in the cable.
- **MirrorLink over the hotspot** may not work while the test is on.
- **Anything else odd:** restart the unit. Nothing runs again until Start, unless "Start by itself" is on.

## Settings

Everything is in the green menu (Wireless > WirelessSettings) and, when the shared page was on the unit before you installed
this, in its section "Wireless". Each menu row changes one thing and says the new state.

| Green menu row | After installing | Counts |
|---|---|---|
| 1. Start by itself | off | after a restart |
| 2. Android Auto | on in the Golf, **off on every other train** | after a restart |
| 3. CarPlay (test) | off | after a restart |
| 4. Car's own Wi-Fi: normal / paused / off | paused while a phone is connected | at once |
| 5. Hotspot | as it was; Start switches it on | at once |
| 6. / 7. Hotspot: new name and password / old ones back | as it was | after a restart |
| WirelessChannel: Automatic, 1 to 11 | as it was | at once |
| 8. Hotspot width: 20 / 40 MHz | 40 MHz | at once |
| 9. Everything here: off / on | on | after a restart |

- **Start by itself** starts about half a minute after Bluetooth is up. If the unit did not run for 90 seconds after three such
  starts in a row, it starts nothing any more until you switch the row off and on. It does nothing while the unit is in update mode.
- **Car's own Wi-Fi**, paused: the search goes on 30 seconds after the phone has left. The hotspot is never touched. If you switch
  the car's Wi-Fi off yourself during a pause, it is switched on again afterwards.
- **CarPlay** needs an iPhone and a unit whose own CarPlay is active. The car offers itself, proves itself with the unit's
  Apple chip and gives the iPhone the hotspot. On the 10 trains of [Testing CarPlay](#testing-carplay) the picture follows, if the
  card has the receiver on it. Elsewhere nothing opens after that yet. Switching it on adds one line to the unit's `lsd.sh` (the start of its
  menu software) and one file; switching it off, or uninstalling, takes both away again. Android Auto and CarPlay can't run at the same time yet.

## The hotspot

It is the car's own hotspot; the unit's Wi-Fi driver has room for exactly one.

- **Password:** nobody has to type it. Start switches the hotspot on if needed (it stays on) and finds the password in the unit's own settings.
  It is used only when it fits the running hotspot, passed to the phone over Bluetooth, and never logged. The settings page
  shows it, as the unit's own menu does. Change it in the car's menu and it is found again within seconds.
- **Never set up?** The unit has made one itself, with a random 12-character password. Start finds that one too.
- **"New name and password"** makes one up (`MIB-` and four characters, password of 12) and writes it into the unit's own setting, so the
  unit's Wi-Fi menu shows it too. The old ones are kept. For a name of your own, use the unit's Wi-Fi menu.
- Uninstalling leaves the name and password as they are then.

### Channel and width

For Android Auto and CarPlay alike. Phones drop out for a few seconds at each change, and join again.

- **Channel:** goes into the unit's own setting. Until you choose, nothing is changed (the unit uses 11). 1, 6 and 11 don't
  overlap each other. Uninstalling puts the old one back.
- **Width:** 40 MHz as the car has it, or 20 MHz: less interference, but it carries less at best. The unit has no setting for 20, so our
  program sets it again after each start, also without "Start by itself". "Everything here: off" stops that.
- When the car's own Wi-Fi joins a network, the hotspot moves to that network's channel. Keep it paused or off to hold yours.
- If the hotspot doesn't come back, restart the unit.

## How it works

It adds an "Android Auto Wireless" service to the car's own Bluetooth, which gives the phone the hotspot's details. When the phone then
connects over Wi-Fi, a virtual phone is plugged into the unit's USB system, and the unit starts its own Android Auto as if a cable were
there. Calls and music over Bluetooth should be unchanged.

What keeps it safe:
- The factory Bluetooth program (`btstack`) is backed up to the card and kept beside our wrapper; uninstalling puts it back.
- Only its first start of each boot gets our library. Any later one, after a crash or a Bluetooth reset, runs the factory program untouched.
- The library checks every address it uses, and does nothing on any other `btstack`.
- After three starts without Android Auto it stops until the next restart. Stop only unplugs the virtual phone; the driver is never unloaded from the running unit.
- No firewall rule is changed. It listens on a port the firewall already allows from the hotspot: 7501 on 10 of the VW, Skoda and
  SEAT trains, 49152 on the other 39 (`AP_PORT` in `card/units/`).
- The hotspot's name and password are never logged.

## Reading the log

Bluetooth half, `aabt.log`:

| Line | Meaning |
|---|---|
| `btstack not known` | nothing done (another train) |
| `waiting for the USB half` | press START |
| `SDP record added` | phones can see the service |
| `the phone says it joined the car's hotspot` | password and hotspot are right |
| `did not find the hotspot` | it is switched off |
| `refused the hotspot's details at once` | the password is wrong |
| `CarPlay: services offered` | iPhones can see the car |

Hotspot, `wlaa_hotspot_tmp.log`: switch on or off, where the password came from, and channel
and width before and after (`hotspot up again: channel 6, 20 MHz`).

CarPlay with picture: `cp_airplayd.log` (receiver), `cp_wlcpd.log` (Bluetooth), `cp_wlcp-bonjour.log`, `cp_menu_hmi.log` (menu part).
Without: `wcp_tmp.log`: `the Apple chip answers`, `the iPhone accepts who we are`,
`the iPhone accepts the Apple chip`, `STEP 1 WORKS`. A start by itself: `wlaa_boot_tmp.log`.

The car's own Wi-Fi, `wlaa_wifi_tmp.log`: when it was paused and put back.

USB half, `wlaa_tmp.log`:

| Line | Meaning |
|---|---|
| `listening on the hotspot` | ready for the phone |
| `phone connected over the hotspot`, `virtual phone plugged in` | the phone is here |
| `the unit asks: ...` | the unit looks at the virtual phone |
| `10 s: N bytes to the phone, M from it` | Android Auto is running |
| `virtual phone unplugged: the phone went silent` | the phone left the hotspot; it starts again by itself when it is back |
| `virtual phone unplugged: the phone left the hotspot` | nobody is on the hotspot any more (or it was switched off) |
| `virtual phone unplugged: the unit stopped reading` | the unit's Android Auto ended first |
| `the phone was sent here but did not come` | the phone joined the hotspot but never connected; the port is opened anew |
| `RESULT: the unit and the phone talked Android Auto` | **step 2b works** |
| `the unit did not start Android Auto` | the unit saw no phone it wanted |

## Undo

Green menu > Wireless > "5. Uninstall" with the card in, then restart the unit. To keep it installed but unused: WirelessSettings >
"9. Everything here: off / on", then restart.

Without the menu: move `UNINSTALL.txt` from its folder up into `aabt/`, rename
`_Swdlautorun.txt` back to `Swdlautorun.txt` and put the card in.

## For developers

[CONTRIBUTING.md](CONTRIBUTING.md): build, tests and rules. [PORTING.md](PORTING.md): other trains, what the Golf taught us, CarPlay.
[BTSTACK_MAP.md](BTSTACK_MAP.md): the Bluetooth program. [REFERENCES.md](REFERENCES.md): other projects and their licences.

Split from mib2h-cluster-map on 2026-12-25. GPL-3.0.
