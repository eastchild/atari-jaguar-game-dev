; cartridge entry, linked at $802000 (at most $fc bytes): stops both RISCs, copies the program to RAM, starts it
	.include	"JAGUAR.INC"
	.text
boot:	move.w	#$2700,sr
	lea	$3ff0,a7
	move.l	#0,D_CTRL		; before filling RAM: the boot ROM leaves the DSP running
	move.l	#0,G_CTRL
	nop
	nop
	nop
	nop
	move.l	#0,D_FLAGS
	move.l	#0,G_FLAGS
	lea	$802100,a0
	lea	$4000,a1
	move.l	$8020fc,d0		; program size, written by build.py
	addq.l	#3,d0
	lsr.l	#2,d0
.c:	move.l	(a0)+,(a1)+
	subq.l	#1,d0
	bne.s	.c
	jmp	$4000
