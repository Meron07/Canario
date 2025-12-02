#!/usr/bin/env python3
"""
Feature Flags API Server
Serves feature flags from flags.json with CORS support
"""

from flask import Flask, jsonify, send_from_directory
from flask_cors import CORS
import json
import os

app = Flask(__name__)
CORS(app)  # Enable CORS for all routes

# Try to read from mounted volume first, fallback to built-in file
FLAGS_FILE = '/app/flags-data/flags.json' if os.path.exists('/app/flags-data/flags.json') else '/app/flags.json'

@app.route('/api/flags', methods=['GET'])
def get_all_flags():
    """Get all feature flags"""
    try:
        with open(FLAGS_FILE, 'r') as f:
            flags = json.load(f)
        return jsonify(flags), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route('/api/flags/<site>', methods=['GET'])
def get_site_flags(site):
    """Get feature flags for a specific site"""
    try:
        with open(FLAGS_FILE, 'r') as f:
            flags = json.load(f)
        
        if site in flags:
            return jsonify(flags[site]), 200
        else:
            return jsonify({"error": "Site not found"}), 404
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route('/health', methods=['GET'])
def health():
    """Health check endpoint"""
    return jsonify({"status": "healthy", "flags_file": FLAGS_FILE}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8000, debug=False)
