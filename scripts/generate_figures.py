#!/usr/bin/env python3
"""
Generate all figures for fpga-itch5-parser project.
Creates publication-quality diagrams for README.
"""

import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.patches import FancyBboxPatch, Rectangle, Circle, Ellipse
import numpy as np
from pathlib import Path

# Set up professional style
plt.rcParams.update({
    'font.family': 'sans-serif',
    'font.sans-serif': ['Arial', 'Helvetica', 'DejaVu Sans'],
    'font.size': 11,
    'axes.titlesize': 14,
    'axes.titleweight': 'bold',
    'figure.facecolor': 'white',
    'axes.facecolor': 'white',
    'axes.edgecolor': '#333333',
    'axes.linewidth': 1.5,
    'grid.alpha': 0.3,
})

# Color palette
COLORS = {
    'primary': '#2E86AB',
    'secondary': '#A23B72',
    'accent': '#F18F01',
    'success': '#2E7D32',
    'dark': '#1B1B1E',
    'light': '#F5F5F5',
    'highlight': '#E94F37',
    'idle': '#78909C',
    'parsing': '#42A5F5',
    'output': '#66BB6A',
}


def create_architecture_diagram(output_path: str):
    """Create FPGA pipeline architecture diagram."""

    fig, ax = plt.subplots(figsize=(14, 8))
    ax.set_xlim(0, 14)
    ax.set_ylim(0, 8)
    ax.axis('off')

    # Title
    ax.text(7, 7.5, 'FPGA ITCH 5.0 Parser Pipeline Architecture',
            ha='center', va='center', fontsize=18, fontweight='bold', color=COLORS['dark'])

    # Pipeline stages
    stages = [
        ('10G NIC', 'RX MAC', '#1565C0', 0.8),
        ('Ethernet\nHeader', 'Parse', '#1976D2', 3.0),
        ('IP/UDP\nFilter', 'Validate', '#1E88E5', 5.2),
        ('MoldUDP64\nDecode', 'Sequence', '#2196F3', 7.4),
        ('ITCH\nParser', 'FSM', '#42A5F5', 9.6),
        ('Parsed\nOutput', 'Valid', '#66BB6A', 11.8),
    ]

    stage_y = 5
    stage_height = 1.8
    stage_width = 1.8

    for i, (name, sublabel, color, x) in enumerate(stages):
        # Main box
        box = FancyBboxPatch((x, stage_y - stage_height/2), stage_width, stage_height,
                             boxstyle="round,pad=0.05,rounding_size=0.15",
                             facecolor=color, edgecolor=COLORS['dark'], linewidth=2)
        ax.add_patch(box)

        # Labels
        ax.text(x + stage_width/2, stage_y + 0.3, name, ha='center', va='center',
                fontsize=11, fontweight='bold', color='white')
        ax.text(x + stage_width/2, stage_y - 0.4, sublabel, ha='center', va='center',
                fontsize=9, color='white', style='italic')

        # Arrow to next stage (except last)
        if i < len(stages) - 1:
            next_x = stages[i + 1][3]
            ax.annotate('', xy=(next_x - 0.1, stage_y), xytext=(x + stage_width + 0.1, stage_y),
                       arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=2))

    # Add byte stream below
    ax.text(7, 3.2, '1 byte/cycle throughput (line-rate processing)',
            ha='center', fontsize=11, style='italic', color='#666666')

    # Timing annotation
    ax.annotate('', xy=(0.8, 2.5), xytext=(11.8 + stage_width, 2.5),
               arrowprops=dict(arrowstyle='<->', color=COLORS['highlight'], lw=2))
    ax.text(7, 2.1, '43 cycles total latency (430 ns @ 100MHz)',
            ha='center', fontsize=12, fontweight='bold', color=COLORS['highlight'])

    # Output signals box
    output_y = 0.8
    outputs = ['add_order_valid', 'order_executed_valid', 'order_delete_valid']
    output_colors = ['#4CAF50', '#2196F3', '#FF9800']

    ax.text(7, output_y + 0.8, 'Parsed Message Outputs', ha='center',
            fontsize=12, fontweight='bold', color=COLORS['dark'])

    for i, (sig, color) in enumerate(zip(outputs, output_colors)):
        x = 3.5 + i * 3.5
        box = FancyBboxPatch((x, output_y - 0.2), 3, 0.5,
                             boxstyle="round,pad=0.02,rounding_size=0.1",
                             facecolor=color, edgecolor=COLORS['dark'], linewidth=1.5)
        ax.add_patch(box)
        ax.text(x + 1.5, output_y + 0.05, sig, ha='center', va='center',
                fontsize=9, fontweight='bold', color='white')

    plt.savefig(output_path, dpi=150, bbox_inches='tight', facecolor='white', edgecolor='none')
    plt.close()
    print(f"Created: {output_path}")


