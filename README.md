# 🏠 Homelab

Self-hosted infrastructure running on Proxmox and unRAID — reverse-proxied, monitored, and fully containerized.

## Overview

Home infrastructure stack built around a Dell T3600 workstation running Proxmox VE and a custom-built NAS running unRAID. All web-facing services are reverse-proxied with wildcard SSL certificates via `*.antrimcompound.com`. DNS ad-blocking is handled by Pi-hole running in a Proxmox LXC container. The full stack is monitored with Prometheus, Grafana, and Uptime Kuma. A UPS protects the infrastructure with orchestrated multi-host shutdown.

### Hardware

| Machine | Specs | Role |
|---------|-------|------|
| **Dell T3600** | Xeon, 32GB RAM | Proxmox hypervisor — VMs & LXCs |
| **Custom NAS** | Intel i5-12500T, 32GB DDR4-3600, 512GB NVMe | unRAID — media, storage, arr stack |
| **Mac Mini** | Apple M2, 8GB RAM | Management host |
| **APC LX1500GAVR** | 900W, USB-managed | UPS — powers NAS, Proxmox, networking |

## Architecture

```
                          ┌─────────────┐
                          │  Internet   │
                          └──────┬──────┘
                                 │
                     ┌───────────┴───────────┐
                     │   UDM-SE (Gateway)    │
                     │   UniFi Switches/APs  │
                     └───────────┬───────────┘
                                 │
           ┌─────────────────────┼─────────────────────┐
           │              192.168.1.0/24                │
           │                                           │
    ┌──────┴──────┐    ┌──────────────┐    ┌───────────┴───────────┐
    │  Proxmox    │    │    NAS       │    │      Mac Mini         │
    │  .97        │    │    .7        │    │      Management       │
    │             │    │              │    │                       │
    │  ┌────────┐ │    │  unRAID      │    └───────────────────────┘
    │  │Jump Box│ │    │  ┌────────┐  │
    │  │  .49   │ │    │  │ Plex   │  │          ┌─────────────┐
    │  │ Docker │ │    │  │LanCache│  │          │     UPS     │
    │  └────────┘ │    │  │Sonarr  │  │          │ APC 1500VA  │
    │  ┌────────┐ │    │  │Radarr  │  │          │ USB → NAS   │
    │  │Pi-hole │ │    │  │  ...   │  │          └─────────────┘
    │  │  .185  │ │    │  └────────┘  │
    │  │LXC 101 │ │    │              │
    │  └────────┘ │    └──────────────┘
    │  ┌────────┐ │
    │  │Minecraft│ │
    │  │  .104  │ │
    │  └────────┘ │
    └─────────────┘
```

## Services

### Jump Box (192.168.1.49) — Docker

| Service | Port | Subdomain | Description |
|---------|------|-----------|-------------|
| Homepage | 3002 | home.antrimcompound.com | Dashboard |
| Prometheus | 9090 | — | Metrics collection |
| Grafana | 3000 | — | Metrics visualization |
| Node Exporter | 9100 | — | Host metrics |
| PVE Exporter | 9221 | — | Proxmox metrics |
| Alertmanager | 9093 | — | Alert routing |
| Blackbox Exporter | 9115 | — | Probe-based monitoring |
| Uptime Kuma | 3001 | — | Service uptime monitoring |
| Speedtest Tracker | 8083 | — | Internet speed history |
| ntfy | 8082 | — | Push notifications |
| ntfy-bridge | — | — | Notification relay |
| Guacamole | 8099 | remote.antrimcompound.com | Remote access gateway |
| EmulatorJS | 3080, 3081 | retro.antrimcompound.com | Retro gaming frontend |
| Weather Station | 8096 | weather.antrimcompound.com | Personal weather dashboard |
| EV Tracker | 8097 | — | Network, power & EV charging tracking |
| SkewT Learning | 8095 | skewt.antrimcompound.com | Severe weather dashboard |
| Upside | 8098 | — | Stock valuation calculator |

### NAS (192.168.1.7) — unRAID + Docker

| Service | Port | Description |
|---------|------|-------------|
| Plex | 32400 (host network) | Media server (Intel Quick Sync HW transcode) |
| Sonarr | 8989 | TV show management |
| Radarr | 7878 | Movie management |
| Lidarr | 8686 | Music management |
| Readarr | 8787 | Book management |
| Bazarr | 6767 | Subtitle management |
| Prowlarr | 9696 | Indexer manager |
| qBittorrent | 8080 (via Gluetun VPN) | Torrent client |
| FlareSolverr | 8191 | Cloudflare bypass for indexers |
| Portainer | 9000 | Container management |
| LanCache | .9 (macvlan) | 150GB SSD game download cache |
| ups-api | 3552 | UPS status JSON API |
| apcupsd | — | UPS monitoring daemon (USB) |

### Proxmox VMs & LXCs (192.168.1.97)

| ID | Host | Type | IP | Description |
|----|------|------|----|-------------|
| 100 | Jump Box | VM (Ubuntu) | .49 | All web services above |
| 101 | Pi-hole | LXC (Debian 12) | .185 | DNS ad-blocking |
| 104 | Cobbleverse | VM | .104 | Minecraft server (Fabric 1.21.1 + Cobblemon + BlueMap) |
| 102 | Wazuh | LXC | — | SIEM (stopped — start when needed) |
| 103 | OpenVAS | VM | — | Vulnerability scanner (stopped — start when needed) |

