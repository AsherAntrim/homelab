# 🏠 Homelab

Self-hosted infrastructure running on Proxmox and unRAID — reverse-proxied, monitored, and fully containerized.

## Overview

This repository contains the configuration and Docker Compose files for a home infrastructure stack built around a Dell T3600 workstation running Proxmox VE and a custom NAS running unRAID. All web-facing services are reverse-proxied through Nginx Proxy Manager with wildcard SSL certificates via `*.antrimcompound.com`. DNS ad-blocking is handled by Pi-hole running in a dedicated LXC container, and the full stack is monitored with Prometheus, Grafana, and Uptime Kuma.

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
    │  │  .49   │ │    │  │ Plex   │  │
    │  │ Docker │ │    │  │LanCache│  │
    │  └────────┘ │    │  │Sonarr  │  │
    │  ┌────────┐ │    │  │Radarr  │  │
    │  │Pi-hole │ │    │  │  ...   │  │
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

| Service | Port | Description |
|---------|------|-------------|
| Nginx Proxy Manager | 80, 443, 81 | Reverse proxy & SSL termination |
| Homepage | 3002 | Dashboard |
| Prometheus | 9090 | Metrics collection |
| Grafana | 3000 | Metrics visualization |
| Node Exporter | 9100 | Host metrics |
| PVE Exporter | 9221 | Proxmox metrics |
| Uptime Kuma | 3001 | Service uptime monitoring |
| Speedtest Tracker | 8083 | Internet speed history |
| ntfy | 8082 | Push notifications |
| Dozzle | — | Docker log viewer |
| Guacamole | 8099 | Remote access gateway |
| EmulatorJS | 3080, 3081 | Retro gaming frontend |
| Weather Station | 8096 | Personal weather station app |
| Homelab Monitor | 8097 | Network, power & EV tracking |
| SkewT Learning | — | Severe weather dashboard |
| Upside | — | Stock valuation calculator |

### NAS (192.168.1.7) — unRAID + Docker

| Service | Port | Description |
|---------|------|-------------|
| Plex | 32400 | Media server |
| Sonarr | 8989 | TV show management |
| Radarr | 7878 | Movie management |
| Lidarr | 8686 | Music management |
| Readarr | 8787 | Book management |
| Bazarr | 6767 | Subtitle management |
| Prowlarr | 9696 | Indexer manager |
| qBittorrent | 8080 | Torrent client |
| Portainer | 9000 | Container management |
| LanCache | — | Game download cache (macvlan) |

### Proxmox VMs & LXCs

| Host | Type | IP | Description |
|------|------|----|-------------|
| Jump Box | VM (Ubuntu) | .49 | All web services above |
| Pi-hole | LXC (Debian 12) | .185 | DNS ad-blocking |
| Cobbleverse | VM | .104 | Minecraft server (Fabric + Cobblemon + BlueMap) |

## Custom Projects

These are custom-built applications running on the jump box, each with their own repository:

- **[weather-station](https://github.com/AsherAntrim/weather-station)** — Real-time weather station dashboard ingesting data from a personal weather station
- **[homelab-monitor](https://github.com/AsherAntrim/homelab-monitor)** — Network topology, UPS power monitoring, and EV charging tracker
- **[skewt-learning](https://github.com/AsherAntrim/skewt-learning)** — Severe weather dashboard with SkewT diagrams, SPC outlooks, and storm reports
- **[upside](https://github.com/AsherAntrim/upside)** — Stock valuation calculator using reverse DCF analysis

## Monitoring

The monitoring stack runs on the jump box and collects metrics from across the infrastructure:

- **Prometheus** scrapes metrics from Node Exporter (host-level), PVE Exporter (Proxmox VMs/LXCs), and Grafana
- **Grafana** provides dashboards for system health, network throughput, and Proxmox resource usage
- **Uptime Kuma** monitors service availability with configurable alerts
- **Speedtest Tracker** runs periodic internet speed tests and charts history
- **ntfy** delivers push notifications for alerts and events

Configuration is in [`monitoring/`](monitoring/).

## Reverse Proxy

All services are exposed through **Nginx Proxy Manager** with:

- Wildcard SSL certificates for `*.antrimcompound.com` via Let's Encrypt DNS challenge
- Proxy hosts routing subdomains to internal services (e.g., `plex.antrimcompound.com` → `192.168.1.7:32400`)
- Access lists for restricting external access where needed

The NPM instance and Homepage dashboard are defined in the root [`docker-compose.yml`](docker-compose.yml).

## Repository Structure

```
homelab/
├── README.md
├── LICENSE
├── .gitignore
├── docker-compose.yml              # NPM + Homepage + Learning Hub
├── homepage/                       # Homepage dashboard configs
│   ├── services.yaml               # Service definitions & widgets
│   ├── settings.yaml               # Theme & layout
│   ├── widgets.yaml                # Top bar widgets
│   ├── bookmarks.yaml
│   ├── docker.yaml                 # Docker socket config
│   ├── proxmox.yaml
│   ├── custom.css                  # Custom editorial theme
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
| Reverse Proxy | Nginx Proxy Manager |
| Monitoring | Prometheus, Grafana, Node Exporter, Uptime Kuma |
| DNS | Pi-hole |
| Networking | UniFi (UDM-SE, switches, APs) |
| Operating Systems | Ubuntu (jump box), Debian 12 (Pi-hole LXC) |
| Dashboard | Homepage |
| Remote Access | Apache Guacamole |

## License

[MIT](LICENSE)
