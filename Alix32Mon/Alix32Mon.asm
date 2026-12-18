;
;	Alix-Mon for the Alix-32 6809 microcomputer
;
;	Version:	2.0
;	Created:	2012 September 04	
;	Updated:	2026 December 5
;	Author:		Laurent Favard
;	Contact:	laurent68k.ios@gmail.com
;
;	Assemble with: ./i6809asm Alix32Mon.asm -bin -l -hxt
;
;	CCR:	7 6 5 4 3 2 1 0
;			E F H I N Z V C
;
;	This source code is free to use without restrictions.
;
;	Change log:
;	----------------------------------------------------------------------------------------------------
;	2026/12/05  -   Removed Tiny BASIC
;					VT100 Terminal interface added
;                   DUMP, DISASM commands added
;	----------------------------------------------------------------------------------------------------
;	2015/02/27	-	Fixed a bug in SkipSpace reported by Roland Leurs. Thank you!
;	2013/05/24	-   Added a tribute to the pioneers
;   2013/04/12	-	Programmed the second version; the monitor works correctly
;				-	LOAD command works
;				-	MEMSIZE displays memory size in decimal
;	2013/04/05	-   Fix in GetHexDigit
;	2013/03/29	-	Fix in WriteDecimal2D
;	2013/03/26	-	Added WriteDecimal2D to print a two-digit number
;	2013/03/25	-	Fixed WriteDecimalBytes to print at least one zero
;	2013/03/22	-	Added automatic execution of the application cartridge's init code
;				-	Display the application count in decimal
;				-	Display the date and time in decimal
;				-	Display the memory size in decimal
;				-	Display the monitor version in decimal as "1.2"
;				-	Ignore leading zeros in the decimal display routine
;				-	Check and execute CA_Init during monitor startup
;	2013/03/21	-	Added routine to display decimal values on the terminal
;				-	Added a CA_Init field to the APP header for an optional init program (unused)
;	2013/03/20	-	Added a diagnostic cartridge; moved automatic cartridge checking before application cartridge checking
;				-	Added date and time fields to the application cartridge
;	2013/03/18	-	Added GetHexDigit and LoadCodeSerial
;   2013/03/15	-	Removed CTRX on SETPIA
;				-	Updated the DUMP command to display characters in the terminal
;				-	Added the LOAD command (not yet functional)
;	----------------------------------------------------------------------------------------------------
;   2013/02/24	-	Programmed the first version; the board and Tiny BASIC both work
;	----------------------------------------------------------------------------------------------------
;               -   Updated to perform a master reset on the 6850
;   2013/01/16	-	Updated to divide the 6850 clock by 16
;	2013/01/12	-	Convert lowercase characters received from the UART to uppercase
;	2013/01/05	-	Updated interrupt disable and re-enable handling
;               -   Fixed a bug that set the PIA to output instead of input mode
;	2012/12/19	-	Initialized the UART for 8 data bits, 1 stop bit, and no parity
;	2012/12/10	-	Added MEMSIZE
;				-	Added SETPIA; CTRX handling remains to be completed
;				-	Use DispatchCommands for the CLI
;	----------------------------------------------------------------------------------------------------
;	2012/09/04	-	Created
;	----------------------------------------------------------------------------------------------------

;   Comment following the board
.define ALIX32BOARD
;.define GRANTBOARD

;	----------------------------------------------------------------------------------------------------
RamStart			equ	$0000
RamEnd				equ	$7FFF
Cartridge           equ $8000
RomStart			equ	$C000
RomEnd				equ	$FFFF
;	----------------------------------------------------------------------------------------------------
Uart				equ	$BC00
UartTDR				equ Uart+1
UartRDR				equ Uart+1
;	----------------------------------------------------------------------------------------------------
.ifndef  GRANTBOARD
Pia					equ	$BC20
PiaDDRA				equ	Pia
PiaORA				equ	Pia
PiaCRA				equ	Pia+1
PiaDDRB				equ	Pia+2
PiaORB				equ	Pia+2
PiaCRB				equ	Pia+3
PIA_INPUTS			equ	$00
PIA_OUTUTS			equ	$FF
.endif
;	----------------------------------------------------------------------------------------------------
Major				equ	RomStart+$06
Minor				equ	RomStart+$07
;	----------------------------------------------------------------------------------------------------
MagicCartHigh		equ	Cartridge
MagicCartLow		equ	MagicCartHigh+1
AutoCartEntry		equ	MagicCartLow+1
;	----------------------------------------------------------------------------------------------------
CA_Next				equ	0
CA_Run				equ	CA_Next+2
CA_Init				equ	CA_Run+2
CA_Date				equ	CA_Init+2
CA_Time				equ	CA_Date+2
CA_Name				equ	CA_Time+2
;	CA_Time is as follows: (Like in Atari GEMDOS)
;unsigned hour		:5		MSb
;unsigned minute	:6
;unsigned second	:5		LSb		0-31 seconds
;	CA_Date is as follows: (Like in Atari GEMDOS)
;unsigned year		:7		MSb		offset from 1980
;unsigned month		:4
;unsigned day		:5		LSb
;	----------------------------------------------------------------------------------------------------
ROMVectors			equ	$FFF0
;	----------------------------------------------------------------------------------------------------
STACK_SIZE_S		equ	64
STACK_SIZE_U		equ	STACK_SIZE_S
PRTLINE_SIZE		equ	17
NLCHAR				equ	$0A
CRCHAR				equ	$0D
SPACE				equ	$20
BACKSPACECHAR		equ	$08
DELETECHAR			equ	$7F
RDSTRBUFSTART		equ	2
RDSTRBUFEND			equ	0
STRDateSep			equ	'/'
STRTimeSep			equ ':'
;	----------------------------------------------------------------------------------------------------
;	Stack pointers used during boot before RAM size evaluation
BootSSP				equ	$100									;	size = 64 bytes
BootUSP				equ	BootSSP-STACK_SIZE_S					;	size = 64 bytes

;	----------------------------------------------------------------------------------------------------
;	BOTTOM RAM

.MEMTYPE RAM
                    ORG $0000
                    
RamSize				rmb	2										;	Size of RAM
RamTop				rmb	2										;	Highest RAM address
Swi3Vector			rmb	2										;	Vector address for SWI3
Swi2Vector			rmb	2										;	Vector address for SWI2
FirqVector			rmb	2										;	Vector address for FIRQ
IrqVector			rmb	2										;	Vector address for IRQ
SwiVector			rmb	2										;	Vector address for SWI
NmiVector			rmb	2										;	Vector address for NMI
Pia_CR				rmb 2										;	Scratch variable
Pia_DDR				rmb 2										;	Scratch variable
save1_reg8bits		rmb	1										;	Scratch variable
save2_reg8bits		rmb	1										;	Scratch variable
save3_reg8bits		rmb	1										;	Scratch variable
save_count			rmb	1										;	Scratch variable
decimalbuffer		rmb	4										;	Scratch variable for BCD operation
bcdbuf				rmb 5										;	Scratch variable for BCD operation
promptLine			rmb PRTLINE_SIZE							;	CLI line buffer
VT100Mode           rmb 1                                  		; 	VT-100 terminal interface. 0 = disabled, 1 = enabled
DumpLineAddress     rmb 2      									; 	Start address of current line
DumpLineCount       rmb 1      									; 	Number of valid bytes in current line
DumpRemaining       rmb 2      									; 	Number of bytes left to display
DumpPageLines       rmb 1      									; 	Lines displayed on the current VT100 page
DisasmAddress       rmb 2
DisasmCursor        rmb 2
DisasmRemaining     rmb 2
DisasmLength        rmb 1
DisasmOpcode        rmb 1
DisasmPage          rmb 1
DisasmFormat        rmb 1
DisasmOperand       rmb 2
DisasmMnemonic      rmb 2
DisasmPostbyte      rmb 1
DisasmLineCount     rmb 1
MemTestNext         rmb 2      ; Address of the next progress threshold
MemTestStep         rmb 2      ; Size of one interval
MemTestCells        rmb 1      ; Number of characters displayed so far
MemTestStepIndex    rmb 1      ; Number of updates performed
MemTestCharCount    rmb 1      ; Number of characters to display
TicBoard            rmb 9
TicCursor           rmb 1
TicIndex            rmb 1
TicRow              rmb 1
TicColumn           rmb 1
TicSymbol           rmb 1
TicStatus           rmb 1
TicPlayer           rmb 1
TicMove             rmb 1
TicScanCount        rmb 1
;	----------------------------------------------------------------------------------------------------
;	Start of System ROM

.MEMTYPE ROM
					org		RomStart					
					
					bra		OSStart
					fcc		"6809"
					fcb		2,0
					fcb		$20,$26,$12,$04
					fdb		FunctionsTable
					
OSStart:			;	Initialize temporary stack pointers
					lds		#BootSSP
					ldu		#BootUSP
					andcc	#$f0
					orcc	#$50                        ;	Disable all interrupts IRQ and FIRQ (E F H I N Z V C)
				
					clr     VT100Mode					;	VT-100 interface disabled by default

					;	Set the interrupts vectors in RAM
					ldx		#Vector_swi3
					stx		Swi3Vector
					
					ldx		#Vector_swi2
					stx		Swi2Vector
					
					ldx		#Vector_firq
					stx		FirqVector
					
					ldx		#Vector_irq
					stx		IrqVector
					
					ldx		#Vector_swi
					stx		SwiVector
					
					ldx		#Vector_nmi
					stx		NmiVector
					
					;	Initialize the UART for 8N1 with a clock divider of 16
                    ;	The CMOS 4060 uses a 2,457,600 Hz crystal; Q4 = 153,600 Hz, then /16 = 9,600 baud
					lda		#$03						;	Reset the ACIA
					sta		Uart
					
					lda		#%00010101                  ;   %0001 0101 => 8N1, divider = 16
                    sta		Uart
					
                    ;   Is a diagnostic cartridge inserted? Code = DG
                    lda		MagicCartHigh
					cmpa	#'D'
					bne		RetAutoCart1
					
					lda		MagicCartLow
					cmpa	#'G'
					bne		RetAutoCart1
					
					ldx		#STRDiagCartOk
					lbsr	WriteString
					
					ldx		#RetAutoCart1				;	Load the return address into X
					jmp		AutoCartEntry				;	Jump to the cartridge entry point
										
                    ;   Display the startup message
RetAutoCart1:		andcc	#$A0                        ;   Enable IRQ and FIRQ interrupts (E F H I N Z V C)

                    ldx		#STRSystemStart
					lbsr	WriteString

					;	Detect RAM size in 512-byte increments
					ldx		#$0000
MemCheck:    		lda  	511,x
					coma
					sta  	511,x
					cmpa 	511,x            			;	Is this RAM?
					bne  	MemCheckEnd        			;	Branch if not (ROM, faulty RAM, or no RAM)
					
					leax 	512,x            			;	Move the pointer up by one block
					com  	512,x            			;	Complement again to restore the byte
					bra  	MemCheck          			;	Continue searching for the end of RAM
		  
MemCheckEnd:   		
					stx  	RamSize   
                    leax    -1,x						;	For 32 KB: $8000
                    stx  	RamTop         				;	For 32 KB: $7FFF
                    				
					; Display detected RAM size in decimal

					; RamSize is a 16-bit value
					ldd     RamSize
					std     decimalbuffer+2

					; Clear upper 16 bits
					clr     decimalbuffer
					clr     decimalbuffer+1

					; Display decimal value
					ldx     #decimalbuffer
					lbsr    WriteDecimalBytes

					ldx     #STRMemSize2
					lbsr    WriteString

					ldx     #STRStartupHelp
					lbsr    WriteString
					
					;	Use the detected RAM size to set the stack pointers
					lds		RamTop						;	Set the system stack
					leax	-STACK_SIZE_S,s				;	X = S - STACK_SIZE_S
					tfr		x,u							;	Set the user stack
					
                    ;	Add initialization for any additional hardware here
.ifndef  GRANTBOARD                    
                    ;   PIA 6821
					;	Set port as input
					lda		#%11111011                  ;	Clear the DDR control bit to access the DDR
					anda	PiaCRA
					sta		PiaCRA
					
					lda		#PIA_INPUTS					;	Pins are inputs
					sta		PiaDDRA						;	Set the direction register to the value in B
										
                    lda		#%00000100                  ;	Set the DDR bit to access the data register next
					ora		PiaCRA
					sta		PiaCRA			
								
					;	Set port as input
					lda		#%11111011					;	Clear the DDR control bit to access the DDR
					anda	PiaCRB
					sta		PiaCRB
					
					lda		#PIA_INPUTS					;	Pins are inputs
					sta		PiaDDRB						;	Set the direction register to the value in B
										
                    lda		#%00000100                  ;	Set the DDR bit to access the data register next
					ora		PiaCRB
					sta		PiaCRB			
.endif

                    ;   Is an automatic cartridge inserted? Code = AT
                    lda		MagicCartHigh
					cmpa	#'A'
					bne		RetAutoCart2
					
					lda		MagicCartLow
					cmpa	#'T'
					bne		RetAutoCart2
					
					ldx		#STRAutCartOk
					lbsr	WriteString
					
					ldx		#RetAutoCart2				;	Load the return address into X
					jmp		AutoCartEntry				;	Jump to the cartridge entry point

					;	check for an application cartridge: Code = AP
					;	Display the number of available applications and run their init code, if any
RetAutoCart2:		lda		MagicCartHigh
					cmpa	#'A'
					bne		Mainloop
					
					lda		MagicCartLow
					cmpa	#'P'
					bne		Mainloop
					
					ldx		#STRAppCartOk
					lbsr	WriteString
					
					
					ldy		#AutoCartEntry				;	Y = $8002
					ldb		#1							;	Initialize the application count
					
_mnAppLoop:         pshs    b

					ldx		CA_Init,y					;	Load the init-code address, if present
					cmpx	#$0000
					beq		_mnAppLoop2
					
                    pshs    a,b,x,y						;	Save registers before calling the init code
					jsr		0,x							;	Execute the init code
					puls    a,b,x,y
                    
_mnAppLoop2:       	ldd     CA_Next,y					
                    
					cmpd	#$0000
					beq		_mnAppLoopEnd
					
                    tfr     d,y
                    puls    b
                    addb	#1
					bra		_mnAppLoop
					
_mnAppLoopEnd:		ldx		#STRCountApp
					lbsr	WriteString

					puls	b
					clra								;	Clear the upper bytes
					std		decimalbuffer+2				;	Store D for display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	Print the 4-byte value in decimal; decimalbuffer is cleared
					
					ldx		#STRNewLine
					lbsr	WriteString
																	
;	----------------------------------------------------------------------------------------------------
;   Monitor Main loop to handle interaction with user
;	Command Line Interpreter

Mainloop:		    tst     VT100Mode
                	beq     _MainloopClassic

                	ldx     #STRPromptVT100
                	bra     _MainloopPrompt

_MainloopClassic:
                	ldx     #STRPromptCLI

_MainloopPrompt:
                	lbsr    WriteString
					
					ldx		#promptLine		
					ldb		#PRTLINE_SIZE
					lbsr	ReadString
					
					ldx		#STRNewLine
					lbsr	WriteString

					;	Command dispatch
					ldy		#DispatchCommands				;	Y = command dispatch table
FindCmd:			ldx		#promptLine						;	X = entered command

					pshs	y								;	Save Y before changing it
					ldy		,y								;	Load the command string from the table
					lbsr	CompareString					;	Compare the strings
					beq		FoundCmd				
					puls	y								;	Restore Y
					
					leay	4,y								;	No match; advance to the next command
					ldd		,y								;	Load the table entry into D
					cmpd	#$0000							;	Is this the end of the table (no address)?
					bne		FindCmd							;	No; continue searching
					
					ldx		#STRSorry						;	End of table: unknown command
					lbsr	WriteString
					
					bra		Mainloop                        ;	Return to the main loop
					
FoundCmd:			puls	y								;	Restore the table address in Y
                    leay    2,y
                    ldy     ,y
					jmp     ,y								

;	----------------------------------------------------------------------------------------------------
;	Command execution
;	----------------------------------------------------------------------------------------------------

;	----------------------------------------------------------------------------------------------------
;	HELP Command
mnHelp:
                    tst     VT100Mode
                    beq     _mnHelpClassic

                    lbsr    VT100_DisplayHelp
                    lbra    Mainloop

_mnHelpClassic:
                    ldx     #STRHelp
                    lbsr    WriteString
                    lbra    Mainloop
;   ----------------------------------------------------------------------------------------------------
;   VT100 Command
;   Syntax: VT100 ON
;           VT100 OFF

mnVT100:            lbsr    SkipSpace
                    pshs    x

                    ldy     #STRVT100On
                    lbsr    CompareString
                    beq     _mnVT100On

                    puls    x
                    ldy     #STRVT100Off
                    lbsr    CompareString
                    beq     _mnVT100Off

                    ldx     #STRWhat
                    lbsr    WriteString
                    lbra    Mainloop

_mnVT100On:         leas    2,s                     ; discard saved X

                    lda     #1
                    sta     VT100Mode

                    lbsr    VT100_ClearScreen

                    ; Welcome screen - 80 columns x 24 rows
                    
                    ; Main title - centered on a full-width reverse video line
                    lbsr    VT100_ReverseOn
                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100BlankLine
                    lbsr    WriteString
                    lda     #0
                    ldb     #32
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100Title
                    lbsr    WriteString
                    lbsr    VT100_ReverseOff

                    ; Terminal type - centered
                    lda     #1             ; Row 1
					ldb     #32
					ldx     #STRVT100Subtitle
					lbsr    VT100_WriteAt

                    ; Help information
                    lda     #3              ; Row 3
                    ldb     #0
                    ldx     #STRVT100HelpInfo
                    lbsr    VT100_WriteAt

                    ; Position cursor for command prompt
                    lda     #4              ; Last row
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    lbra    Mainloop

