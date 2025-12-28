# TinCan Flashback WiFi Bridge

A Raspberry Pi 4 configured as a WiFi-to-Ethernet bridge, allowing the TinCan Flashback "Brain" (Grandstream ATA) to connect to the home network via WiFi instead of requiring a wired ethernet connection.

## Purpose

Nora's TinCan Flashback phone needs internet connectivity for VoIP calling. The "Brain" (the base station) only has ethernet, but we want it upstairs where there's no ethernet drop. This Pi bridges WiFi to ethernet so the Brain can work anywhere with WiFi coverage.

## Architecture

```
Internet
    │
    ▼
┌─────────────────────────┐
│   UniFi Gateway         │
│   10.0.0.1              │
│   SSID: gammarays       │
└───────────┬─────────────┘
            │ WiFi
            ▼
┌─────────────────────────┐
│   Raspberry Pi 4        │
│   wlan0: DHCP (WiFi)    │
│   eth0: 192.168.100.1   │
│   NAT + DHCP Server     │
└───────────┬─────────────┘
            │ Ethernet
            ▼
┌─────────────────────────┐
│   TinCan "Brain"        │
│   (Grandstream ATA)     │
│   192.168.100.x (DHCP)  │
│   MAC: ec:74:d7:88:48:11│
└─────────────────────────┘
            │ Proprietary wireless
            ▼
┌─────────────────────────┐
│   TinCan Flashback      │
│   Handset (Nora's)      │
└─────────────────────────┘
```

## Hardware

| Component | Details |
|-----------|---------|
| Raspberry Pi 4 | Model B, any RAM size works |
| Power Supply | Official Pi 4 USB-C PSU (5V 3A) |
| SD Card | 8GB+ microSD with Raspberry Pi OS Lite |
| Ethernet Cable | Cat5e/Cat6, connects Pi to Brain |

## Network Configuration

### Pi Interfaces

| Interface | IP Address | Purpose |
|-----------|------------|---------|
| wlan0 | DHCP from router | Uplink to home network |
| eth0 | 192.168.100.1/24 | Bridge network for Brain |

### DHCP Server (dnsmasq)

- Range: 192.168.100.10 - 192.168.100.50
- Lease time: 24 hours
- Gateway: 192.168.100.1 (the Pi)
- DNS: 10.0.0.1 (UniFi Gateway)

### NAT Rules

Traffic from eth0 (192.168.100.0/24) is masqueraded through wlan0 to the home network.

## Setup From Scratch

### 1. Flash SD Card

Use Raspberry Pi Imager to flash "Raspberry Pi OS Lite (64-bit)" to the SD card.

### 2. First Boot Configuration

Boot the Pi with ethernet connected to your network, then SSH in:

```bash
ssh pi@<pi-ip-address>
# Default password: raspberry
```

### 3. Connect to WiFi

```bash
# Set WiFi country
sudo raspi-config nonint do_wifi_country US

# Connect to WiFi
sudo nmcli dev wifi connect "gammarays" password "YOUR_WIFI_PASSWORD"
```

### 4. Install Packages

```bash
sudo apt update
sudo apt install -y dnsmasq iptables iptables-persistent
```

### 5. Configure eth0 Static IP

```bash
sudo nmcli con add type ethernet con-name eth0-bridge ifname eth0 ip4 192.168.100.1/24
sudo nmcli con modify eth0-bridge connection.autoconnect yes
```

### 6. Configure DHCP Server

Create `/etc/dnsmasq.d/eth0-dhcp.conf`:

```
interface=eth0
bind-dynamic
dhcp-range=192.168.100.10,192.168.100.50,24h
dhcp-option=option:router,192.168.100.1
dhcp-option=option:dns-server,10.0.0.1
```

### 7. Enable IP Forwarding

```bash
echo 'net.ipv4.ip_forward=1' | sudo tee /etc/sysctl.d/99-ip-forward.conf
sudo sysctl -p /etc/sysctl.d/99-ip-forward.conf
```

### 8. Configure NAT

```bash
sudo iptables -t nat -A POSTROUTING -o wlan0 -j MASQUERADE
sudo iptables -A FORWARD -i eth0 -o wlan0 -j ACCEPT
sudo iptables -A FORWARD -i wlan0 -o eth0 -m state --state RELATED,ESTABLISHED -j ACCEPT
sudo netfilter-persistent save
```

### 9. Restart Services

```bash
sudo systemctl restart dnsmasq
sudo systemctl enable dnsmasq
```

### 10. Reboot and Test

```bash
sudo reboot
```

After reboot, verify:
- WiFi connected: `nmcli dev status`
- eth0 has IP: `ip addr show eth0`
- DHCP running: `systemctl status dnsmasq`
- NAT rules: `sudo iptables -t nat -L`

## Daily Operation

### For Nora (or anyone after power outage):

1. Make sure the Pi is plugged into power
2. Make sure ethernet cable connects Pi to the TinCan Brain
3. Wait ~1 minute for everything to boot
4. Pick up the Flashback phone - it should work

**No software configuration needed. Ever.**

### Checking if Brain Got an IP

SSH to the Pi and check DHCP leases:

```bash
cat /var/lib/misc/dnsmasq.leases
```

## Troubleshooting

### Phone not working after power outage

1. Check Pi has power (red LED on)
2. Check Pi finished booting (green LED stopped flashing rapidly)
3. Check ethernet cable is connected Pi → Brain
4. Power cycle the Brain (unplug/replug its power)
5. Wait 2 minutes

### Pi not connecting to WiFi

SSH via ethernet and check:

```bash
nmcli dev status
nmcli con show
journalctl -u NetworkManager
```

### Brain not getting IP

Check dnsmasq:

```bash
sudo systemctl status dnsmasq
cat /var/lib/misc/dnsmasq.leases
```

### One-way audio on calls

This setup uses double-NAT which can cause VoIP issues. If calls have one-way audio:

1. Try the call again (sometimes resolves itself)
2. Check TinCan app for SIP settings
3. Consider proxy ARP setup instead (more complex)

## Files on the Pi

| File | Purpose |
|------|---------|
| `/etc/dnsmasq.d/eth0-dhcp.conf` | DHCP server config |
| `/etc/sysctl.d/99-ip-forward.conf` | IP forwarding |
| `/etc/iptables/rules.v4` | NAT rules (auto-loaded) |
| `/var/lib/misc/dnsmasq.leases` | Current DHCP leases |

## Pi Credentials

| User | Password |
|------|----------|
| pi | raspberry |

**Note:** SSH password auth is enabled. For production, consider adding SSH keys.

## TinCan Info

- **Device**: TinCan Flashback
- **Brain MAC**: ec:74:d7:88:48:11
- **Subscription**: Party Line ($99/year) - allows external calling
- **Activation**: https://activate.tincan.kids (link subscription to device)

## VoIP Technical Notes

The TinCan Brain is a rebranded Grandstream HT801/HT802 ATA (Analog Telephone Adapter). It:

- Connects to TinCan's SIP servers over the internet
- Converts VoIP to analog for the retro handset
- Uses proprietary wireless to communicate with the Flashback handset

TinCan has locked down the Grandstream admin interface, so we can't configure SIP directly.

## Created

- **Date**: December 27-28, 2025
- **By**: Claude + Jonathan
- **Purpose**: Let Nora use her TinCan phone upstairs without running ethernet
