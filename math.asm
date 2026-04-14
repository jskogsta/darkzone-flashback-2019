// Allocation setup: T1,T2 and PRODUCT preferably on Zero-page.            
//                   square1_lo, square1_hi, square2_lo, square2_hi must be
//                   page aligned. Each table are 512 bytes. Total 2kb.    
//                                                                         
// Table generation: I:0..511                                              
//                   square1_lo = <((I*I)/4)                               
//                   square1_hi = >((I*I)/4)                               
//                   square2_lo = <(((I-255)*(I-255))/4)                   
//                   square2_hi = >(((I-255)*(I-255))/4)                   
.pc = * "multables"
.align $100         // Alignment to the nearest page boundary saves a cycle
square1_lo:         .fill 512, <[[i*i]/4]
square1_hi:         .fill 512, >[[i*i]/4]
square2_lo:         .fill 512, <[[[i-255]*[i-255]]/4]
square2_hi:         .fill 512, >[[[i-255]*[i-255]]/4]

T1:                 .word 0
T2:                 .word 0
PRODUCT:            .word 0,0

mulcnd:             .byte 0,0
mulplr:             .byte 0,0
divisor:            .byte 0,0           // AKA the number that dividend is divided by
dividend:                               // AKA the number to be divided
result:             .byte 0,0           // the routine uses this to derive the calculated output.
remainder:          .byte 0,0

divend:             .byte 0,0
divsor:             .byte 0,0
sign:               .byte 0
setovr:             .byte $40
partial:            .byte 0,0
modulo:             .byte 0,0
result2:            .byte 0,0


// ========================================================================
// Description: Unsigned 8-bit multiplication with unsigned 16-bit result.
//                                                                        
// Input: 8-bit unsigned value in T1                                      
//        8-bit unsigned value in T2                                      
//        Carry=0: Re-use T1 from previous multiplication (faster)        
//        Carry=1: Set T1 (slower)                                        
//                                                                        
// Output: 16-bit unsigned value in PRODUCT                               
//                                                                        
// Clobbered: PRODUCT, X, A, C                                            
//                                                                        
// Allocation setup: T1,T2 and PRODUCT preferably on Zero-page.           
//                   square1_lo, square1_hi, square2_lo, square2_hi must be
//                   page aligned. Each table are 512 bytes. Total 2kb.    
//                                                                         
// Table generation: I:0..511                                              
//                   square1_lo = <((I*I)/4)                               
//                   square1_hi = >((I*I)/4)                               
//                   square2_lo = <(((I-255)*(I-255))/4)                   
//                   square2_hi = >(((I-255)*(I-255))/4)                   
multiply_8bit_unsigned:                                              
          bcc sm0
          lda T1
          sta sm1+1
          sta sm3+1
          eor #$ff
          sta sm2+1
          sta sm4+1
sm0:      ldx T2
          sec
sm1:      lda square1_lo,x
sm2:      sbc square2_lo,x
          sta PRODUCT+0
sm3:      lda square1_hi,x
sm4:      sbc square2_hi,x
          sta PRODUCT+1   
          rts

// Description: Signed 8-bit multiplication with signed 16-bit result.
//                                                                    
// Input: 8-bit signed value in T1                                    
//        8-bit signed value in T2                                    
//        Carry=0: Re-use T1 from previous multiplication (faster)    
//        Carry=1: Set T1 (slower)                                    
//                                                                    
// Output: 16-bit signed value in PRODUCT                             
//                                                                    
// Clobbered: PRODUCT, X, A, C                                        
multiply_8bit_signed:
          jsr multiply_8bit_unsigned

          // Apply sign (See C=Hacking16 for details).
          lda T1
          bpl sm0_8
          sec
          lda PRODUCT+1
          sbc T2
          sta PRODUCT+1
sm0_8:
          lda T2
          bpl sm1_8
          sec
          lda PRODUCT+1
          sbc T1
          sta PRODUCT+1
sm1_8:
          rts

