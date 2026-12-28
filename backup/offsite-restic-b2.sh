#!/bin/bash
# Off-site backup to Backblaze B2 with restic (User Scripts: offsite-backup, daily 05:15). Written 2026-12-08.
# Encrypted client-side; the B2 key only allows this one bucket.
#   daily  (tag daily): NAS apps+compose archive, Unraid flash, budget DB backups, jump-box data export,
#                       Proxmox host settings, the Mac's homelab files
#   weekly (tag vm, Sundays or if none in 7 days): newest jump-box VM + Pi-hole CT dumps
#   weekly (tag minecraft, same rule): newest Cobblemon + vanilla-mc dumps (keep 2)
# Restore cheat-sheet: see /mnt/disk1/backups/OFFSITE-RESTORE.txt
set -uo pipefail
IMG=restic/restic:0.20.0
SEC=/mnt/cache/appdata/secrets
STAGE=/mnt/user/backups/offsite-staging   # user share: hardlinks land on the source file's disk (disk2 since 2026-12-11)
CACHE=/mnt/cache/restic-cache
LOG=/var/log/offsite-backup.log
UPLOAD_KIB=3000          # ~24 Mbit/s cap so the uplink isn't saturated
exec >>"$LOG" 2>&1
exec 9>/tmp/offsite-backup.lock
if ! flock -n 9; then echo "=== $(date) another run is still going (first upload?); skipping"; exit 0; fi
echo "=== $(date) start"

# healthchecks.io dead-man switch (added 2026-12-12): success ping at the end, /fail on any failure.
HC_FAILED=0
hc_ping() {  # $1 = "" or "/fail", $2 = optional message
  [ -r /mnt/cache/appdata/secrets/healthchecks.env ] || return 0
  local u; u=$(grep -oP "^HC_OFFSITE_BACKUP=\K.*" /mnt/cache/appdata/secrets/healthchecks.env) || return 0
  curl -fsS -m 15 --retry 3 --data-raw "${2:-ok}" "$u$1" >/dev/null 2>&1 || true
}

notify_fail() {
  HC_FAILED=1; hc_ping /fail "$1: $2"
  set -a; . $SEC/pushover.env; set +a
  curl -s -m20 --form-string "token=$PUSHOVER_TOKEN" --form-string "user=$PUSHOVER_USER" \
    --form-string "title=⚠️ Off-site backup failed: $1" --form-string "message=$2
Local backups on the NAS are unaffected. Log: /var/log/offsite-backup.log" \
    --form-string "priority=0" https://api.pushover.net/1/messages.json >/dev/null
}
stage() {  # hardlink $1 -> $2 (copy if on another disk); alert if missing or older than $3 hours (2026-12-25)
  if [ -z "$1" ] || { ! ln -f "$1" "$2" 2>/dev/null && ! cp --remove-destination --preserve=timestamps "$1" "$2"; }; then notify_fail "staging" "Could not stage ${2##*/}; the off-site copy would be old."; return 1; fi
  [ -n "$(find "$2" -mmin +$(($3*60)))" ] && notify_fail "stale ${2##*/}" "The newest ${2##*/} is more than $3 hours old."
  return 0
}
restic() {
  set -a; . $SEC/b2.env; set +a
  docker run --rm -i --hostname nas \
    -e RESTIC_REPOSITORY="s3:https://${B2_ENDPOINT}/${B2_BUCKET}/restic" \
    -e RESTIC_PASSWORD_FILE=/pw -e AWS_ACCESS_KEY_ID="$B2_ACCOUNT_ID" -e AWS_SECRET_ACCESS_KEY="$B2_ACCOUNT_KEY" \
    -v $SEC/restic-password:/pw:ro -v "$STAGE":/data:ro -v /mnt/disk1/backups/mac:/data/mac:ro \
    -v "$CACHE":/cache -v /tmp/restic-restore:/restore \
    "$IMG" --cache-dir /cache "$@"
}
mkdir -p "$STAGE"/{appdata,flash,budget,vm,minecraft,jumpbox,proxmox,mac} "$CACHE" /tmp/restic-restore /mnt/disk1/backups/mac

# repo exists? (first run creates it)
if ! restic cat config >/dev/null 2>&1; then
  echo "initializing repository"; restic init || { notify_fail "setup" "Couldn't create the B2 repository."; exit 1; }
fi

# --- stage (hardlinks on the same disk: no extra space) ---
newest() { ls -t $1 2>/dev/null | head -1; }
A=$(newest "/mnt/user/backups/appdata/appdata-*.tar.zst"); F=$(newest "/mnt/user/backups/flash/flash-*.tar.zst")
stage "$A" "$STAGE/appdata/appdata.tar.zst" 30
stage "$F" "$STAGE/flash/flash.tar.zst" 30
rm -rf "$STAGE/budget"/*
PULL="ssh -i /boot/config/ssh/offsite/budget_pull -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ConnectTimeout=15 backup@jumpbox.lan"
$PULL budget | tar -xf - -C "$STAGE/budget" || echo "WARN: budget pull failed"
# jump-box data export (made at 03:20 on the jump-box); keep yesterday's if today's pull fails
if $PULL jumpbox > "$STAGE/jumpbox/jumpbox-data.tar.zst.part" && zstd -tq "$STAGE/jumpbox/jumpbox-data.tar.zst.part"; then
  mv -f "$STAGE/jumpbox/jumpbox-data.tar.zst.part" "$STAGE/jumpbox/jumpbox-data.tar.zst"
else rm -f "$STAGE/jumpbox/jumpbox-data.tar.zst.part"; echo "WARN: jump-box export pull failed"; notify_fail "jump-box data" "Couldn't fetch tonight's jump-box export (budget/weather/monitoring/tunnel). Yesterday's copy is used."; fi
PC=$(newest "/mnt/user/proxmox/host-config/pve-config-*.tar.zst"); stage "$PC" "$STAGE/proxmox/pve-config.tar.zst" 30

# --- daily snapshot ---
if restic backup --tag daily --limit-upload $UPLOAD_KIB /data/appdata /data/flash /data/budget /data/jumpbox /data/proxmox /data/mac; then
  echo "daily snapshot ok"
else
  notify_fail "daily data" "Upload of the apps archive / USB settings / budget DB to Backblaze failed."; exit 1
fi

# --- weekly VM snapshot ---
last_vm=$(restic snapshots --tag vm --latest 1 --json 2>/dev/null | grep -o '"time":"[^"]*"' | head -1 | cut -d'"' -f4)
age_days=999; [ -n "$last_vm" ] && age_days=$(( ( $(date +%s) - $(date -d "${last_vm%%.*}" +%s) ) / 86400 ))
if [ "$(date +%u)" = 7 ] || [ "$age_days" -ge 7 ]; then
  J=$(newest "/mnt/user/proxmox/dump/vzdump-qemu-100-*.vma.zst"); P=$(newest "/mnt/user/proxmox/dump/vzdump-lxc-101-*.tar.zst")
  rm -f "$STAGE/vm"/*; stage "$J" "$STAGE/vm/jump-box.vma.zst" 30; stage "$P" "$STAGE/vm/pihole.tar.zst" 30
  if restic backup --tag vm --limit-upload $UPLOAD_KIB /data/vm; then echo "vm snapshot ok"
  else notify_fail "VM backups" "Weekly upload of the jump-box / Pi-hole backups to Backblaze failed."; fi
fi

# --- weekly Minecraft worlds (not re-downloadable) ---
last_mc=$(restic snapshots --tag minecraft --latest 1 --json 2>/dev/null | grep -o '"time":"[^"]*"' | head -1 | cut -d'"' -f4)
mc_age=999; [ -n "$last_mc" ] && mc_age=$(( ( $(date +%s) - $(date -d "${last_mc%%.*}" +%s) ) / 86400 ))
if [ "$(date +%u)" = 7 ] || [ "$mc_age" -ge 7 ]; then
  C=$(newest "/mnt/user/proxmox/dump/vzdump-qemu-104-*.vma.zst"); V=$(newest "/mnt/user/proxmox/dump/vzdump-lxc-105-*.tar.zst")
  rm -f "$STAGE/minecraft"/*; stage "$C" "$STAGE/minecraft/cobblemon.vma.zst" 200; stage "$V" "$STAGE/minecraft/vanilla-mc.tar.zst" 200
  if restic backup --tag minecraft --limit-upload $UPLOAD_KIB /data/minecraft; then echo "minecraft snapshot ok"
  else notify_fail "Minecraft" "Weekly upload of the Minecraft server backups to Backblaze failed."; fi
fi

# --- retention (Sundays) + integrity check (1st of the month) ---
if [ "$(date +%u)" = 7 ]; then
  restic forget --tag daily --group-by tags --keep-daily 14 --keep-weekly 8 --keep-monthly 12 --prune \
    && restic forget --tag vm --group-by tags --keep-weekly 4 \
    && restic forget --tag minecraft --group-by tags --keep-last 2 --prune || notify_fail "cleanup" "restic forget/prune failed."
fi
if [ "$(date +%d)" = 01 ]; then
  restic check --read-data-subset 5% || notify_fail "integrity check" "restic check found a problem in the off-site repository."
fi
date +%FT%T > /mnt/disk1/backups/OFFSITE_LAST_OK
[ "$HC_FAILED" = 0 ] && hc_ping "" "offsite backup ok"
echo "=== $(date) done"
