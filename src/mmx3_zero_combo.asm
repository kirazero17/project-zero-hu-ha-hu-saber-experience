; ==================================================================================
; Mega Man X3 Zero Project 4.8 - "Zero Combo + Switch" add-on
; Project by GmasterX / Claude 2026
;
; Applied on top of a ROM already patched with Zero Project V4.8 (FastROM).
;
; 1) Zero: Y = Z-Saber (3-hit ground combo, aerial attack in the air)
; X = Z-Buster (shots/charge/sub-weapons)
; X (character): unchanged (shot on Y).
; 2) Select switches X and Zero inside stages (same teleport animation as the menu).
; 3) If a character loses all energy from DAMAGE, automatically switch to the
; partner (if they still have energy). Instant kills (pits, spikes,
; crushing) still kill normally.
; ==================================================================================
lorom

!Combo      = $7EF450   ; current combo attack number (1..3)
!Buffer     = $7EF451   ; saber button pressed during the attack (buffer)
!Flags      = $7EF452   ; Select from the previous frame
!Temp       = $7EF453   ; temporary
!Mode       = $7EF454   ; 0 = off, 1 = ground attack, 2 = aerial attack (new sprites)
!Move       = $7EF455
!Step       = $7EF456   ; steps already processed in the current attack
!Timer      = $7EF457
!ScriptPtr  = $7EF458   ; 16 bits (bank $F0)
!ArcFrame   = $7EF45A
!ArcHB      = $7EF45B
!ArcAlive   = $7EF45C
!Cancel     = $7EF45D
!Fresh      = $7EF45E
!Pending    = $7EF45F   ; body awaiting transfer (heavy frame split in 2)
!PendBody   = $7EF460
!PendPtr    = $7EF461   ; 16 bits
!Instant    = $7EF463   ; damage came from the instant-death path (pit/spikes)
!BossAcc    = $7EF464   ; remainder of boss-damage division
!BossHit    = $7EF465   ; (antigo)
!HitCount   = $7EF740   ; enemies hit by the current attack (0..8)
!Temp16     = $7EF742
!HitList    = $7EF744   ; 8 pointers (16-bit)
!BossExtra  = $7EF4C0   ; purple-bar units (boss extra health)
!FillLeft   = $7EF4C1   ; purple units still to fill
!BossArm    = $7EF4C2   ; waiting for the normal bar to fill before starting the purple bar
!BossTarget = $7EF4C3   ; purple-bar size in this fight (16 or 32)
!PurpleOn   = $7EF4C4   ; loaded purple tile/color

!MaxCombo   = $03       ; number of strikes in the combo
!CutFrame   = $07       ; animation frame from which the next strike can begin
!NextStart  = $02       ; starting frame for strikes 2 and 3

!LungeFrames = $00      ; how many attack steps Zero advances (0 = stationary, as in X4-X6)
!Lunge2     = $0200     ; advance speed for 2nd strike (1.5 px/frame)
!Lunge3     = $0300     ; advance speed for 3rd strike (3 px/frame)

!PurpleColor = $7916    ; extra-bar purple (SNES BGR555)

!PCMenuSwap = $CA81E3   ; Zero Project routine: can switch characters in this stage? (A=0 yes)

; ----------------------------------------------------------------------------------
; Hooks in the original code
; ----------------------------------------------------------------------------------

; (1) Controller read: after building $0A0E/$0A0F, remap buttons for Zero
org $80E4CA
	JSL InputRemap
	RTS

; (2) Z-Saber trigger (previously required the $0A8F "charge", which was never released for Zero)
org $84AED6
	JSL SaberTrigger
	BCS +
	RTS
	NOP #11
+
assert pc() == $84AEE8

; (3) Ground slash (state 5C): start of attack and combo
org $849507
	JSL GroundStart         ; (the original STZ $90 / STZ $1F44 travel along)
	NOP
assert pc() == $84950C
org $84950C
	JSL ComboCheck
	NOP #3
assert pc() == $849513

; (3a) Aerial slash (state 5E)
org $849B68
	JSL AirStart
	NOP #3
assert pc() == $849B6F
org $849B70
	JSL AirTick             ; ends with LDA $5E / BIT #$04 (original)
assert pc() == $849B74

; (3d) New sprites: the game does not send tiles while the new attack is active
org $CA9751
	JML PlayerVramHook
org $818D04
	JSL ArcVram
org $818D84
	JSL ArcAnim
	JSL ArcVram
