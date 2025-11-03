#!/bin/bash
# Swap container script
echo "Swapping containers..."

# Stop current container
docker stop current-site || true
docker rm current-site || true

# Start new container
if [ "$1" == "eminem" ]; then
    docker run -d --name current-site -p 80:80 site-eminem
elif [ "$1" == "artist-b" ]; then
    docker run -d --name current-site -p 80:80 site-artist-b
else
    echo "Usage: $0 [eminem|artist-b]"
    exit 1
fi

echo "Container swap completed!"