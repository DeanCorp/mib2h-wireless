# Golf P4521 btstack: map for a wireless Android Auto service (static, 2026-12-11)

File: unit_dump/eso_bin/apps/btstack, 1846503 bytes, sha256 dd80ce8f6d95589cc4db6674150a595b8412d132e2d9e689fbfe9f72e5789251.
Non-PIE ARM ELF (base 0x100000), ARM mode, stripped. Strings are reached
GOT-relative (GOT 0x2c1268: ldr rX,=off; add rX,rGOT,rX). Stack: Blue SDK
(iAnywhere), path strings ".../connectivity/btstack/bluesdk/rfcomm/rfcomm.c".
Tools: release/wireless_direct/tools/strrefs.py, funcstr.py (+ repo tools/armre.py,
research/firmwares/tools_local/callers.py). Nothing here is car-tested.

## Functions (Blue SDK names are our reading, from the call sites)

| Address | Reading | Evidence |
|---|---|---|
| 0x20725c | SDP_AddRecord(SdpRecord*) -> 0 ok | DID logs "SDP record add failed: Status" on non-zero (0x26c238); called by OPP/PBAP 0x252974, PBAP 0x25412c, AVRCP 0x25fbfc, MAP MNS 0x26a990, DID 0x26c238 |
| 0x2071dc | SDP_RemoveRecord(SdpRecord*) | MAP unregister 0x26a918, same list lock as add |
| 0x27a144 / 0x27a0b8 | OS_LockStack / OS_UnlockStack | around the SDP list in add/remove |
| 0x1db994 | SEC_Register(BtSecurityRecord*) | OBEX server bind 0x24dc80, record at server+0xcc |
| 0x1dc51c | SEC_Unregister | bind failure path 0x24dd2c |
| 0x277a30 | RF_RegisterServerChannel(RfChannel*, RfService*, credits) | OBEX bind 0x24dcc4 (credits 4); fails -> "Unable to bind the server to the protocol stack" |
| 0x277354 | RF accept/respond(RfChannel*, 1) | OBEX "Failed to issue RFCOMM Accept/Reject" 0x24dfb0 |
| 0x277210 | RF_SendData(RfChannel*, BtPacket*) | SIM "RF_SendData(%p)=%s" 0x24cecc |
| 0x27708c | RF_FrameSize(RfChannel*) | SIM send path, length clamp |
| 0x1ccf3c | status -> string | after RF_SendData |
| 0x1ccd94 / 0x1cca94 + 0x1ccbb4 | log / level check + log | everywhere |

## Structures seen

- SdpRecord: +8 num attributes (u8), +0xc SdpAttribute*, +0x10 class-of-device
  bits (MAP: 0x100000), +0x14 handle (set by add). SdpAttribute = 12 bytes
  {u16 id, u16 len, const u8 *value, u16 flags}; MAP copies 6 (0x48 bytes)
  from a template, then fills the RFCOMM channel into attribute 1's value
  (0x250e18 -> 0x24db38: value = 0x13-byte protocol list at server+0xe5,
  channel byte = RfService.serviceId at server+0xe4).
- OBEX server (template for ours): RfChannel at +8 (+0x10 callback, +0x14
  max frame 0x13ab, +0x16 priority), RfService at +0xe4 (serviceId 0 = stack
  picks the channel), BtSecurityRecord at +0xcc.

## Plan for the AA service (LD_PRELOAD into btstack, P4521 only)

1. Constructor: check file size + the bytes at every address above; any
   mismatch = passive (log one line, do nothing).
2. A thread waits for the stack to be up (DID/MAP records present), then
   under OS_LockStack: SEC_Register, RF_RegisterServerChannel (our RfChannel
   + callback), SDP_AddRecord with the AA record (service class UUID
   4de17a00-52cb-11e6-bdf4-0800200c9a66, L2CAP + RFCOMM channel, name).
3. Callback (stack thread): accept on open request, copy received data to a
   127.0.0.1 socket, send from the socket with RF_SendData; a small daemon
   speaks the wireless handshake (WifiStartRequest ip 10.173.189.1 port 5288,
   WifiInfoResponse from uaputl reads).
4. Crash guard as in the btstack wrapper design (one hooked start per boot,
   then factory btstack), kill-switch file on the card.

## RFCOMM callback and packets (from the OBEX server callback 0x24df4c)

- Callback(RfChannel *chan, RfCallbackParms *p); event = byte p+0.
  1 open request -> accept with 0x277354(chan, 1); 2 open; 3 close request;
  4 closed; 5 data: u16 length p+8, data pointer p+0xc, then
  0x277174(chan, n) gives n credits back (RF_AdvanceCredit); 6 send done.
- Send: BtPacket +8 data pointer, +0xc u16 length, +0xe flags (SIM sets 1);
  clamp to 0x27708c(chan) (frame size), then RF_SendData 0x277210(chan, pkt);
  the packet stays ours until event 6.
- RfChannel: callback at +8 relative to channel (OBEX: server+0x10 with the
  channel at server+8), max frame u16 +0xc (0x13ab), priority +0xe.

## How btstack starts

connectivity.json (etc/eso/production): "btstack": exec /eso/bin/apps/btstack,
customer exec /eso/bin/PhoneCustomer/btstack (customer-update mode only,
not a normal-start hook), preCondition /tmp/mvloaded, onFailure runs
/eso/bin/reset_bt.sh, maxUnhealthyReports 3. No env/args keys: the way in is
a wrapper script at /eso/bin/apps/btstack that execs the factory binary
with LD_PRELOAD (as chrzanowy's wlcp does), backed up and undone by our
installer/uninstaller (rule 14).

Open (to check before writing code):
- Does adding a record reach the phone without a new inquiry/EIR update?
- The phone's AA version on the owner's phone (17.4+: RFCOMM start still works).
