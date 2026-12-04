# USBKAV transfer protocol and CBM2 format

USBKAV normally translates keyboard input from a USB keyboard or touch-screen, but it also implements a transfer protocol to upload and run binary data/code to the CBM-II.  

This doc describes the protocol implemented by USBKAV and the matching KBLOAD (**the receiver**) code.  
The KBLOAD code is either embedded in the modified [Kernal ROM version 04u](release/901244-04u-Kernal.bin), or injected by USBKAV after a cold-boot in case of an original ROM.  

This doc discusses:
- Binary protocol over the CBM-II keyboard connector.
- The [CBM2](#5-cbm2-multi-bank-file-format) file format for multi-bank apps.
- Receiver startup, checks, and handoff.

## 1. Overview

USBKAV sends files from the SD card to the CBM-II through the existing keyboard interface.  
The 6525 TPI (Tri-Port Interface) in the CBM-II handles the keyboard interface.  
The 6509 CPU runs KBLOAD in bank 15 and receives four data bits at a time.  
This is totally independend from other devices such as disk drives.  

The Arduino Mega controls a MT8816 crosspoint switch to present the data and control signals to the computer.  

The protocol currently achieves ~1.5 KB/s transfer speed. So about as fast as original disk drives.  
Higher speeds may be possible but untested (TBD).  

**Supported file types:**  

- .CBM2: One or more binary data chunks, with optional CRC checks and execution requests. This new file format is needed to seamlessly handle multi-bank software.  
- .PRG: Program data with a two-byte load address into bank 1. If the .PRG is a BASIC program, it is autostarted with RUN.  
- .SID: C64 SID tune, bundled with the CBM-II [SID player](https://github.com/0x444454/cbm2/tree/main/sidplayer).  

NOTE: .PRG and .SID files are wrapped into CBM2 format before transmission.  

**Definitions:**  

- The "**computer**" is the CPU in the CBM-II machine.
- The "**Mega**" is the Arduino Mega 2560.
- The "**sender**" is the "Mega".
- The "**receiver**" is the CBM-II computer running the KBLOAD program.
- **PA**, **PB** and **PC** are the three 6525 TPI ports.

**During binary transfer:**  

- Keyboard input is suspended.
- The computer drives all eight PA bits and all eight PB bits as outputs.
- The computer configures PC as inputs before enabling the PA/PB outputs.
- PC0..PC3 carry a nibble from the Mega to the computer.
- PC4 is active-low for "DATA_VALID".
- PC5 is a shared readback node through which the Mega samples bits of PA or PB, one bit at a time.
- PB contains a modulo-256 acknowledgement counter, incremented once per received nibble.
- PA reports receiver state.

The link is asynchronous: the sender holds each nibble until it is acknowledged.  
There is no fixed bit rate, separate clock, UART framing, packet sequence number or retransmission mechanism.  
There is an optional per-chunk CRC16 error detection mechanism.  
The CH9350L (USB HID controller) is not involved in this protocol.  

## 2. Electrical interface and wiring

NOTE: For a complete wiring of the USBKAV device, see the [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka) project, which also includes schematics.  

### 2.1 Computer-side TPI usage

The KBLOAD receiver uses the keyboard 6525 TPI as follows (Bank-15):

| Address | Register | Purpose |
| --- | --- | --- |
| `$DF00` | PA data | Receiver status, driven by the computer |
| `$DF01` | PB data | Nibble acknowledgement counter, driven by the computer |
| `$DF02` | PC data | Nibble and "DATA_VALID", read by the computer |
| `$DF03` | PA direction | `$FF` = all outputs |
| `$DF04` | PB direction | `$FF` = all outputs |
| `$DF05` | PC direction | `$00` = all inputs |

NOTE: PA and PB are normally scan outputs during normal KERNAL keyboard operation, while PC0..PC5 are keyboard sense inputs.  
This protocol momentarily changes the values and interpretation of these signals without requiring PA/PB direction reversal.  
Normal KERNAL keyb op is resumed when an executable helper restores the keyboard ports and returns to BASIC.  

### 2.2 MT8816 matrix connections

NOTE: We use Logical MT8816 X/Y line names, not IC package pin numbers.

| Computer signals | MT8816 lines | DB25 pins, in signal order |
| --- | --- | --- |
| PB0..PB7 | X0..X7 | 5, 6, 7, 8, 9, 10, 11, 12 |
| PA0..PA7 | X8..X15 | 1, 14, 2, 15, 3, 16, 4, 17 |
| PC0..PC5 | Y0..Y5 | 18, 19, 20, 21, 25, 13 |
| Ground | Common ground | 22 |

Y5/PC5 is also connected to Mega D40.  
D40 remains an input with its internal pull-up disabled.  
The computer's existing PC5 pull-up supplies the readback HIGH level.  
The isolation diodes on the CBM-II motherboard allow a selected LOW PA/PB output to pull the sensing node (D40, Y5, PC5) LOW.  

Mega's crosspoint-control connections:

| Mega pin | MT8816 signal |
| --- | --- |
| D30, D31, D32, D33 | AX0, AX1, AX2, AX3 |
| D34, D35, D36 | AY0, AY1, AY2 |
| D37 | DATA |
| D38 | STROBE |
| D39 | RESET |
| D40 | Y5/PC5 readback input |

The MT8816 uses VDD = `+5V`, VSS = `GND`, VEE = `GND`, CS = `+5V` .  


### 2.3 Sending data

This protocol sends one nibble (4 bits) at a time. A nibble is sent via PC0..PC4.  
These are normally pulled high by pull-ups on the CBM-II motherboard.  
The Mega can pull PC0..PC4 LOW by connecting them through the MT8816 to PA4 (X12).  
This is possible because the receiver keeps PA4 LOW throughout the transfer.  

| Signal | MT8816 contact | Open contact | Closed contact |
| --- | --- | --- | --- |
| PC0: nibble bit 0 | X12–Y0 | Logic 1 | Logic 0 |
| PC1: nibble bit 1 | X12–Y1 | Logic 1 | Logic 0 |
| PC2: nibble bit 2 | X12–Y2 | Logic 1 | Logic 0 |
| PC3: nibble bit 3 | X12–Y3 | Logic 1 | Logic 0 |
| PC4: "DATA_VALID" | X12–Y4 | Inactive HIGH | Asserted LOW |

The sender releases PC4 before changing PC0..PC3 and asserts PC4 only after setting up the output nibble.  


### 2.4 Reading status and acknowledgements

To read an X line, the Mega closes only that line's contact to Y5, waits 5 μs for settling when changing the selected X, and samples D40.  
The previous Y5 contact is opened before closing the new one.  

- X0..X7 read PB0..PB7.  
- X8..X15 read PA0..PA7.

| PA bits | Purpose |
| --- | --- |
| PA0–PA3 | Receiver state or error number |
| PA4 | Always LOW; supplies LOW through the MT8816 to selected PC0–PC4 lines |
| PA5–PA7 | Normally `000`; set to `111` on error |

| PA value | Meaning |
| --- | --- |
| `$0A` | READY: Waiting for new chunk |
| `$02` | Receiving chunk header |
| `$03` | Receiving payload data |
| `$04` | Chunk complete (debug only, not checked by Mega) |
| `$E1` | Error: Invalid chunk header |
| `$E6` | Error: Chunk CRC mismatch |


## 3. Receiver startup and reuse

The receiver resides in bank 15 `$0400..$0532` (307 bytes).  
The modified KERNAL 04u installs these receiver after each reset, ready to be launched if needed.  
An original KERNAL is supported by USBKAV typing-in the installer if the receiver is not already present at the first upload attempt.  

This SRAM area is usually untouched by normal software.  
The receiver uses zero page `$B4..$BF`, and runs with IRQs disabled.  
While it waits for file data, normal BASIC execution and KERNAL keyboard processing are suspended.  

### 3.1 Upload start

After file validation, USBKAV does the following:  

1. Release keyboard sources and take exclusive ownership of the matrix.
2. Probe for an already running receiver (wait for up to 250 ms).
3. If a READY receiver is found, start sending immediately.
4. Otherwise, type a short BASIC fingerprint check if receiver code is present at $0400. If present, start receiver with "SYS1024".
5. If no receiver present, or start attempt does not produce READY, type-in and run the BASIC installer. Then start the receiver.

The fingerprint checks bank-15 `$0400` = `$78`, `$0417` = `$0A`, and `$052A` = `$8D`.  
These addresses and values are fixed compatibility checks; compatible future receiver code can be added after the last check without changing the fingerprint.  

### 3.2 READY qualification

The required READY signature is **PA=`$0A`, PB=`$00`**.  
The Mega must not enable PC data-driving contacts just because one sample happens to resemble READY during keyboard scanning.  

The current qualification has two stages to rule out false positives:  

1. Sample PB1 and verify it staus LOW for at least 20 ms.  
2. Sample full PA and PB and verify the READY signature over a further 20 ms.  

## 4. Nibble handshake

### 4.1 Initial state

- Receiver: PA=$0A, PB=$00.
- Sender: PC4 HIGH, no valid nibble pending.
- Released PC0..PC4 read as 11111.
- Sender's expected acknowledgement starts at zero for each chunk.

### 4.2 One nibble

1. With PC4 HIGH, the Mega sets PC0..PC3 to the nibble (where PC0 is the LSB).
2. After data setup, it closes X12–Y4, pulling PC4 LOW.
3. The 6509 reads `$DF02`, saves that PC sample and sees PC4 LOW.
4. The 6509 increments PB once (modulo 256).
5. The Mega waits for and verifies PB="previous_ack + 1" (modulo 256).
6. The Mega releases PC4 HIGH.
7. The 6509 waits until it observes PC4 HIGH, then returns the saved sample masked with `$0F`.
8. After the release interval, the Mega may present the next nibble.

The receiver's saved sample determines the nibble; the acknowledgement is issued before `receive_nibble` returns.  
The sender keeps the data stable while waiting for acknowledgement.  

```mermaid
sequenceDiagram
    participant Mega
    participant Matrix as MT8816 and keyboard lines
    participant CPU as 6509 and 6525
    Mega->>Matrix: Set PC0..PC3, with PC4 HIGH
    Mega->>Matrix: Pull PC4 LOW
    Matrix->>CPU: Present valid nibble
    CPU->>CPU: Save PC sample
    CPU->>Matrix: Increment PB acknowledgement
    Mega->>Matrix: Probe PB and verify expected counter
    Matrix-->>Mega: Acknowledgement matches
    Mega->>Matrix: Release PC4 HIGH
    Matrix->>CPU: Data released
    CPU->>CPU: Return saved nibble
```

### 4.3 Byte order and acknowledgement counter

Each byte uses two handshakes: **low nibble first, then high nibble**.  
For example, byte `$AB` is sent as nibble `$B` followed by nibble `$A`.  

PB counts reveived nibbles modulo 256.  
The first low nibble of a new chunk is acknowledged with PB=`$01`, the following high nibble with `$02`, et cetera.  
CBM2 chunk header bytes also contribute to this count.  

For a chunk containing H header bytes and N payload bytes, the final nibble acknowledgement is:  

```text
PB = (2 * (H + N)) mod 256  
```

PB remains stable while the receiver waits for PC4 to be released.  

The receiver resets PB to zero after successfully completing a non-executable chunk, before returning to READY.  

## 5. CBM2 multi-bank file format

A CBM2 file contains one or more chunks concatenated one after each other.  
There is no file-level header.  

### 5.1 Chunk Header

| Offset | Size | Field | Encoding |
| --- | --- | --- | --- |
| 0 | 1 byte | Bank and Flags | Flags and destination bank |
| 1 | 2 bytes | Start address | Little-endian |
| 3 | 2 bytes | Payload length | Little-endian; `$0000` means zero payload bytes |
| 5 | 2 bytes, optional | Expected CRC16 | Little-endian; present only when bit 7 of "Bank and Flags" is set |
| 5 or 7 | N bytes | Payload | Exactly the decoded length |

The header is **5 bytes without CRC** or **7 bytes with CRC**.  
No dummy CRC is sent when CRC is omitted.  
The optional CRC precedes the payload and is never appended as a trailer.  
For a zero-length chunk, USBKAV omits the CRC field and clears bit 7 before transmission.  


### 5.2 Bank and Flags header byte

| Bits | Mask | Meaning |
| --- | --- | --- |
| 7 | `$80` | CRC16 field is present |
| 6..5 | `$60` | Reserved; must be zero |
| 4 | `$10` | Execute this chunk immediately after successful loading (transfer terminated) |
| 3..0 | `$0F` | Destination bank, 0..15 |

Examples: `$81` loads into bank 1 with CRC, `$82` loads into bank 2 with CRC, and `$9F` loads and executes in bank 15 with CRC.  

The execution address is the chunk's start address; there is no separate execution-address field.  
An executable chunk or any zero-length chunk must be the last chunk in a `.CBM2` file accepted by the current sender.  
Multiple non-executable chunks may target the same bank.  
Execution starts at the start address of the executable chunk. To jump to an arbitrary address without writing payload data there, use a final zero-length executable chunk.  
A zero-length non-executable chunk ends the upload and leaves the receiver at READY for another transfer; it does not return to BASIC.  

### 5.3 Bounds and receiver limitations

The maximum nonempty payload is 65534 (`$FFFE`) bytes.  
**NOTE:** A payload size of 65535 (`$FFFF`) is RESERVED for future extensions and MUST NOT be used in the current version of the protocol.  
The sender rejects as illegal chunks with `len > 65534`, nonempty payloads starting below `$0002`, and `start_address + len > 65536`.  
This is because the first two addresses of each bank are reserved for the 6509 CPU banking registers.  
This format-level validity does not imply that every address is ordinary RAM or safe to overwrite.  

The compact receiver has its destination-range, self-overlap and execution-stub-overlap checks disabled.  
It does not protect its own bank-15 code, active stack, monitor workspace or the 6509 banking registers at `$00` and `$01`.  
Files must be prepared with valid hardware-specific memory placement.  
A receiver overlap can destroy the transfer before an error can be reported.  

## 6. CRC16

The CRC algorithm is CRC-16/CCITT-FALSE, also called CRC-16/IBM-3740:  

| Parameter | Value |
| --- | --- |
| Width | 16 bits |
| Polynomial | `$1021` |
| Initial value | `$FFFF` |
| Input reflection | None |
| Output reflection | None |
| Final XOR | `$0000` |
| Check value for ASCII `123456789` | `$29B1` |

CRC covers **payload bytes only**, excluding all header bytes.  
It is reset for each chunk.  
The two CRC bytes are transmitted low byte first, and the bitwise CRC calculation processes each byte most-significant bit first.  

Reference algorithm:  

```python
def crc16(data):
    crc = 0xffff
    for value in data:
        crc ^= value << 8
        for _ in range(8):
            crc = ((crc << 1) ^ (0x1021 if crc & 0x8000 else 0)) & 0xffff
    return crc
```

USBKAV validates the file structure and requested payload CRCs before starting the binary transfer.  
It generates CRCs for chunks wrapping `.PRG` and `.SID` files.  
The receiver independently checks a requested CRC after receiving and writing the payload.  
For zero-length chunks, the receiver ignores the CRC (if present).
CRC failure provides no rollback: all received bytes up to the failure point will stay in memory.  
The protocol does not retransmit a failed chunk, i.e. the transfer is simply interrupted with an error.  

### 6.1 Chunk example

Load ASCII `123456789` at bank 1 `$2000`, with CRC, without execution:  

```text
81 00 20 09 00 B1 29            ; Header
31 32 33 34 35 36 37 38 39      ; Data
```

The first 7 bytes are the [header](#51-chunk-header).  
The final 9 bytes are the payload.  
This requires (7+9)*2 = 32 nibble handshakes.  
The final acknowledgement is PB=`$20`, followed by PB=`$00` once the receiver returns to READY.  

## 7. Receiver states and chunk completion

| PA value | State | Meaning |
| --- | --- | --- |
| `$0A` | READY | Waiting for the first byte of a new chunk; PB is zero on entry |
| `$02` | HEADER | Accepted the bank/flags byte; now reading the rest of the header |
| `$03` | DATA | Receiving payload bytes |
| `$04` | DONE | [Transient state for debug purposes only] |
| `$E1` | Error A | Reserved header flag bits were set (usual cause is receiver protocol older than sender) |
| `$E6` | Error F | Payload CRC mismatch |

After a successful non-executable chunk, the receiver sets PA=`$04`, clears PB to zero, sets PA=`$0A`, and waits for the next chunk header.  
After a successful executable chunk, PA remains $03 for a nonempty payload, or $02 for a zero-length chunk, and PB retains the final nibble acknowledgement count. The receiver then immediately starts execution.  

The transfer is terminated after receiving an executable chunk, a zero-length chunk, or in case of error.  
A zero-length non-executable chunk returns to READY and waits for another transfer.  

**NOTE:** The DONE signal is transient, ignored by the sender, only used for debugging (logic analyzer), and may be removed in future versions of the protocol.  
The sender waits for PA=`$0A`, PB=`$00`.  
It then sends the next chunk header, or ends the upload if there is no further chunk.  

For error codes, the receiver writes the screen-code letter at bank 15 `$D04F`, sets PA to `$E0 | error_code`, then executes `BRK` to enter the monitor.  

## 8. Executable chunks

When a chunk is marked as executable (bit 4 of Bank and Flags is set), and no error condition, the receiver terminates the transfer and constructs this handoff. A zero-length executable chunk uses the same handoff without writing payload data at the jump address:  

**NOTE:** _target_bank_ is the same as the executable chunk bank.  

| Bank | Address | Instructions |
| --- | --- | --- |
| 15 | `$00B4..$00B7` | `LDA #target_bank` followed by `STA $00` |
| _target_bank_ | `$00B8..$00BA` | `JMP chunk_start_address` |

The receiver enables IRQs, then jumps to Bank-15 `$00B4`.
Writing `$00` changes the 6509 execution bank to _target_bank_.
The next instruction is fetched at `$00B8` in the target bank, which is a JMP to the chunk start address.
This is a jump, not a subroutine call (JSR). So no return path is provided.

IMPORTANT: The indirect-data bank register `$01` remains 15 at handoff; a program needing another indirect-data bank must explicitly set it upon exectution.  


### 8.1 Final-nibble cleanup and success semantics

After the final high nibble is acknowledged, the Mega opens the Y5 sensing contact and all active data contacts while PC4 is still LOW.  
It allows the released sense lines to settle, then releases PC4 last.  
This prevents the newly started program or KERNAL from interpreting leftover upload contacts as pressed keys.  

An executable chunk does not subsequently return READY as a successful acknowledgement.  
The final nibble acknowledgement confirms that receiver has processed the final nibble.  

**NOTE:** Advanced error detection on the sender side is not part of this protocol, so there is no way for the sender (USBKAV) to know if the execution was started with no error.  


## 9. File-type handling

### `.CBM2`

USBKAV validates and transmits the concatenated chunk headers and payloads.  
It preserves optional-CRC decisions and bank/execute flags from the file, except that CRC is omitted when transmitting zero-length chunks.  
A load-only file (no executable chunk) leaves KBLOAD waiting in READY for another upload. A final zero-length non-executable chunk explicitly terminates the upload while leaving the receiver at READY.  

### `.PRG`

The first two bytes are the original little-endian load address, not payload.  
USBKAV wraps the remaining file bytes in a Bank-1 load-only chunk with CRC.  
**NOTE:** Bank-1 is the BASIC program bank.  

For the standard CBM-II BASIC load address `$0003`, USBKAV also:  

1. Waits for successful READY after the bank-1 chunk.  
2. Sends a 21-byte executable helper to bank 15 `$0700`.  
3. The helper updates BASIC's text-end pointer at bank-15 `$2F/$30` to the exclusive payload end.  
4. The same helper restores keyboard scan cleanup values PB=`$FF`, PA=`$7F`, enables IRQs and executes `RTS` through the original BASIC `SYS` frame.   
5. USBKAV then waits 300 ms, then clears the screen with Shift+Home, and finally types `run`<Return> to run the BASIC program.  

Other `.PRG` load addresses are loaded without an automatic RUN or execution jump.  

### `.SID`

USBKAV validates the supported SID header, memory ranges and payload, then constructs four CRC-protected chunks:  

| Chunk num | Bank | Content |
| --- | --- | --- |
| 0 | 1 | Original tune at its load address |
| 1 | 1 | Appropriate compact, CIA-timed or generic RSID playback driver |
| 2 | 2 | Resident disk browser and player |
| 3 | 15 | System bridge and patched metadata at `$0550`; executed |

This uses the same transport and chunk format as other uploads.  

NOTE: Some C64 tunes use advanced features and depend on hardware that is not [yet] emulated by the CBM-II [SID player](https://github.com/0x444454/cbm2/tree/main/sidplayer). These tune may sound incorrectly or even crash the player.  
