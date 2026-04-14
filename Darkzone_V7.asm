/* ------------------------------------------------------------------------------------------------
DarkZone Flashback 2019 "Concept & Work in Progress"

This little "demo" was put together early 2019 as a concept to get back into a bit of 6502 asm, 
but was in the end used for a submission to the Flashback retro 8-bit comp in June 2019. It was
never finished and is not optimised, so "approach with caution". ;-P

This is a logo that rotates around the x axis. Does not have line clipping at screen border yet.
Use F6 to move logo 1 pixel to left, and F7 to move the logo to the right. 

This code is updated to include line clipping. Using the Cohen Sutherland Algorithm
(URL: https://code4run.com/line-clipping-algorithm-cohen-sutherland/ ), which is easier
to understand & implement than the others. Its not the fastest, so optimizations can be done. 

Line drawing code based on Robert Huehn's "Graphics V1.0" high speed graphic routines code.
Transactor, Jan 1988: http://csbruce.com/cbm/transactor/pdfs/trans_v9_i02.pdf (page 18 onwards)
------------------------------------------------------------------------------------------------ */
#import "macros/macros.asm"

.var dzlogo_colors = LoadBinary("bitmaps/darkzone_colors.bin")
.var dzlogo_bitmap = LoadBinary("bitmaps/darkzone_bitmap.bin")
.var bitmap_colors = LoadBinary("bitmaps/alieno1_screen.raw")
.var bitmap_bitmap = LoadBinary("bitmaps/alieno1_bitmap.raw")
.var part_1_music = LoadSid("resources/Active_Intro_14.sid")

// Hires bitmap mode setup
.var vic_bank=2 				// vic bank 2 = 32768 ($8000-$BFFF)
.var vic_base=$4000*vic_bank    		// a VIC-II bank indicates a 16K region. vic base = 32768 (0x8000)
.var screen_memory=$0c00 + vic_base		// screen memory = 3072 ($0c00) + 32768 = 35840 (0x8c00)
.var bitmap_address=$2000 + vic_base 		// bitmap address = 8192 ($2000) + 32768 = 40960 (0xa000)

// Text mode screen mode setup
.var text_mode_screen_memory=vic_base		// text memory = $8000. Charset in $1000 which is in bank 2 mapped to character rom

// Used in macro for copy memory chunk
.var sourceaddr = $8060 
.var destaddr = $6300 
.var destend = $8000 

// ZERO PAGE VARIABLES 
// [Line drawing data] -----------------------------------------------------------------------
// using zpage pseudo registers for greater speed
.const r0=$02	// x1, have to use two bytes as screen width is 320
.const r1=$04	// y1
.const r2=$06	// x2, have to use two bytes as screen width is 320
.const r3=$08 	// y2
.const r4=$0a
.const r5=$0c
.const r6=$0e
.const r7=$10
.const r8=$12
.const r9=$14

// The bitmap pointer has to reside in zero page because of the indirect addressing mode used
.const bitmap_pointer = $16
.const screen_color_pointer = $18

.const charpos_temp_lo = $20
.const charpos_temp_hi = $21

.const sourceptr = $fb
.const destptr = $fd


// ZERO PAGE VARIABLES **************

.const part_1_irq0line = 16
//.const part_1_textmodeswitchline = 241
.const part_1_textmodeswitchline = 225
.const part_1_rastercolorline = 250

//.const part_2_irq0line = 16
//.const part_2_textmodeswitchline = 234
//.const part_2_rastercolorline = 250

.label border_color = $d020

// split raster variables
.label screen_control_register_1 = $d011 	// control register 1
.label screen_control_register_2 = $d016 	// control register 2
.label intno  = $fb 			// interrupt counter 

// sub routines later use coordinate names even though they reference the zero page registers
.const x1 = r0
.const y1 = r1
.const x2 = r2
.const y2 = r3

// sub routines later use these descriptive names even though they reference the zero page registers
.const dx = r4 	// delta x
.const dy = r5 	// delta y
.const xi = r5+1 	// l/r flag
.const yi = r6 	// u/d flag
.const base = r7 	// base of pixel addr
.const m = r6+1 	// pixel mask
.const c = r8 	// count
.const r = r9

.const xc = r0
.const yc = r1
.const ptemp = r6+1
// [Line drawing data] -----------------------------------------------------------------------



BasicUpstart2(start)


* = $3400 "Main Code"

start:   
	//// bits 0-2 > %x10: RAM visible at $A000-$BFFF; KERNAL ROM visible at $E000-$FFFF.
	//// http://www.awsm.de/mem64/?fbclid=IwAR1NmZ-i-bOoJlYiyXTxPtGVpGYF_eAXo8Ksr7xVamqgvSNsE1xtNyeskr8
	//lda #%00110110
	//sta $01

	jmp dz_logo

	// jump table
bmon:	jmp ibmon			// turn on bit map at $a000
bmoff:	jmp ibmoff		// back to normal text
bmclr:	jmp bitmap_screen_clear	// clear bit map $a000-bf40
	
txclr:	jmp itxclr		// set bit map colour at $8c00
plot:	jmp iplot			// line draw

// pixel masks
bitab: 	.byte 128,64,32,16,8,4,2,1

	
lotab:	//lotab =* ; base addresses
hitab:	//hitab =*+1 ; in kick assembler you can solve this by adding a byte reference in the lda command itself: lda hitab+1,x

	.word $a000,$a140,$a280,$a3c0
	.word $a500,$a640,$a780,$a8c0
	.word $aa00,$ab40,$ac80,$adc0
	.word $af00,$b040,$b180,$b2c0
	.word $b400,$b540,$b680,$b7c0
	.word $b900,$ba40,$bb80,$bcc0
	.word $be00

// turn on bit map at $a000
// see https://www.atarimagazines.com/compute/issue43/208_1_Bitmap_Graphics_On_The_64.php
// for details on the vic settings that are configured below. Especially which screen * bitmap 
// memory block is set based on bitmap flags set in the vic
ibmon:


	SwitchVICBank(vic_bank)
//	lda $dd00 		// $dd00 = 56576
//	and #%00110000 		// #$30 = #%00110000 .. use AND to set the respective bytes
//	ora #%00000001 		// #$01 = #%00000001 .. use OR to clear respective bytes
//	// setting VIC memory to 32768–49151 (bit 1 and 0 control which memory block is used). 
//	// here 01 is used, which is #$8000-#$bfff
//	sta $dd00			// // $dd00 = 56576 .. set the memory block that will be used for 8k bitmap

	//SetHiresBitmapMode()
//	lda #%00111011 		// #%00111011 >> setting bit #5 which turns on standard bitmap mode
//	sta $d011 		// $d011 = 53265

	SetScreenMemory(screen_memory - vic_base) 	// (screen_memory - vic_base) = (32768-32768)=0 ($0000)
	//WaitForSpace()
	SetBitmapAddress(bitmap_address - vic_base)	// (bitmap_address - vic_base) = (35840-32768)=3072 ($0c00)
	// now two more areas within this 16k block has to be set. one for the 8k bitmap and one for the 1k screen memory
	// bit 7,6,5,4 = screen memory
	// bit 3       = bitmap
	// bit 2,1,0   = not used

	// here we are setting %0011 for screen memory block 3
	// here we are setting 1 for bitmap memory block
	// screen memory starts at: 32768+3072=35840 ($8c00) 	16384+7168=23552     16384+8192=24576
	// bitmap memory starts at: 32768+8192=40960 ($a000)


	// here we are setting %0011 for screen memory block 2 > 16384–32767 > 0x4000-0x7fff
	// here we are setting 1 for bitmap memory block
	// screen memory starts at: 16384+3072=19456 ($4c00)
	// bitmap memory starts at: 16384+8192=24576 ($6000)
//	lda #%00111000
//	sta $d018

	rts

// back to normal text
ibmoff:
	lda $dd00
	and #$30
	ora #$03
	sta $dd00
	lda #$1b
	sta $d011
	lda #$15
	sta $d018
	rts


// clear bit map $a000-bf40 | improved syntax for better readability
// unrolled loop to fill 8000 bytes of screen bitmap // 32 * 250 = 8000
bitmap_screen_clear:
	lda #$00
	tax
clear1: 	sta $a000,x
	sta $a100,x
	sta $a200,x
	sta $a300,x
	sta $a400,x
	sta $a500,x
	sta $a600,x
	sta $a700,x
	sta $a800,x
	sta $a900,x
	sta $aa00,x
	sta $ab00,x
	sta $ac00,x
	sta $ad00,x
	sta $ae00,x
	sta $af00,x
	sta $b000,x
	sta $b100,x
	sta $b200,x
	sta $b300,x
	sta $b400,x
	sta $b500,x
	sta $b600,x
	sta $b700,x
	sta $b800,x
	sta $b900,x
	sta $ba00,x
	sta $bb00,x
	sta $bc00,x
	sta $bd00,x
	sta $be00,x
	sta $bf00,x
	dex
	bne clear1
	rts


// set bit map colour at $8c00
// The Background Pixel Color is defined by Bits#0 - Bit#3 of the corresponding Byte in Screen RAM.
// The Foreground Pixel Color is defined by Bits#4 - Bits#7 - again from the corresponding Byte in Screen RAM. 
itxclr:
	// bits in the bitmap are derived by the following binary setting.
	// bits 7,6,5,4 = foreground color
	// bits 3,2,1,0 = background color
	// see ftp://www.zimmers.net/pub/cbm/c64/manuals/C64_Users_Guide.pdf (page 161) for colors
	// https://www.c64-wiki.com/wiki/Color
	lda #%10110000
	ldx #250
col1: 	sta $8bff,x
	sta $8cf9,x
	sta $8df3,x
	sta $8eed,x
	dex
	bne col1
	rts

// fast line draw
linedraw:
	/* ------------------------------------------------------------------------------------------------
	// variables past through zero page, and using corrected variables for x & y line coordinates:
	.const x1 = r0
	.const y1 = r1
	.const x2 = r2
	.const y2 = r3

	// variables that are being altered within this routine:
	.const dx = r4 	// delta x
	.const dy = r5 	// delta y
	.const xi = r5+1 	// l/r flag
	.const yi = r6 	// u/d flag
	.const base = r7 	// base of pixel addr
	.const m = r6+1 	// pixel mask
	.const c = r8 	// count
	.const r = r9
	------------------------------------------------------------------------------------------------ */

	ldx #0 		// xinc=right
	ldy #0 		// yinc=down
	lda x2 		// calculate dx=x2-x1
	sec
	sbc x1
	sta dx
	lda x2+1
	sbc x1+1
	sta dx+1
	bcs dr1
	dex 		// dx<0, xinc=left
	lda #1
	sbc dx
	sta dx
	lda #0
	sbc dx+1
	sta dx+1
dr1: 	lda y2 		// dy=y2-y1
	sec
	sbc y1
	bcs dr2
	dey 		// dy<0, yinc=up
	eor #$ff 		// dy=abs(dy)
	adc #1
dr2: 	sta dy
	stx xi
	sty yi
	lda y1 		// plot (x1,y1)
	and #7
	tay
	eor y1
	lsr
	lsr
	tax
	lda x1
	and #$f8
	adc lotab,x
	sta base 		// save base
	lda hitab+1,x
	adc x1+1
	sta base+1
	lda x1
	and #7
	tax
	lda bitab,x
	sta m 		// save mask
	ora (base),y
	sta (base),y
	lda dx+1
	bne dri
	lda dx 		// (dx>=dy)
	cmp dy
	bcs dri
	jmp drii
dri: 			// case i -1<slope<1
	lda dx+1
	sta c+1 		// c=dx
	lsr
	sta r+1 		// r=dx/2
	lda dx
	sta c
	ror
	sta r
	lda c
	ora c+1
	beq dr9 		// if single point
dr3: 	lda xi
	bmi dr4
	lsr m 		// right
	bcc dr5
	ror m
	lda base
	adc #8
	sta base
	bcc dr5
	inc base+1
	bne dr5
dr4: 	asl m 		// left
	bcc dr5
	rol m
	lda base
	sbc #7
	sta base
	bcs dr5
	dec base+1
dr5: 	lda r 		// r=r+dy
	clc
	adc dy
	sta r
	bcc dr6
	inc r+1
dr6: 	sec
	sbc dx
	tax
	lda r+1
	sbc dx+1
	bcc dr8
	stx r 		// r>=dx,
	sta r+1 		// r=r-dx
	lda yi
	bmi dr7
	iny 		// down
	cpy #8
	bcc dr8
	ldy #0
	lda base
	adc #$3f
	sta base
	lda base+1
	adc #1
	bcc dr18
dr7: 	dey 		// up
	bpl dr8
	ldy #7
	lda base
	sbc #$40
	sta base
	lda base+1
	sbc #1
dr18: 	sta base+1
dr8: 	lda (base),y
	ora m
	sta (base),y 	// plot (x,y)
	dec c
	bne dr3
	dec c+1
	beq dr3 		// next
dr9: 	rts

drii: 			// -1>slope>1
	lda dy
	beq dr15 		// single point
	sta c 		// c=dy
	lsr
	sta r 		// r=dy/2
dr10: 	lda yi
	bmi dr11
	iny 		// down
	cpy #8
	bcc dr12
	ldy #0
	lda base
	adc #$3f
	sta base
	lda base+1
	adc #1
	bcc dr19
dr11: 	dey 		// up
	bpl dr12
	ldy #7
	sec
	lda base
	sbc #$40
	sta base
	lda base+1
	sbc #1
dr19: 	sta base+1
dr12: 	ldx #0
	lda r 		// r=r+dx
	clc
	adc dx
	sta r
	inx
	sec
dr16: 	sbc dy
	bcs dr17
	dex
	beq dr14
