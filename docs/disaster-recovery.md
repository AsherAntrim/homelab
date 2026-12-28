# Disaster recovery

What to restore, in what order, and roughly how long it takes.

## Where the backups are

| Data | On the NAS | Off-site (encrypted, Backblaze B2) |
|---|---|---|
| Core VMs and containers | nightly, 7 daily + 4 weekly | weekly |
| NAS application data + compose files | nightly, 7 daily + 5 weekly | nightly |
| NAS OS configuration (USB boot stick) | nightly | nightly |
| Service data (monitoring, tunnel, app databases) | nightly export | nightly |
| Hypervisor configuration | nightly, 14 days | nightly |

Media is not backed up. It can be replaced; the rest can't.

## Scenarios

| What broke | Steps | Time |
|---|---|---|
| One application | Stop it, extract its folder from the newest archive, start it | ~10 min |
| A NAS data drive | Replace it, assign the slot, let parity rebuild it. Never format | hours, services stay up |
| NAS boot stick | Fresh install on a new stick, copy `config/` back from the archive | ~45 min |
| NAS cache drive | New drive, extract the application archive, `docker compose up -d` | 1–2 h |
| Hypervisor | Install Proxmox on any machine, attach the NFS backup storage, restore DNS first, then the services VM | ~1 h |
| Everything | New hardware, `restic restore latest --tag daily`, then the VM snapshots | same day |

## Tested

| Date | Test | Result |
|---|---|---|
| 2026-12-12 | Restored the services VM from the previous night's backup into an isolated VM (network link down) | Booted cleanly, 92 s |
| 2026-12-25 | Restored the daily off-site snapshot from B2 and compared SHA-256 hashes with the originals | Identical, 103 s |
