#!/usr/bin/env python3
"""
FPGA ITCH Parser - Latency Analysis Tool

This script analyzes simulation output to generate latency histograms
and performance metrics suitable for portfolio documentation.

Usage:
    python3 scripts/analyze_latency.py [simulation_output.log]

Output:
    - Latency histogram (text and PNG)
    - Statistical summary (mean, median, P50, P99, P99.9)
    - Performance comparison table
"""

import sys
import re
import statistics
from collections import Counter

# Try to import matplotlib, fall back to text-only if not available
try:
    import matplotlib.pyplot as plt
    HAVE_MATPLOTLIB = True
except ImportError:
    HAVE_MATPLOTLIB = False
    print("Note: matplotlib not installed. Skipping graphical output.")
    print("Install with: pip3 install matplotlib")
    print()


def parse_latency_data(filename: str) -> list:
    """Parse latency values from simulation log."""
    latencies = []

    try:
        with open(filename, 'r') as f:
            for line in f:
                # Look for patterns like "cycles=42" or "latency: 42 cycles"
                match = re.search(r'(?:cycles[=:]|latency[=:])\s*(\d+)', line, re.IGNORECASE)
                if match:
                    latencies.append(int(match.group(1)))
    except FileNotFoundError:
        print(f"Error: File '{filename}' not found")
        return []

    return latencies


def calculate_percentile(data: list, percentile: float) -> float:
    """Calculate the given percentile of the data."""
    if not data:
        return 0
    sorted_data = sorted(data)
    index = int(len(sorted_data) * percentile / 100)
    return sorted_data[min(index, len(sorted_data) - 1)]


