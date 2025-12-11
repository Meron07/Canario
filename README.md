# Canario

**A modern multi-tenant SaaS platform demonstrating enterprise-grade DevOps practices with zero-downtime deployments and dynamic feature management.**

## Overview

Canario is a containerized web application platform that showcases modern DevOps methodologies including continuous integration/continuous deployment (CI/CD), feature flag management, and blue-green deployment strategies. The platform hosts multiple artist websites with independently deployable services.

## Key Features

- **Zero-Downtime Deployments**: Blue-green deployment strategy ensuring continuous availability during updates
- **Dynamic Feature Flags**: Runtime feature toggling without code redeployment via centralized API
- **Containerized Architecture**: Docker-based microservices for consistent environments across development and production
- **Automated CI/CD Pipeline**: GitLab CI/CD with automated testing, building, and deployment stages
- **Multi-Tenant Platform**: Isolated services for multiple artist websites (Eminem, Akon)
- **Health Monitoring**: Automated health checks ensuring service reliability

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    GitLab CI/CD                         │
│  (Validate → Build → Test → Deploy)                     │
└─────────────────────────────────────────────────────────┘
                          │
                          ▼
┌─────────────────────────────────────────────────────────┐
│                  Docker Network                         │
│                                                         │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │  Eminem Site │  │  Akon Site   │  │ Feature Flags│ │
│  │   (Port 8080)│  │  (Port 8081) │  │  API (8085)  │ │
│  └──────────────┘  └──────────────┘  └──────────────┘ │
│         │                  │                  │        │
│         └──────────────────┴──────────────────┘        │
│              Shared Feature Flags (flags.json)         │
└─────────────────────────────────────────────────────────┘
```

## Technology Stack

- **Frontend**: HTML5, CSS3, JavaScript (Vanilla)
- **Backend**: Python Flask (Feature Flags API)
- **Containerization**: Docker, Docker Compose
- **CI/CD**: GitLab CI/CD
- **Web Server**: Nginx
- **Automation**: PowerShell, Bash

## Quick Start

### Prerequisites

- Docker 20.10+
- GitLab Runner (for CI/CD)
- Git
- Ubuntu Server 20.04+ or Windows 10/11 with WSL2

### Installation

1. **Clone the repository**
   ```bash
   git clone https://gitlab.cs.oslomet.no/s354594/canario.git
   cd canario
   ```

2. **Create Docker network**
   ```bash
   docker network create canario-network
   ```

3. **Build and deploy services**
   ```bash
   # Build all images
   docker build -t site-eminem:latest ./site-eminem
   docker build -t site-artist-akon:latest ./site-artist-akon
   docker build -t feature-flags-api:latest ./feature-flags-api
   
   # Start services
   docker run -d --name eminem-site-production --network canario-network -p 8080:80 site-eminem:latest
   docker run -d --name akon-site-production --network canario-network -p 8081:80 site-artist-akon:latest
   docker run -d --name feature-flags-api --network canario-network -p 8085:5000 \
     -v $(pwd)/feature-flags:/app/flags feature-flags-api:latest
   ```

4. **Access the applications**
   - Eminem Site: http://10.196.244.223:8080/
   - Akon Site: http://10.196.244.223:8081/
   - Feature Flags API: http://10.196.244.223:8085/api/flags

## Feature Management

### View Current Feature Flags

```bash
curl http://localhost:8085/api/flags/eminem
```

### Update Feature Flags

Edit `feature-flags/flags.json` and changes will be reflected within 10 seconds without redeployment:

```json
{
  "eminem": {
    "darkMode": {
      "enabled": true,
      "description": "Enable dark theme",
      "lastUpdated": "2025-12-11T10:00:00Z"
    }
  }
}
```

## CI/CD Pipeline

The GitLab CI/CD pipeline consists of four stages:

1. **Validate**: Configuration validation and linting
2. **Build**: Parallel Docker image builds for all services
3. **Test**: Automated functional testing on test ports
4. **Deploy**: Manual trigger for production deployment with health checks

### Trigger Manual Deployment

```bash
# Via GitLab UI: CI/CD → Pipelines → Latest Pipeline → deploy-production → Play
```

## Deployment Tools

### PowerShell Deployment Script

```powershell
# Deploy with zero downtime
.\platform\release\canario-deploy.ps1 -Site eminem -Image site-eminem:latest -Port 8080