def create_fsm_diagram(output_path: str):
    """Create parser FSM state diagram with proper spacing."""

    fig, ax = plt.subplots(figsize=(12, 12))  # Increased height
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 12)  # Increased y range
    ax.axis('off')

    # Title
    ax.text(6, 11.3, 'ITCH Parser Finite State Machine',
            ha='center', va='center', fontsize=16, fontweight='bold', color=COLORS['dark'])

    # State definitions - moved up to give more space at bottom
    states = {
        'IDLE': (6, 9.5, COLORS['idle']),
        'READ_LEN_HI': (6, 7.8, COLORS['parsing']),
        'READ_LEN_LO': (6, 6.2, COLORS['parsing']),
        'READ_TYPE': (6, 4.6, COLORS['parsing']),
        'PARSE_ADD': (2.5, 2.8, '#4CAF50'),
        'PARSE_EXEC': (6, 2.8, '#2196F3'),
        'PARSE_DEL': (9.5, 2.8, '#FF9800'),
        'OUTPUT': (6, 1.2, COLORS['output']),
    }

    # Draw states
    for state, (x, y, color) in states.items():
        if state == 'IDLE':
            circle = Circle((x, y), 0.5, facecolor=color, edgecolor=COLORS['dark'], linewidth=2)
        else:
            circle = Ellipse((x, y), 1.8, 0.7, facecolor=color, edgecolor=COLORS['dark'], linewidth=2)
        ax.add_patch(circle)
        ax.text(x, y, state.replace('_', '\n'), ha='center', va='center',
                fontsize=9, fontweight='bold', color='white')

    # Draw arrows between states
    # IDLE -> READ_LEN_HI
    ax.annotate('', xy=(6, 8.15), xytext=(6, 9.0),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5))
    ax.text(6.3, 8.6, 'valid', fontsize=8, color='#555555')

    # READ_LEN_HI -> READ_LEN_LO
    ax.annotate('', xy=(6, 6.55), xytext=(6, 7.45),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5))

    # READ_LEN_LO -> READ_TYPE
    ax.annotate('', xy=(6, 4.95), xytext=(6, 5.85),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5))

    # READ_TYPE -> PARSE states (branching)
    ax.annotate('', xy=(2.5, 3.15), xytext=(5.1, 4.6),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5,
                              connectionstyle="arc3,rad=-0.2"))
    ax.text(3.3, 4.0, "'A'", fontsize=9, color='#555555',
            bbox=dict(boxstyle='round,pad=0.15', facecolor='white', edgecolor='none', alpha=0.8))

    ax.annotate('', xy=(6, 3.15), xytext=(6, 4.25),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5))
    ax.text(6.3, 3.7, "'E'", fontsize=9, color='#555555',
            bbox=dict(boxstyle='round,pad=0.15', facecolor='white', edgecolor='none', alpha=0.8))

    ax.annotate('', xy=(9.5, 3.15), xytext=(6.9, 4.6),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5,
                              connectionstyle="arc3,rad=0.2"))
    ax.text(8.5, 4.0, "'D'", fontsize=9, color='#555555',
            bbox=dict(boxstyle='round,pad=0.15', facecolor='white', edgecolor='none', alpha=0.8))

    # PARSE states -> OUTPUT
    ax.annotate('', xy=(5.1, 1.55), xytext=(2.5, 2.45),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5,
                              connectionstyle="arc3,rad=0.2"))
    ax.annotate('', xy=(6, 1.55), xytext=(6, 2.45),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5))
    ax.annotate('', xy=(6.9, 1.55), xytext=(9.5, 2.45),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5,
                              connectionstyle="arc3,rad=-0.2"))

    # OUTPUT -> IDLE (curved arrow on the right side)
    ax.annotate('', xy=(6.5, 9.5), xytext=(6.9, 1.2),
               arrowprops=dict(arrowstyle='->', color=COLORS['dark'], lw=1.5,
                              connectionstyle="arc3,rad=-0.5"))

    # Legend on the right
    legend_items = [
        (COLORS['idle'], 'Idle State'),
        (COLORS['parsing'], 'Header Parsing'),
        ('#4CAF50', 'Add Order (36B)'),
        ('#2196F3', 'Order Executed (31B)'),
        ('#FF9800', 'Order Delete (19B)'),
        (COLORS['output'], 'Output Valid'),
    ]

    for i, (color, label) in enumerate(legend_items):
        x = 10.5
        y = 9.5 - i * 0.6
        circle = Circle((x, y), 0.2, facecolor=color, edgecolor=COLORS['dark'], linewidth=1)
        ax.add_patch(circle)
        ax.text(x + 0.4, y, label, fontsize=10, va='center')

    plt.savefig(output_path, dpi=150, bbox_inches='tight', facecolor='white', edgecolor='none')
    plt.close()
    print(f"Created: {output_path}")


