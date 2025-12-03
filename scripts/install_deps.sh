#!/bin/bash
#============================================================================
# FPGA ITCH Parser - Dependency Installation Script
#============================================================================
# This script installs the required dependencies for building and simulating
# the ITCH parser project.
#
# Supported platforms:
#   - macOS (via Homebrew)
#   - Ubuntu/Debian (via apt)
#   - Fedora/RHEL (via dnf)
#============================================================================

set -e

echo "============================================"
echo "FPGA ITCH Parser - Dependency Installation"
echo "============================================"

# Detect OS
if [[ "$OSTYPE" == "darwin"* ]]; then
    OS="macos"
elif [[ -f /etc/debian_version ]]; then
    OS="debian"
elif [[ -f /etc/fedora-release ]]; then
    OS="fedora"
else
    echo "Unsupported operating system"
    echo "Please install manually:"
    echo "  - Verilator 4.0+"
    echo "  - GTKWave"
    echo "  - GCC/Clang with C++17 support"
    exit 1
fi

echo "Detected OS: $OS"
echo ""

case $OS in
    macos)
        echo "Installing dependencies via Homebrew..."

        # Check for Homebrew
        if ! command -v brew &> /dev/null; then
            echo "Homebrew not found. Installing..."
            /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        fi

        # Install Verilator
        echo "Installing Verilator..."
        brew install verilator

        # Install GTKWave
        echo "Installing GTKWave..."
        brew install --cask gtkwave || brew install gtkwave || {
            echo "GTKWave installation via brew failed."
            echo "Please install manually from: http://gtkwave.sourceforge.net/"
        }

        # Verify
        echo ""
        echo "Verifying installation..."
        verilator --version
        ;;

    debian)
        echo "Installing dependencies via apt..."

        sudo apt-get update
        sudo apt-get install -y \
            verilator \
            gtkwave \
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
            numactl \
            perl-doc

        # Check Verilator version (Ubuntu packages can be old)
        VER=$(verilator --version | grep -oP 'Verilator \K[0-9]+')
        if [[ "$VER" -lt 4 ]]; then
            echo ""
            echo "WARNING: System Verilator is version $VER (need 4.0+)"
            echo "Consider building from source:"
            echo "  git clone https://github.com/verilator/verilator"
            echo "  cd verilator && autoconf && ./configure && make -j\$(nproc)"
            echo "  sudo make install"
        fi
        ;;

    fedora)
        echo "Installing dependencies via dnf..."

        sudo dnf install -y \
            verilator \
            gtkwave \
            gcc-c++ \
            make \
            perl \
            python3
        ;;
esac

echo ""
echo "============================================"
echo "Installation Complete"
echo "============================================"
echo ""
echo "Verify your installation:"
echo "  verilator --version"
echo "  gtkwave --version"
echo ""
echo "Build the project:"
echo "  make"
echo ""
echo "Run simulation:"
echo "  make run"
echo ""
echo "View waveforms:"
echo "  make waves"
echo "============================================"
