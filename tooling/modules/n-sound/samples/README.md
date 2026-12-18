# N Sound samples (Ioniq 5, real drive)

All 8 profiles rendered offline from 75 s of the 2026-12-18 Ioniq 5 drive (recording `20261218-144150`, t = 250-325 s:
standstill, pull away, up to ~80 km/h, lift-off, braking to a stop), with the 3D-High accelerator + brake inputs
(`0x036` B5, `0x066` B3; commit e6e94ba). Crackle Mild (`NSOUND_POPS=1`), reverb Cabin, flywheel medium, volume 50.

Regenerate:

    python3 -I ../trace_from_canlog.py <recordings/can/20261218-144150/can_all.log> 250 325 > seg.tsv
    NSOUND_POPS=1 NSOUND_IDLE_S=20 ../../../bin/ndg_nsound render seg.tsv out.wav <profile 0-7>
    ffmpeg -i out.wav -c:a libmp3lame -q:a 3 out.mp3
