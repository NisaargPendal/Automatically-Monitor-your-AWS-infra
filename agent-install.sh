#!/bin/bash
# AGENT INSTALLER - Run on any EC2 you want to monitor
# Usage: curl -sL https://your-domain.com/agent-install.sh | sudo bash

echo "==========================================="
echo "📦 Installing Monitoring Agent"
echo "==========================================="

# Download and install Node Exporter
cd /tmp
wget -q https://github.com/prometheus/node_exporter/releases/download/v1.7.0/node_exporter-1.7.0.linux-amd64.tar.gz
tar xzf node_exporter-1.7.0.linux-amd64.tar.gz
sudo mv node_exporter-1.7.0.linux-amd64/node_exporter /usr/local/bin/
rm -rf node_exporter*

# Create systemd service for auto-start
sudo tee /etc/systemd/system/node_exporter.service > /dev/null <<'EOF'
[Unit]
Description=Node Exporter
After=network-online.target

[Service]
User=nobody
Type=simple
ExecStart=/usr/local/bin/node_exporter
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# Enable and start
sudo systemctl daemon-reload
sudo systemctl enable node_exporter
sudo systemctl restart node_exporter

# Get instance info
PRIVATE_IP=$(curl -s http://169.254.169.254/latest/meta-data/local-ipv4)
INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)

echo "✅ Agent installed successfully!"
echo "📊 Private IP: ${PRIVATE_IP}"
echo "📊 Metrics available at: http://${PRIVATE_IP}:9100/metrics"
echo ""
echo "Add this IP to your monitoring server: ${PRIVATE_IP}"
echo "==========================================="