assert pc() == $818D8C
; Zero hitbox tables (copies with new attacks appended)
org $818DE4
	LDA.w #ZC_HB_Ground
org $818DE9
	LDA.w #ZC_HB_Air

; (3b) Saber damage: bonus on the 3rd strike
org $84CF0B
	JSL SaberDamage

; (3c) Zero Buster stops at pink level (green charges the finishing saber)
org $84ACFC
	JSL ChargeTick
assert pc() == $84AD00

; (3e) End of credits: count the second clear
org $CABC2A
	JSL ClearCount
	NOP
assert pc() == $CABC2F

; (3f) Boss health bar: purple bar above the normal bar (extra health after clears)
org $8392BF
	JML BarCheck
org $8392E2
	JSL BarInit
	NOP
assert pc() == $8392E7
org $839322
	JML BarTick
org $8393C1
	JSL BarEnd
	NOP
assert pc() == $8393C6
org $8393D9
	JSL BarEnd
	NOP
assert pc() == $8393DE

; (4) Select switches characters (at the same point where the game opens the menu with Start)
org $80A323
	JSL SelectSwap
	db $F0,$46              ; BEQ $80A36F (skips opening the menu)
	NOP
assert pc() == $80A32A

; (5) Energy depleted by damage -> automatic switch (two damage paths in the game)
org $84CE17
	JSL DeathHook
	NOP #4
assert pc() == $84CE1F

org $84D09F
	JSL DeathHook
	NOP #4
assert pc() == $84D0A7

; (5b) mark which damage entry was used
org $84D066
	JML DmgInstant          ; entry $84D065: instant death (pit, etc.)
org $84D06B
	SEP #$30
	db $80,$01              ; BRA $84D070
org $84D070
	JML DmgNormal           ; entries $84D06A/$84D06F: damage with animation
assert pc() == $84D074

; (6) Boss Rush
org $808EFD
	JSL MenuInit            ; title menu: draw options (+ Boss Rush)
	NOP
assert pc() == $808F02
org $808F3C
	JSL MenuUp
	db $80,$10              ; BRA $8F52
org $808F49
	JSL MenuDown
	db $80,$03              ; BRA $8F52
org $808F5B
	JSL MenuHL              ; highlight of selected option
	NOP #4
assert pc() == $808F63
org $808FE5
	JML MenuGo
org $CAA8D0
	JML MenuCoords
org $809A1C
	JML RushEntry           ; after load o save file
org $809A75
	JSL RushCP
	NOP #2
assert pc() == $809A7B
org $80C203
	JML RushSS
org $CA9A2E
	JML RushClear           ; end de stage              ; screen de selecao de stages
org $CAA7C2
	JSL GetE2
org $CAA7C9
	JSL GetE2
org $CAA7D0
	JSL GetE2
org $CAA7D7
	JSL GetE2
org $CAA7DE
	JSL GetE2
org $CAA7E5
	JSL GetE2
org $CAA7EC
	JSL GetE2
org $CAA7F3
	JSL GetE2
org $CAA807
	JSL GetE2

; ----------------------------------------------------------------------------------
; New code (free bank $F0)
; ----------------------------------------------------------------------------------
org $F08000
db "ZERO COMBO+TROCA GmasterX/Claude 2026",$00

InputRemap:
	; Input: A/X 8-bit. $0A0E/$0A0F = held buttons (already converted by the config)
	LDA $7E0A8E
	CMP #$02
	BNE .compute            ; only o Zero
	LDA $7E09DA
	CMP #$2C
	BEQ .compute            ; inside Ride Armor: normal controls

	LDA $7E0A0E
	AND #$BF
	STA $7E0A0E
	LDA $7E0A0F
	BIT #$40                ; shot button from config (Y by default)
	BEQ .noSaber
	LDA $7E0A0E
	ORA #$40                ; becomes the saber button ($0A0E bit 6, free)
	STA $7E0A0E
.noSaber:
	LDA $7E0A0F
	AND #$BF
	STA $7E0A0F
	LDA $7E00A8
	AND #$40                ; physical X button
	BEQ .compute
	LDA $7E0A0F
	ORA #$40                ; becomes the shot button
	STA $7E0A0F
.compute:
	REP #$20
	LDA $7E0A10
	EOR #$FFFF
	AND $7E0A0E
	STA $7E0A12             ; newly pressed buttons
	SEP #$20
	RTL

