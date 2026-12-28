#!/bin/bash
# Nightly NAS backup (User Scripts: backup-appdata, 04:20 daily). Written 2026-12-08.
#  - appdata  -> /mnt/disk1/backups/appdata/appdata-YYYY-MM-DD.tar.zst   (versioned, on the ARRAY, not the cache NVMe)
#  - flash    -> /mnt/disk1/backups/flash/flash-YYYY-MM-DD.tar.zst       (Unraid settings + license on the USB stick)
#  - keeps 7 daily + 4 weekly (Sunday) copies; each archive is test-read after writing
#  - briefly stops only the containers with databases, for a consistent copy (~1-2 min)
#  - silent on success; Pushover on failure
#  TEST=1 ./script   -> same, but without stopping any containers (for a daytime test)
set -uo pipefail
DEST=/mnt/disk1/backups
SRC=/mnt/cache/appdata
DAY=$(date +%F); DOW=$(date +%u)
LOG=/var/log/nas-backup.log
DB_CONTAINERS="plex tautulli netbox netbox-worker netbox-postgres"
mkdir -p "$DEST/appdata" "$DEST/flash"
exec >>"$LOG" 2>&1
echo "=== $(date) start (TEST=${TEST:-0})"

# healthchecks.io dead-man switch (added 2026-12-12): success ping at the end, /fail on any failure.
HC_FAILED=0
hc_ping() {  # $1 = "" or "/fail", $2 = optional message
  [ "${TEST:-0}" = 1 ] && return 0
  [ -r /mnt/cache/appdata/secrets/healthchecks.env ] || return 0
  local u; u=$(grep -oP "^HC_NAS_APPDATA_BACKUP=\K.*" /mnt/cache/appdata/secrets/healthchecks.env) || return 0
  curl -fsS -m 15 --retry 3 --data-raw "${2:-ok}" "$u$1" >/dev/null 2>&1 || true
}

notify_fail() {   # lock-screen friendly: title = what failed, first line = why
  HC_FAILED=1; hc_ping /fail "$1: $2"
  set -a; . /mnt/cache/appdata/secrets/pushover.env; set +a
  curl -s -m20 --form-string "token=$PUSHOVER_TOKEN" --form-string "user=$PUSHOVER_USER" \
    --form-string "title=⚠️ NAS backup failed: $1" --form-string "message=$2
Log: /var/log/nas-backup.log on the NAS." --form-string "priority=0" \
    https://api.pushover.net/1/messages.json >/dev/null
}

# 1) stop the database apps that are running (remember which, so we only restart those)
stopped=()
if [ "${TEST:-0}" != 1 ]; then
  for c in $DB_CONTAINERS; do
    if [ "$(docker inspect -f '{{.State.Running}}' "$c" 2>/dev/null)" = true ]; then
      docker stop -t 60 "$c" >/dev/null && stopped+=("$c")
    fi
  done
  echo "stopped: ${stopped[*]:-none}"
fi

# 2) appdata archive (skip caches/logs that are rebuilt automatically)
A="$DEST/appdata/appdata-$DAY.tar.zst"
tar --zstd -cf "$A.part" -C "$SRC" \
  --exclude='plex/Library/Application Support/Plex Media Server/Cache' \
  --exclude='plex/Library/Application Support/Plex Media Server/Codecs' \
  --exclude='plex/Library/Application Support/Plex Media Server/Crash Reports' \
  --exclude='plex/Library/Application Support/Plex Media Server/Logs' \
  --exclude='*/logs' --exclude='*/log' --exclude='*/Logs' --exclude='compose/.bin' . \
  -C /mnt/cache compose   # NAS docker-compose files (they live only on the cache NVMe)
rc=$?

# 3) restart exactly what we stopped (postgres first so NetBox comes up cleanly)
if [ ${#stopped[@]} -gt 0 ]; then
  for c in netbox-postgres "${stopped[@]}"; do
    printf '%s\n' "${stopped[@]}" | grep -qx "$c" && docker start "$c" >/dev/null
  done
  echo "restarted: ${stopped[*]}"
fi

# tar exit 1 = "some files changed while reading" (fine for logs/caches); 2+ = real failure
if [ $rc -ge 2 ] || ! zstd -tq "$A.part"; then
  rm -f "$A.part"; echo "appdata backup FAILED (tar rc=$rc)"
  notify_fail "appdata" "The nightly appdata archive couldn't be written or failed its check (tar exit $rc)."
  exit 1
fi
mv -f "$A.part" "$A"

# 4) Unraid flash (settings + license)
F="$DEST/flash/flash-$DAY.tar.zst"
if tar --zstd -cf "$F" -C /boot config && zstd -tq "$F"; then :; else
  echo "flash backup FAILED"; notify_fail "USB settings" "Couldn't back up /boot/config (the Unraid USB stick)."; fi

# 4b) Proxmox: did last night's VM backups land? (they run at 02:30 to this NAS)
[ "${TEST:-0}" = 1 ] || for vm in qemu-100 lxc-101; do   # (skipped in test runs)
  newest=$(ls -t /mnt/user/proxmox/dump/vzdump-$vm-*.zst 2>/dev/null | head -1)
  if [ -z "$newest" ] || [ -n "$(find "$newest" -mmin +1800)" ]; then
    name=$([ $vm = qemu-100 ] && echo jump-box || echo Pi-hole)
    echo "proxmox backup of $name is stale"; notify_fail "Proxmox ($name)" "No backup of the $name newer than 30 hours on the NAS. Check Datacenter → Backup in Proxmox."
  fi
done

# 5) retention: keep 7 days of everything, plus Sundays for 5 weeks
for d in appdata flash; do
  find "$DEST/$d" -maxdepth 1 -name "$d-*.tar.zst" -mtime +6 | while read -r f; do
    fd=$(basename "$f" .tar.zst | sed "s/^$d-//")
    if [ "$(date -d "$fd" +%u 2>/dev/null)" = 7 ] && [ "$(find "$f" -mtime -35)" ]; then continue; fi
    rm -f "$f" && echo "pruned $f"
  done
done

date +%FT%T > "$DEST/appdata/LAST_OK"
[ "$HC_FAILED" = 0 ] && hc_ping "" "appdata backup ok"
echo "=== $(date) done: $(du -h "$A" | cut -f1) appdata, $(du -h "$F" | cut -f1) flash"
