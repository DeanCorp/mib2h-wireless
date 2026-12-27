Reconnect (test), for MHI2_ER_VWG13_P4521 / MU1367 only (MIB2 High, Harman).

What it does
  After a failed start the factory menu never starts that phone or dongle by
  itself again ("blacklist"). If the phone is gone at the moment of the
  failure, the menu can also stay on "connecting" and ignore every phone until
  the unit is restarted. This patch gives a phone three tries in a row, drops
  the mark when it was unplugged for 10 seconds, and never stays on
  "connecting": after 15 seconds without news, plugging in again works.
  "No" and "Disconnect" always stay: such a phone is only started by hand.
  (The factory menu has a reset of its own after 45 seconds, but only for a
  phone picked by hand, not for one it starts by itself.)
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

Not covered
  A mark that was there before the installation, or from before a restart of
  the unit: pick the phone by hand once.

Uninstall
  Green menu > Reconnect > "3. Uninstall", then restart the unit.
  Or move UNINSTALL.txt into the reconn folder and run the update again.
  The patch stops at once, the file itself is out after the restart.
  If it says NOT REMOVED, the menu's start file is damaged. Do NOT restart the
  unit then: the copy from before the installation is still there.