_mnVT100Off:        clr     VT100Mode
                    lbra    Mainloop
;	----------------------------------------------------------------------------------------------------
;	VER Command
mnVersion:			ldx		#STRVersion
					lbsr	WriteString
					
					clra	
					ldb		Major
					std		decimalbuffer+2				;	Store D for display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	Display the version number; decimalbuffer is cleared
					
                	lda		#'.'						;	Decimal point
					lbsr	PutChar						;	display
										
					clra	
					ldb		Minor
					std		decimalbuffer+2				;	Store D for display
					lbsr	WriteDecimalBytes			;	Display the value in decimal; decimalbuffer is cleared
					
					ldx		#STRNewLine
                	lbsr	WriteString					
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
mnMemSize:			ldx		#STRMemSize1
                	lbsr	WriteString
					
					ldd		RamSize						;	Get the total RAM available
					std		decimalbuffer+2				;	Store D for display
                                                    
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	Display the value in decimal; decimalbuffer is cleared
					
					ldx		#STRMemSize2
                	lbsr	WriteString
					
					;ldx		#STRNewLine
                	;lbsr	WriteString					
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	LIST Command
mnList:				lda		MagicCartHigh				;	Check if a cartridge is inserted
					cmpa	#'A'
					lbne	_mnListFailed				;	No
					
					lda		MagicCartLow
					cmpa	#'P'
					lbne	_mnListFailed				;	No
					
					ldy		#AutoCartEntry				;	Y = $8002				
_mnListLoop:		leax	CA_Name,y					;	Display the application name
					lbsr	WriteString	
					
					lda		#$09						;	Tab character
					lbsr	PutChar
					lda		#'$'						;	Hexadecimal prefix
					lbsr	PutChar
										
					ldd		CA_Run,y					;	Print the start address
					lbsr	WriteHexByte
					
					tfr		b,a
					lbsr	WriteHexByte
					
                    lda		#$09						;	Tab separator
					lbsr	PutChar

                    ;	Date bit layout: YYYYYYYM.MMMDDDDD
					ldd		CA_Date,y					;	Write the year as YYYY
					anda	#%11111110
					lsra
					tfr		a,b
                    clra
					addd	#1980

					std		decimalbuffer+2				;	Store D for display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	Print the value in decimal; decimalbuffer is cleared
				
            
					lda		#STRDateSep
					lbsr	PutChar	
					
					ldd		CA_Date,y					;	Write the month as MM
					lsrb	
					lsrb	
					lsrb	
					lsrb	
					lsrb	
					stb		save1_reg8bits
					anda	#%00000001
					lsla	
					lsla	
					lsla							
					ora		save1_reg8bits
					sta		decimalbuffer+3					
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	Print the value in decimal; decimalbuffer is cleared

					lda		#STRDateSep
					lbsr	PutChar	
					
					ldd		CA_Date,y					;	Write the day as DD
					andb	#%00011111
					stb		decimalbuffer+3					
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	Print the value in decimal; decimalbuffer is cleared
                    
					lda		#$09						;	Tab separator
					lbsr	PutChar
					
					;	Time bit layout: HHHHHMMM.MMMSSSSS
					ldd		CA_Time,y					;	Write the hour as HH
					lsra	
					lsra	
					lsra	
					sta		decimalbuffer+3
					clra
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	Print the value in decimal; decimalbuffer is cleared
                    
					lda		#STRTimeSep
					lbsr	PutChar	                    
					
					ldd		CA_Time,y					;	Write the minute as MM
					lsrb
					lsrb
					lsrb
					lsrb
					lsrb
					stb		save1_reg8bits
					anda	#%00000111
					lsla	
					lsla	
					lsla	
					ora		save1_reg8bits
					sta		decimalbuffer+3
					clra					
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	Print the value in decimal; decimalbuffer is cleared
					
					
_mnList2:           ldx		#STRNewLine
					lbsr	WriteString	
					
					ldd		CA_Next,y
					tfr		d,y
					
					cmpy	#$0000
					beq		_mnListEnd
					lbra	_mnListLoop
					
_mnListEnd:			lbra	Mainloop
					
_mnListFailed:		ldx		#STRListFailed
					lbsr	WriteString	
                	lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	RUN Command
mnRun:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address at X into D
					tfr		d,y							;	Store D in Y

                    jsr     0,y                    		;	Call the program at this address
                    lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	LOAD Command
mnLoad:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address at X into D
					tfr		d,y							;	Store the program's load address in Y

					ldx		#STRLoading
					lbsr	WriteString	
												
					lbsr	WriteHexByte				;	Write the byte in A

					tfr		b,a							;	Write the byte in B
					lbsr	WriteHexByte
                                 					
					ldx		#STRNewLine
					lbsr	WriteString	
									
														;	Y = start address
					lbsr	LoadCodeSerial				;	Load code from the RS-232 serial port
					
                    lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	PEEK Command
mnRead:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address at X into D
					tfr		d,x							;	Store D in X
					
					lda		#'$'						;	hex value prefix
					lbsr	PutChar						;	display
					lda		,x							;	load A with the content at the X address
					sta		save_count
					lbsr	WriteHexByte				;	Display the byte in A
					
                                            
					lda		#' '						;	separator
					lbsr	PutChar						;	display					
                        
					lda		#'%'						;	binary value prefix
					lbsr	PutChar						;	display
					lda		save_count
					lbsr	WriteBinByte				;	Display the byte in A

					lda		#' '						;	decimal value prefix
					lbsr	PutChar
					lda		#'d'
					lbsr	PutChar

					clra
					ldb		save_count
					std		decimalbuffer+2
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes

					lda		#' '						;	octal value prefix
					lbsr	PutChar
					lda		#'o'
					lbsr	PutChar

					lda		save_count
					lsra
					lsra
					anda	#3
					adda	#'0'
					lbsr	PutChar

					lda		save_count
					lsra
					lsra
					lsra
					anda	#7
					adda	#'0'
					lbsr	PutChar

					lda		save_count
					anda	#7
					adda	#'0'
					lbsr	PutChar
							
					ldx		#STRNewLine
                	lbsr	WriteString	
					
					lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	POKE Command
mnWrite:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal byte value at X into D
					;stb		save1_reg8bits					;	Only the least significant byte in B is used
					pshs	b
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnWrite2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnWrite2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address at X into D
					
					tfr		d,x							;	Store the address in X
					puls	b
					stb		0,x
					
					lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	DUMP Command
;	----------------------------------------------------------------------------------------------------
mnDump:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the byte count into D
					std		DumpRemaining
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnDump2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnDump2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal start address into D
					
					tfr		d,y							;	Store the start address in Y
					
					; Select the display format for the current terminal mode
                    tst     VT100Mode
                    bne     _mnDumpVT100

                    ; Original DUMP implementation for classic terminal mode

_mnDump3:			ldd		DumpRemaining
					cmpd	#$0000
					beq		_mnDumpDone
					
					subd	#1								;	Decrement the remaining count
					std		DumpRemaining
						
					lda		#'$'						;	Hexadecimal prefix
					lbsr	PutChar						;	Display the prefix
					
					tfr		y,d
					lbsr	WriteHexByte				;	Display the high byte (A)
					
					tfr		b,a
					lbsr	WriteHexByte				;	Display the low byte (B)

					lda		#':'						;	Address/value separator
					lbsr	PutChar						;	Display the separator
					
					lda		#'$'						;	Hexadecimal prefix
					lbsr	PutChar						;	Display the prefix
					lda		,y							;	Load the byte at the address in Y
					lbsr	WriteHexByte				;	Display the byte in A
					
                                            
					lda		#' '						;	Separator
					lbsr	PutChar						;	Display the separator
                        
					lda		#'b'						;	Binary prefix
					lbsr	PutChar						;	Display the prefix
					lda		,y							;	Load the byte at the address in Y
					lbsr	WriteBinByte				;	Display the byte in A
							
							
					lda		#' '						;	Separator
					lbsr	PutChar						;	Display the separator
					lda		,y							;	Load the byte at the address in Y
										
					cmpa    #$20                    	;	Is the character below SPACE?
                    ble     _mnDump4		          	;	Yes
					
					cmpa	#$7F						;	Is the character at or above DEL?
					bge		_mnDump4					;	Yes
					
                    lbsr	PutChar						;	Display the character
					bra		_mnDump5
					
_mnDump4:			lda		#'.'
					lbsr	PutChar						;	Display a dot for non-printable characters
					
_mnDump5:			ldx		#STRNewLine
                	lbsr	WriteString					
					
					leay	1,y							;	Advance to the next byte
					bra		_mnDump3
					
_mnDumpDone:		lbra	Mainloop					

; 
; DUMP command - terminal-mode tabular display
;
; Input:
;   Y = Start address
;   DumpRemaining = Number of bytes left to display
;
; 16 bytes per line

_mnDumpVT100:

                    ; Clear screen
					lbsr    VT100_ClearScreen
                    clr     DumpPageLines

                    ; Keep the title outside the scrolling region
                    lbsr    VT100_SendCSI
                    lda     #'2'
                    lbsr    PutChar
                    lda     #';'
                    lbsr    PutChar
                    lda     #'2'
                    lbsr    PutChar
                    lda     #'4'
                    lbsr    PutChar
                    lda     #'r'
                    lbsr    PutChar

                    ; Title - centered on a full-width reverse video line
                    lbsr    VT100_ReverseOn
                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100BlankLine
                    lbsr    WriteString
                    lda     #0
                    ldb     #29
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100DumpTitle
                    lbsr    WriteString
                    lbsr    VT100_ReverseOff

                    ; Memory dump header - row 2
                    lda     #2
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    ldx     #STRDumpHeader
                    lbsr    WriteString

                    ldx     #STRNewLine
                    lbsr    WriteString

                    ; No data to display?
                    ldd     DumpRemaining
                    lbeq    _mnDumpVT100Done

_mnDumpVT100Line:

                    ; Save current line address
                    sty     DumpLineAddress

                    ; Determine number of valid bytes (max 16)
                    ldd     DumpRemaining
                    cmpd    #16
                    bls     _mnDumpVT100SmallCount

                    lda     #16
                    bra     _mnDumpVT100Count

_mnDumpVT100SmallCount:
                    tfr     b,a
_mnDumpVT100Count:

                    sta     DumpLineCount

                    ; Display address

                    ldd     DumpLineAddress
                    lbsr    WriteHexByte

                    tfr     b,a
                    lbsr    WriteHexByte

                    ; Six spaces after address
                    ldb     #6

_mnDumpVT100AddressPad:

                    lda     #' '
                    lbsr    PutChar
                    decb
                    bne     _mnDumpVT100AddressPad

                    ; Display hexadecimal data (16 columns)

                    lda     DumpLineCount
                    sta     save2_reg8bits

                    ldx     DumpLineAddress
                    ldb     #16

_mnDumpVT100Hex:

                    tst     save2_reg8bits
                    beq     _mnDumpVT100HexPad

                    lda     ,x+
                    lbsr    WriteHexByte

                    dec     save2_reg8bits
                    bra     _mnDumpVT100HexSep

_mnDumpVT100HexPad:

                    ; Empty column: two spaces
                    lda     #' '
                    lbsr    PutChar
                    lbsr    PutChar

_mnDumpVT100HexSep:

                    decb
                    beq     _mnDumpVT100AsciiStart

                    lda     #' '
                    lbsr    PutChar

                    bra     _mnDumpVT100Hex

                    ; Display ASCII column

_mnDumpVT100AsciiStart:

                    ; Two spaces before ASCII
                    lda     #' '
                    lbsr    PutChar
                    lbsr    PutChar

                    ldx     DumpLineAddress
                    ldb     DumpLineCount

_mnDumpVT100Ascii:

                    cmpb    #0
                    beq     _mnDumpVT100AsciiPadStart

                    lda     ,x+

                    ; Printable ASCII: $20 to $7E
                    cmpa    #$20
                    blo     _mnDumpVT100AsciiDot

                    cmpa    #$7F
                    bhs     _mnDumpVT100AsciiDot

                    lbsr    PutChar
                    bra     _mnDumpVT100AsciiNext

_mnDumpVT100AsciiDot:

                    lda     #'.'
                    lbsr    PutChar

_mnDumpVT100AsciiNext:

                    decb
                    bra     _mnDumpVT100Ascii

                    ; Complete ASCII column with spaces

_mnDumpVT100AsciiPadStart:

                    ldb     #16
                    subb    DumpLineCount

_mnDumpVT100AsciiPad:

                    cmpb    #0
                    beq     _mnDumpVT100NextLine

                    lda     #' '
                    lbsr    PutChar

                    decb
                    bra     _mnDumpVT100AsciiPad

                    ; Next line

_mnDumpVT100NextLine:

                    ldx     #STRNewLine
                    lbsr    WriteString

                    ; Decrease remaining byte count
                    ldd     DumpRemaining
                    subb    DumpLineCount
                    sbca    #0
                    std     DumpRemaining

                    ; Advance address by 16 bytes
                    leay    16,y

                    ldd     DumpRemaining
                    lbeq    _mnDumpVT100Done

                    inc     DumpPageLines
                    lda     DumpPageLines
                    cmpa    #20
                    bhs     _mnDumpVT100Pause
                    lbra    _mnDumpVT100Line

_mnDumpVT100Pause:
                    ; Pause after 20 displayed lines
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_EraseToEndOfLine
                    ldx     #STRDumpContinuePrompt
                    lbsr    WriteString

_mnDumpVT100Wait:
                    lbsr    GetCharUntil
                    cmpa    #' '
                    beq     _mnDumpVT100Continue
                    cmpa    #'Q'
                    beq     _mnDumpVT100Quit
                    bra     _mnDumpVT100Wait

_mnDumpVT100Continue:
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_EraseToEndOfLine
                    clr     DumpPageLines
                    lbra    _mnDumpVT100Line

_mnDumpVT100Quit:
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_EraseToEndOfLine
                    bra     _mnDumpVT100Done

_mnDumpVT100Done:

                    ; Restore the default scrolling region and command prompt row
                    lbsr    VT100_SendCSI
                    lda     #'r'
                    lbsr    PutChar
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    lbra    Mainloop

;	----------------------------------------------------------------------------------------------------
;	DISASM Command
;	----------------------------------------------------------------------------------------------------
mnDisasm:           lbsr    SkipSpace
                    lbsr    ReadHexFromString
                    std     DisasmRemaining

                    lda     ,x+
                    cmpa    #','
                    beq     _mnDisasmAddress

                    ldx     #STRSyntErr
                    lbsr    WriteString
                    lbra    Mainloop

_mnDisasmAddress:   lbsr    SkipSpace
                    lbsr    ReadHexFromString
                    std     DisasmAddress

                    tst     VT100Mode
                    beq     _mnDisasmLoop

                    clr     DisasmLineCount
                    lbsr    DisasmVT100Header

_mnDisasmLoop:      ldd     DisasmRemaining
                    lbeq    _mnDisasmDone

                    ldd     DisasmAddress
                    std     DisasmCursor
                    clr     DisasmLength
                    clr     DisasmPage
                    clr     DisasmFormat
                    lbsr    DisasmReadByte
                    cmpa    #$10
                    beq     _mnDisasmPage2
                    cmpa    #$11
                    beq     _mnDisasmPage3
                    sta     DisasmOpcode
                    bra     _mnDisasmDecode

_mnDisasmPage2:     lda     #1
                    sta     DisasmPage
                    lbsr    DisasmReadByte
                    sta     DisasmOpcode
                    bra     _mnDisasmDecode

_mnDisasmPage3:     lda     #2
                    sta     DisasmPage
                    lbsr    DisasmReadByte
                    sta     DisasmOpcode

_mnDisasmDecode:    lbsr    DisasmDecode
                    lbsr    DisasmDisplayLine

                    ldd     DisasmRemaining
                    subb    DisasmLength
                    sbca    #0
                    bcs     _mnDisasmDone
                    cmpd    #0
                    beq     _mnDisasmDone
                    std     DisasmRemaining

                    ldd     DisasmAddress
                    addb    DisasmLength
                    adca    #0
                    std     DisasmAddress

                    tst     VT100Mode
                    beq     _mnDisasmLoop
                    inc     DisasmLineCount
                    lda     DisasmLineCount
                    cmpa    #20
                    blo     _mnDisasmLoop

                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_EraseToEndOfLine
                    ldx     #STRDumpContinuePrompt
                    lbsr    WriteString
_mnDisasmWait:      lbsr    GetCharUntil
                    cmpa    #' '
                    beq     _mnDisasmContinue
                    cmpa    #'Q'
                    bne     _mnDisasmWait
                    bra     _mnDisasmQuit

_mnDisasmContinue:  clr     DisasmLineCount
                    lbsr    DisasmVT100Header
                    lbra    _mnDisasmLoop

_mnDisasmQuit:      lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_EraseToEndOfLine
                    bra     _mnDisasmDone

_mnDisasmDone:      tst     VT100Mode
                    beq     _mnDisasmExit
                    lbsr    VT100_SendCSI
                    lda     #'r'
                    lbsr    PutChar
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
_mnDisasmExit:      lbra    Mainloop

DisasmVT100Header:  lbsr    VT100_ClearScreen
                    lbsr    VT100_SendCSI
                    lda     #'2'
                    lbsr    PutChar
                    lda     #';'
                    lbsr    PutChar
                    lda     #'2'
                    lbsr    PutChar
                    lda     #'4'
                    lbsr    PutChar
                    lda     #'r'
                    lbsr    PutChar
                    lbsr    VT100_ReverseOn
                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100BlankLine
                    lbsr    WriteString
                    lda     #0
                    ldb     #29
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100DisasmTitle
                    lbsr    WriteString
                    lbsr    VT100_ReverseOff
                    lda     #2
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    rts