dr17: 	sta r 		// r>=dy, r=r-dy
	lda xi
	bmi dr13
	lsr m 		// right
	bcc dr14
	ror m
	lda base
	adc #8
	sta base
	bcc dr14
	inc base+1
	bne dr14
dr13: 	asl m 		// left
	bcc dr14
	rol m
	lda base
	sbc #7
	sta base
	bcs dr14
	dec base+1
dr14: 	lda (base),y
	ora m
	sta (base),y 	// plot (x,y)
	dec c
	bne dr10 		// next
dr15: 	rts

// fast plot
/*
variables that are passed through using zero page registers:
.const xc = r0
.const yc = r1

// variables that are being altered within this routine:
.const base =r7
.const ptemp = r6+1
*/
iplot:
	lda yc
	and #7
	sta ptemp
	eor yc
	lsr
	lsr
	tax
	lda hitab+1,x
	adc xc+1
	sta base+1
	lda lotab,x
	sta base
	lda xc
	and #7
	tax
	eor xc
	adc ptemp
	tay
	lda (base),y
	ora bitab,x
	sta (base),y
	rts


// Calculate a vertex region code for a (x,y) coordinate pair
/*
  URL: https://code4run.com/line-clipping-algorithm-cohen-sutherland/
  URL: https://www.siggraph.org/education/materials/HyperGraph/scanline/clipping/clipsuco.htm
  1001 | 1000 | 1010
  ------------------
  0001 | 0000 | 0010
  ------------------
  0101 | 0100 | 0110
  --
  Inputs: 
  x_temp: Byte for x coordinate. 8 bit only.
  y_temp: Byte for y coordinate. 8 bit only.
  Outputs:
  xy_temp_region: Region code for x coordinate. Stored as a 8 bit value.
*/

//OutCode ComputeOutCode(double x, double y)
//{
//	OutCode code;
//	code = INSIDE;          // initialised as being inside of [[clip window]]
//
//	if (x < xmin)           // to the left of clip window
//		code |= LEFT;
//	else if (x > xmax)      // to the right of clip window
//		code |= RIGHT;
//	if (y < ymin)           // below the clip window
//		code |= BOTTOM;
//	else if (y > ymax)      // above the clip window
//		code |= TOP;
//
//	return code;
//}

//  1001 | 1000 | 1010
//  ------------------
//  0001 | 0000 | 0010
//  ------------------
//  0101 | 0100 | 0110
compute_vertex_region_code_xy_16bit: {

line_clip_area_calculate_region:
	lda #0
	sta xy_temp_region			// reset the region code as we are creating a new one

	//x<y
	//---- 
	//lda x
	//cmp y
	//lda x+1
	//sbc y+1
	//bcc lt
	// ---- 
	lda x_temp
	cmp xwmin
	lda x_temp+1
	sbc xwmin+1
	// can now use bmi or bpl for a postive or negative result
	// if x_temp < xwmin ... 40 - 50 .. result is negative
	bcc x_is_less_than_xwmin

	// next check is x is to the right of the window
	lda xwmax
	sbc x_temp
	lda xwmax+1
	sbc x_temp+1
	// 160 - 150 = 10 .. 120 - 150 = -30 
	bcc x_is_greater_than_xwmax

y_ywmin_check:
	// next check is y is above the window > only need to do 8 bit check as y is 200 pixels only
	sec
	lda y_temp
	sbc ywmin 		// 20 - 50 = -30
	bcc y_is_less_than_ywmin

	// next check is y is below the window > only need to do 8 bit check as y is 200 pixels only
	sec
	lda ywmax 		// 150 - 180 = -30
	sbc y_temp
	bcc y_is_more_than_ywmax

	// we are done.
	jmp compute_vertex_region_code_xy_done

y_is_less_than_ywmin:
	// y is above the window > set region code
	lda xy_temp_region 
	ora #%00001000
	sta xy_temp_region  
	jmp compute_vertex_region_code_xy_done

y_is_more_than_ywmax:
	// y is below the window > set region code
	lda xy_temp_region 
	ora #%00000100
	sta xy_temp_region  
	jmp compute_vertex_region_code_xy_done

x_is_greater_than_xwmax:
	// x is to the right of the window > set region code
	lda xy_temp_region
	ora #%00000010
	sta xy_temp_region 
	jmp y_ywmin_check

x_is_less_than_xwmin:
	// x is to the left of the window > set region code
	lda xy_temp_region
	ora #%00000001
	sta xy_temp_region
	jmp y_ywmin_check

compute_vertex_region_code_xy_done:
	// we have now computed the end point codes for all lines, and we need to check if accept or reject
	rts

}

CohenSutherlandLineClip: {

	// assume that the line will not be rejected
	lda #0
	sta clip_line_reject

	// Calculate the out codes for the two vertexes
	lda clip_line_x1
	sta x_temp
	lda clip_line_x1+1
	sta x_temp+1
	lda clip_line_y1
	sta y_temp
	//lda clip_line_y1+1
	//sta y_temp+1
	//jsr compute_vertex_region_code_xy_8bit
	jsr compute_vertex_region_code_xy_16bit
	// Region code is in xy_temp_region
	lda xy_temp_region
	sta vertex_region_code_1

	lda clip_line_x2
	sta x_temp
	lda clip_line_x2+1
	sta x_temp+1
	lda clip_line_y2
	sta y_temp
	//lda clip_line_y2+1
	//sta y_temp+1
	//jsr compute_vertex_region_code_xy_8bit
	jsr compute_vertex_region_code_xy_16bit
	lda xy_temp_region
	sta vertex_region_code_2
	// Both region codes have now been calculated
	
line_clip_area_check_line_vertexes: 
	// now have to check whether line's can be accepted or rejected
	// LDA BYTE1
	// EOR BYTE2
	// AND #$AB  ; $AB = %10101011 (binary)
	// The Z flag will be 1 (BEQ branches) if bits 7, 5, 3, 1, and 0 of BYTE1 
	// are the same as bits 7, 5, 3, 1, and 0 of BYTE2, and the Z flag will be 0 
	// (BNE branches) if they are not. 

	// Endpoint Left of window then set bit 1
	// Endpoint Right of window then set bit 2
	// Endpoint Below window then set bit 3
	// Endpoint Above window then set bit 4

	// this routine sets memory location $22 to "one" if the contents
	// of locations $20 and $21 are equal, and to "zero" if otherwise.

	lda vertex_region_code_1
	ora vertex_region_code_2
	// bitwise OR is 0: both points inside windo - trivially accept and exit loop
	bne check_region_and
	//lda #1
	//sta calc_intersect_bool
	rts
check_region_and:
	lda vertex_region_code_1
	and vertex_region_code_2
	// bitwise AND is not 0: both points share an outside zone (LEFT, RIGHT, TOP or BOTTOM), so both must be outside window: exit loop (accept is false)
	beq calculate_intersect  
	// set code to reject drawing line
	lda #1
	sta clip_line_reject
	rts
calculate_intersect:
	// At least one endpoint is outside the clip rectangle - pick it .. 
	// Read 's 4-bit code in order: Left-to-Right, Bottom-to-Top. 
	// When a set bit (1) is found, compute the intersection I of the corresponding window edge with the line from to . Replace with I and repeat the algorithm.
	// 1001 | 1000 | 1010
	// ------------------
	// 0001 | 0000 | 0010
	// ------------------
	// 0101 | 0100 | 0110
	// At least one endpoint is outside the  
	// rectangle, pick it. 
	// if (code1 != 0) 
	// 	code_out = code1; 
	// else
	// 	code_out = code2; 

	lda #%00000000
	cmp vertex_region_code_1
	beq vertex_region_code_1_zero
	// vertex_region_code_out = vertex_region_code_1
	lda vertex_region_code_1
	sta vertex_region_code_out
	jmp vertex_region_code_1_done
vertex_region_code_1_zero:
	// vertex_region_code_out = vertex_region_code_2
	lda vertex_region_code_2
	sta vertex_region_code_out
vertex_region_code_1_done:

	// 1001 | 1000 | 1010
	// ------------------
	// 0001 | 0000 | 0010
	// ------------------
	// 0101 | 0100 | 0110
	// check if the region code is to the left
	lda #%00000001
	eor vertex_region_code_out
	and #%00000001 		// $ab = %10101011 (binary)
	beq left_next
	jmp check_vertex_1_to_right
left_next:
	// endpoint is to the left - calculate clip
	// y = y1 + (y2 - y1) * (xwmin - x1) / (x2 - x1);
	// x = xmin;

	lda #1
	sta calc_intersect_temp_debug

	// (y2 - y1)
	sec 
	lda clip_line_y2
	sbc clip_line_y1
	sta calc_intersect_temp_1_low
	lda clip_line_y2+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_1_high

	// (xwmin - x1)
	sec
	lda xwmin
	sbc clip_line_x1
	sta calc_intersect_temp_2_low
	lda xwmin+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_2_high

	// (y2 - y1) * (xwmin - x1)
	lda calc_intersect_temp_1_low
	sta mulplr
	lda calc_intersect_temp_1_high
	sta mulplr+1
	lda calc_intersect_temp_2_low
	sta mulcnd
	lda calc_intersect_temp_2_high
	sta mulcnd+1
	lda #$0 			// must set partial to zero
	sta partial
	sta partial+1
	jsr smul16bit 		// perform the multiplication
	lda mulplr 		// move product to result
	sta result
	lda mulplr+1
	sta result+1

	lda result
	sta calc_intersect_temp_3_low
	lda result+1
	sta calc_intersect_temp_3_high

	// (x2 - x1)
	sec
	lda clip_line_x2
	sbc clip_line_x1
	sta calc_intersect_temp_4_low
	lda clip_line_x2+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_4_high

	// (y2 - y1) * (x_min - x1) / (x2 - x1)
	lda #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	lda calc_intersect_temp_3_low
	sta divend
	lda calc_intersect_temp_3_high
	sta divend+1
	lda calc_intersect_temp_4_low
	sta divsor
	lda calc_intersect_temp_4_high
	sta divsor+1
	jsr signed_divide_16_bit
	lda result2
	sta calc_intersect_temp_5_low
	lda result2+1
	sta calc_intersect_temp_5_high

	// y = y1 + (y2 - y1) * (xwmin - x1) / (x2 - x1);

	// Standard low byte addition - works for signed and unsigned. 
	clc
	lda clip_line_y1
	adc calc_intersect_temp_5_low
	sta y_temp
	
	// x = x_max
	lda xwmin
	sta calc_intersect_temp_7_low
	sta x_temp
	lda xwmin+1
	sta calc_intersect_temp_7_high
	sta x_temp+1
	
	jmp check_vertex_1_and_2

check_vertex_1_to_right:
	// 1001 | 1000 | 1010
	// ------------------
	// 0001 | 0000 | 0010
	// ------------------
	// 0101 | 0100 | 0110
	// check if the region code is to the left
	lda #%00000010
	eor vertex_region_code_out
	and #%00000010 		// $ab = %10101011 (binary)
	beq right_next
	jmp check_vertex_1_to_bottom
right_next:
	lda #2
	sta calc_intersect_temp_debug
	// x = xmax;
	// y = y1 + (y2 - y1) * (xmax - x1) / (x2 - x1);

	// (y2 - y1)
	sec 
	lda clip_line_y2
	sbc clip_line_y1
	sta calc_intersect_temp_1_low
	lda clip_line_y2+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_1_high

	// (xmax - x1)
	sec
	lda xwmax
	sbc clip_line_x1
	sta calc_intersect_temp_2_low
	lda xwmax+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_2_high

	// (y2 - y1) * (xmax - x1)
	lda calc_intersect_temp_1_low
	sta mulplr
	lda calc_intersect_temp_1_high
	sta mulplr+1
	lda calc_intersect_temp_2_low
	sta mulcnd
	lda calc_intersect_temp_2_high
	sta mulcnd+1
	lda #$0 			// must set partial to zero
	sta partial
	sta partial+1
	jsr smul16bit 		// perform the multiplication
	lda mulplr 		// move product to result
	sta result
	lda mulplr+1
	sta result+1

	lda result
	sta calc_intersect_temp_3_low
	lda result+1
	sta calc_intersect_temp_3_high

	// (x2 - x1)
	sec
	lda clip_line_x2
	sbc clip_line_x1
	sta calc_intersect_temp_4_low
	lda clip_line_x2+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_4_high

	// (y2 - y1) * (xmax - x1) / (x2 - x1)
	lda #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	lda calc_intersect_temp_3_low
	sta divend
	lda calc_intersect_temp_3_high
	sta divend+1
	lda calc_intersect_temp_4_low
	sta divsor
	lda calc_intersect_temp_4_high
	sta divsor+1
	jsr signed_divide_16_bit
	lda result2
	sta calc_intersect_temp_5_low
	lda result2+1
	sta calc_intersect_temp_5_high

	// y = y1 + (y2 - y1) * (xmax - x1) / (x2 - x1);
	// Standard low byte addition - works for signed and unsigned. 
	clc
	lda clip_line_y1
	adc calc_intersect_temp_5_low
	sta y_temp
	
	// x = x_max
	lda xwmax
	sta calc_intersect_temp_7_low
	sta x_temp
	lda xwmax+1
	sta calc_intersect_temp_7_high
	sta x_temp+1

	jmp check_vertex_1_and_2

check_vertex_1_to_bottom:
	// 1001 | 1000 | 1010
	// ------------------
	// 0001 | 0000 | 0010
	// ------------------
	// 0101 | 0100 | 0110

	lda #%00000100
	eor vertex_region_code_out
	and #%00000100
	beq bottom_next
	jmp check_vertex_1_to_top
bottom_next:
	// endpoint is to the bottom - calculate clip
	lda #3
	sta calc_intersect_temp_debug

	// x = x1 + (x2 - x1) * (ymax - y1) / (y2 - y1);
	// y = ymax;

	// (x2 - x1)
	sec 
	lda clip_line_x2
	sbc clip_line_x1
	sta calc_intersect_temp_1_low
	lda clip_line_x2+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_1_high

	// (ymax - y1)
	sec
	lda ywmax
	sbc clip_line_y1
	sta calc_intersect_temp_2_low
	lda ywmax+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_2_high

	// (x2 - x1) * (ymax - y1)
	lda calc_intersect_temp_1_low
	sta mulplr
	lda calc_intersect_temp_1_high
	sta mulplr+1
	lda calc_intersect_temp_2_low
	sta mulcnd
	lda calc_intersect_temp_2_high
	sta mulcnd+1
	lda #$0 			// must set partial to zero
	sta partial
	sta partial+1
	jsr smul16bit 		// perform the multiplication
	lda mulplr 		// move product to result
	sta result
	lda mulplr+1
	sta result+1

	lda result
	sta calc_intersect_temp_3_low
	lda result+1
	sta calc_intersect_temp_3_high

	// (y2 - y1)
	sec
	lda clip_line_y2
	sbc clip_line_y1
	sta calc_intersect_temp_4_low
	lda clip_line_y2+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_4_high

	// (x2 - x1) * (ymax - y1) / (y2 - y1)
	lda #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	lda calc_intersect_temp_3_low
	sta divend
	lda calc_intersect_temp_3_high
	sta divend+1
	lda calc_intersect_temp_4_low
	sta divsor
	lda calc_intersect_temp_4_high
	sta divsor+1
	jsr signed_divide_16_bit
	lda result2
	sta calc_intersect_temp_5_low
	lda result2+1
	sta calc_intersect_temp_5_high

	// x = x1 + (x2 - x1) * (ymax - y1) / (y2 - y1);
	// Standard low byte addition - works for signed and unsigned. 
	clc
	lda clip_line_x1
	adc calc_intersect_temp_5_low
	sta x_temp
	sta calc_intersect_temp_6_low
	lda clip_line_x1+1
	adc calc_intersect_temp_5_high
	sta x_temp+1
	sta calc_intersect_temp_6_high

	// y = ymax;
	lda ywmax
	sta calc_intersect_temp_7_low
	sta y_temp

	jmp check_vertex_1_and_2

check_vertex_1_to_top:
	// 1001 | 1000 | 1010
	// ------------------
	// 0001 | 0000 | 0010
	// ------------------
	// 0101 | 0100 | 0110
	lda #%00001000
	eor vertex_region_code_out
	and #%00001000
	beq top_next
	jmp check_vertex_1_and_2
top_next:
	lda #4
	sta calc_intersect_temp_debug

	// x = x1 + (x2 - x1) * (ymin - y1) / (y2 - y1);
	// y = ymin;

	// (x2 - x1)
	sec 
	lda clip_line_x2
	sbc clip_line_x1
	sta calc_intersect_temp_1_low
	lda clip_line_x2+1
	sbc clip_line_x1+1
	sta calc_intersect_temp_1_high

	// (ymin - y1)
	sec
	lda ywmin
	sbc clip_line_y1
	sta calc_intersect_temp_2_low
	lda ywmin+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_2_high

	// (x2 - x1) * (ymin - y1)
	lda calc_intersect_temp_1_low
	sta mulplr
	lda calc_intersect_temp_1_high
	sta mulplr+1
	lda calc_intersect_temp_2_low
	sta mulcnd
	lda calc_intersect_temp_2_high
	sta mulcnd+1
	lda #$0 			// must set partial to zero
	sta partial
	sta partial+1
	jsr smul16bit 		// perform the multiplication
	lda mulplr 		// move product to result
	sta result
	lda mulplr+1
	sta result+1

	lda result
	sta calc_intersect_temp_3_low
	lda result+1
	sta calc_intersect_temp_3_high

	// (y2 - y1)
	sec
	lda clip_line_y2
	sbc clip_line_y1
	sta calc_intersect_temp_4_low
	lda clip_line_y2+1
	sbc clip_line_y1+1
	sta calc_intersect_temp_4_high

	// (x2 - x1) * (ymin - y1) / (y2 - y1)
	lda #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	sta partial 		// 16x16 bit caclulatons - set to #0
	lda calc_intersect_temp_3_low
	sta divend
	lda calc_intersect_temp_3_high
	sta divend+1
	lda calc_intersect_temp_4_low
	sta divsor
	lda calc_intersect_temp_4_high
	sta divsor+1
	jsr signed_divide_16_bit
	lda result2
	sta calc_intersect_temp_5_low
	lda result2+1
	sta calc_intersect_temp_5_high

	// x = x1 + (x2 - x1) * (ymin - y1) / (y2 - y1)
	// Standard low byte addition - works for signed and unsigned. 
	clc
	lda clip_line_x1
	adc calc_intersect_temp_5_low
	sta x_temp
	sta calc_intersect_temp_6_low
	lda clip_line_x1+1
	adc calc_intersect_temp_5_high
	sta x_temp+1
	sta calc_intersect_temp_6_high

	// y = ymin;
	lda ywmin
	sta calc_intersect_temp_7_low
	sta y_temp

check_vertex_1_and_2:

	

	// need to check which endpoint we picked up & replace with new (x,y)
	lda vertex_region_code_out
	cmp vertex_region_code_1
	bne vertex_region_code_2_is_the_right_one
	// we picked up vertex_region_code_1, so replace its (x,y)
	
	lda x_temp
	sta clip_line_x1
	lda x_temp+1
	sta clip_line_x1+1
	lda y_temp
	sta clip_line_y1
	// compute new vertex_region_code_1
	lda clip_line_x1
	sta x_temp
	lda clip_line_x1+1
	sta x_temp+1
	lda clip_line_y1
	sta y_temp
	//jsr compute_vertex_region_code_xy_8bit
	jsr compute_vertex_region_code_xy_16bit
	lda xy_temp_region
	sta vertex_region_code_1
	jmp check_vertex_stored
vertex_region_code_2_is_the_right_one:
	// we picked up vertex_region_code_2, so replace its (x,y)

	lda x_temp
	sta clip_line_x2
	lda x_temp+1
	sta clip_line_x2+1
	lda y_temp
	sta clip_line_y2
	// compute new vertex_region_code_2
	lda clip_line_x2
	sta x_temp
	lda clip_line_x2+1
	sta x_temp+1
	lda clip_line_y2
	sta y_temp
	
	//jsr compute_vertex_region_code_xy_8bit
	jsr compute_vertex_region_code_xy_16bit
	
	lda xy_temp_region
	sta vertex_region_code_2

check_vertex_stored:
	jmp line_clip_area_check_line_vertexes
}

