# Homelab

The configuration behind my home infrastructure: a Proxmox hypervisor, an Unraid NAS and about 40 containers, with monitoring, tested off-site backups and automatic shutdown during power cuts.

This repo holds the parts worth sharing: monitoring and alerting, backup automation, and the recovery docs. Hostnames, addresses and secrets are replaced with placeholders.

## Overview

```mermaid
flowchart LR
  net((Internet)) --> cf[Cloudflare Tunnel + Access]
  net --> ts[Tailscale]
  subgraph site[Home network]
    gw[UniFi gateway]
    subgraph pve[Proxmox VE]
      jb["Services VM<br/>Docker"]
      dns["Pi-hole<br/>LXC"]
    end
    nas["Unraid NAS<br/>Docker, parity array"]
    ups[UPS]
  end
  cf --> jb
  ts --> jb
  gw --- pve
  gw --- nas
  pve -- nightly backups over NFS --> nas
  nas -- "restic, encrypted" --> b2[(Backblaze B2)]
  jb -- heartbeat --> hc[healthchecks.io]
  ups -. USB .-> nas
  nas -. UPS status .-> pve
```

| Machine | Hardware | Role |
|---|---|---|
| Hypervisor | Lenovo ThinkStation P3 Ultra, i5-13600, 24 GB DDR5, NVMe, 2.5 GbE | Proxmox VE: services VM, Pi-hole container |
| NAS | Custom build, i5-12500T, 16 GB, parity-protected array + NVMe cache | Unraid: storage, media server, NetBox, drive health |
| UPS | CyberPower LX1500 (900 W) | Protects both, reports over USB |
| Network | UniFi gateway, switches and access points | Routing, Wi-Fi |

**Remote access:** nothing relies on open inbound ports. Web apps go through a Cloudflare Tunnel with Access in front, and everything else is only reachable over Tailscale.

## What's in here

| Path | What it is |
|---|---|
| [`monitoring/`](monitoring/) | Prometheus, Alertmanager and Blackbox config, alert rules, notification templates |
| [`backup/`](backup/) | NAS application backup, off-site restic job, Proxmox backup hook |
| [`docs/disaster-recovery.md`](docs/disaster-recovery.md) | Restore steps per failure, with test results |
| [`docs/lessons-learned.md`](docs/lessons-learned.md) | What went wrong and what changed |
| [`homepage/`](homepage/) | Dashboard configuration |
| [`guacamole/`](guacamole/) | Browser-based remote desktop |

## Monitoring

- **Checks:** host metrics, HTTP and ping probes, Proxmox guests, UPS state, certificate expiry, drive health.
- **Readable alerts:** the notification title says what's wrong with the number in it, such as "NAS disk 91% full", so it makes sense on a lock screen.
- **Low noise:** alerts are grouped per machine, and a machine being offline hides the alerts for its services. Only power problems break through quiet hours.
- **Dead man's switch:** an always-firing alert pings an outside service. If the site goes dark, the outside service notices.

## Backups

- **Three copies:** live data, the NAS, and encrypted off-site storage.
- **Consistent:** database containers are stopped briefly, archived, and restarted.
- **Verified:** each archive is read back after writing, staged files are checked for age, and restores are tested.
- **Watched:** every job reports to a dead man's switch, so a job that never runs is noticed too.

## Power cuts

The NAS reads the UPS over USB and shares its status on the network. The hypervisor shuts down first, at 50% battery or 20 minutes left, while its backup storage is still up. The NAS follows at 20% or 10 minutes. Both start again when power returns.

## Related projects

- [budget-app](https://github.com/AsherAntrim/budget-app): private budget tracker with bank sync and 108 tests
- [weather-station](https://github.com/AsherAntrim/weather-station): dashboard for a personal weather station, with forecasts and alerts
- [skewt-learning](https://github.com/AsherAntrim/skewt-learning): severe weather analysis from live balloon soundings
- [upside](https://github.com/AsherAntrim/upside): stock valuation calculator
- [homelab-monitor](https://github.com/AsherAntrim/homelab-monitor): device, power and EV charging tracker (retired)

## History

| Date | Change |
|---|---|
| 2026-12 | Hypervisor moved to a ThinkStation P3 Ultra; NAS array expanded; off-site backups, dead man's switch and NetBox added; monitoring rebuilt |
| 2026-07 | Automatic shutdown on UPS battery |
| 2026-06 | New NAS replaced an HP ProLiant; media server and Pi-hole moved off their own machines |

## License

[MIT](LICENSE)