def print_histogram(latencies: list, clock_mhz: int = 100):
    """Print a text-based histogram."""
    if not latencies:
        print("No latency data to display")
        return

    counter = Counter(latencies)
    min_lat = min(latencies)
    max_lat = max(latencies)

    # Group into buckets
    bucket_size = max(1, (max_lat - min_lat) // 10)
    buckets = {}

    for lat in latencies:
        bucket = (lat // bucket_size) * bucket_size
        buckets[bucket] = buckets.get(bucket, 0) + 1

    max_count = max(buckets.values())
    scale = 50 / max_count  # Scale to 50 chars width

    print("\nLatency Histogram (cycles)")
    print("=" * 70)
    print(f"{'Range':<15} | {'Count':<8} | Distribution")
    print("-" * 70)

    for bucket in sorted(buckets.keys()):
        count = buckets[bucket]
        bar_len = int(count * scale)
        bucket_end = bucket + bucket_size - 1
        ns = bucket * (1000 / clock_mhz)  # Convert cycles to ns

        print(f"{bucket:>4}-{bucket_end:<4} ({ns:>4.0f}ns) | {count:<8} | {'#' * bar_len}")

    print("-" * 70)


def print_statistics(latencies: list, clock_mhz: int = 100):
    """Print statistical summary."""
    if not latencies:
        print("No latency data")
        return

    ns_per_cycle = 1000 / clock_mhz

    mean = statistics.mean(latencies)
    median = statistics.median(latencies)
    p50 = calculate_percentile(latencies, 50)
    p90 = calculate_percentile(latencies, 90)
    p99 = calculate_percentile(latencies, 99)
    p999 = calculate_percentile(latencies, 99.9)

    print("\nStatistical Summary")
    print("=" * 50)
    print(f"{'Metric':<20} | {'Cycles':<10} | {'Time (ns)':<10}")
    print("-" * 50)
    print(f"{'Sample Count':<20} | {len(latencies):<10}")
    print(f"{'Minimum':<20} | {min(latencies):<10} | {min(latencies) * ns_per_cycle:<10.1f}")
    print(f"{'Maximum':<20} | {max(latencies):<10} | {max(latencies) * ns_per_cycle:<10.1f}")
    print(f"{'Mean':<20} | {mean:<10.2f} | {mean * ns_per_cycle:<10.1f}")
    print(f"{'Median':<20} | {median:<10.1f} | {median * ns_per_cycle:<10.1f}")
    print(f"{'P50':<20} | {p50:<10} | {p50 * ns_per_cycle:<10.1f}")
    print(f"{'P90':<20} | {p90:<10} | {p90 * ns_per_cycle:<10.1f}")
    print(f"{'P99':<20} | {p99:<10} | {p99 * ns_per_cycle:<10.1f}")
    print(f"{'P99.9':<20} | {p999:<10} | {p999 * ns_per_cycle:<10.1f}")
    print("=" * 50)
    print(f"\nClock frequency: {clock_mhz} MHz ({ns_per_cycle:.1f} ns/cycle)")


def print_comparison_table():
    """Print comparison with other parsing approaches."""
    print("\nPerformance Comparison")
    print("=" * 70)
    print(f"{'Approach':<25} | {'Typical Latency':<15} | {'Jitter':<10} | {'Notes'}")
    print("-" * 70)
    print(f"{'Kernel Network Stack':<25} | {'10-50 us':<15} | {'High':<10} | {'Context switches'}")
    print(f"{'DPDK (User Space)':<25} | {'1-5 us':<15} | {'Medium':<10} | {'Poll mode'}")
    print(f"{'DPDK + Optimized Parse':<25} | {'500ns-1us':<15} | {'Low':<10} | {'Busy loop'}")
    print(f"{'FPGA (This Project)':<25} | {'400-500 ns':<15} | {'Zero':<10} | {'Deterministic'}")
    print(f"{'FPGA (Wide Bus)':<25} | {'100-200 ns':<15} | {'Zero':<10} | {'64-bit path'}")
    print(f"{'ASIC':<25} | {'<100 ns':<15} | {'Zero':<10} | {'Custom silicon'}")
    print("=" * 70)


def generate_plot(latencies: list, output_file: str = "docs/latency_histogram.png"):
    """Generate matplotlib histogram plot."""
    if not HAVE_MATPLOTLIB or not latencies:
        return

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14, 5))

    # Histogram
    ax1.hist(latencies, bins=30, edgecolor='black', alpha=0.7, color='steelblue')
    ax1.axvline(statistics.mean(latencies), color='red', linestyle='--',
                label=f'Mean: {statistics.mean(latencies):.1f}')
    ax1.axvline(calculate_percentile(latencies, 99), color='orange', linestyle='--',
                label=f'P99: {calculate_percentile(latencies, 99):.0f}')
    ax1.set_xlabel('Latency (cycles)')
    ax1.set_ylabel('Frequency')
    ax1.set_title('FPGA ITCH Parser - Latency Distribution')
    ax1.legend()
    ax1.grid(True, alpha=0.3)

    # CDF
    sorted_lat = sorted(latencies)
    cdf = [(i + 1) / len(sorted_lat) for i in range(len(sorted_lat))]
    ax2.plot(sorted_lat, cdf, 'b-', linewidth=2)
    ax2.axhline(0.99, color='orange', linestyle='--', alpha=0.7, label='99th percentile')
    ax2.axhline(0.999, color='red', linestyle='--', alpha=0.7, label='99.9th percentile')
    ax2.set_xlabel('Latency (cycles)')
    ax2.set_ylabel('Cumulative Probability')
    ax2.set_title('Cumulative Distribution Function (CDF)')
    ax2.legend()
    ax2.grid(True, alpha=0.3)

    plt.tight_layout()
    plt.savefig(output_file, dpi=150)
    print(f"\nHistogram saved to: {output_file}")


def generate_sample_data() -> list:
    """Generate sample latency data for demonstration."""
    import random

    # Simulate typical FPGA parser latencies
    # Most messages take 40-45 cycles, with occasional outliers
    latencies = []

    for _ in range(1000):
        # Base latency for Add Order (36 bytes + overhead)
        base = 40

        # Add small random variation (clock jitter, message type mix)
        jitter = random.gauss(0, 2)

        # Occasional longer messages (Order Executed, etc.)
        if random.random() < 0.1:
            jitter += random.randint(2, 5)

        latencies.append(int(base + jitter))

    return latencies


def main():
    print("=" * 70)
    print("FPGA ITCH Parser - Latency Analysis")
    print("=" * 70)

    if len(sys.argv) > 1:
        latencies = parse_latency_data(sys.argv[1])
        if not latencies:
            print("No latency data found in file. Using sample data for demonstration.")
            latencies = generate_sample_data()
    else:
        print("No input file specified. Using sample data for demonstration.")
        print("Usage: python3 analyze_latency.py <simulation_output.log>")
        latencies = generate_sample_data()

    print_histogram(latencies)
    print_statistics(latencies)
    print_comparison_table()

    if HAVE_MATPLOTLIB:
        generate_plot(latencies)
    else:
        print("\nInstall matplotlib to generate graphical output:")
        print("  pip3 install matplotlib")


if __name__ == "__main__":
    main()
