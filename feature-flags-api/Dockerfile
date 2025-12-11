# Feature Flags API Dockerfile
FROM python:3.11-slim

WORKDIR /app

# Copy requirements and install dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY app.py .

# Copy flags.json (will be copied by build script)
COPY flags.json /app/flags.json

# Expose port
EXPOSE 8000

# Run the application
CMD ["python", "app.py"]