def create_waveform_diagram(output_path: str):
    """Create digital waveform timing diagram."""

    fig, ax = plt.subplots(figsize=(14, 8))
    ax.set_xlim(0, 100)
    ax.set_ylim(0, 12)
    ax.axis('off')

    # Title
    ax.text(50, 11.5, 'ITCH Parser Timing Diagram (Add Order Message)',
            ha='center', va='center', fontsize=16, fontweight='bold', color=COLORS['dark'])

    # Signal definitions
    signals = [
        ('clk', 10, 'clock'),
        ('rst_n', 9, 'high'),
        ('s_axis_tvalid', 8, 'data'),
        ('s_axis_tdata[7:0]', 7, 'data'),
        ('state[3:0]', 6, 'state'),
        ('byte_count[5:0]', 5, 'counter'),
        ('add_order_valid', 4, 'pulse'),
        ('msg_count', 3, 'counter'),
    ]

    # Draw signal labels
    for name, y, _ in signals:
        ax.text(8, y, name, ha='right', va='center', fontsize=10, fontweight='bold',
                fontfamily='monospace')

    # Time markers
    time_start = 12
    time_end = 95
    time_span = time_end - time_start
    num_cycles = 50

    # Draw time axis
    ax.plot([time_start, time_end], [2, 2], 'k-', lw=1)
    for i in range(0, num_cycles + 1, 5):
        x = time_start + (i / num_cycles) * time_span
        ax.plot([x, x], [1.9, 2.1], 'k-', lw=1)
        ax.text(x, 1.5, str(i), ha='center', fontsize=8)

    ax.text(50, 1, 'Clock Cycles', ha='center', fontsize=10, fontweight='bold')

    # Draw clock signal
    clk_y = 10
    for i in range(num_cycles):
        x = time_start + (i / num_cycles) * time_span
        next_x = time_start + ((i + 1) / num_cycles) * time_span
        mid_x = (x + next_x) / 2

        # Rising edge
        ax.plot([x, x], [clk_y - 0.3, clk_y + 0.3], 'b-', lw=1.5)
        ax.plot([x, mid_x], [clk_y + 0.3, clk_y + 0.3], 'b-', lw=1.5)
        # Falling edge
        ax.plot([mid_x, mid_x], [clk_y + 0.3, clk_y - 0.3], 'b-', lw=1.5)
        ax.plot([mid_x, next_x], [clk_y - 0.3, clk_y - 0.3], 'b-', lw=1.5)

    # Reset signal (high after cycle 2)
    rst_y = 9
    ax.plot([time_start, time_start + (2/num_cycles) * time_span], [rst_y - 0.3, rst_y - 0.3], 'r-', lw=2)
    ax.plot([time_start + (2/num_cycles) * time_span] * 2, [rst_y - 0.3, rst_y + 0.3], 'r-', lw=2)
    ax.plot([time_start + (2/num_cycles) * time_span, time_end], [rst_y + 0.3, rst_y + 0.3], 'g-', lw=2)

    # tvalid signal (high during message transfer)
    tvalid_y = 8
    msg_start = 5
    msg_end = 43
    ax.plot([time_start, time_start + (msg_start/num_cycles) * time_span], [tvalid_y - 0.3, tvalid_y - 0.3], '-', color='#888', lw=2)
    ax.plot([time_start + (msg_start/num_cycles) * time_span] * 2, [tvalid_y - 0.3, tvalid_y + 0.3], 'g-', lw=2)
    ax.plot([time_start + (msg_start/num_cycles) * time_span, time_start + (msg_end/num_cycles) * time_span],
            [tvalid_y + 0.3, tvalid_y + 0.3], 'g-', lw=2)
    ax.plot([time_start + (msg_end/num_cycles) * time_span] * 2, [tvalid_y + 0.3, tvalid_y - 0.3], '-', color='#888', lw=2)
    ax.plot([time_start + (msg_end/num_cycles) * time_span, time_end], [tvalid_y - 0.3, tvalid_y - 0.3], '-', color='#888', lw=2)

    # tdata signal (show data values)
    tdata_y = 7
    data_phases = [
        (5, 7, '00 24', '#E3F2FD'),  # Length
        (7, 8, '41', '#BBDEFB'),     # Type 'A'
        (8, 44, 'Payload...', '#90CAF9'),  # Data
    ]

    ax.plot([time_start, time_start + (5/num_cycles) * time_span], [tdata_y, tdata_y], '-', color='#888', lw=2)
    for start, end, label, color in data_phases:
        x1 = time_start + (start/num_cycles) * time_span
        x2 = time_start + (end/num_cycles) * time_span
        rect = Rectangle((x1, tdata_y - 0.35), x2 - x1, 0.7, facecolor=color,
                         edgecolor=COLORS['dark'], linewidth=1.5)
        ax.add_patch(rect)
        ax.text((x1 + x2) / 2, tdata_y, label, ha='center', va='center', fontsize=8)

    # State signal
    state_y = 6
    state_phases = [
        (0, 5, 'IDLE', COLORS['idle']),
        (5, 6, 'LEN_HI', COLORS['parsing']),
        (6, 7, 'LEN_LO', COLORS['parsing']),
        (7, 8, 'TYPE', COLORS['parsing']),
        (8, 43, 'PARSE_ADD', '#4CAF50'),
        (43, 44, 'OUTPUT', COLORS['output']),
        (44, 50, 'IDLE', COLORS['idle']),
    ]

    for start, end, label, color in state_phases:
        x1 = time_start + (start/num_cycles) * time_span
        x2 = time_start + (end/num_cycles) * time_span
        rect = Rectangle((x1, state_y - 0.35), x2 - x1, 0.7, facecolor=color,
                         edgecolor=COLORS['dark'], linewidth=1.5)
        ax.add_patch(rect)
        if end - start > 3:
            ax.text((x1 + x2) / 2, state_y, label, ha='center', va='center', fontsize=7, color='white', fontweight='bold')

    # Byte counter
    counter_y = 5
    ax.plot([time_start, time_start + (8/num_cycles) * time_span], [counter_y, counter_y], '-', color='#888', lw=2)
    for i in range(35):
        x1 = time_start + ((8 + i)/num_cycles) * time_span
        x2 = time_start + ((9 + i)/num_cycles) * time_span
        rect = Rectangle((x1, counter_y - 0.25), x2 - x1, 0.5, facecolor='#FFF3E0',
                         edgecolor='#FF9800', linewidth=1)
        ax.add_patch(rect)
    ax.text(time_start + (25/num_cycles) * time_span, counter_y, '0→35', ha='center', va='center', fontsize=8)

    # add_order_valid pulse
    valid_y = 4
    ax.plot([time_start, time_start + (43/num_cycles) * time_span], [valid_y - 0.3, valid_y - 0.3], '-', color='#888', lw=2)
    ax.plot([time_start + (43/num_cycles) * time_span] * 2, [valid_y - 0.3, valid_y + 0.3], 'g-', lw=2)
    ax.plot([time_start + (43/num_cycles) * time_span, time_start + (44/num_cycles) * time_span],
            [valid_y + 0.3, valid_y + 0.3], 'g-', lw=2)
    ax.plot([time_start + (44/num_cycles) * time_span] * 2, [valid_y + 0.3, valid_y - 0.3], '-', color='#888', lw=2)
    ax.plot([time_start + (44/num_cycles) * time_span, time_end], [valid_y - 0.3, valid_y - 0.3], '-', color='#888', lw=2)

    # Annotation for latency
    latency_x = time_start + (43/num_cycles) * time_span
    ax.annotate('', xy=(latency_x, 10.8), xytext=(time_start + (5/num_cycles) * time_span, 10.8),
               arrowprops=dict(arrowstyle='<->', color=COLORS['highlight'], lw=2))
    ax.text((time_start + (5/num_cycles) * time_span + latency_x) / 2, 11.1,
            '38 cycles parse latency', ha='center', fontsize=10, fontweight='bold', color=COLORS['highlight'])

    # msg_count
    msg_y = 3
    ax.plot([time_start, time_start + (44/num_cycles) * time_span], [msg_y, msg_y], '-', color='#888', lw=2)
    rect = Rectangle((time_start, msg_y - 0.25), (44/num_cycles) * time_span, 0.5,
                     facecolor='#E8F5E9', edgecolor='#4CAF50', linewidth=1)
    ax.add_patch(rect)
    ax.text(time_start + (22/num_cycles) * time_span, msg_y, '0', ha='center', va='center', fontsize=9)

    rect = Rectangle((time_start + (44/num_cycles) * time_span, msg_y - 0.25),
                     time_end - time_start - (44/num_cycles) * time_span, 0.5,
                     facecolor='#C8E6C9', edgecolor='#4CAF50', linewidth=1)
    ax.add_patch(rect)
    ax.text(time_start + (47/num_cycles) * time_span + (time_end - time_start - (44/num_cycles) * time_span)/2,
            msg_y, '1', ha='center', va='center', fontsize=9)

    plt.savefig(output_path, dpi=150, bbox_inches='tight', facecolor='white', edgecolor='none')
    plt.close()
    print(f"Created: {output_path}")


