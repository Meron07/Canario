# Canario - Ubuntu Server Deployment Guide

## 🐧 Ubuntu Server Setup

This guide explains how to build and deploy the Canario project on your Ubuntu server.

## Prerequisites

Ensure Docker is installed on your Ubuntu server:

```bash
# Install Docker on Ubuntu
sudo apt-get update
sudo apt-get install -y docker.io
sudo systemctl start docker
sudo systemctl enable docker

# Add your user to docker group (optional, to run without sudo)
sudo usermod -aG docker $USER
# Log out and back in for this to take effect
```

## 📦 Building Docker Images

### Build Eminem Site
```bash
cd /path/to/canario/site-eminem
docker build -t site-eminem:latest .
```

### Build Artist Akon Site
```bash
cd /path/to/canario/site-artist-akon
docker build -t site-artist-akon:latest .
```

### Build Both Sites (from project root)
```bash
cd /path/to/canario

# Build Eminem site
docker build -t site-eminem:latest ./site-eminem

# Build Artist Akon site
docker build -t site-artist-akon:latest ./site-artist-akon
```

## 🚀 Running Containers

### Run Eminem Site (Port 8080)
```bash
docker run -d \
  --name eminem-site \
  -p 8080:80 \
  -e FEATURE_DARKMODE=true \
  -e FEATURE_TOURANNOUNCEMENT=false \
  -e FEATURE_NEWLAYOUT=false \
  site-eminem:latest
```

### Run Artist Akon Site (Port 8081)
```bash
docker run -d \
  --name artist-akon-site \
  -p 8081:80 \
  -e FEATURE_DARKMODE=false \
  -e FEATURE_FEATUREDCONTENT=true \
  site-artist-akon:latest
```

## 🔄 Managing Containers

### Stop Containers
```bash
docker stop eminem-site artist-akon-site
```

### Remove Containers
```bash
docker rm eminem-site artist-akon-site
```

### View Running Containers
```bash
docker ps
```

### View Container Logs
```bash
docker logs eminem-site
docker logs artist-akon-site
```

### Restart with New Configuration
```bash
# Stop and remove old container
docker stop eminem-site && docker rm eminem-site

# Start with updated feature flags
docker run -d \
  --name eminem-site \
  -p 8080:80 \
  -e FEATURE_DARKMODE=false \
  -e FEATURE_TOURANNOUNCEMENT=true \
  -e FEATURE_NEWLAYOUT=true \
  site-eminem:latest
```

## 🎛️ Feature Flag Management

Feature flags are passed as environment variables when starting containers:

```bash
# Enable all features
docker run -d \
  --name eminem-site \
  -p 8080:80 \
  -e FEATURE_DARKMODE=true \
  -e FEATURE_TOURANNOUNCEMENT=true \
  -e FEATURE_NEWLAYOUT=true \
  site-eminem:latest

# Minimal features
docker run -d \
  --name eminem-site \
  -p 8080:80 \
  -e FEATURE_DARKMODE=false \
  -e FEATURE_TOURANNOUNCEMENT=false \
  -e FEATURE_NEWLAYOUT=false \
  site-eminem:latest
```

## 🔍 Health Checks

### Test Site Availability
```bash
# Test Eminem site
curl http://localhost:8080

# Test Artist Akon site
curl http://localhost:8081

# From external machine (replace with your server IP)
curl http://YOUR_SERVER_IP:8080
curl http://YOUR_SERVER_IP:8081
```

## 🔧 Troubleshooting

### Check if ports are available
```bash
sudo netstat -tulpn | grep :8080
sudo netstat -tulpn | grep :8081
```

### View container details
```bash
docker inspect eminem-site
docker inspect artist-akon-site
```

### Access container shell
```bash
docker exec -it eminem-site /bin/bash
```

### Remove all stopped containers
```bash
docker container prune
```

### Remove all unused images
```bash
docker image prune -a
```

## 🌐 Access URLs

Once containers are running:

- **Eminem Site**: `http://YOUR_SERVER_IP:8080`
- **Artist Akon Site**: `http://YOUR_SERVER_IP:8081`

Replace `YOUR_SERVER_IP` with your actual Ubuntu server IP address.

## 📋 Quick Start Script

Save this as `deploy.sh`:

```bash
#!/bin/bash

# Canario Quick Deploy Script

echo "🏗️  Building Docker images..."
docker build -t site-eminem:latest ./site-eminem
docker build -t site-artist-akon:latest ./site-artist-akon

echo "🧹 Cleaning up old containers..."
docker stop eminem-site artist-akon-site 2>/dev/null || true
docker rm eminem-site artist-akon-site 2>/dev/null || true

echo "🚀 Starting new containers..."
docker run -d \
  --name eminem-site \
  -p 8080:80 \
  -e FEATURE_DARKMODE=true \
  -e FEATURE_TOURANNOUNCEMENT=false \
  -e FEATURE_NEWLAYOUT=false \
  site-eminem:latest

docker run -d \
  --name artist-akon-site \
  -p 8081:80 \
  -e FEATURE_DARKMODE=false \
  -e FEATURE_FEATUREDCONTENT=true \
  site-artist-akon:latest

echo "✅ Deployment complete!"
echo "📍 Eminem site: http://localhost:8080"
echo "📍 Artist Akon site: http://localhost:8081"

docker ps
```

Make it executable and run:
```bash
chmod +x deploy.sh
./deploy.sh
```

## 🔐 Firewall Configuration

If you need to access the sites from external machines:

```bash
# Ubuntu UFW firewall
sudo ufw allow 8080/tcp
sudo ufw allow 8081/tcp
sudo ufw reload

# Or using iptables
sudo iptables -A INPUT -p tcp --dport 8080 -j ACCEPT
sudo iptables -A INPUT -p tcp --dport 8081 -j ACCEPT
```

## 📊 Monitoring

### Watch container resource usage
```bash
docker stats eminem-site artist-akon-site
```

### Follow logs in real-time
```bash
docker logs -f eminem-site
```

---

## 🎯 Next Steps

1. Build the images on your Ubuntu server
2. Run the containers
3. Test access via browser
4. Set up GitLab Runner on Ubuntu server for CI/CD
5. Configure feature flags via GitLab CI/CD variables
