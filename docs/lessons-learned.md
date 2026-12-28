# Lessons learned

Real problems from running this, and what changed because of them.

### Off-site backups were stale for 12 days while reporting success
A script change moved the staging folder onto a different filesystem from two of its sources. `ln` failed with *Invalid cross-device link*, the script carried on, and restic uploaded the previous files again. Every run was green.

**Changed:** staging goes through one function that falls back to a copy, checks the age of the staged file, and alerts if either is wrong. A restore test compares hashes. *A successful job isn't the same as a correct backup.*

### The power-outage alert could never fire
The rule used a metric name the UPS exporter doesn't have. Prometheus treats a missing series as "no result", so nothing looked wrong.

**Changed:** alerts match metrics that exist on the exporter, and `absent()` covers the case where the exporter goes quiet.

### Nobody was watching the monitoring
Every alert came from one VM. If it died, or the site lost power, the result was silence.

**Changed:** an always-firing `Watchdog` alert pings an outside service every couple of minutes. When the pings stop, that service sends the alert.

### A NAS reboot produced a dozen notifications
**Changed:** alerts are grouped by `host`, and an inhibit rule hides "service down" when the machine itself is down. A reboot is one notification.

### NFS hung after changing the hypervisor's IP address
The NFS client kept its connection bound to the old source address and blocked in uninterruptible sleep.

**Fixed without a reboot:** temporarily re-add the old address, unmount cleanly, remove the address, remount.

### Truncating Docker's log files broke `docker logs`
`logrotate` with `copytruncate` shrank the JSON logs, but Docker tracks its own position in them, so reads hung until each container restarted.

**Changed:** log limits are set in `daemon.json` (`max-size`, `max-file`), not from outside.
