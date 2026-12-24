# Wireless Android Auto, step 2a (TEST ONLY)

**Only for the owner's Golf (`MHI2_ER_VWG13_P4521`, btstack 1846503 bytes).**
Never in a release. The install refuses any other unit or btstack.

Other projects and the plan for step 2: [REFERENCES.md](REFERENCES.md).

What it does: adds an "Android Auto Wireless" service to the car's own
Bluetooth, gives the phone the car's hotspot details when it asks, and waits
for the phone on the hotspot. It asks Android Auto for its version and logs the
answer. **Android Auto does not start yet** (step 2b), so the phone will say it
could not connect. Calls and music over Bluetooth should be unchanged.

It runs no Wi-Fi command and changes no firewall rule: it listens on a port the
car's firewall already allows from its hotspot (7501, 7500 or 49152). MirrorLink
over the hotspot may not work while the test is on. The hotspot's name and key
are never logged.

**Android Auto over the cable may stop working while the test is on**, and
afterwards too (seen in the Golf on 2026-12-24: "Please check whether the mobile
device supports AA"): the phone seems to remember the car as wireless. To fix it:
switch the test off (menu 3), restart the unit, then on the phone turn Wireless
Android Auto off, forget the car under Android Auto > Previously connected cars,
forget the car in Bluetooth, and plug in the cable.

Safety:
- The factory `btstack` is backed up to the card and kept beside the
  wrapper as `btstack.aabt-factory`; uninstall puts it back.
- Only the first `btstack` start of each boot gets the test library; any
  restart in the same boot (a crash, a Bluetooth reset) runs the factory
  program untouched.
- The card's software update copies the menu screen and nothing else. The
  test goes on only when you pick "2. Install test".
- The library checks every address it uses and does nothing on any other
  btstack.

## The hotspot's password

The unit keeps only a 64-digit key made from the hotspot's password, and phones
want the password itself. Enter it once: `set_key.sh` (on the computer, over SSH)
asks for it without showing it, checks it against the car's own key, and stores
it on the unit in `/mnt/app/eso/aabt/hotspot_password`. Uninstall removes it.
Enter it again after changing the hotspot's name or password.

## Steps

1. Card: copy everything in the zip to the root of a FAT32 card. Use a card
   without another package's `metainfo2.txt`. Put it in the car: the update
   starts by itself and only adds the menu screen
   (`aabt/update_result.txt` ends with "AABT_MENU_OK"). Restart the unit.
2. Green menu > AABluetoothTest > "2. Install test". It ends with
   "Installed". (Over SSH: `sh /fs/sda0/aabt/install.sh`.)
3. Restart the unit (hold the volume knob). Wait one minute after the
   screen is up.
4. Phone: Bluetooth on, Android Auto settings > "Wireless Android Auto" on.
   Let the phone connect to the car as usual (calls/music).
5. Green menu > AABluetoothTest > "1. Status and log to card". It shows
   whether the service is registered and the last log lines.
6. Watch the phone for an Android Auto notification. Then green menu
   status again, and send `aabt/aabt.log` and `aabt/aabt_tmp.log` from the card.
7. If the log never shows "phone opens the Android Auto channel": on the
   phone, forget the car in Bluetooth and pair again (the phone may have
   kept the car's old service list from the first pairing). Repeat 5-6.

## Reading the log

| Line | Meaning |
|---|---|
| `not the P4521 btstack` | nothing done (wrong file) |
| `RFCOMM server registered on channel N` | the service exists in the stack |
| `SDP record added` | phones can see it |
| `phone opens the Android Auto channel` | the phone found it and connected: **key result 1** |
| `send WifiStartRequest ... status 2` then `sent` | the car's first message went out |
| `listening on the hotspot, port N` | the car is ready for the phone |
| `from the phone: WifiInfoRequest` | the phone wants the Wi-Fi details (step 1) |
| `the phone says it joined the car's hotspot` | the Wi-Fi details were right |
| `the phone connected over the car's Wi-Fi` | the phone found the car on the hotspot |
| `STEP 2a PASSED` | Android Auto on the phone answered over Wi-Fi: **step 2b is worth building** |
| `channel closed` | the phone gave up (expected in this step) |

## Undo

Green menu > AABluetoothTest > "5. Uninstall test", then restart. Or
"3. Test OFF" to keep it installed but unused from the next restart.

Without the menu: move `UNINSTALL.txt` from its folder up into `aabt/`, rename
`_Swdlautorun.txt` back to `Swdlautorun.txt` and put the card in.
