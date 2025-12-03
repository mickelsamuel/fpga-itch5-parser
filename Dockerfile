# FPGA ITCH Parser - Docker Build Environment
#
# Build:
#   docker build -t fpga-itch-parser .
#
# Run simulation:
#   docker run --rm -v $(pwd)/sim:/app/sim fpga-itch-parser make run
#
# Interactive shell:
#   docker run --rm -it -v $(pwd):/app fpga-itch-parser bash

FROM ubuntu:22.04

LABEL maintainer="your-email@example.com"
LABEL description="FPGA ITCH 5.0 Parser - Verilator Simulation Environment"

# Avoid interactive prompts
ENV DEBIAN_FRONTEND=noninteractive

# Install dependencies
RUN apt-get update && apt-get install -y \
    verilator \
    build-essential \
    git \
    perl \
    python3 \
    make \
    autoconf \
    g++ \
    flex \
    bison \
    ccache \
    libgoogle-perftools-dev \
    && rm -rf /var/lib/apt/lists/*

# Verify Verilator installation
RUN verilator --version

# Set working directory
WORKDIR /app

# Copy source files
COPY rtl/ rtl/
COPY tb/ tb/
COPY Makefile .

# Create simulation directory
RUN mkdir -p sim

# Default command
CMD ["make", "run"]