// Description: Unsigned 16-bit multiplication with unsigned 32-bit result.
//                                                                         
// Input: 16-bit unsigned value in T1                                      
//        16-bit unsigned value in T2                                      
//        Carry=0: Re-use T1 from previous multiplication (faster)         
//        Carry=1: Set T1 (slower)                                         
//                                                                         
// Output: 32-bit unsigned value in PRODUCT                                
//                                                                         
// Clobbered: PRODUCT, X, A, C                                             
//                                                                         
// Allocation setup: T1,T2 and PRODUCT preferably on Zero-page.            
//                   square1_lo, square1_hi, square2_lo, square2_hi must be
//                   page aligned. Each table are 512 bytes. Total 2kb.    
//                                                                         
// Table generation: I:0..511                                              
//                   square1_lo = <((I*I)/4)                               
//                   square1_hi = >((I*I)/4)                               
//                   square2_lo = <(((I-255)*(I-255))/4)                   
//                   square2_hi = >(((I-255)*(I-255))/4)                   
multiply_16bit_unsigned:
          // <T1 * <T2 = AAaa                                        
          // <T1 * >T2 = BBbb                                        
          // >T1 * <T2 = CCcc                                        
          // >T1 * >T2 = DDdd                                        
          //                                                         
          //       AAaa                                              
          //     BBbb                                                
          //     CCcc                                                
          // + DDdd                                                  
          // ----------                                              
          //   PRODUCT!                                              

          // Setup T1 if changed
          bcc m0_16
          lda T1+0
          sta sm1a+1
          sta sm3a+1
          sta sm5a+1
          sta sm7a+1
          eor #$ff
          sta sm2a+1
          sta sm4a+1
          sta sm6a+1
          sta sm8a+1
          lda T1+1
          sta sm1b+1
          sta sm3b+1
          sta sm5b+1
          sta sm7b+1
          eor #$ff
          sta sm2b+1
          sta sm4b+1
          sta sm6b+1
          sta sm8b+1
m0_16:
          // Perform <T1 * <T2 = AAaa
          ldx T2+0
          sec
sm1a:     lda square1_lo,x
sm2a:     sbc square2_lo,x
          sta PRODUCT+0
sm3a:     lda square1_hi,x
sm4a:     sbc square2_hi,x
          sta _AA+1

          // Perform >T1_hi * <T2 = CCcc
          sec
sm1b:     lda square1_lo,x
sm2b:     sbc square2_lo,x
          sta _cc+1
sm3b:     lda square1_hi,x
sm4b:     sbc square2_hi,x
          sta _CC+1

          // Perform <T1 * >T2 = BBbb
          ldx T2+1
          sec
sm5a:     lda square1_lo,x
sm6a:     sbc square2_lo,x
          sta _bb+1
sm7a:     lda square1_hi,x
sm8a:     sbc square2_hi,x
          sta _BB+1

          // Perform >T1 * >T2 = DDdd
          sec
sm5b:     lda square1_lo,x
sm6b:     sbc square2_lo,x
          sta _dd+1
sm7b:     lda square1_hi,x
sm8b:     sbc square2_hi,x
          sta PRODUCT+3

          // Add the separate multiplications together
          clc
_AA:      lda #0
_bb:      adc #0
          sta PRODUCT+1
_BB:      lda #0
_CC:      adc #0
          sta PRODUCT+2
          bcc m1_16
          inc PRODUCT+3
          clc                                    
m1_16:                                          
_cc:      lda #0
          adc PRODUCT+1
          sta PRODUCT+1
_dd:      lda #0
          adc PRODUCT+2
          sta PRODUCT+2
          bcc m2_16
          inc PRODUCT+3
m2_16:
          rts

// Description: Signed 16-bit multiplication with signed 32-bit result.
//                                                                     
// Input: 16-bit signed value in T1                                    
//        16-bit signed value in T2                                    
//        Carry=0: Re-use T1 from previous multiplication (faster)     
//        Carry=1: Set T1 (slower)                                     
//                                                                     
// Output: 32-bit signed value in PRODUCT                              
//
// Clobbered: PRODUCT, X, A, C
multiply_16bit_signed:
          jsr multiply_16bit_unsigned

          // Apply sign (See C=Hacking16 for details).
          lda T1+1
          bpl m0_s_16
          sec
          lda PRODUCT+2
          sbc T2+0
          sta PRODUCT+2
          lda PRODUCT+3
          sbc T2+1
          sta PRODUCT+3