SaberTrigger:
	; D = $09D8 (player object). Returns C=1 to slash.
	LDA $B6
	CMP #$02
	BNE .x
	LDA $3A
	AND #$40                ; saber newly pressed (Zero)
	BEQ .no
	LDA $02
	CMP #$5C                ; already slashing on the ground -> the combo decides
	BEQ .no
	CMP #$5E                ; already slashing in the air
	BEQ .no
	LDA #$01
	STA !Combo
	LDA #$00
	STA !Buffer
	STA !ArcAlive
	STA !Mode
	JSR ClearSaberTable
	SEC
	RTL
.x:	; original behavior (X with Z-Saber)
	LDA #$40
	BIT $3B
	BEQ .no
	LDA $B7
	BEQ .no
	LDA $33
	BEQ .yes
	CMP #$12
	BNE .no
.yes:	SEC
	RTL
.no:	CLC
	RTL

SaberDamage:
	; damage from any weapon to enemies. D = object of the enemy hit
	JSL $CA8ECF             ; CheckZSaberDamage do Zero Project (A = damage, tambem em $0000)
	PHP
	REP #$10
	PHX                     ; X (16-bit) = shot/attack object: used later by the game
	SEP #$30
	STA !Temp
	BEQ .jdone
	BPL .go
.jdone:
	JMP .done
.go:
	; --- Zero saber: each strike uses a fraction of the original damage
	LDA $7E1F2F
	CMP #$02
	BNE .jboss
	LDA $7E0A8E
	CMP #$02
	BNE .jboss
	LDA !Mode
	BNE .saber
.jboss:
	JMP .boss
.saber:
	LDA !Move
	TAX
	REP #$20
	TDC
	CMP $7E1F1F
	SEP #$20
	BEQ .tboss
	LDA.l ZC_DamageTableE,x ; regular enemies: smaller portion
	BRA .tset
.tboss:
	LDA.l ZC_DamageTable,x  ; bosses
.tset:
	STA $004202
	LDA !Temp
	STA $004203
	NOP #4
	REP #$20
	LDA $004216
	CLC
	ADC #$0080              ; round
	XBA
	SEP #$20
	BNE +
	LDA #$01                ; minimum 1
+	STA !Temp
	; each enemy takes only one hit per strike (list of previously hit enemies)
	REP #$30
	TDC
	STA !Temp16
	LDA !HitCount
	AND #$0007
	ASL A
	TAX
-	DEX
	DEX
	BMI .newhit
	LDA !HitList,x
	CMP !Temp16
	BNE -
	SEP #$30
	LDA #$00                ; already took this strike
	STA $7E0000
	JMP .done
.newhit:
	LDA !HitCount
	AND #$0007
	ASL A
	TAX
	LDA !Temp16
	STA !HitList,x
	SEP #$30
	LDA !HitCount
	CMP #$08
	BCS +
	INC A
	STA !HitCount
+
.boss:
	; --- bosses: the purple bar (extra health after clears) absorbs damage first
	REP #$20
	TDC
	CMP $7E1F1F
	SEP #$20
	BNE .store
	LDA !FillLeft           ; if the purple bar was still filling, complete it immediately
	CLC
	ADC !BossExtra
	STA !BossExtra
	LDA #$00
	STA !FillLeft
	STA !BossArm
	LDA !BossExtra
	BEQ .store
	CMP !Temp
	BCC .over
	SEC
	SBC !Temp               ; purple health absorbs the whole strike
	STA !BossExtra
	LDA #$00
	STA !Temp
	BRA .redraw
.over:
	LDA !Temp               ; remainder passes to the normal bar
	SEC
	SBC !BossExtra
	STA !Temp
	LDA #$00
	STA !BossExtra
.redraw:
	LDA $27
	ORA #$80                ; request bar redraw
	STA $27
.store:
	LDA !Temp
	STA $7E0000
.done:
	REP #$10
	PLX
	PLP
	LDA $7E0000
	RTL

ZC_DamageTableE:
	db 26,26,51,51,20       ; /256: combo 10%,10%,20% | jump 20% | spin 8% (regular enemies, X4 proportions)

ClearCount:
	; end of credits: if already NG+, mark the 2nd clear (bit $20)
	LDA $0000
	BIT #$10
	BEQ +
	ORA #$20
+	ORA #$10
	RTL