textbox: {
    .const x1 = 0
    .label y1 = $16
    .label x2 = $27
    .label y2 = $18
    .label _8 = $b
    .label z = 5
    .label i = 2
    .label x = 3
    .label y = 4
    .label _31 = $b
    jsr draw_window
    ldx #y1+1
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda #y1+1
    sta y
    lda #0
    sta i
    lda #1
    sta x
  b1:
    lda x
    clc
    adc z
    sta _8
    lda #0
    adc z+1
    sta _8+1
    clc
    lda _31
    adc #<text_mode_screen_memory
    sta _31
    lda _31+1
    adc #>text_mode_screen_memory
    sta _31+1
    ldy i
    lda textbox_text,y
    ldy #0
    sta (_31),y
    lda #$20
    ldy i
    cmp textbox_text,y
    bne b2
    iny
    ldx #0
  b3:
    lda textbox_text,y
    cmp #$20
    beq b5
    lda textbox_text,y
    cmp #0
    bne b4
  b5:
    txa
    clc
    adc x
    cmp #x2
    bcc b2
    cpx #x2
    bcc b6
  b2:
    inc i
    inc x
    lda #x2
    cmp x
    bne b8
    inc y
    lda #y2
    cmp y
    bne b9
    rts
  b9:
    ldx y
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda #1
    sta x
  b8:
    ldy i
    lda textbox_text,y
    cmp #0
    bne b1
    rts
  b6:
    inc y
    lda #y2
    cmp y
    bne b7
    rts
  b7:
    ldx y
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda #x1
    sta x
    jmp b2
  b4:
    iny
    inx
    jmp b3
}


// Perform binary multiplication of two unsigned 8-bit bytes into a 16-bit unsigned word
// mul8u(byte register(X) a)
mul8u: {
    .label b = $28
    .label mb = 7
    .label res = 5
    .label return = 5
    lda #0
    sta res
    sta res+1
  b1:
    cpx #0
    bne b2
    rts
  b2:
    txa
    and #1
    cmp #0
    beq b3
    lda res
    clc
    adc mb
    sta res
    lda res+1
    adc mb+1
    sta res+1
  b3:
    txa
    lsr
    tax
    asl mb
    rol mb+1
    jmp b1
}
draw_window: {
    .label _13 = $11
    .label _14 = $13
    .label _24 = $1b
    .label z = $d
    .label q = $f
    .label z_1 = 5
    .label y = 9
    .label z_2 = 5
    .label y3 = $a
    .label _27 = $11
    .label _28 = $13
    .label _29 = $15
    .label _30 = $d
    .label _31 = $17
    .label _32 = 5
    .label _33 = $19
    .label _34 = $f
    .label _35 = $1b
    ldx #textbox.y1
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda mul8u.return
    sta z
    lda mul8u.return+1
    sta z+1
    ldx #textbox.y2
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda mul8u.return
    sta q
    lda mul8u.return+1
    sta q+1
    ldx #1
  // draw horizontal lines
  b1:
    txa
    clc
    adc z
    sta _13
    lda #0
    adc z+1
    sta _13+1
    clc
    lda _27
    adc #<text_mode_screen_memory
    sta _27
    lda _27+1
    adc #>text_mode_screen_memory
    sta _27+1
    lda #$43
    ldy #0
    sta (_27),y
    txa
    clc
    adc q
    sta _14
    tya
    adc q+1
    sta _14+1
    clc
    lda _28
    adc #<text_mode_screen_memory
    sta _28
    lda _28+1
    adc #>text_mode_screen_memory
    sta _28+1
    lda #$43
    sta (_28),y
    inx
    cpx #textbox.x2
    bcc b1
    lda z
    clc
    adc #<text_mode_screen_memory
    sta _29
    lda z+1
    adc #>text_mode_screen_memory
    sta _29+1
    // draw upper corners
    lda #$55
    sta (_29),y
    clc
    lda _30
    adc #<text_mode_screen_memory+textbox.x2
    sta _30
    lda _30+1
    adc #>text_mode_screen_memory+textbox.x2
    sta _30+1
    lda #$49
    sta (_30),y
    lda #textbox.y1+1
    sta y
  // draw vertical lines
  b3:
    ldx y
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    lda z_1
    clc
    adc #<text_mode_screen_memory
    sta _31
    lda z_1+1
    adc #>text_mode_screen_memory
    sta _31+1
    lda #$42
    ldy #0
    sta (_31),y
    clc
    lda _32
    adc #<text_mode_screen_memory+textbox.x2
    sta _32
    lda _32+1
    adc #>text_mode_screen_memory+textbox.x2
    sta _32+1
    lda #$42
    sta (_32),y
    inc y
    lda y
    cmp #textbox.y2
    bcc b3
    lda q
    clc
    adc #<text_mode_screen_memory
    sta _33
    lda q+1
    adc #>text_mode_screen_memory
    sta _33+1
    // draw lower corners
    lda #$4a
    sta (_33),y
    clc
    lda _34
    adc #<text_mode_screen_memory+textbox.x2
    sta _34
    lda _34+1
    adc #>text_mode_screen_memory+textbox.x2
    sta _34+1
    lda #$4b
    sta (_34),y
    lda #textbox.y1+1
    sta y3
  // blank inside
  b5:
    ldx y3
    lda #mul8u.b
    sta mul8u.mb
    lda #0
    sta mul8u.mb+1
    jsr mul8u
    ldx #1
  b6:
    txa
    clc
    adc z_2
    sta _24
    lda #0
    adc z_2+1
    sta _24+1
    clc
    lda _35
    adc #<text_mode_screen_memory
    sta _35
    lda _35+1
    adc #>text_mode_screen_memory
    sta _35+1
    lda #$20
    ldy #0
    sta (_35),y
    inx
    cpx #textbox.x2
    bcc b6
    inc y3
    lda y3
    cmp #textbox.y2
    bcc b5
    rts
}


/* ------------------------------------------------------------------------------------------------
   Main program
------------------------------------------------------------------------------------------------ */

dz_logo:
	// bits 0-2 > %x10: RAM visible at $A000-$BFFF; KERNAL ROM visible at $E000-$FFFF.
	// http://www.awsm.de/mem64/?fbclid=IwAR1NmZ-i-bOoJlYiyXTxPtGVpGYF_eAXo8Ksr7xVamqgvSNsE1xtNyeskr8
	lda #%00110110
	sta $01

	// make sure that the scroller is by default on
	lda #1
	sta scroll_on_off
	lda #1			// have to start it at the first iteration. Can't do 0!
	sta textbox_update

	lda #0
	sta charpos
	sta charpos+1
	sta framecount

	lda #BLACK
	sta $d020
	sta $d021

	// init CIA Timer 		// this is requird to get the timer initialized for proper section timing later in the intro
	jsr clock_init

          // init music
          lda #part_1_music.startSong-1
          jsr part_1_music.init

	SwitchVICBank(vic_bank)
	CopyBitmap(Dzlogo_Bitmap, bitmap_address)
	CopyScreenMemory(Dzlogo_Colors, screen_memory)

	// fill text mode screen with space (' ') characters
	FillScreenMemory(text_mode_screen_memory, 32) 	// fill text screen with blank character. See https://www.c64-wiki.com/wiki/File:Zeichensatz-c64-poke1.jpg

	// IRQ setup - part 1
	sei
	// This causes the CPU to see RAM instead of KERNAL and
	// BASIC ROM at $E000-$FFFF and $A000-$BFFF respectively.
	//
	// This causes the CPU to see RAM everywhere except for
	// $D000-$E000, where the VIC-II, SID, CIA's etc are located.
	lda #$35
	sta $01
	// Setup raster IRQ
	SetupIRQ(irq_part1_0, part_1_irq0line, false)
	lda #0
	sta framecount
	cli

