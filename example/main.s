; Minimal bare-metal Jaguar program: a square moved with the joypad on a 320x200 RGB16 picture.
; It is SKILL.md put together (startup, video, object list, VBlank interrupt, Blitter, joypad).
; Built by build.py: linked at $4000, copied there from the cartridge by boot.s.
	.include	"JAGUAR.INC"

STACK	equ	$1ffff0			; top of main RAM
FB	equ	$100000			; framebuffer, phrase aligned
FBW	equ	320
FBH	equ	200
PHR	equ	80			; phrases per line: 320 pixels x 2 bytes / 8
SIZE	equ	16			; the square
FBFLAGS	equ	PITCH1|PIXEL16|WID320|XADDPHR

	.text
start:	move.w	#$2700,sr
	lea	STACK,a7
	move.l	#0,D_CTRL		; stop both RISCs first (rule 4)
	move.l	#0,G_CTRL
	nop
	nop
	nop
	nop
	move.l	#0,D_FLAGS
	move.l	#0,G_FLAGS
	move.l	#$00070007,G_END	; big-endian
	move.l	#$00070007,D_END
	move.w	#$100,JOYSTICK		; audio on

	lea	crash,a0		; exceptions: a colour instead of a silent hang (rule 12)
	move.l	a0,$8			; bus error
	move.l	a0,$c			; address error
	move.l	a0,$10			; illegal instruction
	move.l	a0,$14			; division by zero

	; the object processor onto our own stop object (rule 7)
	clr.l	mystop
	move.l	#STOPOBJ,mystop+4
	lea	set_olp_img,a0
	lea	set_olp,a1
	move.w	#(set_olp_end-set_olp)/4-1,d0
.cp:	move.l	(a0)+,(a1)+
	dbra	d0,.cp
	move.l	#mystop,d0
	bsr	gpu_set_olp

	; RAM is NOT zero at power-on: clear every variable
	lea	vars,a0
	move.w	#(vars_end-vars)/4-1,d0
.cl:	clr.l	(a0)+
	dbra	d0,.cl
	move.w	#148,xpos
	move.w	#92,ypos

	bsr	video
	bsr	build_list
	moveq	#0,d0			; clear the framebuffer
	moveq	#0,d1
	move.l	#(FBH<<16)|FBW,d2
	bsr	fill
	move.l	#list,d0
	bsr	gpu_set_olp

	move.l	#vbl_isr,LEVEL0
	move.w	a_vde,d0
	ori.w	#1,d0			; VI must be odd
	move.w	d0,VI
	move.w	#C_VIDENA,INT1
	move.w	#$6c7,VMODE		; RGB16, pixel width 4 (square pixels)
	move.w	#$2000,sr

loop:	move.w	frames,d0		; one turn per VBlank
.wt:	stop	#$2000			; sleep: no polling on the bus
	cmp.w	frames,d0
	beq.s	.wt
	moveq	#0,d1			; erase the square, move it, draw it
	bsr	square
	bsr	read_pad
	btst	#JOY_LEFT,d0
	beq.s	.nl
	subq.w	#4,xpos			; steps of 4 pixels = 1 phrase (phrase mode blits)
.nl:	btst	#JOY_RIGHT,d0
	beq.s	.nr
	addq.w	#4,xpos
.nr:	btst	#JOY_UP,d0
	beq.s	.nu
	subq.w	#2,ypos
.nu:	btst	#JOY_DOWN,d0
	beq.s	.nd
	addq.w	#2,ypos
.nd:	move.w	xpos,d0			; stay inside the picture
	bpl.s	.x0
	moveq	#0,d0
.x0:	cmp.w	#FBW-SIZE,d0
	ble.s	.x1
	move.w	#FBW-SIZE,d0
.x1:	move.w	d0,xpos
	move.w	ypos,d0
	bpl.s	.y0
	moveq	#0,d0
.y0:	cmp.w	#FBH-SIZE,d0
	ble.s	.y1
	move.w	#FBH-SIZE,d0
.y1:	move.w	d0,ypos
	move.l	#$f83ff83f,d1		; red + green = yellow, 2 pixels
	bsr	square
	bra	loop

; the square at xpos, ypos in colour d1
square:	move.w	ypos,d0
	swap	d0
	move.w	xpos,d0
	move.l	#(SIZE<<16)|SIZE,d2
; Blitter fill: d0 = y<<16|x (x a multiple of 4), d1 = 2 pixels, d2 = rows<<16|pixels
fill:	bsr.s	blit_wait
	move.l	#FB,A1_BASE
	move.l	#FBFLAGS,A1_FLAGS
	move.l	d0,A1_PIXEL
	moveq	#0,d3
	move.l	d3,A1_CLIP
	move.l	#(1<<16),d3		; next line: y + 1, x back to the left
	sub.w	d2,d3
	move.l	d3,A1_STEP
	move.l	d1,B_PATD
	move.l	d1,B_PATD+4
	move.l	d2,B_COUNT
	move.l	#PATDSEL|UPDA1,B_CMD	; last: it starts the blit
blit_wait:
	move.l	B_CMD,d3
	btst	#0,d3
	beq.s	blit_wait
	rts

