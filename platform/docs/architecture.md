# Canario Platform Architecture

## Overview
The Canario platform is designed to host multiple artist sites with seamless switching capabilities.

## Components

### Sites
- **site-eminem**: Dedicated site for Eminem content
- **site-artist-b**: Template site for additional artists

### Platform Services
- **Swap Container**: Enables seamless switching between different artist sites
- **Health Check**: Monitors the health and availability of active services

## Architecture Flow

```
[Load Balancer] → [Active Container] ← [Swap Service]
                       ↓
                  [Health Monitor]
```

### Container Management
The platform uses Docker containers to isolate each artist site. The swap container service allows for:
- Zero-downtime switching between sites
- Independent scaling of each site
- Isolated deployments and updates

### Health Monitoring
Continuous health checks ensure:
- Service availability
- Response time monitoring  
- Automatic failover capabilities

## Deployment
Each site is deployed as a separate Docker container with its own:
- Nginx configuration
- Static assets
- CI/CD pipeline

The platform layer orchestrates these containers and provides management capabilities.