#!/bin/bash
# TinCan Bridge Setup Script
# Run this on a fresh Raspberry Pi OS Lite installation
#
# Usage:
#   1. Flash Raspberry Pi OS Lite to SD card
#   2. Boot Pi with ethernet connected
#   3. SSH in: ssh pi@<ip> (password: raspberry)
#   4. Run: curl -sL <this-script-url> | bash
#
# Or copy this script to the Pi and run it manually.

set -e

WIFI_SSID="${WIFI_SSID:-gammarays}"
WIFI_PASS="${WIFI_PASS:-YOUR_WIFI_PASSWORD}"
DNS_SERVER="${DNS_SERVER:-10.0.0.1}"

echo "=== TinCan WiFi Bridge Setup ==="
echo ""

# Check if running as root
if [ "$EUID" -eq 0 ]; then
    echo "Don't run as root, run as pi user with sudo access"
    exit 1
fi

echo "[1/8] Setting WiFi country code..."
sudo raspi-config nonint do_wifi_country US

echo "[2/8] Connecting to WiFi..."
sudo nmcli dev wifi connect "$WIFI_SSID" password "$WIFI_PASS" || {
    echo "WiFi connection failed. Check SSID and password."
    exit 1
}

echo "[3/8] Installing packages..."
sudo apt update
sudo apt install -y dnsmasq iptables iptables-persistent

echo "[4/8] Configuring eth0 static IP..."
sudo nmcli con add type ethernet con-name eth0-bridge ifname eth0 ip4 192.168.100.1/24 || true
sudo nmcli con modify eth0-bridge connection.autoconnect yes

echo "[5/8] Configuring DHCP server..."
cat <<'EOF' | sudo tee /etc/dnsmasq.d/eth0-dhcp.conf
interface=eth0
bind-dynamic
dhcp-range=192.168.100.10,192.168.100.50,24h
dhcp-option=option:router,192.168.100.1
dhcp-option=option:dns-server,DNS_SERVER_PLACEHOLDER
EOF
sudo sed -i "s/DNS_SERVER_PLACEHOLDER/$DNS_SERVER/" /etc/dnsmasq.d/eth0-dhcp.conf

echo "[6/8] Enabling IP forwarding..."
echo 'net.ipv4.ip_forward=1' | sudo tee /etc/sysctl.d/99-ip-forward.conf
sudo sysctl -p /etc/sysctl.d/99-ip-forward.conf

echo "[7/8] Configuring NAT..."
sudo iptables -t nat -A POSTROUTING -o wlan0 -j MASQUERADE
sudo iptables -A FORWARD -i eth0 -o wlan0 -j ACCEPT
sudo iptables -A FORWARD -i wlan0 -o eth0 -m state --state RELATED,ESTABLISHED -j ACCEPT
sudo netfilter-persistent save

echo "[8/8] Restarting services..."
sudo systemctl restart dnsmasq
sudo systemctl enable dnsmasq

echo ""
echo "=== Setup Complete ==="
echo ""
echo "WiFi: Connected to $WIFI_SSID"
echo "eth0: 192.168.100.1"
echo "DHCP: 192.168.100.10-50"
echo ""
echo "Reboot now with: sudo reboot"
echo "Then connect TinCan Brain to ethernet port."
