#!/bin/bash
# Health check script
echo "Performing health check..."

# Check if container is running
if docker ps | grep -q "current-site"; then
    echo "✓ Container is running"
    
    # Check if service responds
    if curl -f http://localhost:80 > /dev/null 2>&1; then
        echo "✓ Service is responding"
        echo "Health check: PASSED"
        exit 0
    else
        echo "✗ Service is not responding"
        echo "Health check: FAILED"
        exit 1
    fi
else
    echo "✗ Container is not running"
    echo "Health check: FAILED"
    exit 1
fi