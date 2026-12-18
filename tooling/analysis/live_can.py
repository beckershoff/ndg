#!/usr/bin/env python3
"""Live button/signal mapping from the laptop (receive-only; reads ndg_canrx's recording, never sends).

  live_can.py stream  [--host 10.10.0.1] [--out live.tsv]
      SSH to the head unit, follow the newest recordings/can/*/can_all.log and append every frame to live.tsv
      as "<laptop epoch s> <bus> <id> <dlc> <bytes...>". Run it in the background for the whole session.
  live_can.py mark NAME [--out live.tsv]
      append "# MARK <epoch> NAME" (say it just BEFORE pressing; the press window starts here).
  live_can.py diff [--win 4] [--base 8] [--at MARK|epoch] [--out live.tsv]
      bits that CHANGED inside the press window [t, t+win] but were STABLE in the baseline [t-base, t).
      Ranked: bits that flipped and flipped back (a press + release) first, then single flips, then byte value changes.
  live_can.py offline FILE T0 T1 [--base 8]
      same diff on an existing recording (t in seconds since the recording start), for testing.
"""
import argparse, collections, os, subprocess, sys, time

REMOTE = ("f=$(ls -t /mnt/usb/*/*/recordings/can/*/can_all.log /media/usb/*/*/recordings/can/*/can_all.log "
          "/mnt/usb/*/recordings/can/*/can_all.log /media/usb/*/recordings/can/*/can_all.log 2>/dev/null | head -n 1); "
          "echo \"# FILE $f\"; tail -n 0 -F \"$f\" 2>/dev/null || tail -n 0 -f \"$f\"")

def stream(a):
    cmd = ["ssh", "-o", "StrictHostKeyChecking=accept-new", "-o", "ServerAliveInterval=5", "root@" + a.host, REMOTE]
    with open(a.out, "a", buffering=1) as o:
        o.write("# STREAM START %.3f %s\n" % (time.time(), a.host))
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, errors="replace")
        for l in p.stdout:
            if l.startswith("#"): o.write(l if l.startswith("# FILE") else "#" + l); continue
            q = l.split(None, 1)
            if len(q) == 2: o.write("%.3f %s" % (time.time(), q[1]))

def mark(a):
    with open(a.out, "a") as o: o.write("# MARK %.3f %s\n" % (time.time(), a.name))
    print("marked %s at %s - press now" % (a.name, time.strftime("%H:%M:%S")))

def load(path, t0, t1):
    rows = []
    for l in open(path, errors="replace"):
        if l[0] == "#": continue
        p = l.split()
        if len(p) < 4: continue
        try: t = float(p[0])
        except ValueError: continue
        if t < t0 or t > t1: continue
        try: rows.append((t, p[1], p[2].upper(), [int(x, 16) for x in p[4:]]))
        except ValueError: pass
    return rows