part_0_loop:
	jsr clock_get
	ldx seconds
	cpx #20
	bne part_0_loop

	ldx #2
	stx fill_direction 		// fill direction = wipe down ( <3 ) or up ( =3 )
	ldx #0
	stx y1_fill
	ldx #24
	stx y2_fill
	ldx #0
	stx bit_pattern_fill
	ldx #0
	stx color_fill
	jsr FillBitmapBlockRowsWithDirection

	// turn scroller off as we are now in part 2
	lda #0
	sta scroll_on_off
	// have to clear the scroller memory as we are goig to draw info text manually
	FillScreenMemory(text_mode_screen_memory, 32) 	// fill text screen with blank character. See https://www.c64-wiki.com/wiki/File:Zeichensatz-c64-poke1.jpg

	// text: "alien organics..."
	jsr textbox

	CopyBitmap(Bitmap, bitmap_address)
	CopyScreenMemory(Colors, screen_memory)

	ldx #0				// we are on the first vector object
	stx vector_object_iteration

part_2_1_loop:

	lda vector_object_iteration
	cmp #0
	bne part_2_2_section_jump
	jmp part_2_1_object
part_2_2_section_jump:
	jmp part_2_2_section
part_2_1_object:
	CopyBitmap(Bitmap, bitmap_address)
	CopyScreenMemory(Colors, screen_memory)
	// Clear out box in the middle of the screen
	lda #10 		// cell 10 = pixel 80
	sta X1_block
	lda #2 		// cell 8  = pixel 64
	sta Y1_block
	lda #29 		// cell 29 = pixel (29x8) = 232
	sta X2_block
	lda #10		// cell 16 = pixel (16*8) = 128
	sta Y2_block
	FillBitmapBlockRectangle(X1_block, Y1_block, X2_block, Y2_block, $0f, $f0)
	jmp part_2_1_calc_xy_plus_line_clip

part_2_2_section:

	lda vector_object_iteration
	cmp #1
	bne part_2_3_section_jump
	jmp part_2_2_object
part_2_3_section_jump:
	jmp part_2_3_section

part_2_2_object:
	CopyBitmap(Bitmap, bitmap_address)
	CopyScreenMemory(Colors, screen_memory)
	// Clear out box in the middle of the screen
	lda #10 		// cell 10 = pixel 80
	sta X1_block
	lda #8 		// cell 8  = pixel 64
	sta Y1_block
	lda #29 		// cell 29 = pixel (29x8) = 232
	sta X2_block
	lda #16		// cell 16 = pixel (16*8) = 128
	sta Y2_block
	FillBitmapBlockRectangle(X1_block, Y1_block, X2_block, Y2_block, $0f, $f0)
	Part2TextboxUpdate(1)
	jmp part_2_1_calc_xy_plus_line_clip

part_2_3_section:

	lda vector_object_iteration
	cmp #2
	bne part_2_4_section_jump
	jmp part_2_3_object
part_2_4_section_jump:
	jmp part_2_4_section

part_2_3_object:
	CopyBitmap(Bitmap, bitmap_address)
	CopyScreenMemory(Colors, screen_memory)
	// Clear out box in the middle of the screen
	lda #4 		// cell 10 = pixel 80
	sta X1_block
	lda #2 		// cell 8  = pixel 64
	sta Y1_block
	lda #15 		// cell 29 = pixel (29x8) = 232
	sta X2_block
	lda #10		// cell 16 = pixel (16*8) = 128
	sta Y2_block
	FillBitmapBlockRectangle(X1_block, Y1_block, X2_block, Y2_block, $0f, $f0)
	Part2TextboxUpdate(2)
	jmp part_2_1_calc_xy_plus_line_clip


part_2_4_section:




	// END IT??

part_2_1_calc_xy_plus_line_clip:
	// FIND VECTOR MID POIT ON X AXIS & UPDATE LINE CLIPPING BOX IN X DIRECTION
	// Find the vector mid point on the x axis
	sec
	lda X2_block
	sbc X1_block
	// A now hold the number of cells in the box
	// Have to divide by 2 to get the number of cells to get to the mid point of the box
	lsr 
	// Have to add in the number of cells that X1 is to get to the number of cells to mid point
	clc
	adc X1_block
	// A now has the number of cells that represent the mid point of the rectangle
	// Have to multiply with 8 to get the number of pixels that represent
	rol
	rol
	rol
	// A now has the pixels of the midpoint, which is where we will center the rotating object
	sta vector_object_midpoint_x

	// Find the vector mid point on the x axis
	sec
	lda Y2_block
	sbc Y1_block
	// A now hold the number of cells in the box
	// Have to divide by 2 to get the number of cells to get to the mid point of the box
	lsr 
	// Have to add in the number of cells that X1 is to get to the number of cells to mid point
	clc
	adc Y1_block
	// A now has the number of cells that represent the mid point of the rectangle
	// Have to multiply with 8 to get the number of pixels that represent
	rol
	rol
	rol
	// A now has the pixels of the midpoint, which is where we will center the rotating object
	sta vector_object_midpoint_y

	// Update line clipping window X coordinates
	lda X1_block
	rol
	rol
	rol
	sta xwmin 

	lda X2_block
	rol
	rol
	rol
	tax
	inx
	inx
	inx
	inx
	inx
	inx
	txa
	sta xwmax	

	lda Y1_block
	rol
	rol
	rol
	sta ywmin

	lda Y2_block
	rol
	rol
	rol
	tax
	inx
	inx
	inx
	inx
	inx
	inx
	txa
	sta ywmax

	lda #0
	sta xwmin+1
	sta ywmin+1
	sta xwmax+1
	sta ywmin+1

	jmp draw_object

	////// line clipping 


//xwmin: 		.byte 80,0		// left hand x-value of clipping window
//ywmin: 		.byte 64,0		// top hand y-value of clipping window
////xwmax: 		.byte 50,1		// right hand x-value of clipping window
//xwmax: 		.byte 240,0		// right hand x-value of clipping window
//ywmax:		.byte 136,0		// bottom hand y-value of clipping window



////	lda #24
////	sta wiper_temp
//	lda #24
//	sta wiper_temp_2
//
//display_loop:
//
//
////   y1_fill          : highest y row number that needs to be filled (highest up on screen)
////   y2_fill          : lowest y row number that needs to be filled (lowest on the screen). Needs to be a higher number than y1_fill
////   bit_pattern_fill : bit pattern that will be filled into bitmap memory
////   color_fill       : the color scheme that will apply to the filled cells
//	CopyBitmap(Bitmap, bitmap_address)
//	CopyScreenMemory(Colors, screen_memory)
//
//	ldx #0
//	stx y1_fill
//	ldx wiper_temp_2
//	stx y2_fill
//	ldx #0
//	stx bit_pattern_fill
//	ldx #0
//	stx color_fill
//	jsr FillBitmapBlockRows
//
//
//	dec wiper_temp_2
//	bne display_loop_2
//	jmp next_part
//display_loop_2:
//	jmp display_loop
//next_part:


//part_1_loop:
//	jsr clock_get
//	ldx seconds
//	cpx #5
//	bne part_1_loop
//
//	// update the text box at the bottom
//	Part2TextboxUpdate(1)
//
////	lda #4
////	sta waitloop_seconds
////	jsr waitloop
////	jsr clock_reset
//
//part_2_loop:
//	jsr clock_get
//	ldx seconds
//	cpx #10
//	bne part_2_loop
//
//	// update the text box at the bottom
//	Part2TextboxUpdate(2)
//
//part_3_loop:
//	jsr clock_get
//	ldx seconds
//	cpx #15
//	bne part_3_loop
//
//	// update the text box at the bottom
//	Part2TextboxUpdate(3)
//
//part_4_loop:
//	jsr clock_get
//	ldx seconds
//	cpx #20
//	bne part_4_loop

//	// Clear out box in the middle of the screen
//	lda #10 		// cell 10 = pixel 80
//	sta X1_block
//	lda #8 		// cell 8  = pixel 64
//	sta Y1_block
//	lda #29 		// cell 29 = pixel (29x8) = 232
//	sta X2_block
//	lda #16		// cell 16 = pixel (16*8) = 128
//	sta Y2_block
//
//	FillBitmapBlockRectangle(X1_block, Y1_block, X2_block, Y2_block, $0f, $f0)
//	Part2TextboxUpdate(4)

/*	// draw line clipping box
	lda xwmin
	sta x1
	lda xwmin+1
	sta x1+1
	lda ywmin
	sta y1
	lda ywmin+1
	sta y1+1
	lda xwmax
	sta x2
	lda xwmax+1
	sta x2+1
	lda ywmin
	sta y2
	lda ywmin+1
	sta y2+1
	jsr linedraw
	lda xwmin
	sta x2
	lda xwmin+1
	sta x2+1
	lda ywmax
	sta y2
	lda ywmax+1
	sta y2+1
	jsr linedraw
	lda xwmax
	sta x1
	lda xwmax+1
	sta x1+1
	lda ywmax
	sta y1
	lda ywmax+1
	sta y1+1
	jsr linedraw
	lda xwmax
	sta x2
	lda xwmax+1
	sta x2+1
	lda ywmin
	sta y2
	lda ywmin+1
	sta y2+1
	jsr linedraw
	// *************************
*/

//	FillBitmap(bitmap_address, $00)
//	FillScreenMemory(screen_memory, $f0)

//	jsr bmclr		// clear bit map $a000-bf40

/*
	// configure wide screen effect - URL: http://www.0xc64.com/2013/11/20/widescreen-effect/
	sei 		// set up interrupt
	lda #$7f
	sta $dc0d 	// turn off the CIA interrupts
	sta $dd0d
	and $d011 	// clear high bit of raster line
	sta $d011		

	ldy #50 		// trigger on first screen line
	sty $d012

	lda #<widetop 	// load interrupt address
	ldx #>widetop
	sta $0314
	stx $0315

	lda #$01 		// enable raster interrupts
	sta $d01a
	cli
	// ******************
*/

draw_object:

	// draw 3d cube
	lda #0
	sta rx 		// set rotaion angle to 0

cube_loop: 

	ldx rx 

	lda cos_tables, x
	sta cube_c

	lda sin_tables, x
	sta cube_s

	lda #0 		// loop counter for eight points (from 0 to 7) - for dz logo we need 16!!
	sta point_index

rotate_loop:
	// ROTATION ON X AXES ////////////////////////////////////////////////////////////////////////
	// computes yd(np) = (c*yt-s*z(np))/offset
	ldy point_index 	// Y = number representing which point we are working on now... 
	lda y_component,y 	// x_component = starting x vertexes coordinates in two's complement form
			// load starting x coordinate: A = 221
	sta temp_y 	// store temp x coordinate ( first coord = 221, temp_x = 221 )
	lda cube_c 	// first round = 0 ( A = 0 )
	sta multiplicand8 	// first round = 0 ( multiplcand8 = 0 )
	lda temp_y 	// first round = 221
	sta multiplier8 	// first round = 221
	jsr multiply_ab8 	// c * xt     ( first round: c = 0, temp_x = 221 )

	lda multiplier8
	sta prod 
	lda sum8 
	sta prod+1	// prod <--- c * xt

	ldy point_index

	lda cube_s
	sta multiplicand8
	lda z_component,y
	sta multiplier8

	jsr multiply_ab8 	// s * x(np)

	sec 
	lda prod+1
	sbc sum8
	sta prod+1
	lda prod
	adc multiplier8
	sta prod 		// prod <--- prod + s * z(np)

	jsr divide_prod_signed 	// divide prod by offset 64

	ldy point_index

	lda prod+1
	sta yd_component,y

	//computes zd(np) =(s*yt + c*z(np))/offset

	lda cube_s
	sta multiplicand8
	lda temp_y
	sta multiplier8

	jsr multiply_ab8 	// s * yt

	lda multiplier8
	sta prod
	lda sum8
	sta prod+1 	// prod <--- s * yt

	ldy point_index

	lda cube_c
	sta multiplicand8
	lda z_component,y
	sta multiplier8

	jsr multiply_ab8 	// c * z(np)

	clc 
	lda prod+1
	adc sum8 
	sta prod+1
	lda prod 
	adc multiplier8
	sta prod 		// prod <--- prod + c * z(np)

	jsr divide_prod_signed
	ldy point_index

	lda prod+1
	sta zd_component,y 

	lda x_component,y
	sta xd_component,y 	// rem x stays the same

	//////////////////////////////////////////////////////////////////////////////

	sta temp_z 	// used for the following formula 

	//////////////////////////////////////////////////////////////////////////////

	// ROTATION ON Y AXES ////////////////////////////////////////////////////////////////////////
	// computes xd(np) = (c*xt+s*zt)/offset

	ldy point_index 

	lda x_component, y 

	sta temp_x 

	lda c
	sta multiplicand8
	lda temp_x
	sta multiplier8 

	jsr multiply_ab8 		// c * xt

	lda multiplier8
	sta prod
	lda sum8
	sta prod+1 		// prod <--- c * xt

	ldy point_index 

	lda cube_s
	sta multiplicand8
	lda temp_z 
	sta multiplier8 

	jsr multiply_ab8 		// s*zt

	clc 
	lda prod+1
	adc sum8
	sta prod+1
	lda prod
	adc multiplier8
	sta prod 			// prod<---- prod+s*z(np) 

	jsr divide_prod_signed 	// divide prod by offset 64

	ldy point_index 

	lda prod+1
	sta xd_component, y

	// computes zd(np) =(c*zt-s*xt)/offset

	ldy point_index 

	lda c
	sta multiplicand8
	lda temp_z 
	sta multiplier8 

	jsr multiply_ab8 		// c * zt 

	lda multiplier8
	sta prod
	lda sum8
	sta prod+1 		// prod <--- c * zt 

	lda cube_s
	sta multiplicand8
	lda temp_x  
	sta multiplier8 

	jsr multiply_ab8 		// s*xt  

	sec
	lda prod+1
	sbc sum8
	sta prod+1
	lda prod
	sbc multiplier8
	sta prod 			// prod<---- prod-s*xt 

	jsr divide_prod_signed 	// divide prod by offset 64

	ldy point_index 

	lda prod+1
	sta zd_component, y

	// PROJECTS XD //////////////////////////////////////////////////////////////
	// vx = 160 + (x*fs)/(z + fs)

	lda zd_component,y 
	bpl positive_zd

	sec
	lda #$00
	sbc zd_component,y 
	tax 			// takes complement of zd and puts it in x
	lda projneg,x 		// loads negative volue of projection coefficient

	jmp skip_positive_zd

