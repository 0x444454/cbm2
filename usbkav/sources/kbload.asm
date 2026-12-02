; DDT's CBM-II B128/B256 6509 receiver, r45 (20261202).
;
; https://github.com/0x444454/cbm2/blob/main/usbkav/README.md
;
; This is the receiver part of USBKAV, running on the CBM-II machine.
;
;   Entry point:  $0400 in Bank-15.
;   ZP usage:     $B4..$BF.
;
; Assemble with:
;    64tass -a -C -i kbload.asm -o kbload.prg --labels kbload.labels
;
; 

* = $0400

; These three compatibility anchors have fixed addresses and values.
; Future compatible releases may add code after FINGERPRINT_ANCHOR without changing USBKAV's installed-receiver check.
FINGERPRINT_ENTRY  = $0400
FINGERPRINT_READY  = $0417
FINGERPRINT_ANCHOR = $052A

; ---------------------------------------------------------------------------
; Defines
; ---------------------------------------------------------------------------

CODE_BANK       = $00             ; 6509 instruction-bank register.
DATA_BANK       = $01             ; 6509 data-bank register.

TPI_BASE        = $DF00
TPI_PA          = TPI_BASE + $00
TPI_PB          = TPI_BASE + $01
TPI_PC          = TPI_BASE + $02
TPI_DDRA        = TPI_BASE + $03
TPI_DDRB        = TPI_BASE + $04
TPI_DDRC        = TPI_BASE + $05

PC_NIBBLE_MASK  = $0F
PC_DATA_VALID   = $10             ; PC4 active low; REMEMBER: PC5 is the sensing node !

SCREEN_TOP_RIGHT = $D04F          ; Row 0, col 79 on the 80-column B128. This is where we print the error code.

PA_READY        = $0A
PA_HEADER       = $02
PA_DATA         = $03
PA_DONE         = $04
PA_ERROR        = $E0

FLAG_EXEC       = $10
FLAG_RESERVED   = $60

ERR_FLAGS       = $01
ERR_CRC         = $06

; ZP workspace.
; We "steal" the space reserved to the machine-code monitor (i.e. the last thing a normal user would use ;-).
PTR_LO          = $B4
PTR_HI          = $B5
TEMP_BYTE       = $B6
BANK_FLAGS      = $B7
ENTRY_LO        = $B8
ENTRY_HI        = $B9
LENGTH_LO       = $BA
LENGTH_HI       = $BB
REMAIN_LO       = LENGTH_LO
REMAIN_HI       = LENGTH_HI
EXPECT_LO       = $BC
EXPECT_HI       = $BD
CRC_LO          = $BE
CRC_HI          = $BF
; Also used by exe trampoline.
BANK_TRAMPOLINE = $B4
TARGET_JMP      = $B8

; ---------------------------------------------------------------------------
; Entry point
; ---------------------------------------------------------------------------

receiver_start:
        .cerror * != FINGERPRINT_ENTRY, "Receiver entry fingerprint moved"
        sei     ; Disable interrupts.
        cld     ; Just in case.

        ; Keep instruction fetches in bank 15.
        ; IMPORTANT: Do not write CODE_BANK again after this point except through the exe hand-off procedure.
        lda     #$0F
        sta     CODE_BANK

        ; Disable PC output drivers before enabling any PA/PB output drivers.
        ; Configure PC as input. We use PC0..PC5.
        lda     #$00
        sta     TPI_DDRC
        ; Configure PA and PB as CPU outputs. Keep A=0 for the initial acknowledgement.
        ldx     #$FF
        stx     TPI_DDRA
        stx     TPI_DDRB

        ; Set ack value to 0 (start of a new chunk).
        sta     TPI_PB          ; A must be 0 here.
        .cerror *+1 != FINGERPRINT_READY, "READY fingerprint moved"
        lda     #PA_READY
        sta     TPI_PA

receive_next_chunk:
        ; Header: bank_and_flags, address, length, [optional CRC].
        jsr     receive_byte
        sta     BANK_FLAGS
        and     #FLAG_RESERVED
        beq     flags_ok
        ; ERROR.
        lda     #ERR_FLAGS
        jmp     fail

flags_ok:
        lda     #PA_HEADER
        sta     TPI_PA
        ; Entry, length and optional CRC are consecutive in zero page; receive_byte preserves Y.
        ldy     #$00
receive_header:
        jsr     receive_byte
        sta     ENTRY_LO,y
        iny
        cpy     #$04
        bne     header_limit
        bit     BANK_FLAGS
        bpl     header_complete
header_limit:
        cpy     #$06
        bne     receive_header