GroundStart:
	STZ $90
	LDA #$00
	STA $7E1F44
	LDA $B6
	CMP #$02
	BNE .x
	LDA !Mode
	CMP #$02
	BNE .new
	; landed during the aerial attack -> end it
	LDA #$00
	STA !Mode
	LDA #$80
	STA $0F
	RTL
.new:
	LDA !Combo
	BEQ +
	DEC A
+	CMP #$03
	BCC +
	LDA #$02
+	JSR StartMove
	LDA #$01
	STA !Mode
.x:	RTL

AirStart:
	STZ $90
	LDA #$07
	STA $7E1F44
	LDA $B6
	CMP #$02
	BNE .x
	LDA $37
	AND #$04                ; Down held?
	BEQ +
	LDA #$04                ; aerial spin
	BRA ++
+	LDA #$03                ; jump attack
++	JSR StartMove
	LDA #$02
	STA !Mode
.x:	RTL

AirTick:
	LDA $B6
	CMP #$02
	BNE +
	JSL DriverTick
+	LDA $5E
	BIT #$04
	RTL

StartMove:
	; A = attack number. D = $09D8
	PHP
	SEP #$30
	STA !Move
	ASL A
	TAX
	REP #$20
	LDA.l ZC_MoveTable,x
	STA !ScriptPtr
	SEP #$20
	LDA #$00
	STA !Step
	STA !Buffer
	STA !Pending
	STA !BossHit
	STA !HitCount
	LDA #$01
	STA !Fresh
	REP #$10
	LDX.w #ZC_DBlank
	JSR QueueDMA            ; clear reserved tile $7B
	SEP #$10
	JSR LoadStep
	LDA !ArcAlive
	BNE .alive
	LDA $0F
	ORA #$40                ; the game creates the saber-arc object
	STA $0F
	BRA .done
.alive:
	LDA #$46                ; saber sound (the arc already exists)
	JSL $81802B
.done:
	PLP
	RTS

DriverTick:
	PHP
	SEP #$30
	LDA !Mode
	BEQ .out
	LDA !ArcAlive
	BEQ +
	DEC A
	STA !ArcAlive
+	LDA !Fresh
	BEQ +
	LDA #$00
	STA !Fresh
	BRA .out
+	LDA $0F
	BMI .out                ; attack finished
	LDA !Pending
	BEQ +
	LDA #$00
	STA !Pending
	LDA !PendBody
	STA $17
	REP #$30
	LDA !PendPtr
	TAX
	SEP #$20
	JSR QueueDMA
	SEP #$10
+	LDA $0F
	AND #$BF
	STA $0F
	LDA #$7F
	STA $13
	LDA !Timer
	DEC A
	STA !Timer
	BNE .out
	REP #$20
	LDA !ScriptPtr
	CLC
	ADC #$000A
	STA !ScriptPtr
	SEP #$20
	JSR LoadStep
.out:
	PLP
	RTL

LoadStep:
	; read and apply the current script step
	REP #$30
	LDA !ScriptPtr
	TAX
	SEP #$20
	LDA.l ZC_Bank<<16,x     ; duration
	BNE +
	LDA $0F
	ORA #$80                ; end of attack
	STA $0F
	LDA #$01
	STA !Timer
	SEP #$10
	RTS
+	STA !Timer
	LDA.l (ZC_Bank<<16)+2,x
	STA !ArcFrame
	LDA.l (ZC_Bank<<16)+3,x
	STA !ArcHB
	LDA.l (ZC_Bank<<16)+4,x
	AND #$04
	BEQ +
	JSR ClearSaberTable     ; new spin cycle: can hit again
+	LDA.l (ZC_Bank<<16)+4,x
	AND #$01
	STA !Cancel
	LDA !Step
	AND #$0F
	STA $0F
	INC A
	STA !Step
	LDA #$7F
	STA $13
	; arc tiles: already present
	PHX
	REP #$20
	LDA.l (ZC_Bank<<16)+8,x
	TAX
	SEP #$20
	JSR QueueDMA
	PLX
	LDA.l (ZC_Bank<<16)+4,x
	AND #$02
	BEQ .now
	; heavy frame: body in the next frame
	LDA.l (ZC_Bank<<16)+1,x
	STA !PendBody
	REP #$20
	LDA.l (ZC_Bank<<16)+6,x
	STA !PendPtr
	SEP #$20
	LDA #$01
	STA !Pending
	SEP #$10
	RTS