positive_zd:
	ldx zd_component,y 

	lda projpos,x 		// loads positive value of projection coefficient

skip_positive_zd:
	sta multiplicand8
	lda xd_component,y 		// now project yd
	sta multiplier8

	jsr multiply_ab8 		// projpos or neg * xd_component

	jsr divide_signed 		// / 64

	ldy point_index

	clc 
	lda sum8
//	adc #150			// we know that the middle of screen #160 will not cause problem
	adc vector_object_midpoint_x

	adc dzlogodataxyincrement
	bcs x1more
	sta vex, y
	lda #0
	sta vexx, y 
	jmp x1done

x1more: 	
	sta vex, y 		// x vertex
	lda #1
	sta vexx, y 
x1done:
	// jmp here
	// projects yd
	// vy = 100 + (y*fs)/(z + fs)

	lda zd_component, y 
	bpl positive_zd2

	sec
	lda #$00
	sbc zd_component,y 
	tax                     //takes complement of zd and puts it in x 

	lda projneg, x          //loads negative value of projection coefficient


	jmp skip_positive_zd2


positive_zd2:
	ldx zd_component, y    

	lda projpos, x          //loads positive value of projection coefficient 

skip_positive_zd2:

	sta multiplicand8
	lda yd_component, y     //now project yd  
	sta multiplier8 


	jsr multiply_ab8        //projpos or neg * xd_component 

	jsr divide_signed       // / 64

	ldy point_index 

	clc
	lda sum8
//	adc #100
	adc vector_object_midpoint_y
	sta vey,y               // y vertex 

	inc point_index 

	lda point_index 
//	cmp #08 			// compare against the number of points in the object that needs to rotate. cmp #08 is correct for the cube..
	cmp #16 			// compare against the number of points in the object that needs to rotate. cmp #08 is correct for the cube..
	bne jump_rotate_loop

	jmp here 


jump_rotate_loop:
	jmp rotate_loop

here: 
	// draws the cube

//kpress: 	jsr $ffe4
//f6:	cmp #139
//	bne f7
//	dec dzlogodataxyincrement
//	jmp kpressend
//f7:	cmp #136
//	bne kpressend
//	inc dzlogodataxyincrement
//	jmp kpressend
//	jmp kpress
//kpressend:

	//inc $d020
	//jsr bitmap_screen_clear
	FillBitmapBlockRectangle(X1_block, Y1_block, X2_block, Y2_block, $0f, $f0)


	lda #0		// load A = 0
	sta x1 		// sta 0 to zpage x1 (x1 coordinate)
	sta x1+1 		// sta 0 to zpage x1+1 (x1 coordinate)
	sta y1 		// sta 0 to zpage y1 (y1 coordinate)
	sta x2
	sta x2+1 		// sta 0 to zpage x2+1 (x2 coordinate)

	ldy #$00
	sta draw_count

// line clipping applied to the logo

	// draw top part of logo [start]
next_line_top_part_logo:
	ldy draw_count 
	lda vex,y 
	sta clip_line_x1
	lda vexx, y
	sta clip_line_x1+1
	lda vey,y
	sta clip_line_y1
	lda #0
	sta clip_line_y1+1
	iny
	inc draw_count
	lda vex,y 
	sta clip_line_x2
	lda vexx,y
	sta clip_line_x2+1
	lda vey,y 
	sta clip_line_y2
	lda #0
	sta clip_line_y2+1
	// clip the line if required
	jsr CohenSutherlandLineClip
	// check if we can reject the line
	lda clip_line_reject
	cmp #1
	beq reject_line1
	ldx clip_line_x1
	stx x1
	ldx clip_line_x1+1
	stx x1+1
	ldx clip_line_y1
	stx y1
	ldx clip_line_y1+1
	stx y1+1
	ldx clip_line_x2
	stx x2
	ldx clip_line_x2+1
	stx x2+1
	ldx clip_line_y2
	stx y2
	ldx clip_line_y2+1
	stx y2+1
	jsr linedraw
reject_line1:

	// check if you have reached the next to last line
	lda draw_count
	cmp #7
	bne next_line_top_part_logo

	ldy draw_count 
	lda vex,y 
	sta clip_line_x1
	lda vexx, y
	sta clip_line_x1+1
	lda vey,y
	sta clip_line_y1
	lda #0
	sta clip_line_y1+1
	ldy #0				// have to use the first point to finish off top part of logo
	lda vex,y 
	sta clip_line_x2
	lda vexx,y
	sta clip_line_x2+1
	lda vey,y 
	sta clip_line_y2
	lda #0
	sta clip_line_y2+1
	// clip the line if required
	jsr CohenSutherlandLineClip
	// check if we can reject the line
	lda clip_line_reject
	cmp #1
	beq reject_line2
	ldx clip_line_x1
	stx x1
	ldx clip_line_x1+1
	stx x1+1
	ldx clip_line_y1
	stx y1
	ldx clip_line_y1+1
	stx y1+1
	ldx clip_line_x2
	stx x2
	ldx clip_line_x2+1
	stx x2+1
	ldx clip_line_y2
	stx y2
	ldx clip_line_y2+1
	stx y2+1
	jsr linedraw
reject_line2:
	// draw top part of logo [stop]


	// draw bottom part of logo [start]
	inc draw_count
	ldy draw_count

next_line_bottom_part_logo:
	ldy draw_count 
	lda vex,y 
	sta clip_line_x1
	lda vexx, y
	sta clip_line_x1+1
	lda vey,y
	sta clip_line_y1
	lda #0
	sta clip_line_y1+1
	iny
	inc draw_count
	lda vex,y 
	sta clip_line_x2
	lda vexx,y
	sta clip_line_x2+1
	lda vey,y 
	sta clip_line_y2
	lda #0
	sta clip_line_y2+1
	// clip the line if required
	jsr CohenSutherlandLineClip
	// check if we can reject the line
	lda clip_line_reject
	cmp #1
	beq reject_line_bottom
	ldx clip_line_x1
	stx x1
	ldx clip_line_x1+1
	stx x1+1
	ldx clip_line_y1
	stx y1
	ldx clip_line_y1+1
	stx y1+1
	ldx clip_line_x2
	stx x2
	ldx clip_line_x2+1
	stx x2+1
	ldx clip_line_y2
	stx y2
	ldx clip_line_y2+1
	stx y2+1
	jsr linedraw
reject_line_bottom:

	// check if you have reached the next to last line
	lda draw_count
	cmp #15
	bne next_line_bottom_part_logo

	ldy draw_count 
	lda vex,y 
	sta clip_line_x1
	lda vexx, y
	sta clip_line_x1+1
	lda vey,y
	sta clip_line_y1
	lda #0
	sta clip_line_y1+1
	ldy #8				// have to use the first point to finish off top part of logo
	lda vex,y 
	sta clip_line_x2
	lda vexx,y
	sta clip_line_x2+1
	lda vey,y 
	sta clip_line_y2
	lda #0
	sta clip_line_y2+1
	// clip the line if required
	jsr CohenSutherlandLineClip
	// check if we can reject the line
	lda clip_line_reject
	cmp #1
	beq reject_line3
	ldx clip_line_x1
	stx x1
	ldx clip_line_x1+1
	stx x1+1
	ldx clip_line_y1
	stx y1
	ldx clip_line_y1+1
	stx y1+1
	ldx clip_line_x2
	stx x2
	ldx clip_line_x2+1
	stx x2+1
	ldx clip_line_y2
	stx y2
	ldx clip_line_y2+1
	stx y2+1
	jsr linedraw
reject_line3:
	// draw bottom part of logo [stop]

	// dz logo drawn

	inc rx

	lda rx
	cmp #63
	bne jump_cube_loop
	jmp skip_jump_cube_loop
jump_cube_loop:
	jmp cube_loop
skip_jump_cube_loop:
	lda #$00
	sta rx 

	// need to check if timer value has been reached.. move on to next .. 

	// check which iteration we are on
	lda vector_object_iteration
	cmp #0
	bne vec_iteration_1

	// iteration 0
	jsr clock_get
	ldx seconds
	cpx #30
	bne vec_iteration_end
	inc vector_object_iteration
	jmp part_2_1_looping

vec_iteration_1:
	lda vector_object_iteration
	cmp #1
	bne vec_iteration_2

	// iteration 1

	jsr clock_get
	ldx seconds
	cpx #40
	bne vec_iteration_end
	inc vector_object_iteration
	jmp part_2_1_looping

vec_iteration_2:
	lda vector_object_iteration
	cmp #2
	bne vec_iteration_3

	// iteration 1
	jsr clock_get
	ldx seconds
	cpx #50
	bne vec_iteration_end
	inc vector_object_iteration
	jmp part_2_1_looping

vec_iteration_3:

	inc vector_object_iteration
	jmp part_2_1_looping


vec_iteration_end:
	jmp cube_loop

// need to do a proper jump as the jump distance is too far
part_2_1_looping:
	jmp part_2_1_loop


// IRQ PART 1 ----------------------------------------------------------------
irq_part1_0: {
	irq_start(end)

          // iterate through the play routine
          jsr part_1_music.play 


	inc framecount

	// Set screen mode

	// Screen control register #1. Bits:
	//   Bits #0-#2: Vertical raster scroll.
	//   Bit #3: Screen height; 0 = 24 rows; 1 = 25 rows.
	//   Bit #4: 0 = Screen off, complete screen is covered by border; 1 = Screen on, normal screen contents are visible.
	//   Bit #5: 0 = Text mode; 1 = Bitmap mode.
	//   Bit #6: 1 = Extended background mode on.
	//   Bit #7: Read: Current raster line (bit #8). 
	// Write: Raster line to generate interrupt at (bit #8).
	// Default: $1B, %00011011.

	//lda #59 		// standard bitmap mode 320x200
	lda #%00111011
	sta $d011

	//lda #8
	lda #%00001000
	sta $d016
	// screen memory ptr
	lda #56
	sta $d018

	// check if we are in part 1 where the scroller has to be active..
	lda scroll_on_off
	cmp #1
	bne scroller_off

	// we are in part 1 and we have to update the scroller
	jsr part_1_scroller_update_char_row

scroller_off:

	irq_end(irq_part1_1, part_1_textmodeswitchline)
end:
	rti
}

irq_part1_1: {
	irq_start(end)



	lda #27 		// screen on, text mode
	sta $d011

	// check if we are in part 1 where the scroller has to be active..
	lda scroll_on_off
	cmp #1
	bne scroller_off_1

	lda framecount
	and #7
	eor #7 		// xor bits 0-2 and leave bit 3 zero for 38 column mode
	sta $d016

scroller_off_1:

	// lda #$10 // bank + $0400
	lda #4		// this points to the ROM mapped character set
	//lda #0 		// this points to $D018 = %xxxx000x -> charmem is at $0000
	sta $d018

	irq_end(irq_part1_2, part_1_rastercolorline)
	//irq_end(irq0, irq0line)
end:
}

// Stable raster IRQ for color bars
irq_part1_2: {
	double_irq(end, irq_part1_3)

irq_part1_3:

	jsr colwash

	jsr clock_run 

	// this section uses the inverse character set & raster tricks to get colors on the text. 
	// could also do a colorwash trick .. 
/*	txs

	// Wait exactly 9 * (2+3) cycles so that the raster line is in the border
	ldx #$09
	dex
	bne *-1

	// First line is a bad line (so we have only 23 cycles!)
	lda colors1+0           // 4 cycles
	sta $d021               // 4 cycles
	.for (var i = 0; i < 6; i++) {
	nop
	}
	bit $fe

	// Next 7 lines are normal lines, so 63 cycles per line
	ldx #$01
!:
	lda colors1,x           // 4 cycles
	sta $d021               // 4 cycles
	.for (var i = 0; i < (63-15)/2; i++) {
	nop
	}
	inx                     // 2
	cpx #colorend-colors1   // 2
	bne !-                  // 3

	lda #0
	sta $d021
*/

	irq_end(irq_part1_0, part_1_irq0line)
end:
}
// IRQ PART 1 ****************

//============================ 
// Color wash for the scroller
// 
// COLOR MEMORY
//
// Color memory can NOT move. It is always located at locations 55296
// ($D800) through 56295 ($DBE7).
// URL: http://www.zimmers.net/cbmpics/cbm/c64/c64prg.txt
// URL: http://tnd64.unikat.sk (The Colour Washing routine)
//========================== 
colwash:              
	lda colour+$00 
	sta colour+$28 
	ldx #$00 