; Read one byte from the instruction stream.
DisasmReadByte:     ldx     DisasmCursor
                    lda     ,x+
                    stx     DisasmCursor
                    inc     DisasmLength
                    rts

; Decode the instruction, retaining its mnemonic, format and operand for display.
DisasmDecode:       lda     DisasmPage
                    lbne    _DisasmDecodePage
                    lda     DisasmOpcode
                    cmpa    #$20
                    blo     _DisasmDecodeBase
                    cmpa    #$2F
                    bhi     _DisasmDecodeBase
                    ldb     DisasmOpcode
                    andb    #$0F
                    ldx     #DisasmBranches
                    lbsr    DisasmLookupMnemonic
                    lda     #6
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    lbsr    DisasmRelative8
                    rts

_DisasmDecodeBase:  lda     DisasmOpcode
                    cmpa    #$00
                    lbeq    _DisasmDirectUnary
                    cmpa    #$0F
                    lbls    _DisasmDirectUnary
                    cmpa    #$60
                    blo     _DisasmDecodeInherent
                    cmpa    #$6F
                    lbls    _DisasmIndexedUnary
                    cmpa    #$70
                    blo     _DisasmDecodeInherent
                    cmpa    #$7F
                    lbls    _DisasmExtendedUnary
                    cmpa    #$80
                    lbcc    _DisasmDecodeArithmetic

_DisasmDecodeInherent:
                    lda     DisasmOpcode
                    cmpa    #$12
                    beq     _DisasmNop
                    cmpa    #$13
                    beq     _DisasmSync
                    cmpa    #$16
                    lbeq    _DisasmLongBranch
                    cmpa    #$17
                    lbeq    _DisasmLongBranch
                    cmpa    #$19
                    beq     _DisasmDaa
                    cmpa    #$1A
                    lbeq    _DisasmOrcc
                    cmpa    #$1C
                    lbeq    _DisasmAndcc
                    cmpa    #$1D
                    beq     _DisasmSex
                    cmpa    #$1E
                    lbeq    _DisasmRegPair
                    cmpa    #$1F
                    lbeq    _DisasmRegPair
                    cmpa    #$30
                    blo     _DisasmInherentSimple
                    cmpa    #$33
                    lbls    _DisasmLea
                    cmpa    #$34
                    blo     _DisasmInherentSimple
                    cmpa    #$37
                    lbls    _DisasmStack
                    cmpa    #$39
                    beq     _DisasmRts
                    cmpa    #$3A
                    beq     _DisasmAbx
                    cmpa    #$3B
                    beq     _DisasmRti
                    cmpa    #$3C
                    beq     _DisasmCwai
                    cmpa    #$3D
                    beq     _DisasmMul
                    cmpa    #$3F
                    beq     _DisasmSwi
                    cmpa    #$40
                    lbcs    _DisasmUnknown
                    cmpa    #$5F
                    lbls    _DisasmRegisterUnary

_DisasmInherentSimple:
                    lbra    _DisasmUnknown
_DisasmNop:         ldx     #STRDisNop
                    bra     _DisasmSetInherent
_DisasmSync:        ldx     #STRDisSync
                    bra     _DisasmSetInherent
_DisasmDaa:         ldx     #STRDisDaa
                    bra     _DisasmSetInherent
_DisasmSex:         ldx     #STRDisSex
                    bra     _DisasmSetInherent
_DisasmRts:         ldx     #STRDisRts
                    bra     _DisasmSetInherent
_DisasmAbx:         ldx     #STRDisAbx
                    bra     _DisasmSetInherent
_DisasmRti:         ldx     #STRDisRti
                    bra     _DisasmSetInherent
_DisasmMul:         ldx     #STRDisMul
                    bra     _DisasmSetInherent
_DisasmSwi:         ldx     #STRDisSwi
                    bra     _DisasmSetInherent
_DisasmSetInherent: stx     DisasmMnemonic
                    clr     DisasmFormat
                    rts

_DisasmOrcc:        ldx     #STRDisOrcc
                    bra     _DisasmImmediate8
_DisasmAndcc:       ldx     #STRDisAndcc
                    bra     _DisasmImmediate8
_DisasmCwai:        ldx     #STRDisCwai
_DisasmImmediate8:  stx     DisasmMnemonic
                    lda     #1
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts
_DisasmRegPair:     lda     DisasmOpcode
                    cmpa    #$1E
                    beq     _DisasmExg
                    ldx     #STRDisTfr
                    bra     _DisasmRegPairRead
_DisasmExg:         ldx     #STRDisExg
_DisasmRegPairRead: stx     DisasmMnemonic
                    lda     #9
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts

_DisasmLongBranch:  ldx     #DisasmBaseLongBranches
                    lda     DisasmOpcode
                    anda    #$0F
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #7
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    ldd     DisasmOperand
                    addd    DisasmCursor
                    std     DisasmOperand
                    rts

_DisasmLea:         lda     DisasmOpcode
                    suba    #$30
                    ldx     #DisasmLeaTable
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #4
                    sta     DisasmFormat
                    lbsr    DisasmReadIndexed
                    rts

_DisasmStack:       lda     DisasmOpcode
                    suba    #$34
                    ldx     #DisasmStackTable
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #10
                    sta     DisasmFormat
                    lda     DisasmOpcode
                    cmpa    #$36
                    blo     _DisasmReadStack
                    inc     DisasmFormat
_DisasmReadStack:   lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts

_DisasmRegisterUnary:
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #1
                    lbeq    _DisasmUnknown
                    cmpa    #2
                    lbeq    _DisasmUnknown
                    cmpa    #5
                    lbeq    _DisasmUnknown
                    cmpa    #$0B
                    lbeq    _DisasmUnknown
                    lda     DisasmOpcode
                    cmpa    #$50
                    bhs     _DisasmUnaryB
                    ldx     #DisasmUnaryANames
                    bra     _DisasmUnaryLookup
_DisasmUnaryB:      ldx     #DisasmUnaryBNames
_DisasmUnaryLookup: lda     DisasmOpcode
                    anda    #$0F
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    clr     DisasmFormat
                    rts

_DisasmDirectUnary: lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #1
                    lbeq    _DisasmUnknown
                    cmpa    #2
                    lbeq    _DisasmUnknown
                    cmpa    #5
                    lbeq    _DisasmUnknown
                    cmpa    #$0B
                    lbeq    _DisasmUnknown
                    ldx     #DisasmUnaryNames
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #3
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts

_DisasmIndexedUnary:
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #1
                    lbeq    _DisasmUnknown
                    cmpa    #2
                    lbeq    _DisasmUnknown
                    cmpa    #5
                    lbeq    _DisasmUnknown
                    cmpa    #$0B
                    lbeq    _DisasmUnknown
                    lda     DisasmOpcode
                    anda    #$0F
                    ldx     #DisasmUnaryNames
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #4
                    sta     DisasmFormat
                    lbsr    DisasmReadIndexed
                    rts

_DisasmExtendedUnary:
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #1
                    lbeq    _DisasmUnknown
                    cmpa    #2
                    lbeq    _DisasmUnknown
                    cmpa    #5
                    lbeq    _DisasmUnknown
                    cmpa    #$0B
                    lbeq    _DisasmUnknown
                    lda     DisasmOpcode
                    anda    #$0F
                    ldx     #DisasmUnaryNames
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     #5
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts

_DisasmDecodeArithmetic:
                    lda     DisasmOpcode
                    lsra
                    lsra
                    lsra
                    lsra
                    sta     save1_reg8bits
                    cmpa    #$08
                    lbcs    _DisasmUnknown
                    cmpa    #$0B
                    bls     _DisasmArithmeticA
                    cmpa    #$0F
                    lbhi    _DisasmUnknown
                    ldx     #DisasmBNames
                    bra     _DisasmArithmeticTable
_DisasmArithmeticA:
                    ldx     #DisasmANames
_DisasmArithmeticTable:
                    lda     DisasmOpcode
                    anda    #$0F
                    tfr     a,b
                    lbsr    DisasmLookupMnemonic
                    lda     save1_reg8bits
                    anda    #$03
                    cmpa    #0
                    beq     _DisasmArithmeticImmediate
                    cmpa    #1
                    beq     _DisasmArithmeticDirect
                    cmpa    #2
                    beq     _DisasmArithmeticIndexed
                    lda     #5
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts

_DisasmArithmeticImmediate:
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #$03
                    beq     _DisasmArithmeticImm16
                    cmpa    #$0C
                    beq     _DisasmArithmeticImm16
                    cmpa    #$0E
                    beq     _DisasmArithmeticImm16
                    cmpa    #$0D
                    beq     _DisasmArithmeticBranch
                    cmpa    #$07
                    lbeq    _DisasmUnknown
                    cmpa    #$0F
                    lbeq    _DisasmUnknown
                    lda     #1
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts
_DisasmArithmeticImm16:
                    lda     #2
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts
_DisasmArithmeticBranch:
                    lda     DisasmPage
                    lbne    _DisasmUnknown
                    lda     save1_reg8bits
                    cmpa    #$0B
                    lbhi    _DisasmUnknown
                    ldx     #STRDisBsr
                    stx     DisasmMnemonic
                    lda     #6
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    lbsr    DisasmRelative8
                    rts
_DisasmArithmeticDirect:
                    lda     #3
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts
_DisasmArithmeticIndexed:
                    lda     #4
                    sta     DisasmFormat
                    lbsr    DisasmReadIndexed
                    rts

_DisasmDecodePage:  lda     DisasmPage
                    cmpa    #1
                    beq     _DisasmDecodePage2
                    lbra    _DisasmDecodePage3
_DisasmDecodePage2: lda     DisasmOpcode
                    cmpa    #$21
                    blo     _DisasmPage2Special
                    cmpa    #$2F
                    bhi     _DisasmPage2Special
                    ldb     DisasmOpcode
                    andb    #$0F
                    ldx     #DisasmLongBranches
                    lbsr    DisasmLookupMnemonic
                    lda     #7
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    ldd     DisasmOperand
                    addd    DisasmCursor
                    std     DisasmOperand
                    rts
_DisasmPage2Special:
                    lda     DisasmOpcode
                    cmpa    #$3F
                    lbeq    _DisasmPage2Swi
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #$03
                    bne     _DisasmPage2NotCmpD
                    lda     DisasmOpcode
                    anda    #$F0
                    cmpa    #$80
                    lbcs    _DisasmUnknown
                    cmpa    #$B0
                    lbhi    _DisasmUnknown
                    bra     _DisasmPage2CmpD
_DisasmPage2NotCmpD:
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #$0C
                    beq     _DisasmPage2CompareY
                    cmpa    #$0E
                    beq     _DisasmPage2LoadYorS
                    cmpa    #$0F
                    beq     _DisasmPage2StoreYorS
                    lbra    _DisasmUnknown
_DisasmPage2CmpD:   ldx     #STRDisCmpd
                    bra     _DisasmPage2SetOperand
_DisasmPage2CompareY:
                    lda     DisasmOpcode
                    anda    #$F0
                    cmpa    #$80
                    lbcs    _DisasmUnknown
                    cmpa    #$B0
                    lbhi    _DisasmUnknown
                    ldx     #STRDisCmpy
                    bra     _DisasmPage2SetOperand
_DisasmPage2LoadYorS:
                    lda     DisasmOpcode
                    anda    #$F0
                    cmpa    #$80
                    blo     _DisasmPage2LoadS
                    cmpa    #$B0
                    bhi     _DisasmPage2LoadS
                    ldx     #STRDisLdy
                    bra     _DisasmPage2SetOperand
_DisasmPage2LoadS:  cmpa    #$C0
                    lbcs    _DisasmUnknown
                    cmpa    #$F0
                    lbhi    _DisasmUnknown
                    ldx     #STRDisLds
                    bra     _DisasmPage2SetOperand
_DisasmPage2StoreYorS:
                    lda     DisasmOpcode
                    anda    #$F0
                    cmpa    #$90
                    blo     _DisasmPage2StoreS
                    cmpa    #$B0
                    bls     _DisasmPage2StoreY
_DisasmPage2StoreS: cmpa    #$D0
                    lbcs    _DisasmUnknown
                    cmpa    #$F0
                    lbhi    _DisasmUnknown
                    ldx     #STRDisSts
                    bra     _DisasmPage2SetOperand
_DisasmPage2StoreY: ldx     #STRDisSty
_DisasmPage2SetOperand:
                    stx     DisasmMnemonic
                    lda     DisasmOpcode
                    lsra
                    lsra
                    lsra
                    lsra
                    anda    #$03
                    cmpa    #0
                    beq     _DisasmPage2Immediate
                    cmpa    #1
                    beq     _DisasmPage2Direct
                    cmpa    #2
                    beq     _DisasmPage2Indexed
                    lda     #5
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts
_DisasmPage2Immediate:
                    lda     #2
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts
_DisasmPage2Direct:
                    lda     #3
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts
_DisasmPage2Indexed:
                    lda     #4
                    sta     DisasmFormat
                    lbsr    DisasmReadIndexed
                    rts
_DisasmPage2Swi:   ldx     #STRDisSwi2
                    stx     DisasmMnemonic
                    clr     DisasmFormat
                    rts
_DisasmDecodePage3: lda     DisasmOpcode
                    cmpa    #$3F
                    beq     _DisasmPage3Swi
                    lda     DisasmOpcode
                    anda    #$0F
                    cmpa    #$03
                    beq     _DisasmPage3CmpU
                    cmpa    #$0C
                    beq     _DisasmPage3CmpS
                    lbra    _DisasmUnknown
_DisasmPage3CmpU:   ldx     #STRDisCmpu
                    bra     _DisasmPage3SetOperand
_DisasmPage3CmpS:   ldx     #STRDisCmps
_DisasmPage3SetOperand:
                    lda     DisasmOpcode
                    anda    #$F0
                    cmpa    #$80
                    lbcs    _DisasmUnknown
                    cmpa    #$B0
                    lbhi    _DisasmUnknown
                    stx     DisasmMnemonic
                    bra     _DisasmPage3Mode
_DisasmPage3Mode:
                    lda     DisasmOpcode
                    lsra
                    lsra
                    lsra
                    lsra
                    anda    #$03
                    cmpa    #0
                    beq     _DisasmPage3Immediate
                    cmpa    #1
                    beq     _DisasmPage3Direct
                    cmpa    #2
                    beq     _DisasmPage3Indexed
                    lda     #5
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts
_DisasmPage3Immediate:
                    lda     #2
                    sta     DisasmFormat
                    lbsr    DisasmReadWord
                    rts
_DisasmPage3Direct:
                    lda     #3
                    sta     DisasmFormat
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts
_DisasmPage3Indexed:
                    lda     #4
                    sta     DisasmFormat
                    lbsr    DisasmReadIndexed
                    rts
_DisasmPage3Swi:   ldx     #STRDisSwi3
                    stx     DisasmMnemonic
                    clr     DisasmFormat
                    rts

_DisasmUnknown:     ldx     #STRDisFcb
                    stx     DisasmMnemonic
                    lda     #12
                    sta     DisasmFormat
                    lda     DisasmOpcode
                    sta     DisasmOperand+1
                    clr     DisasmOperand
                    rts

DisasmLookupMnemonic:
                    aslb
                    ldd     b,x
                    std     DisasmMnemonic
                    rts

DisasmReadWord:
                    lbsr    DisasmReadByte
                    sta     DisasmOperand
                    lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    rts

DisasmReadIndexed:  lbsr    DisasmReadByte
                    sta     DisasmPostbyte
                    clr     DisasmOperand
                    clr     DisasmOperand+1
                    bita    #$80
                    beq     DisasmIndexedDone
                    anda    #$0F
                    cmpa    #$08
                    beq     DisasmIndexedByte
                    cmpa    #$0C
                    beq     DisasmIndexedByte
                    cmpa    #$09
                    beq     DisasmReadWord
                    cmpa    #$0D
                    beq     DisasmIndexedPcrWord
                    cmpa    #$0F
                    bne     DisasmIndexedDone
                    lda     DisasmPostbyte
                    bita    #$10
                    beq     DisasmIndexedDone
                    bra     DisasmReadWord
DisasmIndexedByte:  lbsr    DisasmReadByte
                    sta     DisasmOperand+1
                    lda     DisasmPostbyte
                    anda    #$0F
                    cmpa    #$0C
                    bne     DisasmIndexedDone
                    lda     DisasmOperand+1
                    tfr     a,b
                    clra
                    bitb    #$80
                    beq     _DisasmIndexedPcrByteAdd
                    lda     #$FF
_DisasmIndexedPcrByteAdd:
                    addd    DisasmCursor
                    std     DisasmOperand
                    rts
DisasmIndexedPcrWord:
                    lbsr    DisasmReadWord
                    ldd     DisasmOperand
                    addd    DisasmCursor
                    std     DisasmOperand
DisasmIndexedDone:  rts

DisasmRelative8:    tfr     a,b
                    clra
                    bitb    #$80
                    beq     _DisasmRelative8Add
                    lda     #$FF
_DisasmRelative8Add:
                    addd    DisasmCursor
                    std     DisasmOperand
                    rts

DisasmDisplayLine:  ldd     DisasmAddress
                    lda     #'$'
                    lbsr    PutChar
                    lda     DisasmAddress
                    lbsr    WriteHexByte
                    lda     DisasmAddress+1
                    lbsr    WriteHexByte
                    lda     #':'
                    lbsr    PutChar
                    lda     #' '
                    lbsr    PutChar

                    ldx     DisasmAddress
                    ldb     DisasmLength
_DisasmDisplayBytes:
                    cmpb    #0
                    beq     _DisasmPadBytes
                    lda     ,x+
                    lbsr    WriteHexByte
                    lda     #' '
                    lbsr    PutChar
                    decb
                    bra     _DisasmDisplayBytes
