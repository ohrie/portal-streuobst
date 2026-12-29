# Dockerfile for Streuobstwiesen Data Processing Pipeline
# Stage 1: Build tippecanoe from the Felt fork
# The apt package (tippecanoe) is based on the abandoned mapbox/tippecanoe repo and is outdated.
# We need felt/tippecanoe (>2.49) for current PMTiles support and bug fixes.
FROM ubuntu:26.04 AS tippecanoe-builder

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    git \
    build-essential \
    libsqlite3-dev \
    zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 \
        https://github.com/felt/tippecanoe.git /tippecanoe-src \
    && cd /tippecanoe-src \
    && make -j$(nproc) \
    && make install PREFIX=/usr/local

# Stage 2: Runtime image (multi-stage keeps it lean, equivalent to slim)
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1

RUN apt-get update && apt-get install -y \
    osmium-tool \
    gdal-bin \
    python3 \
    wget \
    libsqlite3-0 \
    zlib1g \
    && rm -rf /var/lib/apt/lists/*

# Copy tippecanoe binaries from builder stage
COPY --from=tippecanoe-builder \
    /usr/local/bin/tippecanoe \
    /usr/local/bin/tile-join \
    /usr/local/bin/tippecanoe-decode \
    /usr/local/bin/tippecanoe-json-tool \
    /usr/local/bin/

# uv manages the Python dependencies in /opt/venv, based on the system Python.
# Ubuntu 26.04 ships Python 3.14: when changing the base image, adjust
# .python-version and requires-python as well. Because /opt/venv/bin comes
# first in PATH, `python3` always uses the uv environment.
COPY --from=ghcr.io/astral-sh/uv:0.13.15 /uv /usr/local/bin/uv
ENV UV_PROJECT_ENVIRONMENT=/opt/venv \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_NO_CACHE=1 \
    UV_PYTHON_DOWNLOADS=never \
    PATH="/opt/venv/bin:$PATH"

# Create app directory
WORKDIR /app

# Copy project files first for better caching
COPY pyproject.toml uv.lock .python-version ./

# Install locked Python dependencies
RUN uv sync --locked --no-dev

# Copy application files
COPY process_streuobstwiesen.py .
COPY tree_genera.py .
COPY process_laender_stats.py .
COPY build_stats_history.py .
COPY download_streuobst_routes.py .
COPY geodata/bundeslaender.geojson geodata/
COPY *.sh .

# Make scripts executable
RUN chmod +x *.sh

# Create necessary directories
RUN mkdir -p data temp output

# Verify installations
RUN osmium --version && \
    ogr2ogr --version && \
    tippecanoe --version && \
    python3 --version && \
    python3 -c "import geopandas, osmium"

# Default command
CMD ["python3", "process_streuobstwiesen.py"]