cycle:                
	lda colour+$01,x 
	sta colour+$00,x 
	lda colour,x 
	sta $d800+22*40,x 
	sta $d800+23*40,x 
	sta $d800+24*40,x 
	inx 
	cpx #$28 
	bne cycle 
	rts



part_1_scroller_update_char_row: {
	lda framecount
	and #7
	bne noscroll
	ldx #$00
moveline:
	lda (text_mode_screen_memory)+23*40+1, x 	// move one cell/char to the left
	sta (text_mode_screen_memory)+23*40, x
	inx
	cpx #39 					// have we done the whole line? 
	bne moveline 				// if not, then iterate through 

	// pulls the next character from scroltext memory reference based on charpos 
	clc
	lda charpos 
	adc #<scrolltext
	sta charpos_temp_lo

	lda charpos+1
	adc #>scrolltext
	sta charpos_temp_hi

	ldy #0
	lda (charpos_temp_lo),y
	sta (text_mode_screen_memory)+23*40+39

	// this moves the charpos pointer one out to the right so points to the right position
	add16_imm8(charpos, 1)

	// wrap around for scroll char pos
	lda charpos+0
	cmp #<(scrolltextend-scrolltext)
	bne noscroll
	lda charpos+1
	cmp #>(scrolltextend-scrolltext)
	bne noscroll
	lda #0
	sta charpos
	sta charpos+1
noscroll:
	rts
}


// ========================================================================
// subroutine: signed divide by offset 64 (multiplier8, sum8) 
divide_signed:
	lda #$00
	sta n_flag_divs

	lda multiplier8
	bpl skip_comp_divide_signed

	sec 
	lda #$00
	sbc sum8
	sta sum8
	lda #$00
	sbc multiplier8
	sta multiplier8		// takes complement of product 

	lda #$01
	sta n_flag_divs 		// quotient will be negative 

skip_comp_divide_signed:
	lda sum8
	sta $fe 			// shift = $fe, holds bits to recover
	lda multiplier8
	sta sum8
	lda #$00
	sta multiplier8 		// /256

	asl $fe
	rol sum8
	rol multiplier8 		// *2 => /256 * 2 = /128
	asl $fe
	rol sum8
	rol multiplier8 		// *2 => /128 * 2 = /64


	lda n_flag_divs 
	bne comp_quotient 		// if 8 bit result must be negative ,take complement 

	rts 

comp_quotient:
	sec
	lda #$00
	sbc sum8
	sta sum8

	rts 
// ========================================================================


// ========================================================================
// subroutine: signed divide by offset 64 (prod, prod+1) 
divide_prod_signed:
	lda #$00
	sta n_flag_divs

	lda prod
	bpl skip_comp_divide_signed2    

	sec 
	lda #$00
	sbc prod+1 
	sta prod+1 
	lda #$00
	sbc prod
	sta prod 		// takes complement of product 

	lda #$01
	sta n_flag_divs 	// quotient will be negative 
                
skip_comp_divide_signed2:
	lda prod+1
	sta $fe             // shift = $fe, holds bits to recover
	lda prod 
	sta prod+1
	lda #$00
	sta prod            // /256

	asl $fe
	rol prod+1
	rol prod            // *2 => /256 * 2 = /128
	asl $fe
	rol prod+1
	rol prod            // *2 => /128 * 2 = /64

	// a bit faster than using lsr and ror instructions 

	lda n_flag_divs 
	bne comp_quotient2 	// if 8 bit result must be negative ,take complement 

	rts 


comp_quotient2:
	lda #$00
	sbc prod+1
	sta prod+1

	rts 
// ========================================================================


// ========================================================================
// subroutine: signed 8 bit multiply (used for rotations and projections)
multiply_ab8:
	lda #$00
	sta sum8

	sta multiplicand_sign8
	// multiplicand8 sign positive
	sta multiplier_sign8	// multiplier8 sign positive

	ldx #8			// number of bits

	lda multiplicand8 		// checks sign on high byte - first round A = 63 or %0011 1111
	bpl skip_multiplicand_comp8 	// %0011 1111 so high bit = 0 and we do not branch

	sec 			// set carry
	lda #<256 		// A = %0000 0000 - or 'zero'
	sbc multiplicand8 		// 0 - 63
	sta multiplicand8 		// takes complement of multiplicand8 - stores mutltiplican8 = 63

	inc multiplicand_sign8  	// and set sign to negative
	// multiplicand8 sign set to negative
                
skip_multiplicand_comp8:

	lda multiplier8 		// A = 221 or %1101 1101 so high bit set and number is neg
	bpl loop8 		// checks sign on high byte 

	sec

	lda #<256
	sbc multiplier8
	sta multiplier8 		// takes complement of multiplier8 

	inc multiplier_sign8 
          // multiplier8 sign set to negative

// fast multiply 
loop8:
	lda #>square_low
	sta mod12+2
	lda #>square_high
	sta mod22+2

	clc
	lda multiplicand8
	adc multiplier8
	bcc skip_inc

	inc mod12+2
	inc mod22+2
      
skip_inc:
	tax

	sec
	lda multiplicand8
	sbc multiplier8             
	bcs no_diff_fix

	sec
	lda multiplier8
	sbc multiplicand8
                
no_diff_fix:
	tay

	sec
mod12:
	lda square_low,x 
	sbc square_low,y
	sta sum8

mod22:
	lda square_high, x
	sbc square_high, y
	sta multiplier8

	// multiplier8 is high byte, sum8 is low byte 
	// sign of product evaluation

	lda multiplicand_sign8
	eor multiplier_sign8         

	beq skip_product_complement8 
	// if product is positive, skip product complement

	sec
	lda #< 65536
	sbc sum8
	sta sum8
	lda #> 65536
	sbc multiplier8
	sta multiplier8 	// takes 2 complement of product (16 bit)

skip_product_complement8:
	rts




//
// FillBitmapBlockRowsWithDirection - Fill the bitmap screen with a defined pattern and color
//
// Args
//   fill_direction   : <3 = fill down
//  		  :  3 = fill up
// 		  : >3 = TBC
//   y1_fill          : highest y row number that needs to be filled (highest up on screen)
//   y2_fill          : lowest y row number that needs to be filled (lowest on the screen). Needs to be a higher number than y1_fill
//   bit_pattern_fill : bit pattern that will be filled into bitmap memory
//   color_fill       : the color scheme that will apply to the filled cells
//		  : 1 = fill up
// Uses
//   color_iteration  : <TBD>
//
FillBitmapBlockRowsWithDirection: {
	lda fill_direction

	cmp  #03 		// compare accumulator to 3
	bcs  eqgt3
	// accumulator less than 3
	// wipes bitmap screen DOWN cell by cell defined by rows

	ldx #0
	stx color_iteration
clear_more_down:
	stx y1_fill
	inx
	stx y2_fill
	stx color_iteration
	ldx #0
	stx bit_pattern_fill
	ldx #0
	stx color_fill
	jsr FillBitmapBlockRows

	ldx color_iteration
	cpx #24
	bne clear_more_down

	jmp  done
eqgt3:
	bne  gt3
	// accumulator equal to 3
	// wipes bitmap screen UP cell by cell defined by rows

	ldx #24
	stx color_iteration
clear_more_up:
	stx y1_fill
	dex
	stx y2_fill
	stx color_iteration
	ldx #0
	stx bit_pattern_fill
	ldx #0
	stx color_fill
	jsr FillBitmapBlockRows

	ldx color_iteration
	cpx #0
	bne clear_more_up


	jmp  done
gt3:
	// accumulator greater than 3

done:     
}

//
// FillBitmapBlockRows - Fill the bitmap screen with a defined pattern and color
//
// Args
//   y1_fill          : highest y row number that needs to be filled (highest up on screen)
//   y2_fill          : lowest y row number that needs to be filled (lowest on the screen). Needs to be a higher number than y1_fill
//   bit_pattern_fill : bit pattern that will be filled into bitmap memory
//   color_fill       : the color scheme that will apply to the filled cells
//		  : 1 = fill up
// Uses
//   color_iteration  : <TBD>
//
FillBitmapBlockRows: {
	sec
	lda y2_fill
	sbc y1_fill
	sta XY_block_row_height
	sta XY_block_temporary_1        // store temporay height as we have to traverse both screen & colors

	clc
	lda XY_block_row_height
	adc y1_fill
	sta XY_block_start_row
	sta XY_block_temporary_2        // store temporay start row as we have to traverse both screen & colors

	// fill bitmap memory with required bit pattern
outerloop:
	ldx #39 // Column
loop:
	ldy XY_block_start_row // Row
	CalculateBlockAddress()
	lda bit_pattern_fill
	ldy #7
innerloop:
	sta (bitmap_pointer),y
	dey
	bpl innerloop
	dex
	bpl loop
	dec XY_block_start_row
	dec XY_block_row_height
	bpl outerloop

	// fill rows in screen memory with required colors
loop2: 
	ldx #0                                  // we need to set X=0 as we need the first address of the line
	ldy XY_block_temporary_2
	CalculateScreenBlockAddress()
	lda color_fill
	ldy #39                                 // we are setting the offset to 39 and counting down as we fill color
innerloop2: 
	sta (screen_color_pointer),y
	dey
	bpl innerloop2                          // when 0 we have drawn the full line ..
	dec XY_block_temporary_2                // we have to decrement the starting row as we need the next line
	dec XY_block_temporary_1                // decrement the heigh of the "box" as when 0 we break out..
	bpl loop2
	rts
}

//
// CIA Timer control
// This is the routine that needs to be invoked once every frame cycle.. 
// 
clock_init: 
	sta seconds 
	stx minutes 
	sty hours 
	lda #$7f 
	sta $dd0d 
	sta last 
	lda #$0 
	sta set 
	sta $dd07 
	sta $dd0e 
	sta $dd0f 
	lda $2a6 
	beq ntsc 
	//lda #$8a 
	lda #$89
	ldx #$f0 
	//ldy #$10 
	ldy #$f
	bne settimers 
ntsc:
	//lda #$df 
	lda #$de
	ldx #$80 
	//ldy #$1f 
	ldy #$1e
settimers:
	sta $dd04 
	stx $dd05 
	sty $dd06 
starttimers:
	lda #$11 
	sta $dd0e 
	lda #$51 
	sta $dd0f 
	rts 

//
// CIA Timer control
// This is the routine that needs to be run every clock cycle.. 
// 
clock_run: {
	lda set 
	beq noset 
	lda sseconds 
	sta seconds 
	lda sminutes 
	sta minutes 
	lda shours 
	sta hours 
	lda #$0 
	sta set 
	//beq clock_init::starttimers 
	beq starttimers 
noset:
	lda $dd06 
	cmp last 
	sta last 
	beq done 
	bcc done 
	lda $2a6 
	bne nostall 
	dec $dd0e 
	inc $dd0e 
nostall:
	ldx seconds 
	inx 
	stx seconds 
	cpx #60 
	bcc clock_get 
	ldx #$0 
	stx seconds 
	ldx minutes 
	inx 
	stx minutes 
	cpx #60 
	bcc clock_get 
	ldx #$0 
	stx minutes 
	ldx hours 
	inx 
	cpx #24 
	bcc hoursok 
	ldx #$0 
hoursok:
	stx hours 
	bpl clock_get 
done:
	clc 
	rts 
}

//
// CIA Timer control
// This is the routine that SETs the time.. 
// 
clock_set: {
	sta sseconds 
	stx sminutes 
	sty shours 
	inc set 
	rts 
}

//
// CIA Timer control
// This resets the timer to 0
// 
clock_reset: {
	lda #0
	ldx #0
	ldy #0
	sta sseconds 
	stx sminutes 
	sty shours 
	inc set 
	rts 
}

//
// CIA Timer control
// This is the routine that GETs the time.. 
// 
clock_get: {
	lda seconds 
	ldx minutes 
	ldy hours 
	sec 
	rts 
}

//
// Wait a number of seconds
//
// Args
//   waitloop_seconds : number of seconds you want to wait
//
waitloop_seconds: .byte 0
waitloop: {
loop:
	jsr clock_get
	ldx seconds
	cpx waitloop_seconds
	bne loop
	//jsr clock_reset		// we reset the clock to 0, and run timer for the second part
	rts
}

// ========================================================================

vexy_counter:	.byte 0
vex:		.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
vexx:		.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
vey:		.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
vey2:		.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

vertex_clipped_index: 	.byte 0
clipping_routine_temp_x: 	.byte 0
clipping_routine_temp_y: 	.byte 0

clip_line_x1:	.byte 0,0		// if line to be drawn, then holds current/new x1 coordinate
clip_line_y1:	.byte 0,0		// if line to be drawn, then holds current/new y1 coordinate
clip_line_x2:	.byte 0,0		// if line to be drawn, then holds current/new x2 coordinate
clip_line_y2:	.byte 0,0		// if line to be drawn, then holds current/new y2 coordinate
clip_line_result:	.byte 0 		// passes the result whether line to be drawn or not. #0 = line rejected. #1 line accepted.
clip_line_reject:	.byte 0		// holds the code to reject line. 0 = draw line, 1 = reject line