# Update feature flag
.\platform\release\canario-release.ps1 -Command flag -Site eminem -FlagName darkMode -Enabled true

# Health check
.\platform\release\canario-release.ps1 -Command health -Url http://localhost:8080

# List deployments
.\platform\release\canario-release.ps1 -Command list
```

### Bash Deployment Script

```bash
# Deploy with health checks
./platform/release/canario-release.sh deploy eminem site-eminem:latest 8080

# Swap containers (blue-green)
./platform/release/swap_container.sh eminem-site site-eminem:latest 8080
```

## Project Structure

```
canario/
├── .gitlab-ci.yml              # CI/CD pipeline configuration
├── feature-flags/              # Feature flag configuration
│   └── flags.json
├── feature-flags-api/          # Feature flags REST API
│   ├── app.py
│   ├── Dockerfile
│   └── requirements.txt
├── site-eminem/                # Eminem artist website
│   ├── Dockerfile
│   ├── nginx.conf
│   └── public/
│       └── index.html
├── site-artist-akon/           # Akon artist website
│   ├── Dockerfile
│   ├── nginx.conf
│   └── public/
│       └── index.html
└── platform/release/           # Deployment automation scripts
    ├── canario-deploy.ps1
    ├── canario-release.ps1
    └── canario-release.sh
```

## Development Workflow

1. Create feature branch: `git checkout -b feature/new-feature`
2. Make changes and commit: `git commit -m "Add new feature"`
3. Push to GitLab: `git push origin feature/new-feature`
4. Pipeline automatically runs: Validate → Build → Test
5. Create merge request for review
6. After merge to main, manually trigger production deployment

## Testing

### Run Tests Locally

```bash
# Build test images
docker build -t site-eminem:test ./site-eminem
docker build -t site-artist-akon:test ./site-artist-akon

# Run containers on test ports
docker run -d --name eminem-test -p 8082:80 site-eminem:test
docker run -d --name akon-test -p 8083:80 site-artist-akon:test

# Verify
curl -f http://localhost:8082 && echo "Eminem site OK"
curl -f http://localhost:8083 && echo "Akon site OK"
```

## Monitoring & Health Checks

The platform includes automated health monitoring:

```bash
# Check service health
curl -f http://localhost:8080 && echo "Service healthy"

# View container logs
docker logs eminem-site-production

# Monitor in real-time
docker logs -f feature-flags-api
```

## Troubleshooting

### Container won't start

```bash
# Check container logs
docker logs <container-name>

# Inspect container
docker inspect <container-name>

# Verify network
docker network inspect canario-network
```

### Feature flags not updating

```bash
# Restart feature flags API
docker restart feature-flags-api

# Verify JSON syntax
python -m json.tool feature-flags/flags.json

# Check API logs
docker logs feature-flags-api
```

### Port conflicts

```bash
# Check port usage
netstat -ano | findstr :8080  # Windows
lsof -i :8080                 # Linux/Mac

# Stop conflicting container
docker stop <container-name>
```

## Contributing

This is an academic project demonstrating DevOps concepts. For collaboration:

1. Fork the repository
2. Create a feature branch
3. Implement changes with tests
4. Submit merge request with detailed description

## License

This project is developed for educational purposes as part of DevOps coursework at OsloMet.

## Authors

- **Meron** - *Initial implementation* - [s354594@oslomet.no](mailto:s354594@oslomet.no)

## Acknowledgments

- OsloMet Faculty for DevOps course guidance
- GitLab for CI/CD platform
- Docker community for containerization best practices