_DisasmPadBytes:    lda     #5
                    suba    DisasmLength
                    beq     _DisasmPrintMnemonic
                    tfr     a,b
_DisasmPadLoop:     lda     #' '
                    lbsr    PutChar
                    lbsr    PutChar
                    lbsr    PutChar
                    decb
                    bne     _DisasmPadLoop
_DisasmPrintMnemonic:
                    ldx     DisasmMnemonic
                    lbsr    WriteString
                    lda     DisasmFormat
                    cmpa    #0
                    lbeq    _DisasmDisplayEnd
                    cmpa    #1
                    beq     _DisasmPrintImmediate8
                    cmpa    #2
                    beq     _DisasmPrintImmediate16
                    cmpa    #3
                    beq     _DisasmPrintDirect
                    cmpa    #4
                    lbeq    _DisasmPrintIndexed
                    cmpa    #5
                    beq     _DisasmPrintExtended
                    cmpa    #6
                    beq     _DisasmPrintRelative
                    cmpa    #7
                    beq     _DisasmPrintRelative
                    cmpa    #9
                    beq     _DisasmPrintRegPair
                    cmpa    #10
                    lbeq    _DisasmPrintStack
                    cmpa    #11
                    lbeq    _DisasmPrintStack
                    cmpa    #12
                    beq     _DisasmPrintByteValue
                    lda     #' '
                    lbsr    PutChar
                    lda     #'$'
                    lbsr    PutChar
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintImmediate8:
                    ldx     #STRDisImm
                    lbsr    WriteString
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintImmediate16:
                    ldx     #STRDisImm
                    lbsr    WriteString
                    bra     _DisasmPrintWord
_DisasmPrintDirect:
                    ldx     #STRDisDirect
                    lbsr    WriteString
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintExtended:
                    lda     #' '
                    lbsr    PutChar
                    lda     #'$'
                    lbsr    PutChar
_DisasmPrintWord:   lda     DisasmOperand
                    lbsr    WriteHexByte
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintRelative:
                    lda     #' '
                    lbsr    PutChar
                    lda     #'$'
                    lbsr    PutChar
                    bra     _DisasmPrintWord
_DisasmPrintByteValue:
                    lda     #' '
                    lbsr    PutChar
                    lda     #'$'
                    lbsr    PutChar
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintRegPair:
                    lda     #' '
                    lbsr    PutChar
                    lda     DisasmOperand+1
                    lsra
                    lsra
                    lsra
                    lsra
                    lbsr    DisasmWriteRegisterName
                    lda     #','
                    lbsr    PutChar
                    lda     DisasmOperand+1
                    anda    #$0F
                    lbsr    DisasmWriteRegisterName
                    lbra    _DisasmDisplayEnd
_DisasmPrintStack:
                    lda     DisasmOperand+1
                    sta     save2_reg8bits
                    clr     save3_reg8bits
                    lda     #' '
                    lbsr    PutChar
                    lda     save2_reg8bits
                    bita    #$01
                    beq     _DisasmStackA
                    ldx     #STRDisCC
                    lbsr    DisasmWriteStackName
_DisasmStackA:      lda     save2_reg8bits
                    bita    #$02
                    beq     _DisasmStackB
                    ldx     #STRDisAReg
                    lbsr    DisasmWriteStackName
_DisasmStackB:      lda     save2_reg8bits
                    bita    #$04
                    beq     _DisasmStackDP
                    ldx     #STRDisBReg
                    lbsr    DisasmWriteStackName
_DisasmStackDP:     lda     save2_reg8bits
                    bita    #$08
                    beq     _DisasmStackX
                    ldx     #STRDisDP
                    lbsr    DisasmWriteStackName
_DisasmStackX:      lda     save2_reg8bits
                    bita    #$10
                    beq     _DisasmStackY
                    ldx     #STRDisX
                    lbsr    DisasmWriteStackName
_DisasmStackY:      lda     save2_reg8bits
                    bita    #$20
                    beq     _DisasmStackOther
                    ldx     #STRDisY
                    lbsr    DisasmWriteStackName
_DisasmStackOther:  lda     save2_reg8bits
                    bita    #$40
                    beq     _DisasmStackPC
                    lda     DisasmFormat
                    cmpa    #10
                    bne     _DisasmStackS
                    ldx     #STRDisU
                    bra     _DisasmStackOtherName
_DisasmStackS:      ldx     #STRDisS
_DisasmStackOtherName:
                    lbsr    DisasmWriteStackName
_DisasmStackPC:     lda     save2_reg8bits
                    bita    #$80
                    beq     _DisasmStackDone
                    ldx     #STRDisPC
                    lbsr    DisasmWriteStackName
_DisasmStackDone:   lda     save3_reg8bits
                    lbne    _DisasmDisplayEnd
                    ldx     #STRDisImm
                    lbsr    WriteString
                    lda     #0
                    lbsr    WriteHexByte
                    lbra    _DisasmDisplayEnd
_DisasmPrintIndexed:
                    lda     #' '
                    lbsr    PutChar
                    lda     DisasmPostbyte
                    bita    #$10
                    beq     _DisasmIndexNoIndirect
                    lda     #'['
                    lbsr    PutChar
_DisasmIndexNoIndirect:
                    lda     DisasmPostbyte
                    bita    #$80
                    lbeq    _DisasmIndexFiveBit
                    lda     DisasmPostbyte
                    anda    #$0F
                    cmpa    #0
                    beq     _DisasmIndexPostInc
                    cmpa    #1
                    beq     _DisasmIndexPostInc2
                    cmpa    #2
                    beq     _DisasmIndexPreDec
                    cmpa    #3
                    beq     _DisasmIndexPreDec2
                    cmpa    #4
                    beq     _DisasmIndexZero
                    cmpa    #5
                    beq     _DisasmIndexB
                    cmpa    #6
                    beq     _DisasmIndexA
                    cmpa    #8
                    lbeq    _DisasmIndexOffset8
                    cmpa    #9
                    lbeq    _DisasmIndexOffset16
                    cmpa    #$0B
                    lbeq    _DisasmIndexD
                    cmpa    #$0C
                    lbeq    _DisasmIndexPcr8
                    cmpa    #$0D
                    lbeq    _DisasmIndexPcr16
                    cmpa    #$0F
                    lbeq    _DisasmIndexExtended
                    lbra    _DisasmIndexDone
_DisasmIndexPostInc:
                    lda     #','
                    lbsr    PutChar
                    lbsr    DisasmPrintRegister
                    lda     #'+'
                    lbsr    PutChar
                    lbra    _DisasmIndexDone
_DisasmIndexPostInc2:
                    lda     #','
                    lbsr    PutChar
                    lbsr    DisasmPrintRegister
                    lda     #'+'
                    lbsr    PutChar
                    lbra    _DisasmIndexRegPlus
_DisasmIndexPreDec:
                    lda     #','
                    lbsr    PutChar
                    lda     #'-'
                    lbsr    PutChar
                    lbra    _DisasmIndexReg
_DisasmIndexPreDec2:
                    lda     #','
                    lbsr    PutChar
                    lda     #'-'
                    lbsr    PutChar
                    lbsr    PutChar
                    lbra    _DisasmIndexReg
_DisasmIndexZero:   lda     #','
                    lbsr    PutChar
                    lbra    _DisasmIndexReg
_DisasmIndexB:      lda     #'B'
                    lbsr    PutChar
                    lda     #','
                    lbsr    PutChar
_DisasmIndexBContinue: lbra    _DisasmIndexReg
_DisasmIndexA:      lda     #'A'
                    lbsr    PutChar
                    lda     #','
                    lbsr    PutChar
_DisasmIndexAContinue: lbra    _DisasmIndexReg
_DisasmIndexOffset8:
                    lda     DisasmOperand+1
                    bita    #$80
                    beq     _DisasmIndexOffsetByte
                    lda     #'-'
                    lbsr    PutChar
                    lda     DisasmOperand+1
                    coma
                    inca
                    bra     _DisasmIndexOffsetByte
_DisasmIndexOffsetByte:
                    pshs    a
                    lda     #'$'
                    lbsr    PutChar
                    puls    a
                    lbsr    WriteHexByte
                    lda     #','
                    lbsr    PutChar
                    lbra    _DisasmIndexReg
_DisasmIndexOffset16:
                    lda     DisasmOperand
                    bita    #$80
                    beq     _DisasmIndexOffsetWord
                    lda     #'-'
                    lbsr    PutChar
                    ldd     DisasmOperand
                    coma
                    comb
                    addd    #1
                    std     DisasmOperand
_DisasmIndexOffsetWord:
                    lda     #'$'
                    lbsr    PutChar
                    lda     DisasmOperand
                    lbsr    WriteHexByte
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lda     #','
                    lbsr    PutChar
                    bra     _DisasmIndexReg
_DisasmIndexPcr8:   
_DisasmIndexPcr16:  lda     DisasmOperand
                    pshs    a
                    lda     #'$'
                    lbsr    PutChar
                    puls    a
                    lbsr    WriteHexByte
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    lda     #','
                    lbsr    PutChar
                    bra     _DisasmIndexPcr
_DisasmIndexPcr:    lda     #'P'
                    lbsr    PutChar
                    lda     #'C'
                    lbsr    PutChar
                    lda     #'R'
                    lbsr    PutChar
                    bra     _DisasmIndexDone
_DisasmIndexD:      lda     #'D'
                    lbsr    PutChar
                    lda     #','
                    lbsr    PutChar
                    bra     _DisasmIndexReg
_DisasmIndexExtended:
                    lda     #'$'
                    lbsr    PutChar
                    lda     DisasmOperand
                    lbsr    WriteHexByte
                    lda     DisasmOperand+1
                    lbsr    WriteHexByte
                    bra     _DisasmIndexDone
_DisasmIndexFiveBit:
                    lda     DisasmPostbyte
                    anda    #$1F
                    sta     save1_reg8bits
                    bita    #$10
                    beq     _DisasmIndexFivePositive
                    lda     #'-'
                    lbsr    PutChar
                    lda     save1_reg8bits
                    eora    #$1F
                    inca
                    bra     _DisasmIndexFiveValue
_DisasmIndexFivePositive:
                    lda     save1_reg8bits
_DisasmIndexFiveValue:
                    cmpa    #0
                    beq     _DisasmIndexFiveComma
                    pshs    a
                    lda     #'$'
                    lbsr    PutChar
                    puls    a
                    lbsr    WriteHexByte
_DisasmIndexFiveComma:
                    lda     #','
                    lbsr    PutChar
                    bra     _DisasmIndexReg
_DisasmIndexReg:
                    lbsr    DisasmPrintRegister
                    bra     _DisasmIndexDone
_DisasmIndexRegPlus:
                    lda     #'+'
                    lbsr    PutChar
                    bra     _DisasmIndexDone
_DisasmIndexDone:
                    lda     DisasmPostbyte
                    bita    #$10
                    beq     _DisasmDisplayEnd
                    lda     #']'
                    lbsr    PutChar
_DisasmDisplayEnd:  ldx     #STRNewLine
                    lbsr    WriteString
                    rts

DisasmWriteStackName:
                    pshs    x
                    tst     save3_reg8bits
                    beq     _DisasmWriteStackName
                    lda     #','
                    lbsr    PutChar
_DisasmWriteStackName:
                    puls    x
                    lbsr    WriteString
                    inc     save3_reg8bits
                    rts

DisasmWriteRegisterName:
                    asla
                    ldx     #DisasmRegisterNames
                    ldd     a,x
                    tfr     d,x
                    lbsr    WriteString
                    rts

DisasmPrintRegister:
                    lda     DisasmPostbyte
                    lsra
                    lsra
                    lsra
                    lsra
                    lsra
                    anda    #$03
                    ldx     #DisasmIndexRegisters
                    lda     a,x
                    lbsr    PutChar
                    rts

;	----------------------------------------------------------------------------------------------------
;	COPY Command
;	----------------------------------------------------------------------------------------------------
mnCopy:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the byte count into D
					stb		save_count					;	Save the count from B
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnCopy2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnCopy2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal source address into D
					
					tfr		d,y							;	Store the source address in Y
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnCopy3
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnCopy3:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal destination address into D
					
					tfr		d,x							;	Store the destination address in X
					
                    ldb		save_count					;	Reload the count
_mnCopy4:			cmpb	#0
					beq		_mnCopyDone
					
					decb								;	Decrement the count in B
						
                    lda     ,y
                    sta     ,x
                    
					leay	1,y							;	Advance the source address
					leax	1,x
					bra		_mnCopy4
					
_mnCopyDone:		lbra	Mainloop					

;	----------------------------------------------------------------------------------------------------
;	ORI Command
mnOri:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the mask at X into D
					;stb		save1_reg8bits					;	Only the least significant byte in B is used
					pshs	b
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnOri2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop

_mnOri2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address into D
					
					tfr		d,x							;	Store the address in X
					puls	b
					orb		,x
					stb		,x
					
                	lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	ANDI Command
mnAndi:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the mask at X into D
					;stb		save1_reg8bits					;	Only the least significant byte in B is used
					pshs	b
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnAndi2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop

_mnAndi2:			lbsr	ReadHexFromString			;	Read the hexadecimal address into D
					
					tfr		d,x							;	Store the address in X
					puls	b
					andb	,x
					stb		,x
					
                	lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	SW1 Command
mnSw1:              swi
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	SW2 Command
mnSw2:              swi2
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	SW3 Command
mnSw3:              swi3
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	BSET Command
mnBset:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the bit number to set into D
					
					cmpd	#8
					bpl     _mnBset1
					stb		save1_reg8bits					;	Use the least significant byte in B as the bit number
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnBset2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnBset1:			ldx		#STRHow						;	Invalid bit number
					lbsr	WriteString					
                	lbra	Mainloop			

_mnBset2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address into D
					tfr		d,x							;	Store the address in X
					
					lda		save1_reg8bits					;	A = bit number
					ldb		#$01						;	B = mask
_mnBset3:			cmpa	#0
					beq		_mnBset4
					lslb	
					deca
					bra		_mnBset3
					
_mnBset4:          	orb		,x							;	B = B OR (X)
					stb		,x							;	Store B at X

					lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	BCLR Command
mnBclr:				lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the bit number to clear into D
					
					cmpd	#8
					bpl		_mnBclr1
					
					stb		save1_reg8bits					;	Use the least significant byte in B as the bit number
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnBclr2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnBclr1:			ldx		#STRHow						;	Invalid bit number
					lbsr	WriteString					
                	lbra	Mainloop	
					
_mnBclr2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal address into D
					tfr		d,x							;	Store the address in X
					
					lda		save1_reg8bits					;	A = bit number
					ldb		#$FE						;	B = mask
_mnBclr3:			cmpa	#0
					beq		_mnBclr4
					rolb	
					deca
					bra		_mnBclr3
					
_mnBclr4:          	andb	,x							;	B = B AND (X)
					stb		,x							;	Store B at X

					lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	PIA DATA REGISTER Command
mnPiadr:			lbsr	SkipSpace					;	Skip spaces in the command line
					lda		,x+							;	Check the port
					cmpa	#'A'						;	Is port A requested?
					beq		mnPiadr1					;	Yes: port A; otherwise, check port B
							
					cmpa	#'B'
					bne		mnPiadr6
						
					ldy		#PiaCRB
					sty		Pia_CR						;	Store the control-register address for port B
					ldy		#PiaDDRB
					sty		Pia_DDR						;	Store the data-direction-register address for port B
					
					bra		mnPiadr2
					
mnPiadr1:			ldy		#PiaCRA
					sty		Pia_CR						;	Store the control-register address for port A
					ldy		#PiaDDRA
					sty		Pia_DDR						;	Store the data-direction-register address for port A
					
mnPiadr2:			lda		,x+							;	Check the separator
					cmpa	#','
					bra     mnPiadr3
                    
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
mnPiadr3:			lda		,x+							;	Check the input/output mode
					cmpa	#'I'
					beq		mnPiadr4

					ldb		#PIA_OUTUTS					;	Set the pins as outputs
					bra		mnPiadr5
					
mnPiadr4:			ldb		#PIA_INPUTS					;	Set the pins as inputs

					
mnPiadr5:			lda		#$FB						;	Clear the DDR control bit to access the DDR
					anda	[Pia_CR]
					sta		[Pia_CR]
					
					stb		[Pia_DDR]					;	Set the direction register to the value in B
					
					
                    lda		#$04						;	Set the DDR bit to access the data register next
					ora		[Pia_CR]
					sta		[Pia_CR]
					
                    lbra	Mainloop
					
mnPiadr6:			ldx		#STRWhat					;	Invalid port; expected A or B
					lbsr	WriteString
                    lbra	Mainloop
	
;	----------------------------------------------------------------------------------------------------
;	PIA RD Command
mnPiard:			lbsr	SkipSpace					;	Skip spaces in the command line
					lda		,x+							;	Check the port
					cmpa	#'A'						;	Is port A requested?
					beq		mnPiard1				

					cmpa	#'B'
					bne		mnPiard3
					
					ldy		#PiaORB
					bra		mnPiard2
					
mnPiard1:			ldy		#PiaORA

mnPiard2:			lda		#'$'						;	Hexadecimal prefix
					lbsr	PutChar						;	Display the prefix
					lda		0,y							;	Load the PIA output register into A
					lbsr	WriteHexByte				;	Display the byte in A
					
                                            
					lda		#' '						;	Separator
					lbsr	PutChar						;	Display the separator
                        
					lda		#'b'						;	Binary prefix
					lbsr	PutChar						;	Display the prefix
					lda		0,y							;	Reload the PIA output register into A
					lbsr	WriteBinByte				;	Display the byte in A
							
					ldx		#STRNewLine
                	lbsr	WriteString
					
					lbra	Mainloop
					
mnPiard3:			ldx		#STRWhat
					lbsr	WriteString
                    lbra	Mainloop					
