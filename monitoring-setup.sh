#!/bin/bash
# COMPLETE MONITORING SERVER SETUP
# Usage: ./monitoring-setup.sh

echo "==========================================="
echo "🚀 COMPLETE MONITORING SERVER SETUP"
echo "==========================================="

# Install Docker if needed
if ! command -v docker &> /dev/null; then
    echo "Installing Docker..."
    sudo apt-get update
    sudo apt-get install -y docker.io python3
    sudo systemctl start docker
    sudo systemctl enable docker
fi

# Create monitoring directory
sudo mkdir -p /opt/monitoring
cd /opt/monitoring

# Function to add/update IPs
update_targets() {
    cat > /opt/monitoring/prometheus.yml <<EOF
global:
  scrape_interval: 5s

scrape_configs:
  - job_name: 'ec2-monitoring'
    static_configs:
      - targets:
EOF
    
    # Add each IP from targets.txt
    if [ -f /opt/monitoring/targets.txt ]; then
        while IFS= read -r ip; do
            echo "        - '${ip}:9100'" >> /opt/monitoring/prometheus.yml
        done < /opt/monitoring/targets.txt
    fi
    
    echo "Updated monitoring targets"
}

# Create initial empty targets file
touch /opt/monitoring/targets.txt

# Create add-server command
sudo tee /usr/local/bin/add-server > /dev/null <<'EOF'
#!/bin/bash
# Simple command to add new servers to monitoring

if [ -z "$1" ]; then
    echo "Usage: add-server <private-ip>"
    echo "Example: add-server 172.31.27.48"
    exit 1
fi

# Add IP to targets
echo "$1" >> /opt/monitoring/targets.txt

# Remove duplicates
sort -u /opt/monitoring/targets.txt -o /opt/monitoring/targets.txt

# Update Prometheus config
/opt/monitoring/update-config.sh

echo "✅ Added $1 to monitoring"
echo "Current monitored servers:"
cat /opt/monitoring/targets.txt
EOF

sudo chmod +x /usr/local/bin/add-server

# Create remove-server command
sudo tee /usr/local/bin/remove-server > /dev/null <<'EOF'
#!/bin/bash
# Simple command to remove servers from monitoring

if [ -z "$1" ]; then
    echo "Usage: remove-server <private-ip>"
    exit 1
fi

# Remove IP from targets
grep -v "^$1$" /opt/monitoring/targets.txt > /tmp/targets.tmp
mv /tmp/targets.tmp /opt/monitoring/targets.txt

# Update Prometheus config
/opt/monitoring/update-config.sh

echo "✅ Removed $1 from monitoring"
echo "Current monitored servers:"
cat /opt/monitoring/targets.txt
EOF

sudo chmod +x /usr/local/bin/remove-server

# Create list-servers command
sudo tee /usr/local/bin/list-servers > /dev/null <<'EOF'
#!/bin/bash
echo "Currently monitored servers:"
cat /opt/monitoring/targets.txt
echo ""
echo "Total: $(wc -l < /opt/monitoring/targets.txt) servers"
EOF

sudo chmod +x /usr/local/bin/list-servers

# Create update script
sudo tee /opt/monitoring/update-config.sh > /dev/null <<'SCRIPT'
#!/bin/bash
# Update Prometheus config and reload

# Generate new config
cat > /opt/monitoring/prometheus.yml <<EOF
global:
  scrape_interval: 5s

scrape_configs:
  - job_name: 'ec2-monitoring'
    static_configs:
      - targets:
EOF

# Add each IP
while IFS= read -r ip; do
    echo "        - '${ip}:9100'" >> /opt/monitoring/prometheus.yml
done < /opt/monitoring/targets.txt

# Restart VictoriaMetrics to load new config
docker restart victoria 2>/dev/null || echo "VictoriaMetrics will load config on next start"
SCRIPT

sudo chmod +x /opt/monitoring/update-config.sh

# Generate initial config
update_targets

# Start VictoriaMetrics
docker stop victoria 2>/dev/null
docker rm victoria 2>/dev/null
docker run -d \
  --name victoria \
  --restart always \
  -p 8428:8428 \
  -v /opt/monitoring/prometheus.yml:/prometheus.yml \
  victoriametrics/victoria-metrics \
  -promscrape.config=/prometheus.yml

