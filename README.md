# FPGA-Based LZW Compression and Decompression

A hardware implementation of the Lempel-Ziv-Welch (LZW) lossless data compression and decompression algorithm using Verilog HDL on the Digilent Basys 3 FPGA.

![Verilog](https://img.shields.io/badge/HDL-Verilog-blue)
![FPGA](https://img.shields.io/badge/FPGA-Basys%203-orange)
![Vivado](https://img.shields.io/badge/Tool-Xilinx%20Vivado-green)
![Clock](https://img.shields.io/badge/Clock-100%20MHz-purple)

## Overview

This project implements LZW compression and decompression in hardware using Register Transfer Level (RTL) design, finite-state machines (FSMs), dynamic dictionaries and distributed LUTRAM.

The encoder compresses an input string stored in an on-chip ROM. The decoder independently reconstructs the dictionary from the compressed code stream and supports interactive code lookup using the FPGA's switches, LEDs and seven-segment display.

## Features

- Hardware-based lossless compression and dictionary reconstruction
- Fixed-width 9-bit LZW codes
- 512-entry dictionary capacity: 256 implicit single-byte entries and 256 dynamic entries
- Distributed LUTRAM-based dictionary memory
- Automatic encoding on power-up or reset release
- Interactive decoder lookup using FPGA switches
- Automatic playback of compressed codes and decoded characters
- FSM-based encoder and decoder control

## Hardware and Tools

| Component | Specification |
|---|---|
| Development board | Digilent Basys 3 |
| FPGA | Xilinx Artix-7 XC7A35T |
| HDL | Verilog |
| Development tool | Xilinx Vivado |
| Clock frequency | 100 MHz |
| Dictionary capacity | 512 entries |
| Code width | 9 bits |
| Input ROM capacity | 32 characters |
| Output interface | LEDs and four-digit seven-segment display |

## System Architecture

```text
Input String ROM
       |
       v
   LZW Encoder <--> Dynamic Dictionary
       |
       v
Compressed Code Buffer
       |
       v
   LZW Decoder <--> Reconstructed Dictionary
       |
       v
Seven-Segment Display and LEDs
```

The encoder identifies repeated patterns and assigns dictionary codes to them. The compressed stream is stored in an on-chip buffer, from which the decoder reconstructs the dictionary without accessing the encoder's dictionary memory.

## RTL Modules

| File | Description |
|---|---|
| `basys3_top.v` | Integrates the ROM, encoder, decoder, code buffer and board interface |
| `encoder.v` | Performs LZW compression using FSM-based control |
| `decoder.v` | Reconstructs the dictionary and recovers characters using stack-based traversal |
| `dictionary.v` | Manages dynamic dictionary search and insertion |
| `Basys3_Master.xdc` | Defines FPGA pin assignments and clock constraints |

## Repository Structure

```text
FPGA-LZW-Compression/
├── src/
│   ├── basys3_top.v
│   ├── encoder.v
│   ├── decoder.v
│   └── dictionary.v
├── constraints/
│   └── Basys3_Master.xdc
├── docs/
│   └── Project_Report.pdf
├── .gitignore
└── README.md
```

## FPGA Board Controls

| Switch / LED | Function |
|---|---|
| SW15 | Mode selection: 0 = Encoder, 1 = Decoder |
| SW14 | Active-high reset |
| SW8–SW0 | 9-bit decoder lookup code |
| LED15 | Encoder completion indicator in encoder mode |
| LED14 | Decoder ready indicator in decoder mode |
| LED13–LED10 | Compressed code count modulo 16 |
| LED9–LED0 | Final dictionary size |
| Seven-segment display | Compressed codes or decoded characters |

## Experimental Results

### Default Input

```text
TOBEORNOTTOBE
```

### Compressed Output

```text
84, 79, 66, 69, 79, 82, 78, 79, 84, 256, 258
```

### Compression Performance

| Metric | Result |
|---|---:|
| Original characters | 13 |
| Compressed codes | 11 |
| Original data size | 104 bits |
| Compressed data size | 99 bits |
| Final dictionary size | 266 entries |
| Bit reduction | 4.81% |

The original input contains 13 characters of 8 bits each. The compressed stream contains 11 codes of 9 bits each, resulting in a 4.81% reduction for this test input. This comparison excludes hardware resource overhead.

### Decoder Lookup Results

| Lookup code | Decoded output |
|---:|---|
| 84 | T |
| 256 | TO |
| 257 | OB |
| 258 | BE |
| 264 | TT |
| 265 | TOB |
| 266 | Invalid code |

Multi-character dictionary entries are displayed sequentially, with a 1.5-second step period including a 0.2-second blank interval.

## How to Run

1. Clone the repository:

   ```bash
   git clone https://github.com/chandinishaik07/FPGA-LZW-Compression.git
   ```

2. Open Vivado and create a new RTL project.
3. Select the Basys 3 board or the `xc7a35tcpg236-1` FPGA part.
4. Add the four Verilog source files from `src/`.
5. Add the XDC constraints file from `constraints/`.
6. Set `basys3_lzw_top` as the top-level module.
7. Run synthesis and implementation.
8. Generate the bitstream.
9. Connect the Basys 3 board via USB and program the device using Hardware Manager.

### Operating the Hardware

- Set SW14 to 1 and then 0 to reset and restart the system.
- Set SW15 to 0 to observe compressed codes.
- Set SW15 to 1 to enter decoder lookup mode.
- Use SW8–SW0 to enter a dictionary code in binary.
- Observe the corresponding characters on the seven-segment display.

## Video Demonstration

Watch the physical FPGA implementation, compression process and interactive decoder operation.

[Watch Project Demonstration](https://drive.google.com/file/d/1fsrOhL65WOr9nUhELrBwDd6F2i8doVvS/view?usp=sharing)

## Project Report

The report covers the system architecture, dictionary representation, FSM design, hardware implementation and experimental results.

[View Project Report](docs/LZW_Compression_Report.pdf)

## Limitations

- Fixed 9-bit codes with a maximum of 512 dictionary entries.
- Input is supplied through an on-chip ROM with a 32-character capacity.
- Seven-segment displays have limited character representation.
- The decoder demonstration provides interactive dictionary lookup rather than an external decompressed byte stream.
- Compression efficiency depends on input length and pattern repetition.

## Future Improvements

- UART-based external text input and output.
- Variable-width LZW encoding and larger dictionary capacity.
- Support for larger input data streams.
- Hardware resource utilization and throughput benchmarking.

## Contributors

- Shaik Chandini
- Kallam Chinmaye Naga Purnima
- Munugoti Harshitha Bhavana

Department of Computer Science and Engineering  
SRM University AP

Developed as part of the Computer Organization and Architecture (COA) course project.

## References

- T. A. Welch, [A Technique for High-Performance Data Compression](https://doi.org/10.1109/MC.1984.1659158), IEEE Computer, 1984.
- [Digilent Basys 3 FPGA Reference Manual](https://digilent.com/reference/programmable-logic/basys-3/reference-manual)
- [AMD Vivado Design Suite Documentation](https://docs.amd.com/)
- [LZW Verilog Reference Project](https://github.com/arshadri/lzw_verilog)