;	----------------------------------------------------------------------------------------------------
;	PIA WR Command
mnPiawr:			lbsr	SkipSpace					;	Skip spaces in the command line
					lbsr	ReadHexFromString			;	Read the hexadecimal byte value at X into D
					;stb	save1_reg8bits					;	Only the least significant byte in B is used
					
					lda		,x+							;	Check the separator
					cmpa	#','
					beq		_mnPiawr2
					
					ldx		#STRSyntErr					;	Invalid syntax
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnPiawr2:			lbsr	SkipSpace					;	Skip spaces in the command line
					lda		,x+							;	Get the PIA port (A or B) to write to
					cmpa	#'A'
					beq		_mnPiawr3
				
					cmpa	#'B'
					bne		_mnPiawr5
					
					ldy		#PiaORB
					bra		_mnPiawr4
					
_mnPiawr3:			ldy		#PiaORA

_mnPiawr4:			stb		0,y							;	B already contains the value to write
                    lbra	Mainloop
					
_mnPiawr5:			ldx		#STRWhat
					lbsr	WriteString
                    lbra	Mainloop					
;	----------------------------------------------------------------------------------------------------
;	MEMTEST Command

mnMemTest:
                    tst     VT100Mode
                    beq     _mnMemTestClassic

                    lbsr    MemTestDisplay
                    bra     _mnMemTestRun

_mnMemTestClassic:
                    ldx     #STRMemTest
                    lbsr    WriteString

_mnMemTestRun:
                    lbsr    MemTest
                    lbsr    MemTestDisplayMemoryEnd

                    ; In VT100 mode, move the prompt to the last row
                    tst     VT100Mode
                    beq     _mnMemTestReturn

                    lda     #23             ; Last row (24 rows total)
                    ldb     #0
                    lbsr    VT100_CursorPosition

_mnMemTestReturn:
                    lbra    Mainloop

MemTestDisplayMemoryEnd:
                    tst     VT100Mode
                    beq     _MemTestDisplayMemoryEndWrite

                    lda     #13
                    ldb     #30
                    lbsr    VT100_CursorPosition

_MemTestDisplayMemoryEndWrite:
                    ldx     #STRMemCalculated
                    lbsr    WriteString
                    ldd     RamTop
                    lbsr    WriteHexByte
                    tfr     b,a
                    lbsr    WriteHexByte

                    tst     VT100Mode
                    bne     _MemTestDisplayMemoryEndDone
                    ldx     #STRNewLine
                    lbsr    WriteString

_MemTestDisplayMemoryEndDone:
                    rts

; Display memory test screen

MemTestDisplay:

                    lbsr    VT100_ClearScreen

                    ; Title - row 0, full-width reverse video
                    lbsr    VT100_ReverseOn

                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    ldx     #STRVT100BlankLine
                    lbsr    WriteString

                    ; Center the title on row 0
                    lda     #0
                    ldb     #25
                    lbsr    VT100_CursorPosition

                    ldx     #STRVT100MemTestTitle
                    lbsr    WriteString

                    lbsr    VT100_ReverseOff

                    ; Description
                    lda     #5
                    ldb     #27
                    ldx     #STRVT100MemTestLabel
                    lbsr    VT100_WriteAt

                    ; Progress bar
                    lda     #8
                    ldb     #20
                    ldx     #STRVT100MemTestBar
                    lbsr    VT100_WriteAt

                    rts

;	----------------------------------------------------------------------------------------------------
; TICTACTOE Command : Play tic-tac-toe against the monitor in VT100 mode
mnTicTacToe:
                    tst     VT100Mode
                    bne     _mnTicTacToeStart
                    ldx     #STRTicRequiresVT100
                    lbsr    WriteString
                    lbra    Mainloop

_mnTicTacToeStart:
                    ldx     #TicBoard
                    ldb     #9
_mnTicTacToeClearBoard:
                    clr     ,x
                    leax    1,x
                    decb
                    bne     _mnTicTacToeClearBoard

                    lda     #4
                    sta     TicCursor
                    clr     TicStatus

_mnTicTacToeLoop:
                    lbsr    VT100_TicTacToeDisplay
                    lbsr    VT100_TicTacToeReadKey

                    cmpa    #1
                    beq     _mnTicTacToeUp
                    cmpa    #2
                    beq     _mnTicTacToeDown
                    cmpa    #3
                    beq     _mnTicTacToeLeft
                    cmpa    #4
                    beq     _mnTicTacToeRight
                    cmpa    #5
                    beq     _mnTicTacToeQuit
                    cmpa    #$0D
                    beq     _mnTicTacToePlace
                    lbra    _mnTicTacToeLoop

_mnTicTacToeQuit:
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbra    Mainloop

_mnTicTacToeUp:
                    lda     TicCursor
                    cmpa    #3
                    bhs     _mnTicTacToeUpMove
                    lbra    _mnTicTacToeLoop
_mnTicTacToeUpMove:
                    suba    #3
                    sta     TicCursor
                    lbra    _mnTicTacToeLoop

_mnTicTacToeDown:
                    lda     TicCursor
                    cmpa    #6
                    blo     _mnTicTacToeDownMove
                    lbra    _mnTicTacToeLoop
_mnTicTacToeDownMove:
                    adda    #3
                    sta     TicCursor
                    lbra    _mnTicTacToeLoop

_mnTicTacToeLeft:
                    lda     TicCursor
                    cmpa    #0
                    beq     _mnTicTacToeLeftDone
                    cmpa    #3
                    beq     _mnTicTacToeLeftDone
                    cmpa    #6
                    beq     _mnTicTacToeLeftDone
                    deca
                    sta     TicCursor
_mnTicTacToeLeftDone:
                    lbra    _mnTicTacToeLoop

_mnTicTacToeRight:
                    lda     TicCursor
                    cmpa    #2
                    beq     _mnTicTacToeRightDone
                    cmpa    #5
                    beq     _mnTicTacToeRightDone
                    cmpa    #8
                    beq     _mnTicTacToeRightDone
                    inca
                    sta     TicCursor
_mnTicTacToeRightDone:
                    lbra    _mnTicTacToeLoop

_mnTicTacToePlace:
                    ldx     #TicBoard
                    ldb     TicCursor
                    abx
                    tst     ,x
                    lbne    _mnTicTacToeLoop

                    lda     #1
                    sta     ,x
                    lbsr    TicCheckWin
                    cmpa    #0
                    beq     _mnTicTacToeCheckDrawX
                    lda     #1
                    sta     TicStatus
                    lbra    _mnTicTacToeFinished

_mnTicTacToeCheckDrawX:
                    lbsr    TicCheckDraw
                    cmpa    #0
                    beq     _mnTicTacToeAlixMove
                    lda     #3
                    sta     TicStatus
                    lbra    _mnTicTacToeFinished

_mnTicTacToeAlixMove:
                    lbsr    TicChooseMove
                    lda     #2
                    lbsr    TicCheckWin
                    cmpa    #0
                    beq     _mnTicTacToeCheckDrawO
                    lda     #2
                    sta     TicStatus
                    lbra    _mnTicTacToeFinished

_mnTicTacToeCheckDrawO:
                    lbsr    TicCheckDraw
                    cmpa    #0
                    lbeq    _mnTicTacToeLoop
                    lda     #3
                    sta     TicStatus

_mnTicTacToeFinished:
                    lbsr    VT100_TicTacToeDisplay
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    lbra    Mainloop

; Return A = 1..5 for up/down/left/right/quit, $0D for Enter, or 0 otherwise.
VT100_TicTacToeReadKey:
                    lbsr    GetCharUntil
                    cmpa    #'U'
                    beq     _TicTacToeKeyUp
                    cmpa    #'D'
                    beq     _TicTacToeKeyDown
                    cmpa    #'L'
                    beq     _TicTacToeKeyLeft
                    cmpa    #'R'
                    beq     _TicTacToeKeyRight
                    cmpa    #'Q'
                    beq     _TicTacToeKeyQuit
                    cmpa    #$0D
                    beq     _TicTacToeKeyEnter
                    cmpa    #$0A
                    beq     _TicTacToeKeyEnter
                    clra
                    rts

_TicTacToeKeyUp:
                    lda     #1
                    rts
_TicTacToeKeyDown:
                    lda     #2
                    rts
_TicTacToeKeyLeft:
                    lda     #3
                    rts
_TicTacToeKeyRight:
                    lda     #4
                    rts
_TicTacToeKeyQuit:
                    lda     #5
                    rts
_TicTacToeKeyEnter:
                    lda     #$0D
                    rts

VT100_TicTacToeDisplay:
                    lbsr    VT100_ClearScreen
                    lbsr    VT100_ReverseOn
                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100BlankLine
                    lbsr    WriteString
                    lda     #0
                    ldb     #25
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100TicTitle
                    lbsr    WriteString
                    lbsr    VT100_ReverseOff

                    lda     #2
                    ldb     #21
                    ldx     #STRVT100TicInstructions
                    lbsr    VT100_WriteAt

                    lda     #6
                    ldb     #31
                    ldx     #STRVT100TicBoardRow
                    lbsr    VT100_WriteAt
                    lda     #7
                    ldb     #31
                    ldx     #STRVT100TicBoardSeparator
                    lbsr    VT100_WriteAt
                    lda     #9
                    ldb     #31
                    ldx     #STRVT100TicBoardRow
                    lbsr    VT100_WriteAt
                    lda     #10
                    ldb     #31
                    ldx     #STRVT100TicBoardSeparator
                    lbsr    VT100_WriteAt
                    lda     #12
                    ldb     #31
                    ldx     #STRVT100TicBoardRow
                    lbsr    VT100_WriteAt

                    clr     TicIndex
                    lda     #6
                    sta     TicRow
                    lda     #33
                    sta     TicColumn

_TicTacToeDisplayCell:
                    lda     TicRow
                    ldb     TicColumn
                    lbsr    VT100_CursorPosition
                    ldx     #TicBoard
                    ldb     TicIndex
                    abx
                    lda     ,x
                    cmpa    #1
                    beq     _TicTacToeDisplayX
                    cmpa    #2
                    beq     _TicTacToeDisplayO
                    lda     #' '
                    bra     _TicTacToeStoreSymbol
_TicTacToeDisplayX:
                    lda     #'X'
                    bra     _TicTacToeStoreSymbol
_TicTacToeDisplayO:
                    lda     #'O'
_TicTacToeStoreSymbol:
                    sta     TicSymbol
                    lda     TicIndex
                    cmpa    TicCursor
                    bne     _TicTacToeDisplayUnselected
                    lbsr    VT100_ReverseOn
                    lda     TicSymbol
                    lbsr    PutChar
                    lbsr    VT100_ReverseOff
                    bra     _TicTacToeDisplayNext
_TicTacToeDisplayUnselected:
                    lda     TicSymbol
                    lbsr    PutChar

_TicTacToeDisplayNext:
                    inc     TicIndex
                    lda     TicIndex
                    cmpa    #9
                    beq     _TicTacToeDisplayStatus
                    cmpa    #3
                    beq     _TicTacToeDisplayNextRow
                    cmpa    #6
                    beq     _TicTacToeDisplayNextRow
                    lda     TicColumn
                    adda    #6
                    sta     TicColumn
                    bra     _TicTacToeDisplayCell

_TicTacToeDisplayNextRow:
                    lda     #33
                    sta     TicColumn
                    lda     TicRow
                    adda    #3
                    sta     TicRow
                    bra     _TicTacToeDisplayCell

_TicTacToeDisplayStatus:
                    lda     TicStatus
                    cmpa    #1
                    beq     _TicTacToeDisplayXWin
                    cmpa    #2
                    beq     _TicTacToeDisplayOWin
                    cmpa    #3
                    beq     _TicTacToeDisplayDraw
                    ldx     #STRVT100TicYourTurn
                    lda     #16
                    ldb     #30
                    lbsr    VT100_WriteAt
                    rts
_TicTacToeDisplayXWin:
                    ldx     #STRVT100TicXWin
                    ldb     #36
                    bra     _TicTacToeDisplayResult
_TicTacToeDisplayOWin:
                    ldx     #STRVT100TicOWin
                    ldb     #34
                    bra     _TicTacToeDisplayResult
_TicTacToeDisplayDraw:
                    ldx     #STRVT100TicDraw
                    ldb     #38
_TicTacToeDisplayResult:
                    lda     #14
                    lbsr    VT100_WriteReverseAt
                    rts

; Input A = player (1 = X, 2 = O); returns A = 1 if that player has won.
TicCheckWin:
                    sta     TicPlayer
                    lda     TicBoard
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow1
                    lda     TicBoard+1
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow1
                    lda     TicBoard+2
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow1
                    lbra    _TicCheckWinFound

_TicCheckWinRow1:
                    lda     TicBoard+3
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow2
                    lda     TicBoard+4
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow2
                    lda     TicBoard+5
                    cmpa    TicPlayer
                    bne     _TicCheckWinRow2
                    lbra    _TicCheckWinFound

_TicCheckWinRow2:
                    lda     TicBoard+6
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol0
                    lda     TicBoard+7
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol0
                    lda     TicBoard+8
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol0
                    lbra    _TicCheckWinFound

_TicCheckWinCol0:
                    lda     TicBoard
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol1
                    lda     TicBoard+3
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol1
                    lda     TicBoard+6
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol1
                    lbra    _TicCheckWinFound

_TicCheckWinCol1:
                    lda     TicBoard+1
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol2
                    lda     TicBoard+4
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol2
                    lda     TicBoard+7
                    cmpa    TicPlayer
                    bne     _TicCheckWinCol2
                    lbra    _TicCheckWinFound

_TicCheckWinCol2:
                    lda     TicBoard+2
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag0
                    lda     TicBoard+5
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag0
                    lda     TicBoard+8
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag0
                    lbra    _TicCheckWinFound

_TicCheckWinDiag0:
                    lda     TicBoard
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag1
                    lda     TicBoard+4
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag1
                    lda     TicBoard+8
                    cmpa    TicPlayer
                    bne     _TicCheckWinDiag1
                    lbra    _TicCheckWinFound

_TicCheckWinDiag1:
                    lda     TicBoard+2
                    cmpa    TicPlayer
                    bne     _TicCheckWinMissed
                    lda     TicBoard+4
                    cmpa    TicPlayer
                    bne     _TicCheckWinMissed
                    lda     TicBoard+6
                    cmpa    TicPlayer
                    bne     _TicCheckWinMissed

_TicCheckWinFound:
                    lda     #1
                    rts
_TicCheckWinMissed:
                    clra
                    rts

; Returns A = 1 if all nine cells are occupied.
TicCheckDraw:
                    ldx     #TicBoard
                    ldb     #9
_TicCheckDrawCell:
                    lda     ,x+
                    cmpa    #0
                    beq     _TicCheckDrawNo
                    decb
                    bne     _TicCheckDrawCell
                    lda     #1
                    rts
_TicCheckDrawNo:
                    clra
                    rts

; AlixMon wins if possible, otherwise blocks X, then prefers center and corners.
TicChooseMove:
                    lda     #2
                    sta     TicPlayer
                    lbsr    TicTryTacticalMove
                    cmpa    #1
                    beq     _TicChooseMoveDone

                    lda     #1
                    sta     TicPlayer
                    lbsr    TicTryTacticalMove
                    cmpa    #1
                    beq     _TicChooseBlock
                    lbra    _TicChooseFallbackStart

_TicChooseBlock:
                    ldx     #TicBoard
                    ldb     TicMove
                    abx
                    lda     #2
                    sta     ,x
                    lbra    _TicChooseMoveDone

_TicChooseFallbackStart:
                    ldy     #TicMovePriority
                    lda     #9
                    sta     TicScanCount
_TicChooseFallback:
                    lda     ,y+
                    sta     TicMove
                    ldx     #TicBoard
                    ldb     TicMove
                    abx
                    lda     ,x
                    cmpa    #0
                    beq     _TicChooseFallbackFound
                    dec     TicScanCount
                    bne     _TicChooseFallback
                    clra
                    rts
_TicChooseFallbackFound:
                    lda     #2
                    sta     ,x
_TicChooseMoveDone:
                    lda     #1
                    rts

; Temporarily place TicPlayer in each empty cell and look for a winning move.
TicTryTacticalMove:
                    clrb
_TicTryTacticalMoveCell:
                    stb     TicMove
                    ldx     #TicBoard
                    abx
                    lda     ,x
                    bne     _TicTryTacticalMoveNext
                    lda     TicPlayer
                    sta     ,x
                    lda     TicPlayer
                    lbsr    TicCheckWin
                    cmpa    #1
                    beq     _TicTryTacticalMoveFound
                    ldx     #TicBoard
                    ldb     TicMove
                    abx
                    clr     ,x
                    ldb     TicMove
_TicTryTacticalMoveNext:
                    incb
                    cmpb    #9
                    blo     _TicTryTacticalMoveCell
                    clra
                    rts
_TicTryTacticalMoveFound:
                    lda     #1
                    rts
;	----------------------------------------------------------------------------------------------------
;	CLEAR Command
mnClear:			tst     VT100Mode
                    beq     _mnClearEnd

                    lbsr    VT100_ClearScreen
                    lbsr    VT100_CursorHome

_mnClearEnd:        lbra    Mainloop								

;	----------------------------------------------------------------------------------------------------
; 	Display VT-100 HELP screen
; 	Screen: 80 columns x 24 rows
;	----------------------------------------------------------------------------------------------------

