# 🔬 Scan-Based LBIST with Controllable Switching Activity

<p align="center">

**A VHDL-based Scan LBIST architecture for a simplified MIPS32 processor, featuring LFSR-based pseudo-random pattern generation and programmable switching-activity control.**

<br>

<img src="https://img.shields.io/badge/Domain-DFT-blue?style=for-the-badge" />
<img src="https://img.shields.io/badge/Architecture-LBIST-red?style=for-the-badge" />
<img src="https://img.shields.io/badge/HDL-VHDL-orange?style=for-the-badge&logo=vhdl" />
<img src="https://img.shields.io/badge/PRPG-LFSR-purple?style=for-the-badge" />
<img src="https://img.shields.io/badge/Design-MIPS32-green?style=for-the-badge" />

</p>

---

## 📌 Overview

Built-In Self-Test (BIST) enables a digital circuit to test itself using on-chip test-pattern generation and response evaluation.

However, conventional scan-based LBIST can introduce **high switching activity during scan shifting**, potentially increasing dynamic power consumption during testing.

This project implements a **Scan-Based Logic Built-In Self-Test (LBIST)** architecture for a simplified MIPS32 processor, incorporating a controllable switching-activity mechanism.

The architecture combines an LFSR-based Pseudo-Random Pattern Generator (PRPG), a phase shifter, and a toggle controller to regulate test-pattern selection during scan operations.

The primary objective is to reduce unnecessary switching activity while maintaining the intended test-generation process.

---

## ⭐ Key Features

| Feature | Description |
|---|---|
| 🔬 **Scan-Based LBIST** | Self-test architecture for a simplified MIPS32 design |
| 🔢 **PRPG** | LFSR-based pseudo-random pattern generation |
| 🔀 **Phase Shifter** | Distributes PRPG patterns across scan chains |
| ⚡ **Toggle Control** | Controls switching activity during scan shifting |
| 🔄 **Selection LFSR** | Generates values for controlled pattern selection |
| 🎚️ **Programmable Threshold** | Configurable threshold from 0–256 |
| 🧩 **Modular RTL Design** | Separate VHDL modules for LBIST functionality |
| 📊 **Test Configuration** | 1219-bit scan length with 8 test patterns |

---

## 🏗️ LBIST Architecture

The proposed architecture consists of multiple functional blocks working together to generate and control scan-test patterns.

```text
             ┌───────────────────┐
             │    LBIST Control  │
             └─────────┬─────────┘
                       │
                       ▼
             ┌───────────────────┐
             │       PRPG        │
             │    LFSR-Based     │
             └─────────┬─────────┘
                       │
                       ▼
             ┌───────────────────┐
             │   Phase Shifter   │
             └─────────┬─────────┘
                       │
                       ▼
             ┌───────────────────┐
             │  Toggle Controller│◄──── Selection LFSR
             └─────────┬─────────┘
                       │
                       ▼
             ┌───────────────────┐
             │    Scan Chains    │
             │   (MIPS32 CUT)    │
             └───────────────────┘
```

The toggle controller uses a programmable threshold and selection logic to regulate the selection of test-pattern data during scan shifting.

---

## 🧠 Major Functional Blocks

### 1. Pseudo-Random Pattern Generator (PRPG)

The PRPG uses a Linear Feedback Shift Register (LFSR) to generate pseudo-random test patterns.

- Generates deterministic pseudo-random sequences.
- Provides test-pattern data for scan testing.
- Uses feedback-based state transitions.

### 2. Phase Shifter

The phase shifter distributes the PRPG output across multiple scan chains.

Its purpose is to reduce correlation between scan-chain inputs and provide appropriately distributed test patterns.

### 3. Toggle Controller

The toggle controller regulates switching activity during scan shifting.

It uses the configured threshold to determine whether generated pattern data should be selected or held during the selection process.

This helps control unnecessary transitions in the scan-test data.

### 4. Selection LFSR

A separate LFSR generates selection values used by the toggle-control mechanism.

The generated values are evaluated against the programmable threshold to determine pattern-selection decisions.

### 5. LBIST Control

The LBIST control logic coordinates the test operation by managing the required control signals for pattern generation, scan shifting, and capture operations.

---

## ⚡ Switching Activity Control

A key aspect of this project is controlling switching activity during scan-based testing.

Instead of allowing every generated pattern to be applied unconditionally, the architecture incorporates a selection mechanism controlled by a programmable threshold.

**Control mechanism:**

```text
       Selection LFSR
              │
              ▼
       Generated Value
              │
              ▼
      Threshold Comparison
              │
              ▼
       Selection Decision
              │
        ┌─────┴─────┐
        ▼           ▼
     Select       Hold
        │           │
        └─────┬─────┘
              ▼
       Controlled Scan Data
```

The threshold provides configurability over the selection behavior.

This mechanism explores the trade-off between switching activity and test-pattern application.

---

## 📊 Design Specifications

| Parameter | Specification |
|---|---|
| Target Architecture | Simplified MIPS32 |
| Design Language | VHDL |
| Testing Technique | Scan-Based LBIST |
| PRPG | LFSR |
| Phase Shifter | Implemented |
| Scan Length | 1219 bits |
| Number of Test Patterns | 8 |
| Target Toggle Rate | 20% |
| Threshold Range | 0–256 |
| Selection LFSR Steps | 13 |

---

## 🧪 Implementation

The design is organized into modular VHDL components.

| Module | Function |
|---|---|
| `lbist_pkg.vhd` | Common package definitions and configuration |
| `prpg_lfsr.vhd` | Pseudo-random pattern generation |
| `toggle_ctrl.vhd` | Switching-activity control and selection logic |

The modules work together to implement the PRPG and toggle-control functionality of the LBIST architecture.

---

## 🛠️ Technologies Used

| Category | Technology |
|---|---|
| 💻 HDL | VHDL |
| 🔬 Domain | Design for Testability (DFT) |
| 🧠 Test Architecture | Scan-Based LBIST |
| 🔢 Pattern Generator | LFSR |
| 🔀 Pattern Distribution | Phase Shifter |
| ⚡ Power Optimization | Switching-Activity Control |
| 🏗️ Target Design | Simplified MIPS32 |

---

## 📚 Key Learning Outcomes

- Understanding scan-based Design for Testability.
- Implementing LFSR-based pseudo-random pattern generation.
- Understanding phase shifters in LBIST architectures.
- Designing programmable switching-activity control logic.
- Working with selection LFSRs and threshold-based decisions.
- Developing modular VHDL-based digital hardware designs.
- Understanding the relationship between test-pattern generation, switching activity, and test coverage.

---

## 🎯 Project Highlights

```text
       ┌─────────────────────────────────┐
       │       SCAN-BASED LBIST          │
       ├─────────────────────────────────┤
       │                                 │
       │       LFSR-Based PRPG           │
       │               ↓                 │
       │          Phase Shifter          │
       │               ↓                 │
       │       Toggle Controller         │
       │               ↑                 │
       │        Selection LFSR           │
       │               ↓                 │
       │        Controlled Scan          │
       │               ↓                 │
       │          MIPS32 CUT             │
       │                                 │
       └─────────────────────────────────┘
```

### 🔥 In One Line

> **A scan-based LBIST architecture that combines pseudo-random test-pattern generation with programmable switching-activity control for digital circuit testing.**

---

## 👨‍💻 Authors

**Team Members**

- Kripa
- Tharun
- Uma

B.Tech — Microelectronics & VLSI  
IIT Mandi

---

<p align="center">

### ⭐ If you find this project useful, consider starring the repository!

**Built with VHDL • DFT • LBIST • LFSR**

</p>
