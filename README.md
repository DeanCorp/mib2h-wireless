# mib2h-wireless: wireless Android Auto and CarPlay for MIB2 High (TEST ONLY)

**For MIB2 High / MIB2.5 High only (Harman).** The firmware name must start with `MHI2_`. Not for
MIB1, MIB2 Standard, MIB3 or `MHI2Q_`. It activates nothing: Android Auto or CarPlay must already
work with a cable.

Split from [mib2h-cluster-map](https://github.com/MacsInSpace/mib2h-cluster-map) on 2026-12-25. Works beside it or
without it; the settings come up as a section in the shared page of
[mib2h-settings](https://github.com/MacsInSpace/mib2h-settings). GPL-3.0. Rules: [CONTRIBUTING.md](CONTRIBUTING.md).

| | State |
|---|---|
| Wireless Android Auto | works in one car, the Golf `MHI2_ER_VWG13_P4521`; 48 more trains prepared, no car yet |
| Wireless CarPlay | no picture yet. Step 1 (the Bluetooth talk) is on the card; for step 2 (the picture) only the start script is ready, its receiver is not on the card |
| Hotspot channel and width, start by itself | built, not car-tested |

## Which cars

49 trains are on the card; the install refuses every other one. **Only the Golf has run it.** The other 48
were compared with the Golf's firmware file by file (`tools/make_units.py`), not driven: there the install
starts with Android Auto and CarPlay switched off, and testers switch them on by hand. Keep the card: it
holds the backup. A train is the firmware name without the last `_1` or `_2`.

| Make | Trains (`MHI2_...`) |
|---|---|
| VW | `ER_VWG13_P4521` (**tested**), `ER_VWG11_` K3332, K3342, P3301, `US_VWG13_P3659`, `CN_VW48x_` P0627, P0841, P1102 |
| Skoda | `ER_SKG13_` P4518, P4526, `ER_SKG11_` K3333, K3343 |
| SEAT | `ER_SEG11_` K4522, P3302, P4193, P4517, P4709 |
| Audi (Europe) | `AU37x_` P4203, P5089, `AU276_P5088`, `AU43x_P5098`, `AU57x_` K3663, P3634, `AU62x_` K3331, P5099, `AUG22_` K3346, P3241 |
| Audi (USA) | `AU276_P5083`, `AU37x_` K5512, P4219, P5107, `AU43x_` P5124, P5180, `AU57x_` K3324, K3341, `AU62x_` P5125, P5181, `AUG22_` K3345, K3347 |
| Audi (China) | `AU57x_K1006`, `AUG22_K0730` |
| Porsche | `ER_POG11_` K4185, K5126, `ER_POG24_` K4196, K4224, K5137, `US_POG11_K5186`, `US_POG24_K5136`, `CN_POG11_K0816` |

Other trains and CarPlay: [PORTING.md](PORTING.md). Other projects:
[REFERENCES.md](REFERENCES.md).

What it does: adds an "Android Auto Wireless" service to the car's own
Bluetooth and gives the phone the car's hotspot details. When the phone then
connects over Wi-Fi, a virtual phone is plugged into the unit's USB system, and
the unit starts its own Android Auto as if a cable were there. **It works in
the owner's Golf (2026-12-24); no other car was tested.** Calls and music over Bluetooth should be unchanged.

**Nothing starts by itself** unless you switch that on: after every restart you
press Start, on the settings page or in the green menu.
If something goes wrong, restart the unit: that clears everything.

**The car's own Wi-Fi** (when the unit itself is on a home or phone network)
shares one radio with the hotspot. While it searches, sound stutters; when it
joins, the hotspot restarts and the phone drops out. So by default the search
is paused while a phone is connected, and goes on 30 s after the phone has left.
There are three choices: paused, always off, normal. The hotspot is never
touched, and a restart clears it. If you switch the car's Wi-Fi off yourself
during a pause, it is switched on again afterwards. Not tested in a car yet.

It changes no firewall rule: it listens on a port the
car's firewall already allows from its hotspot (7501 on 10 of the VW, Skoda and SEAT trains, 49152 on
the other 39; `AP_PORT` in `card/units/`). MirrorLink over the hotspot may not work while the test is on. The hotspot's name and key
are never logged.

**Android Auto over the cable may stop working while the test is on**, and
afterwards too (seen in the Golf on 2026-12-24: "Please check whether the mobile
device supports AA"): the phone seems to remember the car as wireless. To fix it:
switch it off (green menu > Wireless > WirelessSettings > "Everything here"), restart the unit, then on the phone turn Wireless
Android Auto off, forget the car under Android Auto > Previously connected cars,
forget the car in Bluetooth, and plug in the cable.

Safety:
- The factory `btstack` is backed up to the card and kept beside the
  wrapper as `btstack.aabt-factory`; uninstall puts it back.
- Only the first `btstack` start of each boot gets the test library; any
  restart in the same boot (a crash, a Bluetooth reset) runs the factory
  program untouched.
- The card's software update installs it, with the same checks as the menu's
  "Install again". It runs only after Start, or by itself when you switch that on.
- After three starts without Android Auto it stops until the next restart.
- The driver is never unloaded from the running USB system; STOP only unplugs
  the virtual phone.
- The library checks every address it uses and does nothing on any other
  btstack.

## The hotspot

START looks whether the car's hotspot is on, and switches it on if not (the same
setting as in the Wi-Fi menu; it stays on afterwards). Then it finds the password
by itself: nobody has to type it. It comes from the unit's own settings, and is
used only when the key made from it is the key the running hotspot really has.
It is kept in memory, passed to the phone over Bluetooth, and never logged.
Change the name or password in the car's menu and it is found again within seconds.

**Never set up?** Then the unit has made one itself, with a random 12-character password.
START switches it on and finds that one too.

**A new name and password from our menu:** "Hotspot: new name and password" makes one up
(`MIB-` and four characters, password of 12), writes it into the unit's own hotspot setting
and uses it from the next restart. So the unit's Wi-Fi menu shows the same one. The old
name and password are kept on the unit first; "old name and password back" returns them.
It changes nothing unless the stored hotspot is the running one. To type a name of your
own, use the unit's Wi-Fi menu: we follow it. Uninstalling leaves the hotspot as it is then.

There is no second hotspot of our own: the unit starts its Wi-Fi driver with room
for exactly one (`max_uap_bss=1` in its boot script).

## Channel and width

For Android Auto and CarPlay alike, when the connection stutters where there is much
other Wi-Fi. Settings page: "Hotspot channel" and "Hotspot width". Green menu:
WirelessSettings > WirelessChannel, and row 8 for the width.

- **Channel:** Automatic, or 1 to 11. It goes into the unit's own setting and works at once.
  Until you choose, nothing is changed (the unit uses 11). 1, 6 and 11 don't overlap each other.
- **Width:** 40 MHz as the car always has it, or 20 MHz: it catches less interference, but
  carries less at best. The unit has no setting for 20, so our program sets it again after each
  start of the unit, and whenever the unit starts its hotspot anew. That works without
  "Start by itself" too.
- Phones drop out for a few seconds at each change, and join again.
- One radio: when the car's own Wi-Fi joins a network, the hotspot moves to that network's
  channel. Keep the car's own Wi-Fi on "paused" or "always off" to hold yours.
- Uninstalling puts the old channel back; 40 MHz is back after the restart.
- If the hotspot doesn't come back, restart the unit. The log says so (`wlaa_hotspot_tmp.log`).
- "Everything here: off" also stops setting the width; the channel stays in the unit's setting.

Not tested in a car yet.

## Switches

| Menu row | After installing | |
|---|---|---|
| Android Auto: on / off | on in the Golf, **off on every other train** | switch it on yourself to test |
| CarPlay (step 1): on / off | off | the Bluetooth talk only, **no picture yet**: see below |
| Start by itself: on / off | off | START after every restart, about half a minute after Bluetooth is up |

Each row turns its switch over and says the new state. Restart afterwards.

The same switches, the hotspot with its name and password, and Start and Stop are in the
**shared settings page** too, as a section "Wireless", when the page is on the unit before
you use Install here. The password is shown there, as in the unit's own menu.

**Start by itself** has a guard: when the unit did not run for 90 seconds after
three such starts in a row, it starts nothing any more until you switch the row
off and on. It also does nothing while the unit is in update mode.

**CarPlay, step 1** needs an iPhone and a unit whose own CarPlay is active. The car
offers itself, proves itself with the unit's Apple chip and gives the iPhone the
hotspot. There is no receiver behind it yet, so CarPlay does not open. Without an
iPhone the status still tells whether the Apple chip answers.

## Steps

There is no download yet: whoever has access to this repository builds the card with `bash build.sh`
([CONTRIBUTING.md](CONTRIBUTING.md)), which makes `dist/aabt-step2b.zip`.

1. Card: copy everything in the zip to the root of a FAT32 card. Use a card
   without another package's `metainfo2.txt`. Put it in the car: the update starts
   by itself and installs everything (`aabt/update_result.txt` ends with "AABT_OK").
   Restart the unit.
2. Settings page > Wireless, or green menu > Wireless. The settings page gets its
   section only when the page is on the unit first. Not the Golf? Switch Android Auto on there
   (green menu: Wireless > WirelessSettings > row 2) and restart once more.
3. Nothing to do for the hotspot. If Start says it is OFF, switch it on in the
   unit's Wi-Fi menu.
4. Phone that knew this car before: forget the car in Bluetooth, in Android Auto
   ("Previously connected cars") and the saved hotspot in Wi-Fi, then pair again. Phones keep the
   car's old Bluetooth details; without this the first connection is hard to get (Golf).
   Phone: unplugged, unlocked, Bluetooth and Wi-Fi on, "Wireless Android Auto"
   on in Android Auto's settings.
5. Start. Wait up to a minute.
   **The first time**, open the App (phone) menu on the unit and pick
   "Android Auto wireless": the unit starts a new phone only when it is picked
   by hand. You have 5 minutes. After that it should start by itself, also after
   a drop. If it doesn't (also with a black screen for more than a minute), pick it by hand once more: a session that ended badly
   makes the unit forget to start it.
6. Afterwards green menu > Wireless > "1. Status and log to card".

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

CarPlay, `wcp_tmp.log`: `the Apple chip answers`, `the iPhone accepts who we are`,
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

Green menu > Wireless > "5. Uninstall", then restart. Or WirelessSettings >
"Everything here: off / on" to keep it installed but unused from the next restart.

Without the menu: move `UNINSTALL.txt` from its folder up into `aabt/`, rename
`_Swdlautorun.txt` back to `Swdlautorun.txt` and put the card in.