calc_intersect_temp_1_low:	.byte 0
calc_intersect_temp_1_high:	.byte 0
calc_intersect_temp_2_low:	.byte 0
calc_intersect_temp_2_high:	.byte 0
calc_intersect_temp_3_low:	.byte 0
calc_intersect_temp_3_high:	.byte 0
calc_intersect_temp_4_low:	.byte 0
calc_intersect_temp_4_high:	.byte 0
calc_intersect_temp_5_low:	.byte 0
calc_intersect_temp_5_high:	.byte 0
calc_intersect_temp_6_low:	.byte 0	// new x value
calc_intersect_temp_6_high:	.byte 0	// new x value
calc_intersect_temp_7_low:	.byte 0	// new y value
calc_intersect_temp_7_high:	.byte 0	// new y value
calc_intersect_temp_sign:	.byte 0
calc_intersect_temp_debug:	.byte 0	// just a debug byte whilst developing the code
vertex_region_code_1:	.byte 0 	// region code of (x1,y1)
vertex_region_code_2:	.byte 0 	// region code of (x2,y2)
vertex_region_code_out:	.byte 0 	// temporary region code used in calculating intersect
x_temp: 			.byte 0,0
y_temp:			.byte 0
xy_temp_region:		.byte 0

clip_line_x: 	.word 0
clip_line_y: 	.word 0

//		dec (80,64)
//		dec (240,136)
xwmin: 		.byte 80,0		// left hand x-value of clipping window
ywmin: 		.byte 64,0		// top hand y-value of clipping window
//xwmax: 		.byte 50,1		// right hand x-value of clipping window
xwmax: 		.byte 240,0		// right hand x-value of clipping window
ywmax:		.byte 136,0		// bottom hand y-value of clipping window

test_line_x1:	.byte 0
test_line_y1:	.byte 0
test_line_x2:	.byte 0
test_line_y2:	.byte 0

// storage locations for draw cube 
rx:		.byte 0
cube_c:		.byte 0
cube_s:		.byte 0
temp_y:		.byte 0
temp_z:		.byte 0
temp_x: 		.byte 0
prod:		.byte 0,0
point_index:	.byte 0
draw_count:	.byte 0
n_flag_divs:	.byte 0
actual_screen: 	.byte 0,0,0,0

cos_tables:
	.byte    63 , 63 , 62 , 61 , 58 , 56 , 52 , 48 
	.byte    44 , 39 , 34 , 29 , 23 , 17 , 10 , 4 
	.byte    254 , 247 , 241 , 235 , 229 , 223 , 218
	.byte    213 , 208 , 204 , 201 , 198 , 195 , 193
	.byte    192 , 192 , 192 , 192 , 194 , 196 
	.byte    198 , 201 , 205 , 209 , 214 , 219 , 224
	.byte    230 , 236 , 242 , 248 , 255 , 5 , 11 
	.byte    18 , 24 , 29 , 35 , 40 , 45 , 49 , 53 
	.byte    56 , 59 , 61 , 62 , 63 


sin_tables:     
	.byte    0 , 6 , 12 , 18 , 24 , 30 , 36 , 41 , 45
	.byte    50 , 53 , 57 , 59 , 61 , 63 , 63 , 63
	.byte    63 , 62 , 60 , 58 , 55 , 51 , 47 , 43 
	.byte    38 , 32 , 27 , 21 , 15 , 9 , 2 , 252
	.byte    245 , 239 , 233 , 227 , 222 , 216 , 211
	.byte    207 , 203 , 200 , 197 , 195 , 193 
	.byte    192 , 192 , 192 , 193 , 194 , 196 , 199
	.byte    202 , 206 , 210 , 215 , 220 , 226 , 232
	.byte    238 , 244 , 250 

// These polar coordinates cause 8 bit overflow in rotation / projection routines 
//x_component:	.byte -43, 44, 30, 70, 80, 12, 23,-28,-70, 18,  1, -7, -2, -1,  3,-80
//y_component: 	.byte -44,-44, -7, -7, 28, 28,-12,-12, -6, -6, 46, 32, 32, 36, 28, 28
//z_component: 	.byte   0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0
// This is a scaled down version of the object
x_component:	.byte -43, 44, 30, 50, 60, 12, 23,-28,-50, 18,  1, -7, -2, -1,  3,-60
y_component: 	.byte -44,-44, -7, -7, 28, 28,-12,-12, -6, -6, 46, 32, 32, 36, 28, 28
z_component: 	.byte   0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0

// storage locations for 8 bit multiply
multiplicand_sign8:	.byte 0
multiplier_sign8:	.byte 0
multiplicand8:	.byte 0
multiplier8:	.byte 0	// high byte of product
sum8:		.byte 0	// low byte of product                  	

// working coordinates
xd_component:	.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
yd_component:	.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
zd_component:	.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

dzlogodataxyincrement:
	.byte 0


// all values from 0 to 255 are computed, though not necessary 
projpos:
	.byte  64 , 63 , 63 , 63 , 62 , 62
	.byte  62 , 61 , 61 , 61 , 60 , 60
	.byte  60 , 60 , 59 , 59 , 59 , 58
	.byte  58 , 58 , 58 , 57 , 57 , 57
	.byte  57 , 56 , 56 , 56 , 56 , 55
	.byte  55 , 55 , 55 , 54 , 54 , 54
	.byte  54 , 54 , 53 , 53 , 53 , 53
	.byte  52 , 52 , 52 , 52 , 52 , 51
	.byte  51 , 51 , 51 , 50 , 50 , 50
	.byte  50 , 50 , 50 , 49 , 49 , 49
	.byte  49 , 49 , 48 , 48 , 48 , 48
	.byte  48 , 47 , 47 , 47 , 47 , 47
	.byte  47 , 46 , 46 , 46 , 46 , 46
	.byte  46 , 45 , 45 , 45 , 45 , 45
	.byte  45 , 44 , 44 , 44 , 44 , 44
	.byte  44 , 43 , 43 , 43 , 43 , 43
	.byte  43 , 43 , 42 , 42 , 42 , 42
	.byte  42 , 42 , 42 , 41 , 41 , 41
	.byte  41 , 41 , 41 , 41 , 41 , 40
	.byte  40 , 40 , 40 , 40 , 40 , 40
	// **********************

	.byte  40 , 39 , 39 , 39 , 39 , 39
	.byte  39 , 39 , 39 , 38 , 38 , 38
	.byte  38 , 38 , 38 , 38 , 38 , 37
	.byte  37 , 37 , 37 , 37 , 37 , 37
	.byte  37 , 37 , 36 , 36 , 36 , 36
	.byte  36 , 36 , 36 , 36 , 36 , 36
	.byte  35 , 35 , 35 , 35 , 35 , 35
	.byte  35 , 35 , 35 , 35 , 34 , 34
	.byte  34 , 34 , 34 , 34 , 34 , 34
	.byte  34 , 34 , 34 , 33 , 33 , 33
	.byte  33 , 33 , 33 , 33 , 33 , 33
	.byte  33 , 33 , 32 , 32 , 32 , 32
	.byte  32 , 32 , 32 , 32 , 32 , 32
	.byte  32 , 32 , 32 , 31 , 31 , 31
	.byte  31 , 31 , 31 , 31 , 31 , 31
	.byte  31 , 31 , 31 , 30 , 30 , 30
	.byte  30 , 30 , 30 , 30 , 30 , 30
	.byte  30 , 30 , 30 , 30 , 30 , 29
	.byte  29 , 29 , 29 , 29 , 29 , 29
	.byte  29 , 29 , 29 , 29 , 29 , 29
	// **********************

	// **********************
	.byte  29 , 29 , 28 , 28 , 28 , 28
	.byte  28 , 28 , 28 , 28 , 28 , 28
	.byte  28 , 28 , 28 , 28

// only values indexed from 0 to 99 to stay on the 8 bit signed positive limit
// those values should be enough (z check may be included in the code)
projneg:
	.byte 64 , 64 , 64 , 64 , 65
	.byte 65 , 65 , 66 , 66 , 67
	.byte 67 , 67 , 68 , 68 , 68
	.byte 69 , 69 , 69 , 70 , 70
	.byte 71 , 71 , 71 , 72 , 72
	.byte 73 , 73 , 73 , 74 , 74
	.byte 75 , 75 , 76 , 76 , 77
	.byte 77 , 78 , 78 , 79 , 79
	.byte 80 , 80 , 81 , 81 , 82
	.byte 82 , 83 , 83 , 84 , 84
	.byte 85 , 85 , 86 , 87 , 87
	.byte 88 , 88 , 89 , 90 , 90
	.byte 91 , 92 , 92 , 93 , 94
	.byte 94 , 95 , 96 , 96 , 97
	.byte 98 , 99 , 100 , 100 , 101
	.byte 102 , 103 , 104 , 104 , 105
	.byte 106 , 107 , 108 , 109 , 110
	.byte 111 , 112 , 113 , 114 , 115
	.byte 116 , 117 , 118 , 119 , 120
	.byte 121 , 123 , 124 , 125 , 126        
	// **********************


// squares 0...510 high bytes
square_high:
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 0 , 0 , 0
	.byte  0 , 0 , 1 , 1 , 1
	.byte  1 , 1 , 1 , 1 , 1
	.byte  1 , 1 , 1 , 1 , 1
	.byte  1 , 2 , 2 , 2 , 2
	.byte  2 , 2 , 2 , 2 , 2
	.byte  2 , 3 , 3 , 3 , 3
	.byte  3 , 3 , 3 , 3 , 4
	.byte  4 , 4 , 4 , 4 , 4
	.byte  4 , 4 , 5 , 5 , 5
	.byte  5 , 5 , 5 , 5 , 6
	.byte  6 , 6 , 6 , 6 , 6
	.byte  7 , 7 , 7 , 7 , 7
	.byte  7 , 8 , 8 , 8 , 8
	.byte  8 , 9 , 9 , 9 , 9
	// ***************************

	.byte  9 , 9 , 10 , 10 , 10
	.byte  10 , 10 , 11 , 11 , 11
	.byte  11 , 12 , 12 , 12 , 12
	.byte  12 , 13 , 13 , 13 , 13
	.byte  14 , 14 , 14 , 14 , 15
	.byte  15 , 15 , 15 , 16 , 16
	.byte  16 , 16 , 17 , 17 , 17
	.byte  17 , 18 , 18 , 18 , 18
	.byte  19 , 19 , 19 , 19 , 20
	.byte  20 , 20 , 21 , 21 , 21
	.byte  21 , 22 , 22 , 22 , 23
	.byte  23 , 23 , 24 , 24 , 24
	.byte  25 , 25 , 25 , 25 , 26
	.byte  26 , 26 , 27 , 27 , 27
	.byte  28 , 28 , 28 , 29 , 29
	.byte  29 , 30 , 30 , 30 , 31
	.byte  31 , 31 , 32 , 32 , 33
	.byte  33 , 33 , 34 , 34 , 34
	.byte  35 , 35 , 36 , 36 , 36
	.byte  37 , 37 , 37 , 38 , 38
	// ***************************

	.byte  39 , 39 , 39 , 40 , 40
	.byte  41 , 41 , 41 , 42 , 42
	.byte  43 , 43 , 43 , 44 , 44
	.byte  45 , 45 , 45 , 46 , 46
	.byte  47 , 47 , 48 , 48 , 49
	.byte  49 , 49 , 50 , 50 , 51
	.byte  51 , 52 , 52 , 53 , 53
	.byte  53 , 54 , 54 , 55 , 55
	.byte  56 , 56 , 57 , 57 , 58
	.byte  58 , 59 , 59 , 60 , 60
	.byte  61 , 61 , 62 , 62 , 63
	.byte  63 , 64 , 64 , 65 , 65
	.byte  66 , 66 , 67 , 67 , 68
	.byte  68 , 69 , 69 , 70 , 70
	.byte  71 , 71 , 72 , 72 , 73
	.byte  73 , 74 , 74 , 75 , 76
	.byte  76 , 77 , 77 , 78 , 78
	.byte  79 , 79 , 80 , 81 , 81
	.byte  82 , 82 , 83 , 83 , 84
	.byte  84 , 85 , 86 , 86 , 87
	// ***************************

	.byte  87 , 88 , 89 , 89 , 90
	.byte  90 , 91 , 92 , 92 , 93
	.byte  93 , 94 , 95 , 95 , 96
	.byte  96 , 97 , 98 , 98 , 99
	.byte  100 , 100 , 101 , 101 , 102
	.byte  103 , 103 , 104 , 105 , 105
	.byte  106 , 106 , 107 , 108 , 108
	.byte  109 , 110 , 110 , 111 , 112
	.byte  112 , 113 , 114 , 114 , 115
	.byte  116 , 116 , 117 , 118 , 118
	.byte  119 , 120 , 121 , 121 , 122
	.byte  123 , 123 , 124 , 125 , 125
	.byte  126 , 127 , 127 , 128 , 129
	.byte  130 , 130 , 131 , 132 , 132
	.byte  133 , 134 , 135 , 135 , 136
	.byte  137 , 138 , 138 , 139 , 140
	.byte  141 , 141 , 142 , 143 , 144
	.byte  144 , 145 , 146 , 147 , 147
	.byte  148 , 149 , 150 , 150 , 151
	.byte  152 , 153 , 153 , 154 , 155
	// ***************************

	.byte  156 , 157 , 157 , 158 , 159
	.byte  160 , 160 , 161 , 162 , 163
	.byte  164 , 164 , 165 , 166 , 167
	.byte  168 , 169 , 169 , 170 , 171
	.byte  172 , 173 , 173 , 174 , 175
	.byte  176 , 177 , 178 , 178 , 179
	.byte  180 , 181 , 182 , 183 , 183
	.byte  184 , 185 , 186 , 187 , 188
	.byte  189 , 189 , 190 , 191 , 192
	.byte  193 , 194 , 195 , 196 , 196
	.byte  197 , 198 , 199 , 200 , 201
	.byte  202 , 203 , 203 , 204 , 205
	.byte  206 , 207 , 208 , 209 , 210
	.byte  211 , 212 , 212 , 213 , 214
	.byte  215 , 216 , 217 , 218 , 219
	.byte  220 , 221 , 222 , 223 , 224
	.byte  225 , 225 , 226 , 227 , 228
	.byte  229 , 230 , 231 , 232 , 233
	.byte  234 , 235 , 236 , 237 , 238
	.byte  239 , 240 , 241 , 242 , 243
	// ***************************

	.byte  244 , 245 , 246 , 247 , 248
	.byte  249 , 250 , 251 , 252 , 253
	.byte  254 

	// ***************************


