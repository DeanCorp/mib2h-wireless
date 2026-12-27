Reconnect (test), for MHI2_ER_VWG13_P4521 / MU1367 only (MIB2 High, Harman).

What it does
  After a failed start the factory menu never starts that phone or dongle by
  itself again ("blacklist"). If the phone is gone at the moment of the
  failure, the menu can also stay on "connecting" and ignore every phone until
  the unit is restarted. This patch gives a phone three tries in a row, drops
  the mark when it was unplugged for 10 seconds, and never stays on
  "connecting": after 60 seconds without news, plugging in again works. "No" and "Disconnect" still count.
  It also writes a log, without names, addresses or phone numbers.

Install
  1. Copy everything to an empty SD card (FAT32).
  2. For the log only, with the factory behaviour: move LOG_ONLY.txt from the
     options folder into the reconn folder.
  3. Card in. The software update starts by itself, or start it by hand.
     The unit restarts.

When the phone doesn't start by itself
  Do NOT restart the unit yet. Card in, green menu > Reconnect >
  "1. Save the log to the card". Then send reconn/reconnect_log.txt.

Uninstall
  Green menu > Reconnect > "3. Uninstall", then restart the unit.
  Or move UNINSTALL.txt into the reconn folder and run the update again.