def analyse(rows, tm, win, base):
    pre = collections.defaultdict(list); inw = collections.defaultdict(list); last = {}; hist = collections.Counter()
    for t, bus, i, b in rows:
        if t < tm - base:                                 # history: on-change state + how often each bit toggles anyway
            k = (bus, i); pv = last.get(k)
            if pv:
                for byte in range(min(len(b), len(pv[1]))):
                    x = b[byte] ^ pv[1][byte]
                    for bit in range(8):
                        if x >> bit & 1: hist[(bus, i, byte, bit)] += 1
            last[k] = (t, b)
        elif t < tm: pre[(bus, i)].append((t, b))
        elif tm <= t <= tm + win: inw[(bus, i)].append((t, b))
    for k, v in last.items():
        if len(pre[k]) < 3: pre[k] = [v] * 3 + pre[k]     # an on-change ID that was quiet = stable at its last value
    out = []
    for k, fr in inw.items():
        base_fr = pre.get(k, [])
        if 0 < len(base_fr) < 3: continue                # too few baseline frames to call anything "stable" (on-change IDs)
        n = max(len(b) for _, b in fr)
        for byte in range(n):
            vals_b = {b[byte] for _, b in base_fr if len(b) > byte}
            seq = [b[byte] for _, b in fr if len(b) > byte]
            if not seq: continue
            for bit in range(8):
                bb = {(v >> bit) & 1 for v in vals_b}
                s = [(v >> bit) & 1 for v in seq]
                if len(bb) == 1 and len(set(s)) > 1:          # stable before, moves in the window
                    flips = sum(1 for x, y in zip(s, s[1:]) if x != y)
                    back = s[-1] == next(iter(bb))
                    score = (2 if back and flips >= 2 else 1) * 10 + min(flips, 9)
                    if hist[(k[0], k[1], byte, bit)]: score -= 15    # also toggles without the button: noise
                    out.append((score, k[0], k[1], byte, bit, "%d->%d%s" % (next(iter(bb)), 1 - next(iter(bb)), " ->back (press+release)" if back and flips >= 2 else " (stays)"), flips, len(base_fr), len(fr)))
            if not base_fr and len(set(seq)) >= 1:
                out.append((5, k[0], k[1], byte, -1, "NEW message (not in baseline) values %s" % sorted(set(seq))[:6], 0, 0, len(fr)))
    # ignore counters/checksums: a byte where >4 bits move every frame
    busy = collections.Counter((o[1], o[2], o[3]) for o in out if o[4] >= 0)
    out = [o for o in out if o[4] < 0 or busy[(o[1], o[2], o[3])] <= 4]
    out.sort(key=lambda o: (-o[0], o[2]))
    return out

def report(out, top=25):
    if not out: print("nothing changed in the window that was stable before -> press again (longer / firmer)"); return
    for o in out[:top]:
        where = "B%d bit%d" % (o[3], o[4]) if o[4] >= 0 else "B%d" % o[3]
        print("  %s 0x%s %-11s %s  (%d flips; %d baseline frames, %d in window)" % (o[1], o[2], where, o[5], o[6], o[7], o[8]))

def diff(a):
    t_mark = None; name = ""
    for l in open(a.out, errors="replace"):
        if l.startswith("# MARK"):
            _, _, t, n = l.rstrip("\n").split(" ", 3)
            if a.at in (None, n) or a.at == t: t_mark, name = float(t), n
    if a.at and t_mark is None:
        try: t_mark = float(a.at)
        except ValueError: sys.exit("no mark %s" % a.at)
    if t_mark is None: sys.exit("no MARK yet: run 'live_can.py mark NAME' just before pressing")
    rows = load(a.out, t_mark - a.base - 120, t_mark + a.win)
    print("== %s @ %s: window %.0f s, baseline %.0f s, %d frames" % (name, time.strftime("%H:%M:%S", time.localtime(t_mark)), a.win, a.base, len(rows)))
    report(analyse(rows, t_mark, a.win, a.base))

def offline(a):
    rows = []
    for l in open(a.file, errors="replace"):
        if l[0] == "#": continue
        p = l.split()
        try: t = int(p[0]) / 1000.0
        except (ValueError, IndexError): continue
        if t < a.t0 - a.base - 120 or t > a.t1: continue
        try: rows.append((t, p[1], p[2].upper(), [int(x, 16) for x in p[4:]]))
        except ValueError: pass
    report(analyse(rows, a.t0, a.t1 - a.t0, a.base))

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
sp = ap.add_subparsers(dest="cmd", required=True)
s = sp.add_parser("stream"); s.add_argument("--host", default="10.10.0.1"); s.add_argument("--out", default="live.tsv"); s.set_defaults(f=stream)
s = sp.add_parser("mark"); s.add_argument("name"); s.add_argument("--out", default="live.tsv"); s.set_defaults(f=mark)
s = sp.add_parser("diff"); s.add_argument("--win", type=float, default=4); s.add_argument("--base", type=float, default=8)
s.add_argument("--at"); s.add_argument("--out", default="live.tsv"); s.set_defaults(f=diff)
s = sp.add_parser("offline"); s.add_argument("file"); s.add_argument("t0", type=float); s.add_argument("t1", type=float)
s.add_argument("--base", type=float, default=8); s.set_defaults(f=offline)
a = ap.parse_args(); a.f(a)