// squares 0...510 low bytes
square_low:
	.byte  0 , 0 , 1 , 2 , 4
	.byte  6 , 9 , 12 , 16 , 20
	.byte  25 , 30 , 36 , 42 , 49
	.byte  56 , 64 , 72 , 81 , 90
	.byte  100 , 110 , 121 , 132 , 144
	.byte  156 , 169 , 182 , 196 , 210
	.byte  225 , 240 , 0 , 16 , 33
	.byte  50 , 68 , 86 , 105 , 124
	.byte  144 , 164 , 185 , 206 , 228
	.byte  250 , 17 , 40 , 64 , 88
	.byte  113 , 138 , 164 , 190 , 217
	.byte  244 , 16 , 44 , 73 , 102
	.byte  132 , 162 , 193 , 224 , 0
	.byte  32 , 65 , 98 , 132 , 166
	.byte  201 , 236 , 16 , 52 , 89
	.byte  126 , 164 , 202 , 241 , 24
	.byte  64 , 104 , 145 , 186 , 228
	.byte  14 , 57 , 100 , 144 , 188
	.byte  233 , 22 , 68 , 114 , 161
	.byte  208 , 0 , 48 , 97 , 146
	// ***************************

	.byte  196 , 246 , 41 , 92 , 144
	.byte  196 , 249 , 46 , 100 , 154
	.byte  209 , 8 , 64 , 120 , 177
	.byte  234 , 36 , 94 , 153 , 212
	.byte  16 , 76 , 137 , 198 , 4
	.byte  66 , 129 , 192 , 0 , 64
	.byte  129 , 194 , 4 , 70 , 137
	.byte  204 , 16 , 84 , 153 , 222
	.byte  36 , 106 , 177 , 248 , 64
	.byte  136 , 209 , 26 , 100 , 174
	.byte  249 , 68 , 144 , 220 , 41
	.byte  118 , 196 , 18 , 97 , 176
	.byte  0 , 80 , 161 , 242 , 68
	.byte  150 , 233 , 60 , 144 , 228
	.byte  57 , 142 , 228 , 58 , 145
	.byte  232 , 64 , 152 , 241 , 74
	.byte  164 , 254 , 89 , 180 , 16
	.byte  108 , 201 , 38 , 132 , 226
	.byte  65 , 160 , 0 , 96 , 193
	.byte  34 , 132 , 230 , 73 , 172
	// ***************************

	.byte  16 , 116 , 217 , 62 , 164
	.byte  10 , 113 , 216 , 64 , 168
	.byte  17 , 122 , 228 , 78 , 185
	.byte  36 , 144 , 252 , 105 , 214
	.byte  68 , 178 , 33 , 144 , 0
	.byte  112 , 225 , 82 , 196 , 54
	.byte  169 , 28 , 144 , 4 , 121
	.byte  238 , 100 , 218 , 81 , 200
	.byte  64 , 184 , 49 , 170 , 36
	.byte  158 , 25 , 148 , 16 , 140
	.byte  9 , 134 , 4 , 130 , 1
	.byte  128 , 0 , 128 , 1 , 130
	.byte  4 , 134 , 9 , 140 , 16
	.byte  148 , 25 , 158 , 36 , 170
	.byte  49 , 184 , 64 , 200 , 81
	.byte  218 , 100 , 238 , 121 , 4
	.byte  144 , 28 , 169 , 54 , 196
	.byte  82 , 225 , 112 , 0 , 144
	.byte  33 , 178 , 68 , 214 , 105
	.byte  252 , 144 , 36 , 185 , 78
	// ***************************

	.byte  228 , 122 , 17 , 168 , 64
	.byte  216 , 113 , 10 , 164 , 62
	.byte  217 , 116 , 16 , 172 , 73
	.byte  230 , 132 , 34 , 193 , 96
	.byte  0 , 160 , 65 , 226 , 132
	.byte  38 , 201 , 108 , 16 , 180
	.byte  89 , 254 , 164 , 74 , 241
	.byte  152 , 64 , 232 , 145 , 58
	.byte  228 , 142 , 57 , 228 , 144
	.byte  60 , 233 , 150 , 68 , 242
	.byte  161 , 80 , 0 , 176 , 97
	.byte  18 , 196 , 118 , 41 , 220
	.byte  144 , 68 , 249 , 174 , 100
	.byte  26 , 209 , 136 , 64 , 248
	.byte  177 , 106 , 36 , 222 , 153
	.byte  84 , 16 , 204 , 137 , 70
	.byte  4 , 194 , 129 , 64 , 0
	.byte  192 , 129 , 66 , 4 , 198
	.byte  137 , 76 , 16 , 212 , 153
	.byte  94 , 36 , 234 , 177 , 120
	// ***************************

	.byte  64 , 8 , 209 , 154 , 100
	.byte  46 , 249 , 196 , 144 , 92
	.byte  41 , 246 , 196 , 146 , 97
	.byte  48 , 0 , 208 , 161 , 114
	.byte  68 , 22 , 233 , 188 , 144
	.byte  100 , 57 , 14 , 228 , 186
	.byte  145 , 104 , 64 , 24 , 241
	.byte  202 , 164 , 126 , 89 , 52
	.byte  16 , 236 , 201 , 166 , 132
	.byte  98 , 65 , 32 , 0 , 224
	.byte  193 , 162 , 132 , 102 , 73
	.byte  44 , 16 , 244 , 217 , 190
	.byte  164 , 138 , 113 , 88 , 64
	.byte  40 , 17 , 250 , 228 , 206
	.byte  185 , 164 , 144 , 124 , 105
	.byte  86 , 68 , 50 , 33 , 16
	.byte  0 , 240 , 225 , 210 , 196
	.byte  182 , 169 , 156 , 144 , 132
	.byte  121 , 110 , 100 , 90 , 81
	.byte  72 , 64 , 56 , 49 , 42
	// ***************************

	.byte  36 , 30 , 25 , 20 , 16
	.byte  12 , 9 , 6 , 4 , 2
	.byte  1 

// Store the screen bitmap references for fast lookups
// Based on http://codebase64.org/doku.php?id=base:various_techniques_to_calculate_adresses_fast_common_screen_formats_for_pixel_graphics
// Store the Y (column) reference table to derive quickly the screen address
// 
//        0 -> 0+(320*0)  (first character row)
//        1 -> 1+(320*0)
//        2 -> 2+(320*0)
//        3 -> 3+(320*0)
//        4 -> 4+(320*0)
//        5 -> 5+(320*0)
//        6 -> 6+(320*0)
//        7 -> 7+(320*0)
//        
//        8 -> 0+(320*1)  (second character row)
//        9 -> 1+(320*1)
//        10-> 2+(320*1)
//        11-> 3+(320*1)
//        12-> 4+(320*1)
//        13-> 5+(320*1)
//        14-> 6+(320*1)
//        15-> 7+(320*1)
//        
//        etc.
//
// Store the X reference table to derive quickly the screen address
//
//        X table:
//        
//        X coord | value
//        
//        0 -> 0*8 (first character column)
//        1 -> 0*8
//        2 -> 0*8
//        3 -> 0*8
//        4 -> 0*8
//        5 -> 0*8
//        6 -> 0*8
//        7 -> 0*8
//        
//        8 -> 1*8 (second character column)
//        9 -> 1*8
//        10-> 1*8
//        11-> 1*8
//        12-> 1*8
//        13-> 1*8
//        14-> 1*8
//        15-> 1*8
//        
//        etc.
//
//  The color table follows the same principle. Screen memory mapped 40x25=1000 bytes.
//  Creating a screen memory lookup table so can derive memory addres by (x,y) coordinate.
// 
// These are reference tables & data variables specific to writing & updating bitmaps & colours
Y_Table_Lo: .fill 25,<(bitmap_address+i*320)
Y_Table_Hi: .fill 25,>(bitmap_address+i*320)
X_Table_Lo: .fill 40,<(i*8)
X_Table_Hi: .fill 40,>(i*8)
Y_Color_Table_Lo: .fill 25,<(screen_memory+i*40)
Y_Color_Table_Hi: .fill 25,>(screen_memory+i*40)
X_Color_Table_Lo: .fill 40,<(i)
X_Color_Table_Hi: .fill 40,>(i)
XY_block_row_height:	.byte 0
XY_block_row_width:		.byte 0
XY_block_start_row:		.byte 0
X1_block:			.byte 0
Y1_block:			.byte 0
X2_block:			.byte 0
Y2_block:			.byte 0
XY_block_temporary_1:	.byte 0
XY_block_temporary_2:	.byte 0
XY_block_temporary_3:	.byte 0
XY_block_temporary_4:	.byte 0
// **************

// Store the binary data for the Alien Organics
Bitmap: .fill bitmap_bitmap.getSize(), bitmap_bitmap.get(i)
Colors: .fill bitmap_colors.getSize(), bitmap_colors.get(i)

// Store the binary data for the logo and colors
Dzlogo_Bitmap: .fill dzlogo_bitmap.getSize(), dzlogo_bitmap.get(i)
Dzlogo_Colors: .fill dzlogo_colors.getSize(), dzlogo_colors.get(i)

//*=part_2_music.location "SID Music - Part 2"
//	.fill part_2_music.size, part_2_music.getData(i)

*=part_1_music.location "SID Music - Part 1"
	.fill part_1_music.size, part_1_music.getData(i)

//y_coords: .fill 256, round([sin(toRadians(4*i*360/256))+1]/2*7)
//x_coords: .fill 256, round([cos(toRadians(2*i*360/256))+1]/2*7)

// Data points for the scroller on the intro screen
framecount: 	.byte 0
charpos:    	.byte 0, 0
scrolltext: 
    .text "darkzone craptro at flashback 2019. code agnostic gfx intrinsic "
    .text "sid unknown url www.darkzone.no (yes.. we are from norway!)      "
    .text "                                              "
scrolltextend:

/*
textbox_text: 	.text "                                      " << This is 38 char wide. do not use string wider
textbox_text: 	.text "                                        " << This is 40 char wide. do not use string wider
*/
textbox_text: 	.text "    alien organics gfx by intrinsic   " 
		.text "    real time math + line clipping!   "
		.text "   no 2x buffers = shitty flickering! "
		.text "                                      " 
		.text "                                      " 
		.text "                                      " 
textbox_update:	.byte 0		// used to track which textbox update we are doing. tracks up from 0 at the start


// Used in the memory move macros
move_memory_size_l: .byte 0
move_memory_size_h: .byte 0

colour:      
  .byte $09,$09,$02,$02,$08 
  .byte $08,$0a,$0a,$0f,$0f 
  .byte $07,$07,$01,$01,$01 
  .byte $01,$01,$01,$01,$01 
  .byte $01,$01,$01,$01,$01 
  .byte $01,$01,$01,$07,$07 
  .byte $0f,$0f,$0a,$0a,$08 
  .byte $08,$02,$02,$09,$09 
  .byte $00,$00,$00,$00,$00

scroll_on_off:	.byte 0 		// used to turn the scroller off in part 2. if #1 = it's on!

.align 64
colors1:
                .text "cmagcmag"
colorend:

// Used for bitmap fill routines
y1_fill:		.byte 0
y2_fill:		.byte 0
bit_pattern_fill:	.byte 0
color_fill:	.byte 0
color_iteration:	.byte 0
fill_direction:	.byte 0

// temp variable wiper
wiper_temp:	.byte 0
wiper_temp_2:	.byte 0

// vector objecti screen midpoint - used to calculate the mid point in rectangle boxes drawn
vector_object_midpoint_x: 	.byte 0
vector_object_midpoint_y: 	.byte 0
vector_object_iteration: 	.byte 0

*=$f000
// Used for CIA timer control 
seconds:        .byte 1 
minutes:        .byte 1 
hours:          .byte 1 
sseconds:       .byte 1 
sminutes:       .byte 1 
shours:         .byte 1 
set:            .byte 1 
last:           .byte 1 
numstr:         .byte 0,0 

//----------------------------------------------------------
// Print the music info while assembling SID1
.print ""
.print "SID Data"
.print "--------"
.print "location=$"+toHexString(part_1_music.location)
.print "init=$"+toHexString(part_1_music.init)
.print "play=$"+toHexString(part_1_music.play)
.print "songs="+part_1_music.songs
.print "startSong="+part_1_music.startSong
.print "size=$"+toHexString(part_1_music.size)
.print "name="+part_1_music.name
.print "author="+part_1_music.author
.print "copyright="+part_1_music.copyright

.print ""
.print "Additional tech data"
.print "--------------------"
.print "header="+part_1_music.header
.print "header version="+part_1_music.version
.print "flags="+toBinaryString(part_1_music.flags)
.print "speed="+toBinaryString(part_1_music.speed)
.print "startpage="+part_1_music.startpage
.print "pagelength="+part_1_music.pagelength

//----------------------------------------------------------
// Print the screen & bitmap info while assembling
.print "vic_bank: " + toHexString(vic_bank)
.print "vic_base: " + toHexString(vic_base)
.print "screen_memory: " + toHexString(screen_memory)
.print "bitmap_address: " + toHexString(bitmap_address)



//---------------------------------
// Import 8 & 16 bit math routines. 
// a) Signed & unsiged multiply
// b) Signed & unsiged divide
//---------------------------------
#import "math.asm"  

