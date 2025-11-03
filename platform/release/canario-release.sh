#!/bin/bash

# Canario Release Engineering Framework
# This script handles zero-downtime deployments and feature flag integration

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Configuration
DOCKER_NETWORK="canario-network"
FEATURE_FLAGS_FILE="$PROJECT_ROOT/feature-flags/flags.json"
LOG_FILE="/var/log/canario-releases.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')] $1${NC}"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
    log "SUCCESS: $1"
}

error() {
    echo -e "${RED}❌ $1${NC}"
    log "ERROR: $1"
}

warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
    log "WARNING: $1"
}

# Function to create Docker network if it doesn't exist
setup_network() {
    if ! docker network ls | grep -q "$DOCKER_NETWORK"; then
        log "Creating Docker network: $DOCKER_NETWORK"
        docker network create "$DOCKER_NETWORK"
        success "Docker network created"
    fi
}

# Function to load feature flags for a site
load_feature_flags() {
    local site=$1
    if [[ -f "$FEATURE_FLAGS_FILE" ]]; then
        local flags=$(jq -r ".$site // {}" "$FEATURE_FLAGS_FILE")
        echo "$flags"
    else
        warning "Feature flags file not found: $FEATURE_FLAGS_FILE"
        echo "{}"
    fi
}

# Function to convert feature flags to environment variables
flags_to_env() {
    local site=$1
    local flags=$(load_feature_flags "$site")
    
    echo "$flags" | jq -r 'to_entries[] | "FEATURE_" + (.key | ascii_upcase) + "=" + (.value.enabled | tostring)'
}

# Function to perform health check
health_check() {
    local url=$1
    local max_attempts=30
    local attempt=1
    
    log "Performing health check on $url"
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s "$url" > /dev/null 2>&1; then
            success "Health check passed on attempt $attempt"
            return 0
        fi
        
        log "Health check attempt $attempt failed, retrying in 2 seconds..."
        sleep 2
        ((attempt++))
    done
    
    error "Health check failed after $max_attempts attempts"
    return 1
}

# Function to perform zero-downtime deployment
deploy_site() {
    local site=$1
    local new_image=$2
    local port=$3
    
    local container_name="${site}-container"
    local temp_container_name="${site}-temp-container"
    local temp_port=$((port + 1000))
    
    log "Starting zero-downtime deployment for $site"
    log "Image: $new_image, Port: $port"
    
    # Setup network
    setup_network
    
    # Load feature flags and convert to environment variables
    local env_flags=$(flags_to_env "$site")
    log "Feature flags for $site: $env_flags"
    
    # Start new container on temporary port
    log "Starting new container on temporary port $temp_port"
    
    # Build docker run command with feature flags
    local docker_cmd="docker run -d --name $temp_container_name --network $DOCKER_NETWORK -p $temp_port:80"
    
    # Add feature flag environment variables
    while IFS= read -r flag; do
        if [[ -n "$flag" ]]; then
            docker_cmd="$docker_cmd -e '$flag'"
        fi
    done <<< "$env_flags"
    
    docker_cmd="$docker_cmd $new_image"
    
    eval $docker_cmd
    
    # Health check on new container
    if ! health_check "http://localhost:$temp_port"; then
        error "New container failed health check, rolling back"
        docker stop "$temp_container_name" 2>/dev/null || true
        docker rm "$temp_container_name" 2>/dev/null || true
        return 1
    fi
    
    # Stop old container
    if docker ps | grep -q "$container_name"; then
        log "Stopping old container: $container_name"
        docker stop "$container_name"
        docker rm "$container_name"
    fi
    
    # Switch new container to production port
    log "Switching new container to production port $port"
    docker stop "$temp_container_name"
    
    # Start final container with production configuration
    docker_cmd="docker run -d --name $container_name --network $DOCKER_NETWORK -p $port:80"
    
    # Add feature flag environment variables again
    while IFS= read -r flag; do
        if [[ -n "$flag" ]]; then
            docker_cmd="$docker_cmd -e '$flag'"
        fi
    done <<< "$env_flags"
    
    docker_cmd="$docker_cmd $new_image"
    
    eval $docker_cmd
    
    # Remove temporary container
    docker rm "$temp_container_name"
    
    # Final health check
    if health_check "http://localhost:$port"; then
        success "Zero-downtime deployment completed successfully for $site"
        log "Site $site is now running with image $new_image on port $port"
        return 0
    else
        error "Final health check failed for $site"
        return 1
    fi
}

