# AppNavi native-nav cluster capture (session 20261212-193001, fw 260128)

First on-car capture of the **factory navigation's own** cluster frames via the `hu_can_tx` eavesdrop
(`SetCANMicomRecv` on `com.lge.car.micom`), from a real drive with the head unit's own navigation guiding. This is the
reference the AA→cluster work was missing (earlier sessions captured none). It **validates our arrow/ETA encoding** and
gives hard evidence for the "AppNavi no-route interruption" TODO.

Source: `<stick>/logs/20261212-193001/hu_can_tx.log` (56026 lines; copied + decoded, stick unmounted). Counts this
session: **0x115 ×477, 0x1E7 ×271, 0x49B street-text ×42**. Format: `SetCANMicomRecv [01 15 08 d0..d7]` = CAN 0x115.

## 0x115 (turn arrow / distance) — type histogram
`0x0d ×244` (near turn) · `0x47 ×110`, `0x46 ×42`, `0x42 ×32` (far) · `0x21 ×39` · `0xc0 ×5` (roundabout) ·
`0x08 ×3` (compass/no-route) · `0x02 ×1` (route, no turn) · `0x09 ×1` (route start).

### NEAR turn (type 0x0d) — matches our MAN_NEAR
`[0d 00 00 DIR 00 DIST 00 MK]` — DIR = direction (0x0c right, 0x06 slight-right, 0x2a slight-left seen), DIST = metres
(byte 4-5, big-endian), countdown in real units. Example run (a right turn): `0d..0c..64`(100 m) → `..5a`(90) → `..50`
(80) … → `..0a`(10) → `..00`(0). Byte 7 is `00` far out, `10` as it nears. **This confirms our `MAN_NEAR=0x0D` + the
metre distance encoding (bytes 4-5) + our direction codes.**

### FAR (type 0x42/0x46/0x47) — refines our MAN_FAR
`[42 00 00 ff 00 DIST 1f CTR]` — DIR byte is **0xff** on far frames (AppNavi does not carry a near direction when far),
byte 6 = `0x1f`, byte 7 = a countdown sub-counter `f9→f8→…→f0` within each distance step, DIST in bytes 4-5 (e.g.
`03 84` = 900 m, `02 bc` = 700 m). Our `MAN_FAR` uses 0x41-0x48 with the direction in byte 3; AppNavi's far frames put
`0xff` in byte 3 and a sub-counter in byte 7. **Our far arrows show (drive 1 proved it), but if a far frame ever looks
wrong on the cluster, this is the exact factory layout to match (byte 3 = 0xff, byte 6 = 0x1f, byte 7 counts down).**

### Roundabout (type 0xc0) ×5 — our aa_arrow() roundabout path (0xC0+k) is the right family.

## 0x1E7 (destination dist + ETA) — confirms remaining-time mode (byte 6 = 0x0a)
`[UT 00 MM BR 00 DIST 0a 00]` — byte 1 = HH (0 here), byte 2 = MM (minutes remaining), **byte 6 = 0x0a = remaining-time
mode**, byte 3 = next-turn direction (varies 00 / 0c / ff). Example: `15 00 1a 00 00 18 0a 00` = 26 min, dist 0x18.
**This is exactly what our follower sends by default (`AA_TBT_ETA=2`, byte 6 `0x0a`), and we keep byte 3 at our tested
`00` — the capture shows AppNavi does use non-zero byte-3 values (the next-turn direction), which we could add later
from the phone's data; for now `00` is safe and matches one of AppNavi's own values.**

## 0x49B street text — 42 ISO-TP frames (we send these on change; confirmed in use).

## ⭐ Evidence for the "AppNavi no-route interruption" TODO
AppNavi emits its **compass / no-route frame mid-route**, exactly as reported:
```
t=315.10  [01 15 08 08 00 00 09 00 00 00 f0]   type 08 = compass/no-route  (between dist=50 and dist=40 of a NEAR turn)
t=330.91  [01 15 08 08 00 00 00 00 00 00 f0]   type 08 again
t=334.27  [01 15 08 08 00 00 00 00 00 00 f0]
```
These land **while the route is active** (the surrounding frames are `0d .. NEAR turn` at 50/40 m). So the factory nav
itself flashes the compass over the arrow during guidance — which is what overwrites our mirrored arrow (the ~25 s blank
/ flicker). This is the hard evidence behind the TODO "patch AppNavi so it does not send its no-route interruption while
a route is underway": the frame to suppress is `0x115` type `08` (`08 00 00 .. 00 00 00 f0`) emitted while AppNavi has a
route. The route markers in the same stream: route-start `09 ff ff 00 ff ff ff ff`, no-turn `02 00 00 00 00 00 00 f0`.

## Re-run the decode
```sh
# distinct 0x115 payloads, by count:
grep -E '01 15 08' <hu_can_tx.log> | sed -E 's/^.* (01 15 08 .*)$/\1/' | sort | uniq -c | sort -rn
# the compass-during-route frames:
grep -E '01 15 08 08 ' <hu_can_tx.log>
```