# Create Dashboard HTML
cat > /opt/monitoring/dashboard.html <<'EOF'
<!DOCTYPE html>
<html>
<head>
    <title>EC2 Fleet Monitoring</title>
    <meta charset="UTF-8">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 20px;
            min-height: 100vh;
        }
        .header {
            text-align: center;
            margin-bottom: 30px;
            background: rgba(255,255,255,0.1);
            padding: 20px;
            border-radius: 10px;
        }
        .controls {
            text-align: center;
            margin: 20px;
        }
        .controls button {
            background: rgba(255,255,255,0.2);
            color: white;
            border: 2px solid white;
            padding: 10px 20px;
            margin: 5px;
            border-radius: 5px;
            cursor: pointer;
            font-size: 16px;
        }
        .controls button:hover {
            background: rgba(255,255,255,0.3);
        }
        .stats {
            display: flex;
            justify-content: center;
            gap: 30px;
            margin: 20px 0;
        }
        .stat {
            background: rgba(255,255,255,0.2);
            padding: 15px 30px;
            border-radius: 10px;
            text-align: center;
        }
        .instances-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(350px, 1fr));
            gap: 20px;
            max-width: 1400px;
            margin: 0 auto;
        }
        .instance {
            background: rgba(255,255,255,0.95);
            color: #333;
            border-radius: 10px;
            padding: 20px;
            box-shadow: 0 10px 30px rgba(0,0,0,0.2);
        }
        .instance-header {
            display: flex;
            justify-content: space-between;
            align-items: center;
            margin-bottom: 15px;
            padding-bottom: 10px;
            border-bottom: 2px solid #eee;
        }
        .instance-name {
            font-weight: bold;
            font-size: 18px;
        }
        .status {
            padding: 5px 10px;
            border-radius: 20px;
            font-size: 12px;
            font-weight: bold;
        }
        .status.online { background: #4caf50; color: white; }
        .status.offline { background: #f44336; color: white; }
        .metric {
            margin: 12px 0;
        }
        .metric-label {
            font-size: 11px;
            color: #666;
            text-transform: uppercase;
            margin-bottom: 5px;
        }
        .metric-value {
            font-size: 24px;
            font-weight: bold;
        }
        .progress-bar {
            height: 10px;
            background: #e0e0e0;
            border-radius: 5px;
            overflow: hidden;
            margin-top: 5px;
        }
        .progress-fill {
            height: 100%;
            background: linear-gradient(90deg, #4caf50, #8bc34a);
            transition: width 0.3s;
        }
        .progress-fill.warning { background: linear-gradient(90deg, #ff9800, #ffc107); }
        .progress-fill.danger { background: linear-gradient(90deg, #f44336, #ff5722); }
        .no-instances {
            text-align: center;
            padding: 50px;
            background: rgba(255,255,255,0.1);
            border-radius: 10px;
            margin: 20px;
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>🖥️ EC2 Fleet Monitoring Dashboard</h1>
        <div class="stats">
            <div class="stat">
                <div>Total Instances</div>
                <div id="totalInstances" style="font-size: 24px;">0</div>
            </div>
            <div class="stat">
                <div>Online</div>
                <div id="onlineInstances" style="font-size: 24px; color: #4caf50;">0</div>
            </div>
            <div class="stat">
                <div>Offline</div>
                <div id="offlineInstances" style="font-size: 24px; color: #f44336;">0</div>
            </div>
        </div>
        <div>Updates every second • Last update: <span id="lastUpdate"></span></div>
    </div>
    
    <div class="instances-grid" id="instances">
        <div class="no-instances">
            <h2>No instances configured yet</h2>
            <p>SSH to monitoring server and run:</p>
            <code>add-server [PRIVATE_IP]</code>
        </div>
    </div>

    <script>
        const API = 'http://' + window.location.hostname + ':8428/api/v1/query';
        
        async function fetchMetric(query) {
            try {
                const response = await fetch(API + '?query=' + encodeURIComponent(query));
                const data = await response.json();
                return data.data.result || [];
            } catch (e) {
                console.error('Error fetching metric:', e);
                return [];
            }
        }
        
        async function updateDashboard() {
            // Fetch all metrics
            const upData = await fetchMetric('up{job="ec2-monitoring"}');
            
            if (upData.length === 0) {
                document.getElementById('instances').innerHTML = `
                    <div class="no-instances">
                        <h2>No instances found</h2>
                        <p>Add instances using: <code>add-server [PRIVATE_IP]</code></p>
                    </div>`;
                document.getElementById('totalInstances').textContent = '0';
                document.getElementById('onlineInstances').textContent = '0';
                document.getElementById('offlineInstances').textContent = '0';
                return;
            }
            
            const container = document.getElementById('instances');
            container.innerHTML = '';
            
            let totalCount = 0;
            let onlineCount = 0;
            let offlineCount = 0;
            
            // Process each instance
            for (const item of upData) {
                totalCount++;
                const instance = item.metric.instance;
                const isUp = item.value[1] === "1";
                
                if (isUp) onlineCount++; else offlineCount++;
                
                // Fetch metrics for this instance
                const cpuData = await fetchMetric(`100-100*rate(node_cpu_seconds_total{mode="idle",instance="${instance}"}[1m])`);
                const memTotalData = await fetchMetric(`node_memory_MemTotal_bytes{instance="${instance}"}`);
                const memAvailData = await fetchMetric(`node_memory_MemAvailable_bytes{instance="${instance}"}`);
                const diskTotalData = await fetchMetric(`node_filesystem_size_bytes{instance="${instance}",mountpoint="/"}`);
                const diskAvailData = await fetchMetric(`node_filesystem_avail_bytes{instance="${instance}",mountpoint="/"}`);
                const loadData = await fetchMetric(`node_load1{instance="${instance}"}`);
                
                // Calculate values
                let cpuUsage = 0;
                if (cpuData[0]) cpuUsage = parseFloat(cpuData[0].value[1]).toFixed(1);
                
                let memUsage = 0;
                if (memTotalData[0] && memAvailData[0]) {
                    const memTotal = parseFloat(memTotalData[0].value[1]);
                    const memAvail = parseFloat(memAvailData[0].value[1]);
                    memUsage = ((1 - memAvail/memTotal) * 100).toFixed(1);
                }
                
                let diskUsage = 0;
                if (diskTotalData[0] && diskAvailData[0]) {
                    const diskTotal = parseFloat(diskTotalData[0].value[1]);
                    const diskAvail = parseFloat(diskAvailData[0].value[1]);
                    diskUsage = ((1 - diskAvail/diskTotal) * 100).toFixed(1);
                }
                
                let load = 0;
                if (loadData[0]) load = parseFloat(loadData[0].value[1]).toFixed(2);
                
                // Create instance card
                const card = document.createElement('div');
                card.className = 'instance';
                
                const cpuClass = cpuUsage > 80 ? 'danger' : cpuUsage > 60 ? 'warning' : '';
                const memClass = memUsage > 90 ? 'danger' : memUsage > 75 ? 'warning' : '';
                const diskClass = diskUsage > 85 ? 'danger' : diskUsage > 70 ? 'warning' : '';
                
                card.innerHTML = `
                    <div class="instance-header">
                        <div class="instance-name">${instance.split(':')[0]}</div>
                        <div class="status ${isUp ? 'online' : 'offline'}">${isUp ? 'ONLINE' : 'OFFLINE'}</div>
                    </div>
                    
                    <div class="metric">
                        <div class="metric-label">CPU Usage</div>
                        <div class="metric-value">${cpuUsage}%</div>
                        <div class="progress-bar">
                            <div class="progress-fill ${cpuClass}" style="width: ${cpuUsage}%"></div>
                        </div>
                    </div>
                    
                    <div class="metric">
                        <div class="metric-label">Memory Usage</div>
                        <div class="metric-value">${memUsage}%</div>
                        <div class="progress-bar">
                            <div class="progress-fill ${memClass}" style="width: ${memUsage}%"></div>
                        </div>
                    </div>
                    
                    <div class="metric">
                        <div class="metric-label">Disk Usage (/)</div>
                        <div class="metric-value">${diskUsage}%</div>
                        <div class="progress-bar">
                            <div class="progress-fill ${diskClass}" style="width: ${diskUsage}%"></div>
                        </div>
                    </div>
                    
                    <div class="metric">
                        <div class="metric-label">Load Average</div>
                        <div class="metric-value">${load}</div>
                    </div>
                `;
                
                container.appendChild(card);
            }
            
            // Update stats
            document.getElementById('totalInstances').textContent = totalCount;
            document.getElementById('onlineInstances').textContent = onlineCount;
            document.getElementById('offlineInstances').textContent = offlineCount;
            document.getElementById('lastUpdate').textContent = new Date().toLocaleTimeString();
        }
        
        // Update immediately and then every second
        updateDashboard();
        setInterval(updateDashboard, 1000);
    </script>
</body>
</html>
EOF

# Start web server
pkill -f "python3 -m http.server" 2>/dev/null
cd /opt/monitoring
nohup python3 -m http.server 8080 > /dev/null 2>&1 &

# Get IPs
PUBLIC_IP=$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)
PRIVATE_IP=$(curl -s http://169.254.169.254/latest/meta-data/local-ipv4)

# Create help file
cat > /opt/monitoring/HELP.txt <<EOF
MONITORING SERVER COMMANDS:
===========================

add-server [IP]     - Add a server to monitoring
remove-server [IP]  - Remove a server from monitoring  
list-servers        - Show all monitored servers

Examples:
  add-server 172.31.27.48
  add-server 172.31.28.100
  remove-server 172.31.27.48
  list-servers

Dashboard: http://${PUBLIC_IP}:8080/dashboard.html
API: http://${PUBLIC_IP}:8428
EOF

echo ""
echo "==========================================="
echo "✅ MONITORING SERVER READY!"
echo "==========================================="
echo ""
echo "📊 Dashboard: http://${PUBLIC_IP}:8080/dashboard.html"
echo "📈 API: http://${PUBLIC_IP}:8428"
echo ""
echo "COMMANDS YOU CAN USE:"
echo "  add-server [private-ip]    - Add a server to monitoring"
echo "  remove-server [private-ip] - Remove a server"
echo "  list-servers              - List all monitored servers"
echo ""
echo "EXAMPLE:"
echo "  add-server 172.31.27.48"
echo ""
echo "==========================================="