.now:
	LDA.l (ZC_Bank<<16)+1,x
	STA $17                 ; body frame (without bit 7: tile transfer is ours)
	REP #$20
	LDA.l (ZC_Bank<<16)+6,x
	TAX
	SEP #$20
	JSR QueueDMA
	SEP #$10
	RTS

QueueDMA:
	; X = list (bank $F0): n, then [destination(2) size(2) source(3)]
	PHB
	LDA #$7E
	PHA
	PLB
	LDA.l ZC_Bank<<16,x
	STA !Temp
	INX
	REP #$20
	LDA $00A4
	AND #$00FF
	TAY
.loop:
	SEP #$20
	LDA !Temp
	BEQ .end
	DEC A
	STA !Temp
	CPY #$00F8
	BCS .end                ; queue full
	LDA #$80
	STA $0500,y
	REP #$20
	LDA.l ZC_Bank<<16,x
	STA $0501,y
	LDA.l (ZC_Bank<<16)+2,x
	STA $0503,y
	LSR #5
	CLC
	ADC $1F38
	STA $1F38
	LDA.l (ZC_Bank<<16)+4,x
	STA $0505,y
	SEP #$20
	LDA.l (ZC_Bank<<16)+6,x
	STA $0507,y
	REP #$21
	TYA
	ADC #$0008
	TAY
	TXA
	CLC
	ADC #$0007
	TAX
	BRA .loop
.end:
	SEP #$20
	TYA
	STA $00A4
	PLB
	RTS

ComboCheck:
	; state 5C, sub-state 2. D = $09D8
	LDA $B6
	CMP #$02
	BNE .orig
	JSL DriverTick
	LDA !Mode
	BEQ .orig
	LDA !Step
	CMP #$02
	BCC +
	LDA $3A
	AND #$40
	BEQ +
	LDA #$01
	STA !Buffer             ; buffer the press for the next strike
+	LDA !Buffer
	BEQ .lunge
	LDA !Cancel
	BEQ .lunge
	LDA !Combo
	CMP #!MaxCombo
	BCS .lunge
	INC A
	STA !Combo
	LDA #$00
	STA !Buffer
	LDA !HitCount           ; the current attack is still active in this frame
	PHA
	JSR ClearSaberTable
	PLA
	STA !HitCount
	STZ $03                 ; reset state -> GroundStart chooses the next strike
	RTL
.lunge:
	JSR Lunge
.orig:
	LDA $0F
	BPL .ret
	PLA
	PLA
	PLA
	JML $84A6EA             ; end: return to normal
.ret:	RTL

Lunge:
	; lunge forward during strikes 2 and 3 (stop at walls)
	LDA $5E
	AND #$04
	BEQ .end                ; ground only
	LDA !Step
	CMP #!LungeFrames
	BCS .end
	LDA !Move
	BEQ .end
	CMP #$03
	BCS .end
	CMP #$02
	REP #$20
	LDA #!Lunge2
	BCC +
	LDA #!Lunge3
+	STA $1A
	SEP #$20
	BIT $69                 ; $0A41 bit 6 = facing right
	BVS .right
	LDA $5E
	AND #$02
	BNE .stop
	REP #$20
	LDA $1A
	EOR #$FFFF
	INC A
	STA $1A
	SEP #$20
	BRA .move
.right:
	LDA $5E
	AND #$01
	BNE .stop
.move:
	JSL $82D7F3
.stop:
	STZ $1A
	STZ $1B
.end:
	RTS

PlayerVramHook:
	; replaces the start of the Zero Project tile-transfer routine ($CA9751)
	PHP
	SEP #$30
	JSR ModeActive
	BCC .orig
	REP #$20
	TDC
	CMP #$09D8
	SEP #$20
	BNE .orig
	LDA $17
	AND #$7F
	STA $17
	PLP
	RTL
.orig:
	STZ $0006
	JML $CA9757

ArcAnim:
	; arc object: in the new mode, frame and hitbox come from the engine
	PHP
	SEP #$30
	JSR ModeActive
	BCC .orig
	LDA #$02
	STA !ArcAlive
	LDA !ArcFrame
	STA $17
	LDA !ArcHB
	STA $0F
	LDA #$7F
	STA $13
	LDA $7E1F44
	STA $3C
	PLP
	RTL
.orig:
	PLP
	JML $84B94A

ArcVram:
	PHP
	SEP #$30
	JSR ModeActive
	BCC .orig
	LDA $17
	AND #$7F
	STA $17
	PLP
	RTL