## UPS & Power Protection

The **APC LX1500GAVR** (900W) protects the NAS, Proxmox host, and networking gear via USB connection to the NAS.

- **apcupsd** on the NAS monitors UPS status
- **ups-api** container exposes status via JSON API on port 3552
- **Homepage widget** shows real-time UPS status
- **Orchestrated shutdown**: when UPS triggers shutdown (20% battery or 10 min remaining), the NAS SSHes to Proxmox and jump box to shut them down first, then shuts itself down after a 30-second delay
  - Script: `/boot/config/plugins/dynamix.apcupsd/doshutdown` (persistent across reboots)
  - NAS SSH key deployed to Proxmox (root) and jump box (aantrim)
  - `KILLUPS=no` — other devices may share the UPS circuit

## Custom Projects

Custom-built applications running on the jump box, each with their own repository:

- **[weather-station](https://github.com/AsherAntrim/weather-station)** — Real-time weather dashboard ingesting data from an Ecowitt GW2000B, includes a Pokémon-themed clock display
- **[pi-weather-display](https://github.com/AsherAntrim/pi-weather-display)** — Pokémon battle scene weather display for Raspberry Pi (OLED + kiosk)
- **[homelab-monitor](https://github.com/AsherAntrim/homelab-monitor)** — Network device tracking, power monitoring (Sense Energy), and EV charging cost estimation
- **[skewt-learning](https://github.com/AsherAntrim/skewt-learning)** — Severe weather dashboard with SkewT diagrams, SPC outlooks, and storm reports
- **[upside](https://github.com/AsherAntrim/upside)** — Stock valuation calculator using reverse DCF analysis

## Monitoring

The monitoring stack runs on the jump box and collects metrics from across the infrastructure:

- **Prometheus** scrapes metrics from Node Exporter (host-level), PVE Exporter (Proxmox VMs/LXCs), Blackbox Exporter (probe checks), and apcupsd-exporter (UPS)
- **Alertmanager** handles alert routing and notification delivery
- **Grafana** provides dashboards for system health, network throughput, and Proxmox resource usage
- **Uptime Kuma** monitors service availability with configurable alerts
- **Speedtest Tracker** runs periodic internet speed tests and charts history
- **ntfy** delivers push notifications for alerts and events

Configuration is in [`monitoring/`](monitoring/).

## Reverse Proxy

Web-facing services are exposed with wildcard SSL certificates for `*.antrimcompound.com` via Let's Encrypt DNS challenge. Subdomains route to internal services (e.g., `plex.antrimcompound.com` → `192.168.1.7:32400`).

## Infrastructure History

| Date | Change |
|------|--------|
| 2026-07 | UPS orchestrated shutdown configured across NAS → Proxmox → jump box |
| 2026-06 | Plex + arr stack migrated from Dell Inspiron to NAS; LanCache added |
| 2026-06 | Pi-hole migrated from Dell OptiPlex (bare metal) to Proxmox LXC 101 |
| 2026-06 | New NAS built (i5-12500T, DDR4-3600, 512GB NVMe) replacing HP ProLiant |
| 2026-04 | Weather station DB recovery, piezo rain gauge support, Home Assistant removed |
| 2026-04 | Plex server reclaimed, GPU passthrough enabled, ethernet upgraded to 1Gbps |

### Retired Hardware

| Machine | Role | Reason | Est. Resale |
|---------|------|--------|-------------|
| Dell Inspiron 3650 (i3-6100) | Plex server @ .244 | Replaced by NAS | $50-80 |
| HP ProLiant ML310e Gen8 v2 | NAS (Xeon E3-1220 v3) | Replaced by custom build | $80-120 |
| Dell OptiPlex 3046 (i5-6500T) | Pi-hole | Migrated to Proxmox LXC | $70-100 |

## Repository Structure

```
homelab/
├── README.md
├── LICENSE
├── .gitignore
├── docker-compose.yml              # Homepage + core services
├── homepage/                       # Homepage dashboard configs
│   ├── services.yaml
│   ├── settings.yaml
│   ├── widgets.yaml
│   ├── bookmarks.yaml
│   ├── docker.yaml
│   ├── proxmox.yaml
│   ├── custom.css
│   └── custom.js
├── monitoring/
│   ├── docker-compose.yml          # Prometheus + Grafana + exporters
│   └── prometheus.yml              # Scrape targets
├── guacamole/
│   └── docker-compose.yml          # Guacamole + guacd + Postgres
└── emulatorjs/
    └── docker-compose.yml          # EmulatorJS retro gaming
```

## Tech Stack

| Category | Technologies |
|----------|-------------|
| Hypervisor | Proxmox VE |
| NAS | unRAID |
| Containers | Docker, Docker Compose |
| Monitoring | Prometheus, Grafana, Alertmanager, Blackbox, Node Exporter, Uptime Kuma |
| DNS | Pi-hole (Proxmox LXC) |
| Networking | UniFi (UDM-SE, switches, APs) |
| UPS | APC LX1500GAVR, apcupsd, orchestrated shutdown |
| Operating Systems | Ubuntu (jump box), Debian 12 (Pi-hole LXC), unRAID (NAS) |
| Dashboard | Homepage |
| Remote Access | Apache Guacamole |

## License

[MIT](LICENSE)
