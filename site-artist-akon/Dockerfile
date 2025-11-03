# Dockerfile for site-artist-b (Ubuntu-based)
FROM ubuntu:22.04

# Install Python for serving static content
RUN apt-get update && \
    apt-get install -y python3 && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Create web directory
WORKDIR /app

# Copy website files
COPY public/ /app/

# Expose port 80
EXPOSE 80

# Start Python HTTP server
CMD ["python3", "-m", "http.server", "80"]