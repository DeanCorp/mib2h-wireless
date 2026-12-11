# Wireless Android Auto, Bluetooth step 1 (TEST ONLY)

**Only for the owner's Golf (`MHI2_ER_VWG13_P4521`, btstack 1846503 bytes).**
Never in a release. The install refuses any other unit or btstack.

What it does: adds an "Android Auto Wireless" service to the car's own
Bluetooth (the way wireless cars announce it). When the phone opens it, the
car sends the hotspot address and port (`WifiStartRequest`) and logs what
the phone answers. It does NOT send the hotspot name or password (step 2),
so the phone stops there; it may say it could not connect wirelessly.
Calls and music over Bluetooth should be unchanged.

Safety:
- The factory `btstack` is backed up to the card and kept beside the
  wrapper as `btstack.aabt-factory`; uninstall puts it back.
- Only the first `btstack` start of each boot gets the test library; any
  restart in the same boot (a crash, a Bluetooth reset) runs the factory
  program untouched.
- The library checks every address it uses and does nothing on any other
  btstack.

## Steps

1. Card: copy the `aabt` folder to the card root. Card in the car.
2. Install over SSH (once): `sh /fs/sda0/aabt/install.sh` (or the slot the
   card is in: `ls /fs`). It ends with "Installed".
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
| `from the phone: WifiInfoRequest` | the phone wants the Wi-Fi details: **key result 2, step 1 done** |
| `channel closed` | the phone gave up (expected in step 1) |

## Undo

Green menu > AABluetoothTest > "4. Uninstall test", then restart. Or
"2. Test OFF" to keep it installed but unused from the next restart.