def create_message_format_diagram(output_path: str):
    """Create ITCH Add Order message format diagram."""

    fig, ax = plt.subplots(figsize=(14, 6))
    ax.set_xlim(0, 14)
    ax.set_ylim(0, 6)
    ax.axis('off')

    # Title
    ax.text(7, 5.5, 'ITCH 5.0 Add Order Message Format (36 bytes)',
            ha='center', va='center', fontsize=16, fontweight='bold', color=COLORS['dark'])

    # Field definitions
    fields = [
        ('Type', 1, '#E91E63'),
        ('Stock\nLocate', 2, '#9C27B0'),
        ('Track\nNum', 2, '#673AB7'),
        ('Timestamp', 6, '#3F51B5'),
        ('Order Ref', 8, '#2196F3'),
        ('B/S', 1, '#00BCD4'),
        ('Shares', 4, '#009688'),
        ('Stock', 8, '#4CAF50'),
        ('Price', 4, '#8BC34A'),
    ]

    # Calculate positions
    x_start = 0.5
    y = 3.5
    height = 1.2
    total_bytes = sum(f[1] for f in fields)
    scale = 13 / total_bytes

    x = x_start
    for name, size, color in fields:
        width = size * scale
        rect = FancyBboxPatch((x, y - height/2), width - 0.05, height,
                              boxstyle="round,pad=0.02,rounding_size=0.08",
                              facecolor=color, edgecolor='white', linewidth=2)
        ax.add_patch(rect)

        # Field name
        ax.text(x + width/2, y + 0.15, name, ha='center', va='center',
                fontsize=9, fontweight='bold', color='white')

        # Size label
        ax.text(x + width/2, y - 0.35, f'{size}B', ha='center', va='center',
                fontsize=8, color='white')

        x += width

    # Byte offset ruler
    ruler_y = 2
    ax.plot([x_start, x_start + 13], [ruler_y, ruler_y], 'k-', lw=1)

    offsets = [0, 1, 3, 5, 11, 19, 20, 24, 32, 36]
    x = x_start
    for i, (_, size, _) in enumerate(fields):
        ax.plot([x, x], [ruler_y - 0.1, ruler_y + 0.1], 'k-', lw=1)
        ax.text(x, ruler_y - 0.3, str(offsets[i]), ha='center', fontsize=8)
        x += size * scale

    ax.plot([x, x], [ruler_y - 0.1, ruler_y + 0.1], 'k-', lw=1)
    ax.text(x, ruler_y - 0.3, '36', ha='center', fontsize=8)
    ax.text(7, ruler_y - 0.7, 'Byte Offset', ha='center', fontsize=10, fontweight='bold')

    # Field descriptions
    desc_y = 1
    descriptions = [
        "'A' (0x41) - Add Order",
        "Stock locate code",
        "Internal tracking",
        "Nanoseconds since midnight",
        "Unique order identifier",
        "Buy='B' / Sell='S'",
        "Number of shares",
        "Symbol (right-padded)",
        "Price (4 decimals)",
    ]

    ax.text(0.5, desc_y, 'Fields:', fontsize=10, fontweight='bold')
    for i, desc in enumerate(descriptions):
        col = i // 3
        row = i % 3
        ax.text(1 + col * 4.5, desc_y - 0.35 - row * 0.35, f'• {desc}', fontsize=8)

    plt.savefig(output_path, dpi=150, bbox_inches='tight', facecolor='white', edgecolor='none')
    plt.close()
    print(f"Created: {output_path}")