VT100_DisplayHelp:
                    lbsr    VT100_ClearScreen

                    ; Header - centered on a full-width reverse video line
                    lbsr    VT100_ReverseOn
                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100BlankLine
                    lbsr    WriteString
                    lda     #0
                    ldb     #29
                    lbsr    VT100_CursorPosition
                    ldx     #STRVT100HelpHeader
                    lbsr    WriteString
                    lbsr    VT100_ReverseOff

                    ; SYSTEM - left column
                    lda     #2
                    ldb     #2
                    ldx     #STRHelpSystem
                    lbsr    VT100_WriteReverseAt

                    lda     #3
                    ldb     #2
                    ldx     #STRHelpSystemCmd
                    lbsr    VT100_WriteAt

                    ; MEMORY - right column
                    lda     #2
                    ldb     #42
                    ldx     #STRHelpMemory
                    lbsr    VT100_WriteReverseAt

                    lda     #3
                    ldb     #42
                    ldx     #STRHelpMemoryCmd1
                    lbsr    VT100_WriteAt

                    lda     #4
                    ldb     #42
                    ldx     #STRHelpMemoryCmd2
                    lbsr    VT100_WriteAt

                    ; PROGRAMS - left column
                    lda     #7
                    ldb     #2
                    ldx     #STRHelpPrograms
                    lbsr    VT100_WriteReverseAt

                    lda     #8
                    ldb     #2
                    ldx     #STRHelpProgramsCmd
                    lbsr    VT100_WriteAt

                    ; HARDWARE - right column
                    lda     #7
                    ldb     #42
                    ldx     #STRHelpHardware
                    lbsr    VT100_WriteReverseAt

                    lda     #8
                    ldb     #42
                    ldx     #STRHelpHardwareCmd1
                    lbsr    VT100_WriteAt

                    lda     #9
                    ldb     #42
                    ldx     #STRHelpHardwareCmd2
                    lbsr    VT100_WriteAt

                    ; TERMINAL - left column
                    lda     #12
                    ldb     #2
                    ldx     #STRHelpTerminal
                    lbsr    VT100_WriteReverseAt

                    lda     #13
                    ldb     #2
                    ldx     #STRHelpTerminalCmd
                    lbsr    VT100_WriteAt

                    ; GAMES - right column
                    lda     #12
                    ldb     #42
                    ldx     #STRHelpGames
                    lbsr    VT100_WriteReverseAt

                    lda     #13
                    ldb     #42
                    ldx     #STRHelpGamesCmd
                    lbsr    VT100_WriteAt

                    ; Command prompt
                    lda     #23
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    rts
;	----------------------------------------------------------------------------------------------------
; 	Display reverse video string at position
; 	Input:
;   A = row
;   B = column
;   X = string address

VT100_WriteReverseAt:
                    lbsr    VT100_CursorPosition
                    lbsr    VT100_WriteReverse
                    rts					
;	----------------------------------------------------------------------------------------------------
; 	Display string at VT-100 cursor position
; 	Input:
;   A = row
;   B = column
;   X = string address

VT100_WriteAt:
                    lbsr    VT100_CursorPosition
                    lbsr    WriteString
                    rts
;	----------------------------------------------------------------------------------------------------
; 	Display a reverse video string
; 	Input:
;   X = string address

VT100_WriteReverse:
                    pshs    x

                    lbsr    VT100_ReverseOn

                    puls    x
                    lbsr    WriteString

                    lbsr    VT100_ReverseOff
                    rts					
;   ----------------------------------------------------------------------------------------------------
;   Send a two-byte ESC sequence
;   Input: A = command character

VT100_SendEscape:
                    pshs    a

                    lda     #$1B                    ; ESC
                    lbsr    PutChar

                    puls    a
                    lbsr    PutChar

                    rts

; --------------------------------------------------------------------
; Reverse video ON
; VT-100 : CSI 7 m
; --------------------------------------------------------------------

VT100_ReverseOn:
                    lbsr    VT100_SendCSI
                    lda     #'7'
                    lbsr    PutChar
                    lda     #'m'
                    lbsr    PutChar
                    rts

; --------------------------------------------------------------------
; Reverse video OFF
; VT-100 : CSI 0 m
; --------------------------------------------------------------------

VT100_ReverseOff:
                    lbsr    VT100_SendCSI
                    lda     #'0'
                    lbsr    PutChar
                    lda     #'m'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Clear screen
;   VT-100 : CSI 2 J

VT100_ClearScreen:
                    lbsr    VT100_SendCSI
                    lda     #'2'
                    lbsr    PutChar
                    lda     #'J'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Cursor home
;   VT-100 : CSI H

VT100_CursorHome:
                    lbsr    VT100_SendCSI
                    lda     #'H'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Cursor up
;   VT-100 : CSI A

VT100_CursorUp:
                    lbsr    VT100_SendCSI
                    lda     #'A'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Cursor down
;   VT-100 : CSI B

VT100_CursorDown:
                    lbsr    VT100_SendCSI
                    lda     #'B'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Cursor right
;   VT-100 : CSI C

VT100_CursorRight:
                    lbsr    VT100_SendCSI
                    lda     #'C'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Cursor left
;   VT-100 : CSI D

VT100_CursorLeft:
                    lbsr    VT100_SendCSI
                    lda     #'D'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Erase to end of screen
;   VT-100 : CSI J

VT100_EraseToEndOfScreen:
                    lbsr    VT100_SendCSI
                    lda     #'J'
                    lbsr    PutChar
                    rts

;   ----------------------------------------------------------------------------------------------------
;   Erase to end of line
;   VT-100 : CSI K

VT100_EraseToEndOfLine:
                    lbsr    VT100_SendCSI
                    lda     #'K'
                    lbsr    PutChar
                    rts
;   ----------------------------------------------------------------------------------------------------
;   Set cursor position
;   Input: A = row (0-based)
;          B = column (0-based)
;   VT-100 : CSI row+1 ; column+1 H

VT100_CursorPosition:
                    pshs    d

                    lbsr    VT100_SendCSI
                    lda     ,s
                    inca
                    lbsr    VT100_WriteParam
                    lda     #';'
                    lbsr    PutChar

                    lda     1,s
                    inca
                    lbsr    VT100_WriteParam
                    lda     #'H'
                    lbsr    PutChar

                    puls    d
                    rts					