m0_s_16:
          lda T2+1
          bpl m1_s_16
          sec
          lda PRODUCT+2
          sbc T1+0
          sta PRODUCT+2
          lda PRODUCT+3
          sbc T1+1
          sta PRODUCT+3
m1_s_16:
          rts

// divisor:         .byte 0,0           // AKA the number that dividend is divided by
// dividend:                            // AKA the number to be divided
// result:          .byte 0,0           // the routine uses this to derive the calculated output.
// remainder:       .byte 0,0
// result = dividend ;save memory by reusing divident to store the result

divide_16_bit:
          lda #0                        // preset remainder to 0
          sta remainder
          sta remainder+1
          ldx #16                       // repeat for each bit: ...

divloop:  asl dividend                  // dividend lb & hb*2, msb -> Carry
          rol dividend+1      
          rol remainder                 // remainder lb & hb * 2 + msb from carry
          rol remainder+1
          lda remainder
          sec
          sbc divisor                   // substract divisor to see if it fits in
          tay                           // lb result -> Y, for we may need it later
          lda remainder+1
          sbc divisor+1
          bcc skip                      // if carry=0 then divisor didn't fit in yet

          sta remainder+1               // else save substraction result as new remainder,
          sty remainder       
          inc result                    //and INCrement result cause divisor fit in 1 times

skip:     dex
          bne divloop         
          rts

// SIGNED 16-BIT DIVISION ROUTINE
// V FLAG IS RETURNED SET IF ZERO DIVIDE OCCURS
//
// THIS ROUTINE COMPUTES (DIVEND,PARTIAL)/DIVEND
// AS WELL AS (DIVEND,PARTIAL) MOD DIVEND
// URL: http://www.easy68k.com/paulrsm/6502/HYDE6502.TXT
//
// Input:           signed 16 bit number in divend, divend+1
// Output:          signed 16 bit number in result, result+1
// 
// How to use: 
// 
/* [test signed 16 bit division] ---------------------------------------------
          lda #0
          sta partial                   // 16x16 bit caclulatons - set to #0
          sta partial                   // 16x16 bit caclulatons - set to #0
          lda #<-200
          sta divend
          lda #>-200
          sta divend+1
          lda #<10
          sta divsor
          lda #>10
          sta divsor+1
          jsr signed_divide_16_bit

          lda result2
          sta calc_intersect_temp_5_low
          lda result2+1
          sta calc_intersect_temp_5_high
// [test signed 16 bit division] --------------------------------------------- */
signed_divide_16_bit:
          pha
          lda divend+1                  // check sign bits
          eor divsor+1

          and #$80
          sta sign
          jsr dabs1                     // absolute value of divsor
          jsr dabs2                     // absolute value of divend
          jsr usdiv                     // compute unsigned division
          lda divend                    // check for zero divide
          and divend+1
          cmp #$ff
          beq ovrflw
          lda sign                      // sign if result must be
          bpl sdiv1                     // negative
          jsr divneg                    // reset result to a signed negative number
sdiv1:

          lda divend 
          sta result2
          lda divend+1
          sta result2+1
          lda partial 
          sta modulo 
          lda partial+1
          sta modulo+1

          clv                           // no zero division
          pla
          rts

ovrflw:
          bit setovr                    // set overflow flag
          pla
          rts
// reset sign; e.g. number was negative, so convert to two's complement negative number
divneg:   sec
          lda #$0
          sbc divend
          sta divend
          lda #$0
          sbc divend+1
          sta divend+1
          rts
// abs(divsor)
dabs1:    lda divsor+1
          bpl dabs12
          sec
          lda #$0
          sbc divsor
          sta divsor
          lda #$0
          sbc divsor+1
          sta divsor+1
dabs12:   rts

// abs(divend)
dabs2:    lda divend+1
          bpl dabs22
          sec
          lda #$0
          sbc divend
          sta divend
          lda #$0
          sbc divend+1
          sta divend+1
dabs22:   rts

