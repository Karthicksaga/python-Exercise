#!/usr/bin/env bash
# Godot / Blender run slots (rule of 7 Dec 2026, owner decision: up to 3 runs at once, was 1).
#
#   source tools/godot_slot.sh
#   SLOT=$(slot_acquire light)   # headless tests, compile checks: may use slot-light-1, slot-light-2 or slot-game
#   ...run godot...
#   slot_release "$SLOT"
#   SLOT=$(slot_acquire heavy)   # rendering/screenshots, exports, imports, phone install, Blender, main.tscn: slot-game only
#
# Slots are folders in D:/tmp-build created with mkdir (atomic). Whoever creates one owns it and removes it
# right after the run. `slot-game` is the HEAVY slot (the old single lock, still taken by older agents for
# everything). Limit: 3 runs at once (1 heavy + 2 light), and a new run only starts when enough RAM is free
# (available RAM: light 700 MB, heavy 1500 MB; the PC has 7.8 GB and Chrome/Edge take 1.5 GB: closing them is the biggest speed-up).
# Stale slots (older than 90 min with no Godot/Blender process) may be deleted by anyone.
SLOT_DIR="${SLOT_DIR:-D:/tmp-build}"

_avail_mb() {  # "Available" memory (includes the reclaimable file cache), not "Free"
  powershell -NoProfile -Command "[int](Get-Counter '\Memory\Available MBytes').CounterSamples[0].CookedValue" 2>/dev/null | tr -d '\r'
}

_clean_stale() {
  local d
  for d in slot-game slot-light-1 slot-light-2; do
    if [ -d "$SLOT_DIR/$d" ] && [ -n "$(find "$SLOT_DIR/$d" -maxdepth 0 -mmin +90 2>/dev/null)" ]; then
      if ! tasklist 2>/dev/null | grep -qiE "godot|blender"; then rmdir "$SLOT_DIR/$d" 2>/dev/null; fi
    fi
  done
}

# slot_acquire light|heavy : waits (polls every 20 s, up to 45 min), prints the slot folder on stdout.
slot_acquire() {
  local kind="${1:-light}" need=700 tries=0 s free
  [ "$kind" = "heavy" ] && need="${HEAVY_MIN_MB:-1500}"
  _clean_stale
  # A waiting HEAVY run raises a flag so light runs stop borrowing slot-game and the heavy run is not starved.
  [ "$kind" = "heavy" ] && touch "$SLOT_DIR/heavy-waiting"
  while [ $tries -lt 135 ]; do
    free=$(_avail_mb); free=${free:-0}
    if [ "$free" -ge "$need" ]; then
      if [ "$kind" = "heavy" ]; then
        if mkdir "$SLOT_DIR/slot-game" 2>/dev/null; then rm -f "$SLOT_DIR/heavy-waiting"; echo "$SLOT_DIR/slot-game"; return 0; fi
      else
        for s in slot-light-1 slot-light-2 slot-game; do
          # slot-game is the heavy slot: light runs may only use it when no heavy run (flag younger than 60 min) is waiting
          if [ "$s" = "slot-game" ] && [ -n "$(find "$SLOT_DIR/heavy-waiting" -maxdepth 0 -mmin -60 2>/dev/null)" ]; then continue; fi
          # heavy priority: while a heavy run waits (flag younger than 10 min) no NEW light run starts, so RAM can free up
          if [ -n "$(find "$SLOT_DIR/heavy-waiting" -maxdepth 0 -mmin -10 2>/dev/null)" ]; then break; fi
          if mkdir "$SLOT_DIR/$s" 2>/dev/null; then echo "$SLOT_DIR/$s"; return 0; fi
        done
      fi
    fi
    tries=$((tries + 1)); sleep 20
  done
  [ "$kind" = "heavy" ] && rm -f "$SLOT_DIR/heavy-waiting"
  echo "slot_acquire: no free $kind slot (or too little RAM) after 45 min" >&2
  return 1
}

slot_release() { [ -n "$1" ] && rmdir "$1" 2>/dev/null; return 0; }

# The phone is a shared device too (one USB cable): take it for a whole install + run + log-reading session,
# release it when you are done. `phone_acquire` waits up to 60 min; the folder is D:/tmp-build/slot-phone.
phone_acquire() {
  local tries=0
  while [ $tries -lt 180 ]; do
    if mkdir "$SLOT_DIR/slot-phone" 2>/dev/null; then echo "$SLOT_DIR/slot-phone"; return 0; fi
    if [ -n "$(find "$SLOT_DIR/slot-phone" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then rmdir "$SLOT_DIR/slot-phone" 2>/dev/null; fi
    tries=$((tries + 1)); sleep 20
  done
  echo "phone_acquire: phone slot busy for 60 min" >&2
  return 1
}
phone_release() { rmdir "$SLOT_DIR/slot-phone" 2>/dev/null; return 0; }