.orig:
	PLP
	JML $84BCA2

ModeActive:
	; C=1 if the new mode is active and Zero is slashing
	LDA !Mode
	BEQ .no
	LDA $7E09DA
	CMP #$5C
	BEQ .yes
	CMP #$5E
	BEQ .yes
	LDA #$00
	STA !Mode
.no:	CLC
	RTS
.yes:	SEC
	RTS

ChargeTick:
	INC $57                 ; charge time
	LDA $B6
	CMP #$02
	BNE +
	LDA $57
	CMP #$C8                ; $C8 = green level
	BCC +
	LDA #$C7
	STA $57                 ; Zero stays pink
+	LDA $57
	RTL

ClearSaberTable:
	; allow enemies to take saber damage again (works with 8-bit or 16-bit X)
	PHP
	REP #$10
	PHX
	SEP #$20
	LDA #$00
	STA !BossHit
	STA !HitCount
	LDX.w #$000F
-	LDA #$00
	STA $7EF500,x
	DEX
	BPL -
	PLX
	PLP
	RTS

SelectSwap:
	LDA $7E00A9
	AND #$20                ; Select held (physical controller)
	STA !Temp
	LDA !Flags              ; previous-frame state
	EOR #$20
	AND !Temp               ; 1 only if held now AND released before
	PHA
	LDA !Temp
	STA !Flags
	PLA
	BEQ .menu
	PHP
	SEP #$30
	JSR CanSwap
	BCC .denied
	JSR DoSwap
	PLP
	LDA #$00                ; Z=1 -> do not open the menu
	RTL
.denied:
	PLP
.menu:
	LDA $7E0A13
	AND #$10
	RTL

DmgInstant:
	SEP #$30
	JSR MarkBigDamage
	JML $84D084
DmgNormal:
	SEP #$30
	JSR MarkBigDamage
	LDA #$8E
	JML $84D074
MarkBigDamage:
	; damage >= $40 (pit, spikes, crushing) = instant death
	LDA #$00
	STA !Instant
	LDA $7E09FE
	CMP #$40
	BCC +
	LDA #$01
	STA !Instant
+	RTS

DeathHook:
	PHP
	SEP #$30
	LDA #$00
	STA $7E09FF
	LDA !Instant
	BEQ +
	LDA #$00
	STA !Instant
	BRA .die                ; pit/spikes: die for real
+	JSR CanSwap
	BCC .die
	JSR DoSwap
	PLP
	RTL
.die:
	LDA #$8C                ; normal death
	STA $7E0A7B
	PLP
	RTL

CanSwap:
	; A/X/Y 8-bit. C=1 if switching to the partner is possible.
	LDA $7E09DA
	CMP #$2C                ; Ride Armor
	BEQ .no
	CMP #$76                ; already switching
	BEQ .no
	CMP #$0C                ; dying
	BEQ .no
	LDA $7E0A8E
	CMP #$03
	BCS .no                 ; only X (0) or Zero (2)
	PHB
	LDA #$80                ; DB must see WRAM ($0A8E, $1FB2...)
	PHA
	PLB
	JSL !PCMenuSwap         ; Zero Project rules (stage / X Z-Saber)
	PLB
	SEP #$30
	CMP #$00
	BNE .no
	LDA $7E1F5D
	BMI .no
	LDA $7E0A8E
	BNE .partnerIsX
	LDA $7EF44A             ; Zero energy stored
	BRA .chk
.partnerIsX:
	LDA $7EF41A             ; X energy stored
.chk:	AND #$7F
	BEQ .no                 ; partner without energy
	SEC
	RTS
.no:	CLC
	RTS

DoSwap:
	LDA $7E0A8E
	EOR #$02
	STA $7E1FFF
	LDA #$76
	STA $7E09DA
	LDA #$00
	STA $7E09DB
	STA $7E0A7B
	RTS

; ----------------------------------------------------------------------------------
; Frame lists: set $4B (Zero body with saber) and $50 (arc)
; ----------------------------------------------------------------------------------
; ----------------------------------------------------------------------------------
; Double boss bar
; ----------------------------------------------------------------------------------
BarInit:
	; boss bar start (runs every frame until the fight begins). A 8-bit, X 16-bit
	LDA !PurpleOn
	BNE .none               ; already prepared
	LDA #$00
	STA !BossExtra
	STA !FillLeft
	STA !BossArm
	LDA $7EF4E0
	AND #$10
	BEQ +
	LDA #$20                ; after clearing: +100%
	BRA ++