// unsigned 16-bit division
// computes (divend,partial) / divsor
// (i.e., 32 bits divided by 16 bits)
//
// How to use: 
//
/* [test unsigned 16 bit division] ---------------------------------------------
          lda #<195
          sta divend
          lda #>195
          sta divend+1
          lda #<24
          sta divsor
          lda #>24
          sta divsor+1
          lda #0
          sta partial                   // 16x16 bit caclulatons - set to #0
          sta partial                   // 16x16 bit caclulatons - set to #0
          jsr usdiv

          lda divend 
          sta result2
          lda divend+1
          sta result2+1
          lda partial 
          sta modulo 
          lda partial+1
          sta modulo+1
// [test unsigned 16 bit division] --------------------------------------------- */
usdiv:
          pha
          tya
          pha
          txa
          pha

          ldy #$10                      // set up for 16 bits
usdiv2:
          asl divend
          rol divend+1
          rol partial
          rol partial+1
          sec                           // leave divend mod divsor
          lda partial                   // in partial
          sbc divsor
          tax
          lda partial+1
          sbc divsor+1
          bcc usdiv3
          stx partial
          sta partial+$1
          inc divend

usdiv3:
          dey
          bne usdiv2

          pla
          tax
          pla
          tay
          pla
          rts




// usmul- unsigned 16-bit multiplication.
//        32 bit result is returned in locations
//        (mulplr, partial).
//
//
/* [test unsigned 16 bit multiplication] ---------------------------------------------
          lda #<25
          sta mulplr
          lda #>25
          sta mulplr+1
          lda #<66
          sta mulcnd
          lda #>66
          sta mulcnd+1
          lda #$0                       // must set partial to zero
          sta partial
          sta partial+1
          jsr usmul                     // perform the multiplication
          lda mulplr                    // move product to result
          sta result
          lda mulplr+1
          sta result+1
// [test unsigned 16 bit multiplication] --------------------------------------------- */
usmul16bit:
          pha
          tya
          pha
usmul1:   ldy #$10                      // set up for 16-bit multiply
usmul2:   lda mulplr                    // test l.o. bit to see if set
          lsr
          bcc usmul4
          clc                           // l.o. bit set, add mulcnd to
          lda partial                   //partial product
          adc mulcnd
          sta partial
          lda partial+1
          adc mulcnd+1
          sta partial+1
          // shift result into mulplr and get the next bit
          // of the multiplier into the low!order bit of
          // mulplr
usmul4:   ror partial+$1
          ror partial
          ror mulplr+$1
          ror mulplr
          // see if done yet
          dey
          bne usmul2
          pla
          tay
          pla
          rts


// signed 16-bit multiplication
/* [test signed 16 bit multiplication] ---------------------------------------------
          lda #<-25
          sta mulplr
          lda #>-25
          sta mulplr+1
          lda #<66
          sta mulcnd
          lda #>66
          sta mulcnd+1
          lda #$0                       // must set partial to zero
          sta partial
          sta partial+1
          jsr smul16bit                 // perform the multiplication
          lda mulplr                    // move product to result
          sta result
          lda mulplr+1
          sta result+1
// [test signed 16 bit multiplication] --------------------------------------------- */
smul16bit:
          pha
          tya
          pha

          lda mulcnd+1                  // test sign bits
          eor mulplr+1                  // to see if h.o bits are unequ
          and #$80
          sta sign                      // save sign status
          jsr abs1                      // take absolute value of mulplr
          jsr abs2                      // take absolute value of mulcnd
          jsr usmul16bit                // unsigned multiply
          lda sign                      // test sign flag
          bpl smul1                     // if not set, result is correct
          jsr negate                    // negate result

smul1:    pla
          tay
          pla
          rts

abs1:     lda mulplr+1                  // see if negative
          bpl abs12

negate:
          sec                           // negate mulplr
          lda #$0
          sbc mulplr
          sta mulplr
          lda #$0
          sbc mulplr+1
          sta mulplr+1

abs12:    rts

abs2:     lda mulcnd+1                  // see if negative
          bpl abs22
          sec                           // negate mulcnd
          lda #$0
          sbc mulcnd
          sta mulcnd
          lda #$0
          sbc mulcnd+1
          sta mulcnd+1
abs22:    rts