;   Send the VT-100 CSI introducer: ESC [
VT100_SendCSI:
                    lda     #$1B
                    lbsr    PutChar
                    lda     #'['
                    lbsr    PutChar
                    rts

;   Write a two-digit decimal CSI parameter (terminal row/column range: 1-99)
;   Input: A = value
VT100_WriteParam:
                    pshs    a,b
                    clrb
_VT100_WriteParamTens:
                    cmpa    #10
                    blo     _VT100_WriteParamDigits
                    suba    #10
                    incb
                    bra     _VT100_WriteParamTens

_VT100_WriteParamDigits:
                    pshs    a
                    tfr     b,a
                    adda    #'0'
                    lbsr    PutChar
                    puls    a
                    adda    #'0'
                    lbsr    PutChar
                    leas    2,s
                    rts
;	----------------------------------------------------------------------------------------------------
;	Write a string on the ACIA/Terminal Console
;	X = address of the string to write

WriteString			pshs	a,x,cc
WSloop:				lda		,x+
					beq		WS_done
					lbsr	PutChar
					bra		WSloop
					
WS_done:			puls	a,x,cc
					rts

;	----------------------------------------------------------------------------------------------------
; Read a string from the ACIA/terminal console
; Input: X = pointer to the string buffer
;        B = maximum number of characters
; Returns: string copied to the buffer
; Clobbers: A, B

ReadString:			pshs	x					;	Save the buffer start address

					decb						;	Leave room for the null terminator
					abx							;	Calculate the buffer end address
					pshs	x
					ldx		RDSTRBUFSTART,s		;	Restore the buffer start address
					
rl_getchar:			lbsr	GetCharUntil
					cmpa	#NLCHAR				;	Stop on CR or LF
					beq		rl_linedone
					
					cmpa	#CRCHAR
					beq		rl_linedone
		
					cmpa	#BACKSPACECHAR		;	Handle backspace or delete
					beq		rl_deletechar
		
					cmpa	#DELETECHAR
					beq		rl_deletechar
					
					; lbsr	VALIDATE_ALL		;	Validate the character
					; bvs		rl_getchar
					
rl_storechar:		cmpx	RDSTRBUFEND,s		;	Has the maximum input length been reached?
					bge		rl_getchar			;	Yes; do not store the character
					
					lbsr	PutChar				;	Echo the character
					sta		,x+					;	Store the character in the buffer
					bra		rl_getchar
					
rl_deletechar:		cmpx	RDSTRBUFSTART,s		;	Do not delete before the first character
					beq		rl_getchar
		
					lda		#$08
					lbsr	PutChar				;	Send the erase sequence (\b space \b)
		
					lda		#$20
					lbsr	PutChar
		
					lda		#$08
					lbsr	PutChar
		
					lda		#0					;	Replace the last character with a null
					sta		,-x
					bra		rl_getchar
					
rl_linedone:		lda		#0					;	Null-terminate the string
					sta		,x+
					
					leas	2,s					;	Discard the saved buffer end address
					puls	x					;	Restore X
					
					rts

;	----------------------------------------------------------------------------------------------------
;	Input: X = string to scan
;	Output: X points to the first non-space character

SkipSpace:    		lda    ,x
					cmpa   #SPACE
					bne    SkipSpaceEnd
					leax   1,x   
					bra    SkipSpace
SkipSpaceEnd:  		rts

					
;	----------------------------------------------------------------------------------------------------
;	Compare two strings
;	Input: X = command-line string
;	       Y = reference string
;	CCR.Z = 1 if the strings are equal; otherwise, 0
;	Output: X points to the next character after the matched substring
;
;	Example: X = "READ FFFE", Y = "READ"

CompareString:		pshs	a,y

_CompareString:		lda		,y+						;	Get a character from the reference string
					cmpa	#0						;	Compare with the end-of-string marker
					beq		_CMPStringdone			;	Yes; the reference string has ended
					
					cmpa	,x+						;	Compare with the entered character
					bne		_CMPStringfailed		;	They differ
										
					bra		_CompareString			;	Continue comparing
					
_CMPStringfailed:	puls	a,y
					andcc	#$FB					;	clear bit Z					
					rts
					
_CMPStringdone:		puls	a,y
					orcc	#$04					;	set bit Z			
					rts			

;	----------------------------------------------------------------------------------------------------
;	compare the strings
;	Register: X = substring to find
;	Register: Y = string to search
;	CCR.Z = 1 if the substring is found; otherwise, 0

StartWithString:	pshs	a,y

_StartWithString:	lda		,x+
					cmpa	,y+
					bne		_StartWithfailed
					
					cmpa	#0                      ;   End of the null-terminated string
					beq		_StartWithdone
                    
                    cmpa	#' '                    ;   End of the string or a space
					beq		_StartWithdone
                    
					bra		_StartWithString
				
_StartWithfailed:	puls	a,y
					andcc	#$FB					;	clear bit Z					
					rts
					
_StartWithdone:		puls	a,y
					orcc	#$04					;	set bit Z			
					rts			
					
;	----------------------------------------------------------------------------------------------------
;	Write a byte in hexadecimal on the ACIA/Terminal Console
;	register: A = byte to display
			
WriteHexByte		pshs	cc
					rora
					rora
					rora
					rora
					bsr		PutHexChar
					rora
					rora
					rora
					rora
					rora
					bsr		PutHexChar
					puls	cc
					rts

;	----------------------------------------------------------------------------------------------------
;	Write a byte in hexadecimal on the ACIA/Terminal Console
;	register: A = byte to display

WriteBinByte:		pshs	b,cc
					ldb		#$80
					
_WriteBinByte1:		stb		save1_reg8bits
                    pshs    a
					anda	save1_reg8bits
					beq		_WriteBinByte2			;	bit = 0
					
					lda		#'1'
					lbsr	PutChar
					puls	a
					bra		_WriteBinByte3
					
_WriteBinByte2:     lda		#'0'
					lbsr	PutChar
					puls	a

_WriteBinByte3:		lsrb							;	A >> 1		    
					beq		_WriteBinByte			;	A = 0 ?
					bra		_WriteBinByte1
					
_WriteBinByte:		puls	b,cc
					rts
					
;	----------------------------------------------------------------------------------------------------
;	Convert the LSB of register A to ASCII and call PutChar to display it
PutHexChar			pshs	a,cc
					anda	#$0F
					adda	#'0'
					cmpa	#'9'
					ble		_PutHexChar1
					
					adda	#7
_PutHexChar1		lbsr	PutChar
					puls	a,cc
					rts

;	----------------------------------------------------------------------------------------------------
;	Write the last byte of the 4-byte buffer pointed to by X to the terminal
;	Print only the last two digits
;	The value at that location is destroyed by this routine

WriteDecimal2D:		pshs	a,b,x,y,u
							
					lbsr 	bin2bcd             ;	Convert to bcd

        			ldx 	#bcdbuf             ;	Traverse 5-byte buffer.
					leax	4,x					;	Point to the last byte
					
					lda 	,x
                    
					lbsr	WriteHexByte		;	Reuse this routine for a quicker conversion
					
					;pshs    a
					;lsra
					;lsra
					;lsra
					;lsra                        ;	Extract higher digit from bcd byte.
					;adda 	#'0'								
					;lbsr	PutChar				;	A contains a character greater than '0'
					
					;puls    a
					;anda 	#$0F				;	Extract lower digit.
					;adda 	#'0'	                    
					;lbsr 	PutChar						
						
					lda 	#4				
_WriteDecimal2D1:	clr 	,x+					;	Clear the 4-byte buffer.
					deca
					bne 	_WriteDecimal2D1
										
					puls	a,b,x,y,u
										
					rts
					
;	----------------------------------------------------------------------------------------------------
;	Write the 4-byte buffer pointed to by X to the terminal
;	Print the number, including leading zeros
;	The value at that location is destroyed by this routine
;   X must point to RAM

WriteDecimalBytes:	pshs	a,b,x,y,u
							
					bsr 	bin2bcd             ;	Convert to bcd

        			ldx 	#bcdbuf             ;	Traverse 5-byte buffer.
					ldb		#5
					stb		save1_reg8bits
					clr		save3_reg8bits		;	Number of digits printed
				
					ldb		#'0'				;	set '0' to say previous BCD was '0'
pdloop:				lda 	,x+
                    pshs    a

					lsra
					lsra
					lsra
					lsra                        ;	Extract the high digit from the BCD byte

					adda 	#'0'				
					cmpa	#'0'
					beq		_WriteDecimalByte1	;	A contains '0', which should be displayed
					
					lbsr	PutChar				;	A contains a character greater than '0'
					inc		save3_reg8bits
					tfr		a,b					;	Remember the new non-zero digit
					bra		_WriteDecimalByte2
					
_WriteDecimalByte1:	cmpb	#'0'				;	If B contains '0', the previous character was also '0'; do not display A
					beq		_WriteDecimalByte2				
					lbsr     PutChar			;	Display '0' in A because the previous character was not '0'
					inc		save3_reg8bits
						
_WriteDecimalByte2: puls    a

					anda 	#$0F				;	Extract lower digit.
					adda 	#'0'	
                    cmpa    #'0'
                    beq     _WriteDecimalByte3
					
					lbsr 	PutChar
					tfr		a,b					;	Save the current digit
					inc		save3_reg8bits
					
                    bra     _WriteDecimalByte4

_WriteDecimalByte3: cmpb	#'0'				;	If B contains '0', the previous character was also '0'; do not display A
					beq		_WriteDecimalByte4				
					lbsr     PutChar			;	Display '0' in A because the previous character was not '0'
					inc		save3_reg8bits

_WriteDecimalByte4:	dec	 	save1_reg8bits				
					bne 	pdloop
															
													
					;clra	
					;sta		0,x
					;sta		1,x
					;sta		2,x
					;sta		3,x
							
					lda		save3_reg8bits		;	Number of digits printed
					cmpa	#0					;	No digits printed?
					bne		_WriteDecimalByte7	;	No; at least one digit was printed
					
					lda		#'0'
					lbsr     PutChar			;	Print at least one zero
						
_WriteDecimalByte7:	lda 	#4	
                    leax    -4,x
                    
_WriteDecimalByte8:	clr 	,x+					;	Clear the 4-byte buffer.
					deca
					bne 	_WriteDecimalByte8
										
					puls	a,b,x,y,u
										
					rts
					
;	----------------------------------------------------------------------------------------------------
;	Convert the 4-byte number pointed to by X to 5-byte (10-digit) BCD

bin2bcd:			ldu 	#bcdbuf

					ldb 	#5				
bbclr:				clr 	,u+				;Clear the 5-byte BCD buffer
					decb
					bne 	bbclr
					
					ldb 	#4				;Process the 4-byte binary number
					stb 	save1_reg8bits
					
bbloop:				ldb 	#8				;Process each byte from most significant bit to least significant bit
					stb 	save2_reg8bits
bbl1:				rol 	,x				;Extract next bit from binary number.

					ldb 	#5
					ldu 	#bcdbuf+5
bbl2:				lda 	,-u				;Multiply the BCD value by 2 and add the extracted bit
					adca 	,u				;Add the extracted bit
					daa
					sta 	,u
					
					decb
					bne 	bbl2
					
					dec 	save2_reg8bits
					bne 	bbl1
					
					leax 	1,x
					dec 	save1_reg8bits
					bne 	bbloop
					
					rts
	
;	----------------------------------------------------------------------------------------------------
; Send the contents of register A to the UART
PutChar				pshs	a
_PutChar1			lda		Uart
					bita	#$02
					beq		_PutChar1
					puls	a
					sta		UartTDR
					rts

;	----------------------------------------------------------------------------------------------------
; Wait for a new character from the UART and return it in register A
GetCharUntil:		lda		Uart
					bita	#$01
					beq		GetCharUntil
					
                    lda		UartRDR                 ;   Read the character
                    
                    cmpa    #'a'                    ;   Is the character >= 'a'?
                    bge     _GetCharUntil1          ;   Yes
                    bra     GetCharUntilEnd
                        
_GetCharUntil1:     cmpa    #'z'                    ;   Is the character <= 'z'?
                    ble     _GetCharUntil2          ;   Yes
                    bra     GetCharUntilEnd
                    
_GetCharUntil2:     suba    #32                     ;   Subtract 32 to convert to uppercase
                    
GetCharUntilEnd:	rts

;	----------------------------------------------------------------------------------------------------
; Try to get a new character from the UART and return it in register A
;	CCR.Z = 1 if a new character is available

GetChar:			lda		Uart				
					bita	#$01
					beq		GetCharFailed
										
					lda		Uart+1
					orcc	#$04					;	set bit Z	
					rts
					
GetCharFailed:		andcc	#$FB					;	clear bit Z	
					rts

;	----------------------------------------------------------------------------------------------------
;;; Read hexadecimal digits from the string in X into a 16-bit integer
;;; Stop at the first invalid character
;;; Input: string pointer in X
;;; Returns: value in D
;;; X is advanced
ReadHexFromString:	ldd		#$0000
					pshs	d			;	Temporary result is on the stack
readhexdigit:		ldb		,x+			;	Get a character
					cmpb	#'0'		;	Is it a decimal digit?
					blo		nothex
					cmpb	#'9'
					bhi		testaf
					subb	#'0'		;	It is a decimal digit
					bra		addhexdigit	;	Continue with this digit
testaf:				cmpb	#'A'		;	Is it between A and F?
					blo		nothex
					cmpb	#'F'
					bhi		testaflower
					subb	#55
					bra		addhexdigit
testaflower:		cmpb	#'a'
					blo		nothex
					cmpb	#'f'
					bhi		nothex
					subb	#87
addhexdigit:		lsl		1,s		;	Multiply the temporary value by 16
					rol		,s
					lsl		1,s
					rol		,s
					lsl		1,s
					rol		,s
					lsl		1,s
					rol		,s
					orb		1,s			;	Add the digit to the low nibble
					stb		1,s
					bra		readhexdigit
nothex:				leax	-1,x		;	Back up X
					puls	d			;	Restore the result in D
					andcc	#$FD		;	Clear V
					rts

;	----------------------------------------------------------------------------------------------------
;	Memory test

MemTest:
                    pshs    a,b,x

                    ldx     RamTop

                    ; Calculate interval = RamSize / 16
                    ;
                    ; Four right shifts on D
                    ;
                    ldd     RamSize
                    lsra
                    rorb
                    lsra
                    rorb
                    lsra
                    rorb
                    lsra
                    rorb

                    std     MemTestStep

                    ; First progress threshold
                    ;
                    ldd     RamTop
                    subd    MemTestStep
                    std     MemTestNext

                    clr     MemTestCells
                    clr     MemTestStepIndex

MMloop1:
                    cmpx    #$0000
                    beq     MMSuccess

                    lda     0,x
                    coma
                    sta     0,x

                    cmpa    0,x
                    bne     MMError

                    com     0,x

                    leax    -1,x

                    ; Check progress threshold
                    cmpx    MemTestNext
                    bne     MMloop1

                    lbsr    MemTestProgress

                    ; Prepare next threshold
                    ldd     MemTestNext
                    subd    MemTestStep
                    std     MemTestNext

                    bra     MMloop1


; Memory test successful
MMSuccess:
                    tst     VT100Mode
                    beq     _MMSuccessClassic

                    lbsr    MemTestCompleteBar

                    lda     #12
                    ldb     #30
                    ldx     #STRVT100MemTestPassed
                    lbsr    VT100_WriteAt

                    bra     _MMSuccessEnd

_MMSuccessClassic:
                    ldx     #STRNewLine
                    lbsr    WriteString

_MMSuccessEnd:
                    puls    a,b,x
                    rts


; Memory test failed

MMError:
                    tst     VT100Mode
                    beq     _MMErrorClassic

                    lda     #12
                    ldb     #30
                    ldx     #STRVT100MemTestFailed
                    lbsr    VT100_WriteAt

                    bra     _MMErrorEnd

_MMErrorClassic:
                    ldx     #STRFailed
                    lbsr    WriteString

_MMErrorEnd:
                    puls    a,b,x
                    rts

; Complete memory test progress bar
;
MemTestCompleteBar:
                    pshs    d,x,y,u,cc

                    ; Position cursor after last displayed cell

                    lda     MemTestCells
                    adda    #21
                    tfr     a,b

                    lda     #8
                    lbsr    VT100_CursorPosition

_MemTestCompleteLoop:
                    lda     MemTestCells
                    cmpa    #40
                    bhs     _MemTestCompleteEnd

                    lda     #'#'
                    lbsr    PutChar

                    inc     MemTestCells
                    bra     _MemTestCompleteLoop

_MemTestCompleteEnd:
                    puls    d,x,y,u,cc
                    rts

; --------------------------------------------------------------------
; Update memory test progress bar
;
MemTestProgress:
                    pshs    d,x,y,u,cc

                    tst     VT100Mode
                    beq     _MemTestProgressClassic

                    ; Mode VT100 : positionnement dans la barre
                    lda     MemTestCells
                    adda    #21
                    tfr     a,b
                    lda     #8
                    lbsr    VT100_CursorPosition
                    bra     _MemTestProgressOutput

_MemTestProgressClassic:
                    ; Classic mode: display sequentially from the left

_MemTestProgressOutput:
                    ; Number of characters to display
                    lda     MemTestStepIndex
                    bita    #1
                    bne     _MemTestProgress2
                    lda     #3
                    bra     _MemTestProgressCount

_MemTestProgress2:
                    lda     #2

_MemTestProgressCount:
                    sta     MemTestCharCount

_MemTestProgressLoop:
                    lda     #'#'
                    lbsr    PutChar
                    inc     MemTestCells
                    dec     MemTestCharCount
                    bne     _MemTestProgressLoop

                    inc     MemTestStepIndex
                    puls    d,x,y,u,cc
                    rts

;	----------------------------------------------------------------------------------------------------
;	
GetHexDigit:		lbsr	GetCharUntil					
					cmpa	#'A'

					blt		_GetHexDigit1
                    
					suba	#55
					bra		_GetHexDigitEnd
					
_GetHexDigit1:		suba	#48
					
										
_GetHexDigitEnd:	anda	#$0F
					rts
					
;	----------------------------------------------------------------------------------------------------
;	Load code from a hexadecimal text file over the serial port
;	Y = destination address
LoadCodeSerial:		bsr		GetHexDigit							;	First byte: high nibble of length
					lsla
					lsla
					lsla
					lsla
					sta		save1_reg8bits						;	Save the high nibble
					
					bsr		GetHexDigit							;	First byte: low nibble of length
					ora		save1_reg8bits
					sta		save1_reg8bits						;	Save the low nibble
					
                    lbsr    WriteHexByte

					bsr		GetHexDigit							;	Second byte: high nibble of length
					lsla
					lsla
					lsla
					lsla
					sta		save2_reg8bits						;	save 
					
                    
					bsr		GetHexDigit							;	Second byte: low nibble of length
					ora		save2_reg8bits
					
                    lbsr    WriteHexByte
                    
					tfr		a,b
					lda		save1_reg8bits						;	read back the MSB
					
					tfr		d,x									;	X contents now the length
					
_LoadCodeSerial1:	cmpx	#$0000
					beq		_LoadCodeSerial2
					
					bsr		GetHexDigit							;	Data byte: high nibble
					lsla
					lsla
					lsla
					lsla
					sta		save1_reg8bits						;	save 
					
					bsr		GetHexDigit							;	Data byte: low nibble
					ora		save1_reg8bits						;	Now A content the complete byte
					
                    lbsr    WriteHexByte

					sta		0,y+								;	store the byte to the location
					
					leax	-1,x								;	count to upload - 1
					bra		_LoadCodeSerial1
					
_LoadCodeSerial2:	ldx		#STRNewLine
					lbsr	WriteString
                    
					rts

;	----------------------------------------------------------------------------------------------------
;	SWI software interrupt: display registers on the console

Vector_swi:			ldx		#system_sw1
					lbsr	WriteString

					rti

;	----------------------------------------------------------------------------------------------------
;	Interrupt handler
Vector_irq:			
					ldx		#system_irq
					lbsr	WriteString
					
					rti
;	----------------------------------------------------------------------------------------------------
;	Interrupt handler
Vector_firq:		
					ldx		#system_firq
					lbsr	WriteString
					
					rti
;	----------------------------------------------------------------------------------------------------
;	Interrupt handler
Vector_nmi:
					ldx		#system_nmi
					lbsr	WriteString
					
					rti
;	----------------------------------------------------------------------------------------------------
;	Interrupt handler
Vector_swi2:		
					ldx		#system_sw2
					lbsr	WriteString
					
					rti
;	----------------------------------------------------------------------------------------------------
;	Interrupt handler
Vector_swi3:		
					ldx		#system_sw3
					lbsr	WriteString
					
					rti
;	----------------------------------------------------------------------------------------------------
;	Interrupt handler reserved for Motorola
Vector_reserved:	
					rti

;	----------------------------------------------------------------------------------------------------
;   remember:
;   \015 = $0D  return
;   \012 = $0A  newline

; --------------------------------------------------------------------
; VT-100 Welcome screen

STRVT100Title:		fcc 	"ALIX-32 MONITOR"
					fcc 	"\0"

STRVT100Subtitle:	fcc 	"VT-100 TERMINAL"
					fcc 	"\0"

STRVT100HelpInfo:	fcc 	"Type HELP for commands\0"

;	----------------------------------------------------------------------------------------------------
; VT-100 HELP strings

STRVT100HelpHeader: fcc 	"ALIX-32 MONITOR - HELP\0"
STRHelpSystem:		fcc 	"SYSTEM                              "
					fcc 	"\0"
STRHelpSystemCmd:	fcc 	"HELP      CLS       VER      MEMSIZE"
                    fcc 	"\0"
STRHelpMemory:		fcc 	"MEMORY                              "
					fcc 	"\0"
STRHelpMemoryCmd1:	fcc 	"PEEK    POKE    DUMP    DISASM\0"
STRHelpMemoryCmd2:	fcc 	"COPY    ORI     ANDI    BSET    BCLR"
                    fcc 	"\0"
STRHelpPrograms:	fcc 	"PROGRAMS                            "
					fcc 	"\0"
STRHelpProgramsCmd:	fcc 	"LIST            RUN             LOAD"
                    fcc 	"\0"
STRHelpHardware:	
					fcc 	"HARDWARE                            "
					fcc 	"\0"
STRHelpHardwareCmd1:fcc 	"SETPIA    RDPIA     WRPIA\0"
STRHelpHardwareCmd2:fcc 	"SW1       SW2       SW3      MEMTEST"
                    fcc 	"\0"
STRHelpTerminal:	fcc 	"TERMINAL                            "
					fcc 	"\0"
STRHelpTerminalCmd:	fcc 	"VT100 ON            VT100 OFF\0"
STRHelpGames:		fcc 	"GAMES                               "
					fcc 	"\0"
STRHelpGamesCmd:	fcc 	"TICTACTOE"
                    fcc 	"\0"
;	----------------------------------------------------------------------------------------------------
STRVT100BlankLine:
                    fcc 	"                                                                                "
                    fcb 	0
;	----------------------------------------------------------------------------------------------------

STRSystemStart:
                    fcc     " /"
                    fcb     $5C
                    fcc     "_/"
                    fcb     $5C
                    fcc     "    Alix32 Monitor - Favard L. 2012-2026\015\012"
                    fcc     "( o.o )   RAM detected: "
					fcc 	"\0"
STRStartupHelp:
                    fcc     " > ^ <    Type HELP for commands\015\012\0"

;	----------------------------------------------------------------------------------------------------
STRPromptCLI		fcc		"CLI>\0"
STRPromptVT100   	fcc 	"ALIX>\0"
;	----------------------------------------------------------------------------------------------------

STRNewLine			fcc		"\015\012\0"
STRMemCalculated	fcc		"End of memory: $\0"
STRMemSize1			fcc 	"Available: \0"
STRMemSize2			fcc 	" bytes\015\012\0"
STRVersion			fcc		"Alix Version: \0"
STRDiagCartOk		fcc		"Diagnostic cartridge inserted.\015\012\0"
STRAutCartOk		fcc		"Automatic cartridge inserted.\015\012\0"
STRAppCartOk		fcc		"Application cartridge inserted.\015\012\0"
STRMemTest			fcc 	"Memory test running...\015\012\0"
STRList				fcc		"List of applications:\015\012\0"
STRListFailed		fcc		"No application cartridge inserted.\015\012\0"
STRCountApp			fcc		"Count: \0"
STRLoading			fcc		"Loading at $\0"
STRVT100On          fcc 	"ON\0"
STRVT100Off         fcc 	"OFF\0"
;	----------------------------------------------------------------------------------------------------
; 	VT-100 DUMP screen

STRVT100DumpTitle:
                    fcc 	"ALIX-32 MONITOR - DUMP\0"
STRVT100DisasmTitle:
                    fcc    "ALIX-32 MONITOR - DISASM\0"
STRDumpContinuePrompt:
                    fcc 	"SPACE: CONTINUE  Q: QUIT\0"
STRTicRequiresVT100:
                    fcc     "TICTACTOE requires VT100 mode.\015\012\0"
STRVT100TicTitle:
                    fcc     "ALIX-32 MONITOR - TIC-TAC-TOE\0"
STRVT100TicInstructions:
                    fcc     "U/L/R/D: MOVE  ENTER: PLACE X  Q: QUIT\0"
STRVT100TicBoardRow:
                    fcc     "     |     |     \0"
STRVT100TicBoardSeparator:
                    fcc     "-----+-----+-----\0"
STRVT100TicYourTurn:
                    fcc     "YOUR TURN: X\0"
STRVT100TicXWin:
                    fcc     "YOU WIN!\0"
STRVT100TicOWin:
                    fcc     "ALIXMON WINS\0"
STRVT100TicDraw:
                    fcc     "DRAW\0"
TicMovePriority:
                    fcb     4,0,2,6,8,1,3,5,7
STRDumpHeader:	
                    fcc 	"ADDRESS   00 01 02 03 04 05 06 07 "
                    fcc 	"08 09 0A 0B 0C 0D 0E 0F  ASCII"
                    fcb 	0

; --------------------------------------------------------------------
; VT100 MEMORY TEST screen
STRVT100MemTestTitle:
                    fcc 	"ALIX-32 MONITOR - MEMORY TEST\0"

STRVT100MemTestLabel:
                    fcc 	"Memory test in progress...\0"

STRVT100MemTestBar: fcc 	"[........................................]\0"

STRVT100MemTestPassed:
                    fcc 	"MEMORY TEST PASSED\0"

STRVT100MemTestFailed:
                    fcc 	"MEMORY TEST FAILED\0"
;	----------------------------------------------------------------------------------------------------
STRSorry            fcc		"Unknown command.\015\012\0"
STRSyntErr       	fcc		"Syntax error.\015\012\0"
STRHow				fcc		"Invalid bit number (0-7).\015\012\0"
STRWhat				fcc		"Invalid input.\015\012\0"
STRFailed			fcc		"Memory test failed.\015\012\0"
;	----------------------------------------------------------------------------------------------------
system_irq			fcc		"IRQ!\015\012\0"
system_firq			fcc		"FIRQ!\015\012\0"
system_nmi			fcc		"NMI!\015\012\0"
system_sw1			fcc		"SW1 interrupt.\015\012\0"
system_sw2			fcc		"SW2 interrupt.\015\012\0"
system_sw3			fcc		"SW3 interrupt.\015\012\0"
;	----------------------------------------------------------------------------------------------------
STRHelp				fcc 	"HELP/? : Commands list\015\012" 
                    fcc 	"CLS    : CLear Screen\015\012" 
					fcc		"VER    : VERsion\015\012" 
					fcc		"MEMSIZE: Memory size\015\012" 
					fcc		"LIST   : LIST contents of App Cartridge\015\012" 
					fcc 	"RUN    : RUN <AE> Run a program\015\012" 
					fcc 	"LOAD   : LOAD <AE> Load a program\015\012" 
					fcc		"PEEK   : READ <AE>\015\012" 
					fcc		"POKE   : WRITE <byte>,<AE>\015\012" 
					fcc		"DUMP   : DUMP <byte>,<AE>\015\012" 
                    fcc		"DISASM : DISAM <count>,<address>\015\012"
					fcc		"COPY   : COPY <byte>,<SAE>,<DAE>\015\012" 
					fcc		"ORI    : ORI <mask>,<AE>\015\012" 
					fcc		"ANDI   : ANDI <mask>,<AE>\015\012" 
					fcc		"BSET   : BSET [0-7],<AE>\015\012" 
					fcc		"BCLR   : BCLR [0-7],<AE>\015\012" 
					fcc		"SETPIA : PIA set A/B,[I/O]\015\012" 
					fcc		"RDPIA  : PIA Read A/B\015\012" 
					fcc		"WRPIA  : PIA Write <byte>,A/B\015\012" 
					fcc		"SW1/2/3: SW interrupt\015\012" 
					fcc		"MEMTEST: MEMory TEST\015\012" 
					fcc		"VT100  : VT100 ON or OFF\015\012" 
					fcc 	"\0"

;	----------------------------------------------------------------------------------------------------
;	Disassembler mnemonics and lookup tables
STRDisNop          fcc     "NOP\0"
STRDisSync         fcc     "SYNC\0"
STRDisDaa          fcc     "DAA\0"
STRDisOrcc         fcc     "ORCC\0"
STRDisAndcc        fcc     "ANDCC\0"
STRDisSex          fcc     "SEX\0"
STRDisExg          fcc     "EXG\0"
STRDisTfr          fcc     "TFR\0"
STRDisRts          fcc     "RTS\0"
STRDisAbx          fcc     "ABX\0"
STRDisRti          fcc     "RTI\0"
STRDisCwai         fcc     "CWAI\0"
STRDisMul          fcc     "MUL\0"
STRDisSwi          fcc     "SWI\0"
STRDisSwi2         fcc     "SWI2\0"
STRDisSwi3         fcc     "SWI3\0"
STRDisFcb          fcc     "FCB\0"
STRDisBsr          fcc     "BSR\0"
STRDisCmpd         fcc     "CMPD\0"
STRDisCmpy         fcc     "CMPY\0"
STRDisLdy          fcc     "LDY\0"
STRDisSty          fcc     "STY\0"
STRDisLds          fcc     "LDS\0"
STRDisSts          fcc     "STS\0"
STRDisCmpu         fcc     "CMPU\0"
STRDisCmps         fcc     "CMPS\0"
STRDisSuba         fcc     "SUBA\0"
STRDisCmpa         fcc     "CMPA\0"
STRDisSbca         fcc     "SBCA\0"
STRDisSubd         fcc     "SUBD\0"
STRDisAnda         fcc     "ANDA\0"
STRDisBita         fcc     "BITA\0"
STRDisLda          fcc     "LDA\0"
STRDisSta          fcc     "STA\0"
STRDisEora         fcc     "EORA\0"
STRDisAdca         fcc     "ADCA\0"
STRDisOra          fcc     "ORA\0"
STRDisAdda         fcc     "ADDA\0"
STRDisCmpx         fcc     "CMPX\0"
STRDisJsr          fcc     "JSR\0"
STRDisLdx          fcc     "LDX\0"
STRDisStx          fcc     "STX\0"
STRDisSubb         fcc     "SUBB\0"
STRDisCmpb         fcc     "CMPB\0"
STRDisSbcb         fcc     "SBCB\0"
STRDisAddd         fcc     "ADDD\0"
STRDisAndb         fcc     "ANDB\0"
STRDisBitb         fcc     "BITB\0"
STRDisLdb          fcc     "LDB\0"
STRDisStb          fcc     "STB\0"
STRDisEorb         fcc     "EORB\0"
STRDisAdcb         fcc     "ADCB\0"
STRDisOrb          fcc     "ORB\0"
STRDisAddb         fcc     "ADDB\0"
STRDisLdd          fcc     "LDD\0"
STRDisStd          fcc     "STD\0"
STRDisLdu          fcc     "LDU\0"
STRDisStu          fcc     "STU\0"
STRDisB_zero       fcc     "NEG\0"
STRDisB_com        fcc     "COM\0"
STRDisB_lsr        fcc     "LSR\0"
STRDisB_ror        fcc     "ROR\0"
STRDisB_asr        fcc     "ASR\0"
STRDisB_asl        fcc     "ASL\0"
STRDisB_rol        fcc     "ROL\0"
STRDisB_dec        fcc     "DEC\0"
STRDisB_inc        fcc     "INC\0"
STRDisB_tst        fcc     "TST\0"
STRDisB_jmp        fcc     "JMP\0"
STRDisB_clr        fcc     "CLR\0"
STRDisA_nega       fcc     "NEGA\0"
STRDisA_coma       fcc     "COMA\0"
STRDisA_lsra       fcc     "LSRA\0"
STRDisA_rora       fcc     "RORA\0"
STRDisA_asra       fcc     "ASRA\0"
STRDisA_asla       fcc     "ASLA\0"
STRDisA_rola       fcc     "ROLA\0"
STRDisA_deca       fcc     "DECA\0"
STRDisA_inca       fcc     "INCA\0"
STRDisA_tsta       fcc     "TSTA\0"
STRDisA_clra       fcc     "CLRA\0"
STRDisB_negb       fcc     "NEGB\0"
STRDisB_comb       fcc     "COMB\0"
STRDisB_lsrb       fcc     "LSRB\0"
STRDisB_rorb       fcc     "RORB\0"
STRDisB_asrb       fcc     "ASRB\0"
STRDisB_aslb       fcc     "ASLB\0"
STRDisB_rolb       fcc     "ROLB\0"
STRDisB_decb       fcc     "DECB\0"
STRDisB_incb       fcc     "INCB\0"
STRDisB_tstb       fcc     "TSTB\0"
STRDisB_clrb       fcc     "CLRB\0"
STRDisImm          fcc     " #$\0"
STRDisDirect       fcc     " <$\0"
STRDisD            fcc     "D\0"
STRDisX            fcc     "X\0"
STRDisY            fcc     "Y\0"
STRDisU            fcc     "U\0"
STRDisS            fcc     "S\0"
STRDisPC           fcc     "PC\0"
STRDisAReg         fcc     "A\0"
STRDisBReg         fcc     "B\0"
STRDisCC           fcc     "CC\0"
STRDisDP           fcc     "DP\0"
STRDisUnknownReg   fcc     "?\0"

DisasmBranches     fdb     STRDisBra,STRDisBrn,STRDisBhi,STRDisBls
                    fdb     STRDisBcc,STRDisBcs,STRDisBne,STRDisBeq
                    fdb     STRDisBvc,STRDisBvs,STRDisBpl,STRDisBmi
                    fdb     STRDisBge,STRDisBlt,STRDisBgt,STRDisBle
DisasmLongBranches fdb     STRDisLbra,STRDisLbrn,STRDisLbhi,STRDisLbls
                    fdb     STRDisLbcc,STRDisLbcs,STRDisLbne,STRDisLbeq
                    fdb     STRDisLbvc,STRDisLbvs,STRDisLbpl,STRDisLbmi
                    fdb     STRDisLbge,STRDisLblt,STRDisLbgt,STRDisLble
DisasmBaseLongBranches fdb  STRDisFcb,STRDisFcb,STRDisFcb,STRDisFcb
                    fdb     STRDisFcb,STRDisFcb,STRDisLbra,STRDisLbsr
                    fdb     STRDisFcb,STRDisFcb,STRDisFcb,STRDisFcb
                    fdb     STRDisFcb,STRDisFcb,STRDisFcb,STRDisFcb
DisasmLeaTable      fdb     STRDisLeax,STRDisLeay,STRDisLeas,STRDisLeau
DisasmStackTable    fdb     STRDisPshs,STRDisPuls,STRDisPshu,STRDisPulu
DisasmUnaryNames    fdb     STRDisB_zero,STRDisFcb,STRDisFcb,STRDisB_com
                    fdb     STRDisB_lsr,STRDisFcb,STRDisB_ror,STRDisB_asr
                    fdb     STRDisB_asl,STRDisB_rol,STRDisB_dec,STRDisFcb
                    fdb     STRDisB_inc,STRDisB_tst,STRDisB_jmp,STRDisB_clr
DisasmUnaryANames   fdb     STRDisA_nega,STRDisFcb,STRDisFcb,STRDisA_coma
                    fdb     STRDisA_lsra,STRDisFcb,STRDisA_rora,STRDisA_asra
                    fdb     STRDisA_asla,STRDisA_rola,STRDisA_deca,STRDisFcb
                    fdb     STRDisA_inca,STRDisA_tsta,STRDisFcb,STRDisA_clra
DisasmUnaryBNames   fdb     STRDisB_negb,STRDisFcb,STRDisFcb,STRDisB_comb
                    fdb     STRDisB_lsrb,STRDisFcb,STRDisB_rorb,STRDisB_asrb
                    fdb     STRDisB_aslb,STRDisB_rolb,STRDisB_decb,STRDisFcb
                    fdb     STRDisB_incb,STRDisB_tstb,STRDisFcb,STRDisB_clrb
DisasmANames        fdb     STRDisSuba,STRDisCmpa,STRDisSbca,STRDisSubd
                    fdb     STRDisAnda,STRDisBita,STRDisLda,STRDisSta
                    fdb     STRDisEora,STRDisAdca,STRDisOra,STRDisAdda
                    fdb     STRDisCmpx,STRDisJsr,STRDisLdx,STRDisStx
DisasmBNames        fdb     STRDisSubb,STRDisCmpb,STRDisSbcb,STRDisAddd
                    fdb     STRDisAndb,STRDisBitb,STRDisLdb,STRDisStb
                    fdb     STRDisEorb,STRDisAdcb,STRDisOrb,STRDisAddb
                    fdb     STRDisLdd,STRDisStd,STRDisLdu,STRDisStu
DisasmRegisterNames fdb     STRDisD,STRDisX,STRDisY,STRDisU
                    fdb     STRDisS,STRDisPC,STRDisUnknownReg,STRDisUnknownReg
                    fdb     STRDisAReg,STRDisBReg,STRDisCC,STRDisDP
                    fdb     STRDisUnknownReg,STRDisUnknownReg
                    fdb     STRDisUnknownReg,STRDisUnknownReg
DisasmIndexRegisters fcc    "XYUS"
STRDisBra           fcc     "BRA\0"
STRDisBrn           fcc     "BRN\0"
STRDisBhi           fcc     "BHI\0"
STRDisBls           fcc     "BLS\0"
STRDisBcc           fcc     "BCC\0"
STRDisBcs           fcc     "BCS\0"
STRDisBne           fcc     "BNE\0"
STRDisBeq           fcc     "BEQ\0"
STRDisBvc           fcc     "BVC\0"
STRDisBvs           fcc     "BVS\0"
STRDisBpl           fcc     "BPL\0"
STRDisBmi           fcc     "BMI\0"
STRDisBge           fcc     "BGE\0"
STRDisBlt           fcc     "BLT\0"
STRDisBgt           fcc     "BGT\0"
STRDisBle           fcc     "BLE\0"
STRDisLbra          fcc     "LBRA\0"
STRDisLbsr          fcc     "LBSR\0"
STRDisLbrn          fcc     "LBRN\0"
STRDisLbhi          fcc     "LBHI\0"
STRDisLbls          fcc     "LBLS\0"
STRDisLbcc          fcc     "LBCC\0"
STRDisLbcs          fcc     "LBCS\0"
STRDisLbne          fcc     "LBNE\0"
STRDisLbeq          fcc     "LBEQ\0"
STRDisLbvc          fcc     "LBVC\0"
STRDisLbvs          fcc     "LBVS\0"
STRDisLbpl          fcc     "LBPL\0"
STRDisLbmi          fcc     "LBMI\0"
STRDisLbge          fcc     "LBGE\0"
STRDisLblt          fcc     "LBLT\0"
STRDisLbgt          fcc     "LBGT\0"
STRDisLble          fcc     "LBLE\0"
STRDisLeax          fcc     "LEAX\0"
STRDisLeay          fcc     "LEAY\0"
STRDisLeas          fcc     "LEAS\0"
STRDisLeau          fcc     "LEAU\0"
STRDisPshs          fcc     "PSHS\0"
STRDisPuls          fcc     "PULS\0"
STRDisPshu          fcc     "PSHU\0"
STRDisPulu          fcc     "PULU\0"

;	----------------------------------------------------------------------------------------------------
CMDHelp				fcc 	"?\0"
CMDHelp2			fcc 	"HELP\0"
CMDVersion			fcc 	"VER\0"
CMDMemSize			fcc		"MEMSIZE\0"
CMDClear			fcc 	"CLS\0"
CMDList				fcc 	"LIST\0"
CMDRun				fcc 	"RUN\0"
CMDRead				fcc 	"PEEK\0"
CMDWrite			fcc 	"POKE\0"
CMDSw1				fcc 	"SW1\0"
CMDSw2				fcc 	"SW2\0"
CMDSw3				fcc 	"SW3\0"
CMDOri				fcc 	"ORI\0"
CMDAndi				fcc 	"ANDI\0"
CMDBset				fcc 	"BSET\0"
CMDBclr				fcc 	"BCLR\0"
CMDDump				fcc 	"DUMP\0"
CMDDisasm           fcc     "DISASM\0"
CMDCopy				fcc 	"COPY\0"
CMDPIADR			fcc		"SETPIA\0"
CMDPIARD			fcc		"RDPIA\0"
CMDPIAWR			fcc		"WRPIA\0"
CMDMemTest			fcc 	"MEMTEST\0"
CMDLoad				fcc 	"LOAD\0"
CMDVT100            fcc 	"VT100\0"
CMDTicTacToe        fcc     "TICTACTOE\0"
;	----------------------------------------------------------------------------------------------------
;	Jmp table for CLI commands
DispatchCommands	fdb 	CMDHelp
					fdb		mnHelp
					fdb 	CMDHelp2
					fdb		mnHelp
					fdb 	CMDVersion
					fdb		mnVersion
					fdb		CMDMemSize
					fdb		mnMemSize
					fdb 	CMDClear
					fdb		mnClear
					fdb		CMDList
					fdb		mnList
					fdb		CMDRun
					fdb		mnRun
					fdb 	CMDRead
					fdb		mnRead
					fdb 	CMDWrite
					fdb		mnWrite
					fdb 	CMDSw1
					fdb		mnSw1
					fdb 	CMDSw2
					fdb		mnSw2
					fdb 	CMDSw3
					fdb		mnSw3
					fdb 	CMDOri
					fdb		mnOri
					fdb 	CMDAndi
					fdb		mnAndi
					fdb 	CMDBset
					fdb		mnBset
					fdb 	CMDBclr
					fdb		mnBclr
					fdb 	CMDDump
					fdb		mnDump
					fdb     CMDDisasm
                    fdb     mnDisasm
					fdb 	CMDCopy
					fdb		mnCopy
					fdb		CMDPIADR
					fdb		mnPiadr
					fdb		CMDPIARD
					fdb		mnPiard
					fdb		CMDPIAWR
					fdb		mnPiawr
					fdb 	CMDMemTest
					fdb		mnMemTest
					fdb 	CMDLoad
					fdb		mnLoad
					fdb     CMDVT100
                    fdb     mnVT100
                    fdb     CMDTicTacToe
                    fdb     mnTicTacToe
					fdb		$0000						;	end of table
                    
;	----------------------------------------------------------------------------------------------------
;	Monitor functions table exported
FunctionsTable		fdb		PutChar
					fdb		PutHexChar
					fdb		GetChar
					fdb		GetCharUntil
					fdb		WriteHexByte
					fdb		WriteBinByte
					fdb		WriteString
					fdb		ReadString
					fdb		ReadHexFromString
					fdb		$0000						;	end of table
                    
;	----------------------------------------------------------------------------------------------------
;   Jmp table to vectors stored in RAM, excepted RESET

JmpSwi3:            jmp    [Swi3Vector]
JmpSwi2:            jmp    [Swi2Vector]
JmpFirq:            jmp    [FirqVector]
JmpIrq:             jmp    [IrqVector]
JmpSwi:             jmp    [SwiVector]
JmpNmi:             jmp    [NmiVector]

;	----------------------------------------------------------------------------------------------------
;	System vector specification
					
					spaceto ROMVectors				; special LFD directive: fill from last PC = * to here 
					org	ROMVectors
Vectors:			
					fdb		Vector_reserved		
					fdb		JmpSwi3
					fdb		JmpSwi2
					fdb		JmpIrq
					fdb		JmpIrq
					fdb		JmpSwi
					fdb		JmpNmi
					fdb		RomStart            

					end

;	----------------------------------------------------------------------------------------------------
; 
; Address...........Size..........Signal CS.........Peripheral
; 
; $0000 - $7FFF.....32 KB......../CSRAM.............RAM
; $8000 - $BBFF.....15 KB........Not decoded (*)
; $BC00 - $BC0F.....16 bytes...../CSUSB.............UART-1 USB
; $BC10 - $BC1F.....16 bytes...../CSC64.............UART-2 Optional
; $BC20 - $BC2F.....16 bytes...../CSPIA.............PIA
; $BC30 - $BC3F.....16 bytes...../CSPTM.............PTM
; $BC40 - $BEFF.....704 bytes....Not decoded
; $BF00 - $BF3F.....64 bytes...../CSFREE0...........Free 0
; $BF40 - $BF7F.....64 bytes...../CSFREE1...........Free 1
; $BF80 - $BFBF.....64 bytes...../CSFREE2...........Free 2
; $BFC0 - $BFFF.....64 bytes...../CSFREE3...........Free 3
; $C000 - $FFFF.....16 KB......../CSROM.............ROM
; 
; (*) A second GAL will partially decode this area, allowing the monitor to use part of it for a cartridge.
; 
; FFFF +----------------------+
;      |        ROM           |
; C000 |      /CSROM          |
;      +----------------------+
; BFFF +----------------------+
;      | FREE3  /CSFREE3      |
; BFC0 +----------------------+
;      | FREE2  /CSFREE2      |
; BF80 +----------------------+
;      | FREE1  /CSFREE1      |
; BF40 +----------------------+
;      | FREE0  /CSFREE0      |
; BF00 +----------------------+
; BEFF |                      |
;      |                      |
;      |   Free area          |
; BC40 |                      |
; BC3F +----------------------+
;      | PTM    /CSPTM        |  PTM 6840
; BC30 +----------------------+
;      | PIA    /CSPIA        |  PIA 6821
; BC20 +----------------------+
;      | C64    /CSC64        |  UART 6850 2 (optional)
; BC10 +----------------------+
;      | USB    /CSUSB        |  UART 6850 1
; BC00 +----------------------+
; BBFF |                      |
;      |   Not decoded        |
; 8000 |                      |
; 7FFF +----------------------+
;      |                      |
; 0000 | RAM      /CSRAM      |
;      +----------------------+
; 
; 
; ## Extend the memory map with a cartridge
; 
;      ...
;      |                      |
; BC10 +----------------------+
;      | USB    /CSUSB        |  UART 6850 1
; BC00 +----------------------+
; BBFF |                      |
; 9000 |   Not decoded        |
;      +----------------------+
; 8FFF |                      |
;      |     CARTRIDGE        |  4 KB cartridge
; 8000 |                      |
; 7FFF +----------------------+
;      |                      |
; 0000 | RAM      /CSRAM      |
;      +----------------------+
; 
; 