; display window (Atari's formula) -> a_vdb, a_vde
video:	move.w	CONFIG,d0
	andi.w	#VIDTYPE,d0
	beq.s	.pal
	move.w	#NTSC_WIDTH,d3
	move.w	#NTSC_HMID,d2
	move.w	#NTSC_VMID,d6
	move.w	#NTSC_HEIGHT,d4
	bra.s	.set
.pal:	move.w	#PAL_WIDTH,d3
	move.w	#PAL_HMID,d2
	move.w	#PAL_VMID,d6
	move.w	#PAL_HEIGHT,d4
.set:	lsr.w	#1,d3			; WIDTH/2
	sub.w	d3,d2
	addq.w	#4,d2
	move.w	d2,HDB1
	move.w	d2,HDB2
	subq.w	#1,d3
	ori.w	#$400,d3
	move.w	d3,HDE
	move.w	d6,d5
	sub.w	d4,d5
	move.w	d5,a_vdb
	add.w	d4,d6
	move.w	d6,a_vde
	sub.w	#FBH,d4			; the picture's first half-line: centred, even
	add.w	d5,d4
	andi.w	#$fffe,d4
	move.w	d4,bmp_y
	move.w	d5,VDB
	move.w	#$ffff,VDE
	move.w	#0,BG
	move.l	#0,BORD1		; BORD1 and BORD2
	rts

; list: branch (below the display -> stop), branch (above -> stop), pad, bitmap, stop
build_list:
	lea	list,a0
	move.l	#stopobj,d3
	move.w	a_vde,d0
	move.w	#2,d1			; VC > YPOS
	bsr.s	branch
	move.w	a_vdb,d0
	move.w	#1,d1			; VC < YPOS
	bsr.s	branch
	lea	bitmap,a0
	move.l	#FB>>3,d0
	moveq	#11,d1
	lsl.l	d1,d0			; DATA
	move.l	d3,d1
	lsr.l	#3,d1
	move.l	d1,d2
	lsr.l	#8,d2
	or.l	d2,d0			; LINK, high bits
	andi.l	#$ff,d1
	ror.l	#8,d1			; LINK, low 8 bits
	or.l	#(FBH<<14)|BITOBJ,d1
	moveq	#0,d2
	move.w	bmp_y,d2
	lsl.l	#3,d2
	or.l	d2,d1
	move.l	d0,(a0)+
	move.l	d1,(a0)+
	move.l	d0,phrase0		; the OP rewrites this phrase: the ISR restores it
	move.l	d1,phrase0+4
	move.l	#PHR>>4,(a0)+
	move.l	#16|(4<<12)|(1<<15)|(PHR<<18)|((PHR&15)<<28),(a0)+
	clr.l	stopobj
	move.l	#STOPOBJ,stopobj+4
	rts
; branch object at a0: CC d1, YPOS d0, to d3
branch:	move.l	d3,d2
	lsr.l	#8,d2
	lsr.l	#3,d2
	move.l	d2,(a0)+		; LINK, high bits
	move.l	d3,d2
	lsr.l	#3,d2
	andi.l	#$ff,d2
	ror.l	#8,d2			; LINK, low 8 bits
	andi.l	#$7ff,d0
	lsl.l	#3,d0
	or.l	d0,d2
	ext.l	d1
	moveq	#14,d0
	lsl.l	d0,d1
	or.l	d1,d2
	or.l	#BRANCHOBJ,d2
	move.l	d2,(a0)+
	rts

crash:	move.w	#$2700,sr
	move.w	#$07c0,BG		; blue background = a 68000 exception
.hang:	bra.s	.hang

vbl_isr:
	move.l	phrase0,bitmap
	move.l	phrase0+4,bitmap+4
	addq.w	#1,frames
	move.w	#C_VIDCLR|C_VIDENA,INT1	; acknowledge
	move.w	#0,INT2			; always: gives the bus priority back
	rte

; d0 = buttons (1 = pressed), bit numbers in JAGUAR.INC
read_pad:
	move.l	#$f0fffffc,d1
	moveq	#-1,d2
	move.w	#$81fe,JOYSTICK
	move.l	JOYSTICK,d0
	or.l	d1,d0
	ror.l	#4,d0
	and.l	d0,d2
	move.w	#$81fd,JOYSTICK
	move.l	JOYSTICK,d0
	or.l	d1,d0
	ror.l	#8,d0
	and.l	d0,d2
	move.w	#$81fb,JOYSTICK
	move.l	JOYSTICK,d0
	or.l	d1,d0
	rol.l	#6,d0
	rol.l	#6,d0
	and.l	d0,d2
	move.w	#$81f7,JOYSTICK
	move.l	JOYSTICK,d0
	or.l	d1,d0
	rol.l	#8,d0
	and.l	d0,d2
	not.l	d2
	move.l	d2,d0
	rts

; d0 = list address: the GPU writes OLP and stops (it must be idle, with set_olp loaded)
gpu_set_olp:
	swap	d0			; OLP is word-swapped
	move.l	d0,olp_val
	move.l	#set_olp,G_PC
	move.l	#RISCGO,G_CTRL
.wt:	move.l	G_CTRL,d0
	btst	#0,d0
	bne.s	.wt
	rts

	.long
set_olp_img:
	.gpu
	.org	$f03000
set_olp:
	movei	#olp_val,r1
	load	(r1),r0
	movei	#OLP,r2
	store	r0,(r2)
	movei	#G_CTRL,r1
	moveq	#0,r3
	store	r3,(r1)
	nop
	nop
	.long
olp_val: dc.l	0
set_olp_end:
	.68000

	.bss
	.qphrase
list:	ds.l	4			; the 2 branches, padding to 16 bytes
bitmap:	ds.l	4
stopobj: ds.l	2
mystop:	ds.l	2
phrase0: ds.l	2
vars:
frames:	ds.w	1
xpos:	ds.w	1
ypos:	ds.w	1
a_vdb:	ds.w	1
a_vde:	ds.w	1
bmp_y:	ds.w	1
vars_end:
	.end
