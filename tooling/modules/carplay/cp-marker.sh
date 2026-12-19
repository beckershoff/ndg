#!/bin/sh
# Sportage fix (260319, usb2root): NDG's vbtd bridge links the phone's CarPlay iAP2 channel but writes no channel-open
# record, and iap2bt learns the channel only from that record (addioCable's patched vbtd wrote it) or from the phone's
# first bytes; the phone waits for the car to speak first, so iap2bt drops every frame ("no UIPC channel known yet").
# This watches the bridge log and, for every new CarPlay LINK, writes the 8-byte record iap2bt expects into its RX FIFO:
# event 0xF0, len 0, offset 1 (ioctl result), layer_specific = uipc channel. It also gives wlan0 an IPv6 link-local
# address if the AP left it without one (iap2bt defers CarPlayStartSession until wlan0 has fe80::).
# Usage: cp-marker.sh <iap2bt pid> <log file>
PID=$1; L=${2:-/dev/null}; VL=/run/ndg_aa/vbtd.log; RX=/run/iap2bt/rx
ll6(){ grep -qiE '^fe80[0-9a-f]* .* wlan0$' /proc/net/if_inet6 2>/dev/null; }
fix_ll6(){
  ll6 && return 0
  echo 0 > /proc/sys/net/ipv6/conf/wlan0/disable_ipv6 2>/dev/null; sleep 1; ll6 && { echo "cp-marker: enabled IPv6 on wlan0 (link-local now present)" >>"$L"; return 0; }
  m=$(cat /sys/class/net/wlan0/address 2>/dev/null); [ -n "$m" ] || return 1
  set -- $(echo "$m" | tr ':' ' ')
  a=$(printf '%02x' $(( 0x$1 ^ 2 )))
  ip -6 addr add "fe80::$a$2:$3ff:fe$4:$5$6/64" dev wlan0 2>>"$L" && echo "cp-marker: added fe80::$a$2:$3ff:fe$4:$5$6 on wlan0" >>"$L"
}
# The car's IPv6 firewall has a stock CARPLAY_IN chain (7000 AirPlay, 5353 mDNS, 5000/5001/6000.. streams, ICMPv6)
# that only its own wireless CarPlay hooks into INPUT; without it the phone's session to fe80::..:7000 is dropped.
# Hook it for wlan0 while iap2bt lives; unhooked on exit (RAM only, a reboot drops it anyway).
fw_on(){ ip6tables -C WL_DYNAMIC_IN -i wlan0 -j CARPLAY_IN 2>/dev/null || { ip6tables -I WL_DYNAMIC_IN 1 -i wlan0 -j CARPLAY_IN 2>>"$L" && echo "cp-marker: IPv6 firewall: stock CARPLAY_IN hooked for wlan0" >>"$L"; }
         ip6tables -C CARPLAY_OUT -o wlan0 -j ACCEPT 2>/dev/null; }
fw_off(){ while ip6tables -D WL_DYNAMIC_IN -i wlan0 -j CARPLAY_IN 2>/dev/null; do :; done; echo "cp-marker: IPv6 firewall: CARPLAY_IN unhooked" >>"$L"; }
# /run logs vanish at power-off: copy them next to the worker log on the stick every 15 s, through the privacy filter
# (they name the phone: Bluetooth / Wi-Fi addresses, device name), as every other log NDG writes to the stick
. "$(dirname "$0")/../_privacy.sh" 2>/dev/null || ndg_scrub_cp(){ return 1; }
LD=$(dirname "$L"); keep(){ [ -d "$LD" ] && [ "$LD" != /dev ] || return 0
  for f in /run/iap2bt/iap2bt.log /run/iap2bt/cpaac.log /run/ndg_aa/vbtd.log /run/ndg_projection_ap/wpa.log /run/ndg_projection_ap/dhcp.log; do
    [ -f "$f" ] && ndg_scrub_cp "$f" "$LD/live-$(basename "$f")"; done
  ip6tables -L INPUT -v -n > "$LD/live-ip6tables.txt" 2>&1; sync; }
fw_on; trap 'fw_off; keep' EXIT
n=$(wc -l < "$VL" 2>/dev/null || echo 0); ch=""; t=0
echo "cp-marker: watching $VL for CarPlay links (iap2bt pid $PID)" >>"$L"
while kill -0 "$PID" 2>/dev/null; do
  sleep 1; t=$((t+1)); [ $((t % 5)) = 1 ] && { fix_ll6; fw_on; }; [ $((t % 15)) = 2 ] && keep
  m=$(wc -l < "$VL" 2>/dev/null || echo 0); [ "$m" -lt "$n" ] && n=0
  [ "$m" -gt "$n" ] || continue
  new=$(sed -n "$((n+1)),${m}p" "$VL"); n=$m
  c=$(printf '%s\n' "$new" | sed -n 's/.*SPP_CONNECTED: CarPlay iAP2 slot [0-9]* uipc_ch=\([0-9]*\).*/\1/p' | tail -n 1)
  [ -n "$c" ] && ch=$c
  printf '%s\n' "$new" | grep -q 'bridge: LINKED CarPlay iAP2' || continue
  [ -n "$ch" ] && [ "$ch" -ge 0 ] && [ "$ch" -le 254 ] || continue
  printf "\360\000\000\000\001\000\\$(printf %03o "$ch")\000" > "$RX" && echo "cp-marker: channel-open record for uipc_ch=$ch sent to iap2bt" >>"$L"
done
echo "cp-marker: iap2bt gone - exit" >>"$L"