# Function to update feature flags
update_feature_flag() {
    local site=$1
    local flag_name=$2
    local enabled=$3
    
    log "Updating feature flag: $site.$flag_name = $enabled"
    
    if [[ ! -f "$FEATURE_FLAGS_FILE" ]]; then
        error "Feature flags file not found: $FEATURE_FLAGS_FILE"
        return 1
    fi
    
    # Update the flag using jq
    local updated_timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    jq ".$site.$flag_name.enabled = $enabled | .$site.$flag_name.lastUpdated = \"$updated_timestamp\"" "$FEATURE_FLAGS_FILE" > "${FEATURE_FLAGS_FILE}.tmp"
    
    if [[ $? -eq 0 ]]; then
        mv "${FEATURE_FLAGS_FILE}.tmp" "$FEATURE_FLAGS_FILE"
        success "Feature flag updated: $site.$flag_name = $enabled"
        
        # Restart containers to pick up new flags
        restart_site_container "$site"
    else
        error "Failed to update feature flag"
        rm -f "${FEATURE_FLAGS_FILE}.tmp"
        return 1
    fi
}

# Function to restart a site container with updated feature flags
restart_site_container() {
    local site=$1
    local container_name="${site}-container"
    
    if docker ps | grep -q "$container_name"; then
        log "Restarting container $container_name to apply feature flag changes"
        
        # Get current image
        local current_image=$(docker inspect --format='{{.Config.Image}}' "$container_name")
        local port=$(docker port "$container_name" | head -1 | cut -d':' -f2)
        
        # Redeploy with current image but updated feature flags
        deploy_site "$site" "$current_image" "$port"
    else
        warning "Container $container_name is not running"
    fi
}

# Function to list current deployments
list_deployments() {
    log "Current Canario deployments:"
    echo
    docker ps --filter "network=$DOCKER_NETWORK" --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}"
    echo
    
    log "Feature flags status:"
    if [[ -f "$FEATURE_FLAGS_FILE" ]]; then
        jq . "$FEATURE_FLAGS_FILE"
    else
        warning "No feature flags file found"
    fi
}

# Main script logic
case "$1" in
    "deploy")
        if [[ $# -ne 4 ]]; then
            echo "Usage: $0 deploy <site> <image> <port>"
            echo "Example: $0 deploy eminem site-eminem:latest 8080"
            exit 1
        fi
        deploy_site "$2" "$3" "$4"
        ;;
    "flag")
        if [[ $# -ne 4 ]]; then
            echo "Usage: $0 flag <site> <flag_name> <true|false>"
            echo "Example: $0 flag eminem darkMode true"
            exit 1
        fi
        update_feature_flag "$2" "$3" "$4"
        ;;
    "list")
        list_deployments
        ;;
    "health")
        if [[ $# -ne 2 ]]; then
            echo "Usage: $0 health <url>"
            echo "Example: $0 health http://localhost:8080"
            exit 1
        fi
        health_check "$2"
        ;;
    *)
        echo "Canario Release Engineering Framework"
        echo "Usage: $0 {deploy|flag|list|health}"
        echo
        echo "Commands:"
        echo "  deploy <site> <image> <port>    - Deploy a site with zero downtime"
        echo "  flag <site> <flag> <enabled>    - Update a feature flag"
        echo "  list                            - List current deployments and flags"
        echo "  health <url>                    - Perform health check on URL"
        echo
        echo "Examples:"
        echo "  $0 deploy eminem site-eminem:latest 8080"
        echo "  $0 flag eminem darkMode true"
        echo "  $0 list"
        echo "  $0 health http://localhost:8080"
        exit 1
        ;;
esac