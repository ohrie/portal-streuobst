#!/bin/bash

# Streuobstwiesen Data Processing Setup Script
# This script installs all required dependencies for the data processing pipeline

set -e

echo "🚀 Setting up Streuobstwiesen data processing environment"

# Update package list
echo "📦 Updating package list..."
sudo apt-get update

# Install system dependencies
echo "🔧 Installing system dependencies..."
sudo apt-get install -y \
    osmium-tool \
    gdal-bin \
    build-essential \
    git \
    curl \
    wget

# Install tippecanoe
echo "🗺️  Installing tippecanoe..."
if ! command -v tippecanoe &> /dev/null; then
    # Install tippecanoe from source
    cd /tmp
    git clone https://github.com/felt/tippecanoe.git
    cd tippecanoe
    make -j$(nproc)
    sudo make install
    cd ..
    rm -rf tippecanoe
    echo "✅ tippecanoe installed successfully"
else
    echo "✅ tippecanoe already installed"
fi

# Install uv (manages Python itself and all Python dependencies)
if ! command -v uv &> /dev/null; then
    echo "📥 Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
    export PATH="$HOME/.local/bin:$PATH"
else
    echo "✅ uv already installed"
fi

# Create the virtual environment (.venv) and install locked dependencies
echo "🐍 Installing Python dependencies..."
cd "$(dirname "$0")"
uv sync --locked

echo "✅ Setup completed successfully!"
echo ""
echo "To run the data processing pipeline:"
echo "  uv run process_streuobstwiesen.py"
echo ""
echo "For cron job setup, see setup_cron.sh"