+	LDA #$10                ; from the start: +50%
++	STA !BossTarget
	LDA #$01
	STA !BossArm
	STA !PurpleOn
	; purple color at index 10 of sprite palette 2 (unused in stages)
	REP #$20
	LDA.w #!PurpleColor
	STA $7E0454
	SEP #$20
	PHY
	LDX.w #ZC_PurpleDMA
	JSR QueueDMA
	PLY
.none:
	LDA #$AA
	STA.l $006203
	RTL

BarCheck:
	; no boss ($1F1F = 0): remove the purple bar if it is still loaded
	JSL RushTick
	LDX $1F1F
	BEQ +
	JML $8392C4
+	JSL BarEnd
	JML $8392BE             ; RTS

BarEnd:
	; boss bar disappearing: restore the original tile and color
	LDA !PurpleOn
	BEQ +
	LDA #$00
	STA !PurpleOn
	STA !BossExtra
	STA !FillLeft
	STA !BossArm
	REP #$20
	LDA.w #$5903
	STA $7E0454
	SEP #$20
	PHY
	LDX.w #ZC_BlueDMA
	JSR QueueDMA
	PLY
+	LDX.w #$0018
	LDA #$E0
	RTL

BarTick:
	; bar state 2 (every frame). Y/X 16-bit, A 8-bit
	LDY $1F1F
	LDA !BossArm
	BEQ .fill
	LDA $0027,y
	AND #$7F
	CMP #$20
	BNE .fill
	LDA #$00                ; normal bar full: start filling the purple bar
	STA !BossArm
	LDA !BossTarget
	STA !FillLeft
.fill:
	LDA !FillLeft
	BEQ .chk
	DEC A
	STA !FillLeft
	LDA !BossExtra
	INC A
	STA !BossExtra
	LDA $0027,y
	ORA #$80
	STA $0027,y
	LDA !FillLeft
	AND #$01
	BNE .chk
	PHP
	PHB
	LDA #$1F                ; sound for filling the bar
	JSL $81802B
	PLB
	PLP
	LDY $1F1F
.chk:
	LDA $0027,y
	BMI .draw
	JML $8393C0             ; RTS
.draw:
	AND #$7F
	STA $00
	LDA !BossExtra
	BNE .double
	JML $839331             ; original drawing
.double:
	; lower section: purple (tile $C4); upper section: full normal bar (tile $80)
	STA $00
	LDA #$40
	STA $01
	LDX.w #$0004
.p1:
	LDA $00
	BEQ .p1end
	SEC
	SBC #$08
	STA $00
	BMI .p1part
	LDA $01
	STA $6041,x
	SEC
	SBC #$10
	STA $01
	LDA #$C4
	STA $6042,x
	INX #4
	BRA .p1
.p1part:
	ASL $00
	LDA $01
	SEC
	SBC $00
	STA $6041,x
	SEC
	SBC #$10
	STA $01
	LDA #$C4
	STA $6042,x
	INX #4
.p1end:
	LDA $0027,y
	AND #$7F
	STA $0027,y
	LDA #$20
	SEC
	SBC !BossExtra
	STA $00
.p2:
	LDA $00
	SEC
	SBC #$08
	STA $00
	BMI .p2part
	LDA $01
	STA $6041,x
	SEC
	SBC #$10
	STA $01
	LDA #$80
	STA $6042,x
	INX #4
	BRA .p2
.p2part:
	ASL $00
	LDA $01
	SEC
	SBC $00
	STA $6041,x
	SEC
	SBC #$10
	STA $01
	LDA #$80
	STA $6042,x
	INX #4
	LDA $01
	STA $6041,x
	LDA #$84
	STA $6042,x
	JML $8393C0

ZC_PurpleDMA:
	db $02 : dw $6C40,$0040 : dl ZC_PurpleTile : dw $6D40,$0040 : dl ZC_PurpleTile
ZC_BlueDMA:
	db $02 : dw $6C40,$0040 : dl ZC_BlueTile : dw $6D40,$0040 : dl ZC_BlueTile
incsrc zc_bar.asm
incsrc zc_rush.asm

org $8D80E1
	dl ZC_Set4B&$7FFFFF
org $8D80F0
	dl ZC_Set50&$7FFFFF

ZC_Bank = $F0
incsrc zc_data.asm