header_complete:
        lda     BANK_FLAGS
        and     #$0F
        sta     DATA_BANK

        ; WARNING: There are no safety checks (to minimize code size).
        ; The sender is responsible for supplying safe ranges and correctly formed chunks.
        
        ; Configure CRC accumulator for this payload.
        lda     #$FF
        sta     CRC_LO
        sta     CRC_HI

        lda     ENTRY_LO
        sta     PTR_LO
        lda     ENTRY_HI
        sta     PTR_HI

        ; Zero length means no payload. Optional CRC header bytes have already been consumed; skip checking them.
        lda     LENGTH_LO
        ora     LENGTH_HI
        beq     crc_ok

        ; Bias the high-byte block count when the low byte is nonzero.
        lda     LENGTH_LO
        beq     length_ready
        inc     REMAIN_HI
length_ready:
        lda     #PA_DATA
        sta     TPI_PA

receive_data:
        jsr     receive_byte
        bit     BANK_FLAGS
        bpl     crc_not_requested
        pha
        jsr     crc_update
        pla
crc_not_requested:
        ldy     #$00
        sta     (PTR_LO),y           ; 6509 write into target DATA_BANK.
        inc     PTR_LO
        bne     ptr_inc
        inc     PTR_HI
ptr_inc:
        dec     REMAIN_LO
        bne     receive_data
        dec     REMAIN_HI
        bne     receive_data

payload_complete:
        lda     BANK_FLAGS
        bpl     crc_ok

        lda     CRC_LO
        cmp     EXPECT_LO
        bne     crc_failure
        lda     CRC_HI
        cmp     EXPECT_HI
        beq     crc_ok

crc_failure:
        lda     #ERR_CRC
        jmp     fail

crc_ok:
        lda     BANK_FLAGS
        and     #FLAG_EXEC
        beq     chunk_done

        ; This was an executable chunk. Install the exe stub.
install_execution_stub:
        lda     BANK_FLAGS
        and     #$0F
        tax
        sta     DATA_BANK
        lda     #$00
        sta     PTR_LO
        sta     PTR_HI
        ; Write high operand first so a Bank-15 target cannot overwrite ENTRY before it has been read.
        ldy     #TARGET_JMP+2
        lda     ENTRY_HI
        sta     (PTR_LO),y
        dey
        lda     ENTRY_LO
        sta     (PTR_LO),y
        dey
        lda     #$4C
        sta     (PTR_LO),y
        lda     #$0F
        sta     DATA_BANK
        lda     #$A9
        sta     BANK_TRAMPOLINE
        stx     BANK_TRAMPOLINE+1
        lda     #$85
        sta     BANK_TRAMPOLINE+2
        lda     #$00
        sta     BANK_TRAMPOLINE+3
        ; The Bank-15 transition code at $B4 selects the target bank.
        
        ; Enable interrupts before target execution.
        cli
        jmp     BANK_TRAMPOLINE     ; EXECUTE TARGET (all done).

chunk_done:
        lda     #PA_DONE
        sta     TPI_PA
        lda     #$00
        sta     TPI_PB
        lda     #PA_READY
        sta     TPI_PA
        jmp     receive_next_chunk

; ---------------------------------------------------------------------------
; Receive one byte from PC0..PC4; PC5 may change freely during readback
; ---------------------------------------------------------------------------

; Return: A = one complete byte, low nibble first.
receive_byte:
        jsr     receive_nibble
        tax
        jsr     receive_nibble
        asl     a
        asl     a
        asl     a
        asl     a
        stx     TEMP_BYTE
        ora     TEMP_BYTE
        rts


; Return: A = nibble value.
receive_nibble:
wait_data_valid:
        lda     TPI_PC
        sta     TEMP_BYTE
        and     #PC_DATA_VALID
        bne     wait_data_valid

        ; Acknowledge exactly once. The Mega must see this PB change before it releases DATA_VALID or presents the next nibble.
        inc     TPI_PB

wait_data_release:
        lda     TPI_PC
        and     #PC_DATA_VALID
        beq     wait_data_release

        lda     TEMP_BYTE
        and     #PC_NIBBLE_MASK
        rts

; ---------------------------------------------------------------------------
; CRC-16/CCITT, MSB first
; ---------------------------------------------------------------------------

; Input: A = payload byte
crc_update:
        eor     CRC_HI
        sta     CRC_HI
        ldx     #$08
crc_bit:
        asl     CRC_LO
        rol     CRC_HI
        bcc     crc_no_polynomial
        lda     CRC_LO
        eor     #$21
        sta     CRC_LO
        lda     CRC_HI
        eor     #$10
        sta     CRC_HI
crc_no_polynomial:
        dex
        bne     crc_bit
        rts

; ---------------------------------------------------------------------------
; Failure display and halt
; ---------------------------------------------------------------------------

; Input: A = error code 1..15, displayed as screen letters "A".."O".
fail:
        .cerror * != FINGERPRINT_ANCHOR, "Compatibility anchor moved; preserve this address in compatible releases"
        ; A is the error code and CBM-II screen code $01 is A.
        sta     SCREEN_TOP_RIGHT
        ora     #PA_ERROR
        sta     TPI_PA

failure_halt:
        brk

receiver_end:

