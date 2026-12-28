#!/bin/bash
# vzdump hook -> healthchecks.io "Proxmox nightly backup" (added 2026-12-12).
# Nightly job backs up 100 then 101. Success ping when 101 finishes (unless something failed); /fail on any abort.
phase="$1"; vmid="$3"; flag=/run/vzdump-hc-failed
url=$(sed -n "s/^HC_PROXMOX_BACKUP=//p" /root/.healthchecks.env 2>/dev/null)
ping(){ [ -n "$url" ] && curl -fsS -m 15 --retry 3 --data-raw "$2" "$url$1" >/dev/null 2>&1 || true; }
case "$phase" in
  job-start) rm -f "$flag" ;;
  backup-abort) case "$vmid" in 100|101) touch "$flag"; ping /fail "vzdump of guest $vmid failed";; esac ;;
  job-abort) [ -e /run/vzdump-hc-running-daily ] && ping /fail "vzdump job aborted" ;;
  backup-start) case "$vmid" in 100|101) touch /run/vzdump-hc-running-daily;; esac ;;
  backup-end) [ "$vmid" = 101 ] && [ ! -e "$flag" ] && ping "" "vzdump 100+101 ok" ;;
  job-end) rm -f /run/vzdump-hc-running-daily ;;
esac
exit 0
