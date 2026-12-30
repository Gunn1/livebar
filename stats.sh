#!/usr/bin/env bash
# Prints one line every 2 seconds: cpu% gpu% memory% cpu°C gpu°C interface
big=0; for d in /sys/class/drm/card[0-9]/device; do read -r v < "$d/mem_info_vram_total" 2>/dev/null || continue; (( v > big )) && { big=$v; gpu=$d; }; done
for h in /sys/class/hwmon/hwmon*; do read -r n < "$h/name"; [ "$n" = k10temp ] && cput=$h/temp1_input; done
gput=$(ls "$gpu"/hwmon/hwmon*/temp1_input 2>/dev/null | head -1); t0=0; i0=0
while :; do
  read -r _ a b c d e f g h _ < /proc/stat; t=$((a+b+c+d+e+f+g+h)); i=$((d+e)); cpu=$(( t>t0 ? 100*(t-t0-i+i0)/(t-t0) : 0 )); t0=$t; i0=$i
  while read -r k v _; do case $k in MemTotal:) mt=$v ;; MemAvailable:) ma=$v; break ;; esac; done < /proc/meminfo
  gp=0; ct=0; gt=0; read -r gp < "$gpu/gpu_busy_percent"; read -r ct < "$cput"; read -r gt < "$gput"
  net=none; read -r _ _ _ _ net _ < <(ip -4 route show default | head -1)
  echo "$cpu $gp $((100*(mt-ma)/mt)) $((ct/1000)) $((gt/1000)) ${net:-none}" || exit
  sleep 2
done 2>/dev/null