def create_latency_comparison(output_path: str):
    """Create latency comparison bar chart."""

    fig, ax = plt.subplots(figsize=(12, 6))

    approaches = ['Kernel\nStack', 'DPDK\n(User)', 'DPDK+\nOptimized',
                  'FPGA\n(This)', 'FPGA\n(64-bit)', 'ASIC']
    latencies = [30000, 3000, 750, 430, 150, 50]
    colors = ['#9E9E9E', '#9E9E9E', '#9E9E9E', COLORS['highlight'], '#9E9E9E', '#9E9E9E']

    bars = ax.bar(approaches, latencies, color=colors, edgecolor='white', linewidth=2)

    ax.set_yscale('log')
    ax.set_ylabel('Latency (nanoseconds, log scale)', fontsize=12, fontweight='bold')
    ax.set_xlabel('Implementation Approach', fontsize=12, fontweight='bold')
    ax.set_title('Wire-to-Logic Latency Comparison', fontsize=14, fontweight='bold', pad=15)

    # Add value labels
    for bar, val in zip(bars, latencies):
        height = bar.get_height()
        if val >= 1000:
            label = f'{val/1000:.1f} μs'
        else:
            label = f'{val} ns'
        ax.annotate(label, xy=(bar.get_x() + bar.get_width()/2, height),
                   xytext=(0, 5), textcoords='offset points',
                   ha='center', va='bottom', fontsize=11, fontweight='bold')

    ax.set_ylim(10, 100000)
    ax.grid(True, alpha=0.3, axis='y')
    ax.set_axisbelow(True)

    # Add annotation for this project
    ax.annotate('This Project\n430 ns @ 100MHz\nZero Jitter',
               xy=(3, 430), xytext=(4.5, 2000),
               fontsize=10, fontweight='bold', color=COLORS['highlight'],
               arrowprops=dict(arrowstyle='->', color=COLORS['highlight'], lw=2))

    plt.tight_layout()
    plt.savefig(output_path, dpi=150, bbox_inches='tight', facecolor='white', edgecolor='none')
    plt.close()
    print(f"Created: {output_path}")


def main():
    docs_dir = Path(__file__).parent.parent / 'docs'
    docs_dir.mkdir(exist_ok=True)

    print("Generating figures for fpga-itch5-parser...")
    print("=" * 50)

    create_architecture_diagram(docs_dir / 'architecture_diagram.png')
    create_fsm_diagram(docs_dir / 'fsm_diagram.png')
    create_waveform_diagram(docs_dir / 'waveform_example.png')
    create_message_format_diagram(docs_dir / 'message_format.png')
    create_latency_comparison(docs_dir / 'latency_comparison.png')

    print("=" * 50)
    print("All figures generated successfully!")


if __name__ == "__main__":
    main()
