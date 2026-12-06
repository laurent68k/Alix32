;
;	Alix-Mon for Alix-32 6809 micro-computer
;
;	Version:	2.0
;	Created:	2012 September 04	
;	Updated:	2026 November 27
;	Author:		Laurent Favard
;	Contact:	laurent68k@gmail.com
;
;	Asemble me: ./i6809asm Alix32Mon.asm -bin -l -hxt
;
;	CCR:	7 6 5 4 3 2 1 0
;			E F H I N Z V C
;
;	This source code is free and can be used wihtout restrictions.
;
;	Change log:
;	----------------------------------------------------------------------------------------------------
;	2026/11/24  -   Tiny Basic Removed
;					First VT-52 Command added
;	----------------------------------------------------------------------------------------------------
;	2015/02/27	-	Fix in SkipSpace about the bug found in SkipSpace by "Roland Leurs". Thanks you!
;	2013/05/24	-   Added a tribute to the pioniers
;   2013/04/12	-	SECOND VERSION BURNED ! Monitor works fine
;				-	LOAD command ok
;				-	MEMSIZE with decimal memory display ok
;	2013/04/05	-   Fix in GetHexDigit
;	2013/03/29	-	Fix in WriteDecimal2D
;	2013/03/26	-	Added WriteDecimal2D to print a number with the digit
;	2013/03/25	-	Fix in WriteDecimalBytes, print at least one Zero.
;	2013/03/22	-	Added automatic execute of Application Cart. init code
;				-	Display the Application count in decimal 
;				-	Display the Date and Time in decimal
;				-	Display the memory size in decimal 
;				-	Display the monitor version in decimal as: '1.2'
;				-	display decimal routine ignore the firsts '0' on the left
;				-	CA_Init is now checked and executed while monitor booting 
;	2013/03/21	-	Added routine to display decimal values on the terminal
;				-	Added CA_Init field in APP header for extra init program. Not used.
;	2013/03/20	-	Added new Disgnostic cartridge, then Automatic moved before Application cart. checking
;				-	Added Date and Time of applications cartridge			
;	2013/03/18	-	Added GetHexDigit and LoadCodeSerial
;   2013/03/15	-	Removed CTRX on SETPIA
;				-	Added Dump command display now the letter on the terminal
;				-	Load command added without action
;	----------------------------------------------------------------------------------------------------
;   2013/02/24	-	FIRST VERSION BURNED ! The Board Works and tinyBasic too
;	----------------------------------------------------------------------------------------------------
;               -   Updated to peform a Master Reset on the 6850
;   2013/01/16	-	Updated to divide by 16 the clock of 6850
;	2013/01/12	-	Updated, uppercase all received characters from UART when between [a,z]
;	2013/01/05	-	Updated disable and reenable inerrupts
;               -   Bug fixed, PIA was set as out instead of In mode.
;	2012/12/19	-	Added init of UART, 8 bits 1 stop Parity None
;	2012/12/10	-	Added MEMSIZE
;				-	Added SETPIA CTRX: to finish
;				-	Using of DispatchCommands for the CLI
;	----------------------------------------------------------------------------------------------------
;	2012/09/04	-	Creation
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
Pia					equ	$BC20
PiaDDRA				equ	Pia
PiaORA				equ	Pia
PiaCRA				equ	Pia+1
PiaDDRB				equ	Pia+2
PiaORB				equ	Pia+2
PiaCRB				equ	Pia+3
PIA_INPUTS			equ	$00
PIA_OUTUTS			equ	$FF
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
PRTLINE_SIZE		equ	16
NLCHAR				equ	$0A
CRCHAR				equ	$0D
SPACE				EQU	$20
BACKSPACECHAR		equ	$08
DELETECHAR			equ	$7F
RDSTRBUFSTART		equ	2
RDSTRBUFEND			equ	0
STRDateSep			equ	'/'
STRTimeSep			equ ':'
;	----------------------------------------------------------------------------------------------------
;	Stack pointer while boot sequence before RAM size evaluation
BootSSP				equ	$100									;	size = 64 bytes
BootUSP				equ	BootSSP-STACK_SIZE_S					;	size = 64 bytes

;	----------------------------------------------------------------------------------------------------
;	BOTTOM RAM

                    ORG $0000
                    
RamSize				rmb	2										;	Size of the RAM 
RamTop				rmb	2										;	Top RAM address
Swi3Vector			rmb	2										;	Vector address to SW3
Swi2Vector			rmb	2										;	Vector address to SW2
FirqVector			rmb	2										;	Vector address to FIRQ
IrqVector			rmb	2										;	Vector address to IRQ
SwiVector			rmb	2										;	Vector address to SWI
NmiVector			rmb	2										;	Vector address to NMI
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
MemTestNext         rmb 2      ; Adresse du prochain seuil de progression
MemTestStep         rmb 2      ; Taille d'un intervalle
MemTestCells        rmb 1      ; Nombre de caractères déjà affichés
MemTestStepIndex    rmb 1      ; Nombre de mises à jour effectuées
MemTestCharCount    rmb 1      ; Nombre de caractères à afficher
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

					org		RomStart					
					
					bra		OSStart
					fcc		"6809"
					fcb		2,0
					fcb		$20,$26,$12,$04
					fdb		FunctionsTable
					
OSStart:			;	Strategic init temporaly Stack pointer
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
					
					;	Init Uart for format 8N1 and dib by 16
                    ;	CMOS 4060 has a crystal of 2457600 Hz => Q4: 2457600/16=153600 so need 153600/16=9600
					lda		#$03						;	ACIA master reset
					sta		Uart
					
					lda		#%00010101                  ;   %0001 0110 => 8N1, div by 16					
                    sta		Uart
					
                    ;   Diagnostic cartdridge inserted ? Code = DG
                    lda		MagicCartHigh
					cmpa	#'D'
					bne		RetAutoCart1
					
					lda		MagicCartLow
					cmpa	#'G'
					bne		RetAutoCart1
					
					ldx		#STRDiagCartOk
					lbsr	WriteString
					
					ldx		#RetAutoCart1				;	Load in X the return address in case of...				
					jmp		AutoCartEntry				;	Jump to the first instruction
										
                    ;   Display system started
RetAutoCart1:		andcc	#$A0                        ;   Enable all interrupts IRQ and FIRQ (E F H I N Z V C)

                    ldx		#STRSystemStart
					lbsr	WriteString

					;	Automatic memory checking and size compute by step of 512 bytes
					ldx		#$0000
MemCheck:    		lda  	511,x
					coma                			
					sta  	511,x
					cmpa 	511,x            			;	IS IT RAM?
					bne  	MemCheckEnd        			;	BRANCH IF NOT (ROM, BAD RAM OR NO RAM)
					
					leax 	512,x            			;	MOVE POINTER UP ONE
					com  	512,x            			;	RE-COMPLEMENT TO RESTORE BYTE
					bra  	MemCheck          			;	KEEP LOOKING FOR END OF RAM 
		  
MemCheckEnd:   		
					stx  	RamSize   
                    leax    -1,x						;	for 32Kb: $8000
                    stx  	RamTop         				;	for 32Kb: $7FFF
                    				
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
					
					;	use the calculated RAM size to set the stacks to the good location
					lds		RamTop						;	set System stack
					leax	-STACK_SIZE_S,s				;	x = x - STACK_SIZE_S
					tfr		x,u							;	store x in User stack
					
                    ;	add here init of any additionnal hardware	
					;	Set port as input
					lda		#%11111011                  ;	clear bit DDR to access to DDR register
					anda	PiaCRA
					sta		PiaCRA
					
					lda		#PIA_INPUTS					;	pins are input
					sta		PiaDDRA						;	set Direction register, b contains the good value
										
                    lda		#%00000100                  ;	Set the DDR bit to enable next access to Data Register
					ora		PiaCRA
					sta		PiaCRA			
								
					;	Set port as input
					lda		#%11111011					;	clear bit DDR to access to DDR register
					anda	PiaCRB
					sta		PiaCRB
					
					lda		#PIA_INPUTS					;	pins are input
					sta		PiaDDRB						;	set Direction register, b contains the good value
										
                    lda		#%00000100                  ;	Set the DDR bit to enable next access to Data Register
					ora		PiaCRB
					sta		PiaCRB			

                    ;   Automatic cartdridge inserted ? Code = AT
                    lda		MagicCartHigh
					cmpa	#'A'
					bne		RetAutoCart2
					
					lda		MagicCartLow
					cmpa	#'T'
					bne		RetAutoCart2
					
					ldx		#STRAutCartOk
					lbsr	WriteString
					
					ldx		#RetAutoCart2				;	Load in X the return address in case of...				
					jmp		AutoCartEntry				;	Jump to the first instruction

					;	check for an application cartridge: Code = AP
					;	Display the count of available Application and execute their init code if any
RetAutoCart2:		lda		MagicCartHigh
					cmpa	#'A'
					bne		Mainloop
					
					lda		MagicCartLow
					cmpa	#'P'
					bne		Mainloop
					
					ldx		#STRAppCartOk
					lbsr	WriteString
					
					
					ldy		#AutoCartEntry				;	Y = $8002		
					ldb		#1							;	count of applications
					
_mnAppLoop:         pshs    b

					ldx		CA_Init,y					;	Load the address of Init code if any
					cmpx	#$0000
					beq		_mnAppLoop2
					
                    pshs    a,b,x,y						;	Be secure: save our registers before !
					jsr		0,x							;	Execute init code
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
					clra								;	clear upper bytes
					std		decimalbuffer+2				;	store D to display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	print the 4 bytes in decimal, decimalbuffer is cleared
					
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

					;	experimentation
					ldy		#DispatchCommands				;	Y = jumps table
FindCmd:			ldx		#promptLine						;	X = String entered

					pshs	y								;	save y before change
					ldy		,y								;	load content of Y with command string to check
					lbsr	CompareString					;	compare
					beq		FoundCmd				
					puls	y								;	restore
					
					leay	4,y								;	not found, inc to next command to check
					ldd		,y								;	load D with the content at Y
					cmpd	#$0000							;	is the end of table (No address)?
					bne		FindCmd							;	No, loop again
					
					ldx		#STRSorry						;	end of table, unknow command
					lbsr	WriteString
					
					bra		Mainloop                        ;	go main loop 
					
FoundCmd:			puls	y								;	reload X with last table address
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
					std		decimalbuffer+2				;	store D to display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	print the 4 bytes in decimal, decimalbuffer is cleared
					
                	lda		#'.'						;	symbol for data to display
					lbsr	PutChar						;	display
										
					clra	
					ldb		Minor
					std		decimalbuffer+2				;	store D to display
					lbsr	WriteDecimalBytes			;	print the 4 bytes in decimal, decimalbuffer is cleared
					
					ldx		#STRNewLine
                	lbsr	WriteString					
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
mnMemSize:			ldx		#STRMemSize1
                	lbsr	WriteString
					
					ldd		RamSize						;	Get the total RAM available
					std		decimalbuffer+2				;	store D to display
                                                    
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	print the 4 bytes in decimal, decimalbuffer is cleared
					
					ldx		#STRMemSize2
                	lbsr	WriteString
					
					;ldx		#STRNewLine
                	;lbsr	WriteString					
					lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	LIST Command
mnList:				lda		MagicCartHigh				;	Check if a cartidge is inserted		
					cmpa	#'A'
					lbne	_mnListFailed				;	no
					
					lda		MagicCartLow
					cmpa	#'P'
					lbne	_mnListFailed				;	no
					
					ldy		#AutoCartEntry				;	Y = $8002				
_mnListLoop:		leax	CA_Name,y					;	display the name
					lbsr	WriteString	
					
					lda		#$09						;	tabulation
					lbsr	PutChar
					lda		#'$'						;	Hexa symbol
					lbsr	PutChar
										
					ldd		CA_Run,y					;	print the start address
					lbsr	WriteHexByte
					
					tfr		b,a
					lbsr	WriteHexByte
					
                    lda		#$09						;	Space separator
					lbsr	PutChar

                    ;	DATE: DDDDDDDM.MMMDDDDD
					ldd		CA_Date,y					;	Write year as YYYY
					anda	#%11111110
					lsra
					tfr		a,b
                    clra
					addd	#1980

					std		decimalbuffer+2				;	store D to display
					clr		decimalbuffer
					clr		decimalbuffer+1
					ldx		#decimalbuffer
					lbsr	WriteDecimalBytes			;	print the 4 bytes in decimal, decimalbuffer is cleared
				
            
					lda		#STRDateSep
					lbsr	PutChar	
					
					ldd		CA_Date,y					;	Write month as MM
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
					lbsr	WriteDecimal2D				;	print the 4 bytes in decimal, decimalbuffer is cleared

					lda		#STRDateSep
					lbsr	PutChar	
					
					ldd		CA_Date,y					;	Write day as DD
					andb	#%00011111
					stb		decimalbuffer+3					
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	print the 4 bytes in decimal, decimalbuffer is cleared
                    
					lda		#$09						;	Space separator
					lbsr	PutChar
					
					;	TIME:	HHHHHMMM.MMMSSSSS
					ldd		CA_Time,y					;	Write Hour as HH
					lsra	
					lsra	
					lsra	
					sta		decimalbuffer+3
					clra
					ldx		#decimalbuffer
					lbsr	WriteDecimal2D				;	print the 4 bytes in decimal, decimalbuffer is cleared
                    
					lda		#STRTimeSep
					lbsr	PutChar	                    
					
					ldd		CA_Time,y					;	Write Minute as MM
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
					lbsr	WriteDecimal2D				;	print the 4 bytes in decimal, decimalbuffer is cleared
					
					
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
mnRun:				lbsr	SkipSpace					;	skip space from current X									
					lbsr	ReadHexFromString			;	read hexa address pointed by X and store it to D
					tfr		d,y							;	store D in Y

                    jsr     0,y                    		;	Jump to this address given to run the program
                    lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	LOAD Command
mnLoad:				lbsr	SkipSpace					;	skip space from current X									
					lbsr	ReadHexFromString			;	read hexa address pointed by X and store it to D
					tfr		d,y							;	store D in X, the start address where upload the program

					ldx		#STRLoading
					lbsr	WriteString	
												
					lbsr	WriteHexByte				;	write the byte of A

					tfr		b,a							;	write the byte of B
					lbsr	WriteHexByte
                                 					
					ldx		#STRNewLine
					lbsr	WriteString	
									
														;	Y = start address
					lbsr	LoadCodeSerial				;	Code loading form Serial port RS-232					
					
                    lbra	Mainloop
;	----------------------------------------------------------------------------------------------------
;	PEEK Command
mnRead:				lbsr	SkipSpace					;	skip space from current X									
					lbsr	ReadHexFromString			;	read hexa value pointed by X and store it to D
					tfr		d,x							;	store D in X
					
					lda		#'$'						;	hex value prefix
					lbsr	PutChar						;	display
					lda		,x							;	load A with the content at the X address
					sta		save_count
					lbsr	WriteHexByte				;	display A
					
                                            
					lda		#' '						;	separator
					lbsr	PutChar						;	display					
                        
					lda		#'%'						;	binary value prefix
					lbsr	PutChar						;	display
					lda		save_count
					lbsr	WriteBinByte				;	display A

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
mnWrite:			lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value to poke pointed by X and store it to D
					;stb		save1_reg8bits					;	only LSB in B will be used
					pshs	b
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnWrite2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnWrite2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,x							;	store D in X
					puls	b
					stb		0,x
					
					lbra	Mainloop
					
;	----------------------------------------------------------------------------------------------------
;	DUMP Command
;	----------------------------------------------------------------------------------------------------
mnDump:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value = count and store it to D
					std		DumpRemaining
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnDump2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnDump2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,y							;	store D (adress start) in Y										
					
					; Select display according to terminal mode
                    tst     VT100Mode
                    bne     _mnDumpVT100

                    ; Original DUMP implementation Terminal ASCII mode

_mnDump3:			ldd		DumpRemaining
					cmpd	#$0000
					beq		_mnDumpDone
					
					subd	#1								;	decrement count
					std		DumpRemaining
						
					lda		#'$'						;	symbol for data to display
					lbsr	PutChar						;	display
					
					tfr		y,d
					lbsr	WriteHexByte				;	display upper D = A
					
					tfr		b,a
					lbsr	WriteHexByte				;	display lower D = B

					lda		#':'						;	symbol separator
					lbsr	PutChar						;	display
					
					lda		#'$'						;	symbol for data to display
					lbsr	PutChar						;	display
					lda		,y							;	load A with the content at the X address
					lbsr	WriteHexByte				;	display A
					
                                            
					lda		#' '						;	separator
					lbsr	PutChar						;	display					
                        
					lda		#'b'						;	symbol for data to display
					lbsr	PutChar						;	display
					lda		,y							;	load A with the content at the X address
					lbsr	WriteBinByte				;	display A
							
							
					lda		#' '						;	separator
					lbsr	PutChar						;	display	
					lda		,y							;	load A with the content at the X address
										
					cmpa    #$20                    	;   is the char <= SPACE ?
                    ble     _mnDump4		          	;   yes		
					
					cmpa	#$7F						;	is the char >= DEL ?
					bge		_mnDump4					;   yes		
					
                    lbsr	PutChar						;	display
					bra		_mnDump5
					
_mnDump4:			lda		#'.'
					lbsr	PutChar						;	display
					
_mnDump5:			ldx		#STRNewLine
                	lbsr	WriteString					
					
					leay	1,y							;	next value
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
;	COPY Command
;	----------------------------------------------------------------------------------------------------
mnCopy:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value = count and store it to D
					stb		save_count					;	only LSB in B will be used
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnCopy2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnCopy2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,y							;	store D (adress source) in Y										
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnCopy3
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnCopy3:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,x							;	store D (adress destination) in X	
					
                    ldb		save_count					;	reload the count
_mnCopy4:			cmpb	#0
					beq		_mnCopyDone
					
					decb								;	decrement count in B
						
                    lda     ,y
                    sta     ,x
                    
					leay	1,y							;	next value Y = Y +1
					leax	1,x
					bra		_mnCopy4
					
_mnCopyDone:		lbra	Mainloop					

;	----------------------------------------------------------------------------------------------------
;	ORI Command
mnOri:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read mask to set pointed by X and store it to D
					;stb		save1_reg8bits					;	only LSB in B will be used										
					pshs	b
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnOri2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop

_mnOri2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,x							;	store D in X
					puls	b
					orb		,x
					stb		,x
					
                	lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	ANDI Command
mnAndi:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read mask to set pointed by X and store it to D
					;stb		save1_reg8bits					;	only LSB in B will be used
					pshs	b
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnAndi2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop

_mnAndi2:			lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					
					tfr		d,x							;	store D in X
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
mnBset:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value as bit number to set pointed by X and store it to D
					
					cmpd	#8
					bpl     _mnBset1
					stb		save1_reg8bits					;	only LSB in B will be used as bit number
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnBset2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnBset1:			ldx		#STRHow						;	bit number incorrect
					lbsr	WriteString					
                	lbra	Mainloop			

_mnBset2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					tfr		d,x							;	store D in X
					
					lda		save1_reg8bits					;	A = bit number
					ldb		#$01						;	B = mask
_mnBset3:			cmpa	#0
					beq		_mnBset4
					lslb	
					deca
					bra		_mnBset3
					
_mnBset4:          	orb		,x							;	B= B OR (x) 
					stb		,x							;	(x) = B

					lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	BCLR Command
mnBclr:				lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value as bit number to set pointed by X and store it to D
					
					cmpd	#8
					bpl		_mnBclr1
					
					stb		save1_reg8bits					;	only LSB in B will be used as bit number
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnBclr2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnBclr1:			ldx		#STRHow						;	bit number incorrect
					lbsr	WriteString					
                	lbra	Mainloop	
					
_mnBclr2:			lbsr	SkipSpace					;	skip space from current X	
					lbsr	ReadHexFromString			;	read hexa adr value pointed by X and store it to D
					tfr		d,x							;	store D in X
					
					lda		save1_reg8bits					;	A = bit number
					ldb		#$FE						;	B = mask
_mnBclr3:			cmpa	#0
					beq		_mnBclr4
					rolb	
					deca
					bra		_mnBclr3
					
_mnBclr4:          	andb	,x							;	B = B AND (x) 
					stb		,x							;	(x) = B

					lbra	Mainloop

;	----------------------------------------------------------------------------------------------------
;	PIA DATA REGISTER Command
mnPiadr:			lbsr	SkipSpace					;	skip space from current X	
					lda		,x+							;	check the port
					cmpa	#'A'						;	is port A requested ?
					beq		mnPiadr1					;	Yes port A, else port B
							
					cmpa	#'B'
					bne		mnPiadr6
						
					ldy		#PiaCRB
					sty		Pia_CR						;	contains the correct CR according to port A or B
					ldy		#PiaDDRB
					sty		Pia_DDR						;	contains the correct DDR according to port A or B
					
					bra		mnPiadr2
					
mnPiadr1:			ldy		#PiaCRA
					sty		Pia_CR						;	contains the correct CR according to port A or B
					ldy		#PiaDDRA
					sty		Pia_DDR						;	contains the correct DDR according to port A or B
					
mnPiadr2:			lda		,x+							;	check the separator
					cmpa	#','
					bra     mnPiadr3
                    
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
mnPiadr3:			lda		,x+							;	check the separator
					cmpa	#'I'
					beq		mnPiadr4

					ldb		#PIA_OUTUTS					;	PINs will be in Output
					bra		mnPiadr5
					
mnPiadr4:			ldb		#PIA_INPUTS					;	PINs will be in Input

					
mnPiadr5:			lda		#$FB						;	clear bit DDR to access to DDR register
					anda	[Pia_CR]
					sta		[Pia_CR]
					
					stb		[Pia_DDR]					;	set Direction register, b contains the good value
					
					
                    lda		#$04						;	Set the DDR bit to enable next access to Data Register
					ora		[Pia_CR]
					sta		[Pia_CR]
					
                    lbra	Mainloop
					
mnPiadr6:			ldx		#STRWhat					;	Misunderstood: isn't port A or B....
					lbsr	WriteString
                    lbra	Mainloop
	
;	----------------------------------------------------------------------------------------------------
;	PIA RD Command
mnPiard:			lbsr	SkipSpace					;	skip space from current X	
					lda		,x+							;	check the port
					cmpa	#'A'						;	is port A requested ?
					beq		mnPiard1				

					cmpa	#'B'
					bne		mnPiard3
					
					ldy		#PiaORB
					bra		mnPiard2
					
mnPiard1:			ldy		#PiaORA

mnPiard2:			lda		#'$'						;	symbol for data to display
					lbsr	PutChar						;	display
					lda		0,y							;	load A with the content of PIA DDRx
					lbsr	WriteHexByte				;	display A
					
                                            
					lda		#' '						;	separator
					lbsr	PutChar						;	display					
                        
					lda		#'b'						;	symbol for data to display
					lbsr	PutChar						;	display
					lda		0,y							;	reload A with the content of PIA DDRx
					lbsr	WriteBinByte				;	display A
							
					ldx		#STRNewLine
                	lbsr	WriteString
					
					lbra	Mainloop
					
mnPiard3:			ldx		#STRWhat
					lbsr	WriteString
                    lbra	Mainloop					
;	----------------------------------------------------------------------------------------------------
;	PIA WR Command
mnPiawr:			lbsr	SkipSpace					;	skip space from current X				
					lbsr	ReadHexFromString			;	read hexa value to write pointed by X and store it to D
					;stb	save1_reg8bits					;	only LSB in B will be used
					
					lda		,x+							;	check the separator
					cmpa	#','
					beq		_mnPiawr2
					
					ldx		#STRSyntErr					;	failed
					lbsr	WriteString					
                	lbra	Mainloop
					
_mnPiawr2:			lbsr	SkipSpace					;	skip space from current X	
					lda		,x+							;	get the correct PIA port A or B to write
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

                    ; En VT100, placer le prompt sur la dernière ligne
                    tst     VT100Mode
                    beq     _mnMemTestReturn

                    lda     #23             ; Dernière ligne (24 lignes)
                    ldb     #0
                    lbsr    VT100_CursorPosition

_mnMemTestReturn:
                    lbra    Mainloop

MemTestDisplayMemoryEnd:
                    tst     VT100Mode
                    beq     _MemTestDisplayMemoryEndWrite

                    lda     #12
                    ldb     #32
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

                    ; Titre - ligne 0, largeur complète en vidéo inverse
                    lbsr    VT100_ReverseOn

                    lda     #0
                    ldb     #0
                    lbsr    VT100_CursorPosition

                    ldx     #STRVT100BlankLine
                    lbsr    WriteString

                    ; Titre centré sur la ligne 0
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
; Read a string from the ACIA/Terminal Console
; arguments:	X = pointer to string buffer
;				B = maximum character count in B
; returns:		string copied to buffer
; destroys:		A,B

ReadString:			pshs	x					;	save buffer origin

					decb						;	leave room for null char.
					abx							;	save buffer end
					pshs	x
					ldx		RDSTRBUFSTART,s		;	restore buffer origin
					
rl_getchar:			lbsr	GetCharUntil
					cmpa	#NLCHAR				;	return could be CR or LF
					beq		rl_linedone
					
					cmpa	#CRCHAR
					beq		rl_linedone
		
					cmpa	#BACKSPACECHAR		;	handle delete or backspace
					beq		rl_deletechar
		
					cmpa	#DELETECHAR
					beq		rl_deletechar
					
					; lbsr	VALIDATE_ALL		;	validate character
					; bvs		rl_getchar
					
rl_storechar:		cmpx	RDSTRBUFEND,s		;	max amount of characters typed?
					bge		rl_getchar			;	yes, don't store character
					
					lbsr	PutChar				;	echo character
					sta		,x+					;	store char in buffer
					bra		rl_getchar
					
rl_deletechar:		cmpx	RDSTRBUFSTART,s		;	don't delete if at first char
					beq		rl_getchar
		
					lda		#$08
					lbsr	PutChar				;	send delete sequence (\b space \b)
		
					lda		#$20
					lbsr	PutChar
		
					lda		#$08
					lbsr	PutChar
		
					lda		#0					;	overwrite last char with 0
					sta		,-x
					bra		rl_getchar
					
rl_linedone:		lda		#0					;	null-terminate the string
					sta		,x+
					
					leas	2,s					;	throw away end address
					puls	x					;	restore X
					
					rts

;	----------------------------------------------------------------------------------------------------
;	register: X = string where to skip space
;	output: X = next character not equal to SPACE

SkipSpace:    		lda    ,x
					cmpa   #SPACE
					bne    SkipSpaceEnd
					leax   1,x   
					bra    SkipSpace
SkipSpaceEnd:  		rts

					
;	----------------------------------------------------------------------------------------------------
;	compare the strings
;	register: X = prompt line string
;	register: Y = reference string
;	CCR.Z = 1 if equal else 0
;	output:	x point to the next character to compare after the recognized sub-string reference
;
;	ex:	X = "READ FFFE"		Y = "READ"

CompareString:		pshs	a,y

_CompareString:		lda		,y+						;	get a character from reference string
					cmpa	#0						;	compare to EOS
					beq		_CMPStringdone			;	YES, end of string
					
					cmpa	,x+						;	compare this ref character with the entered
					bne		_CMPStringfailed		;	different
										
					bra		_CompareString			;	continue
					
_CMPStringfailed:	puls	a,y
					andcc	#$FB					;	clear bit Z					
					rts
					
_CMPStringdone:		puls	a,y
					orcc	#$04					;	set bit Z			
					rts			

;	----------------------------------------------------------------------------------------------------
;	compare the strings
;	register: X = string where to find inside the second
;	register: Y = second string
;	CCR.Z = 1 if equal else 0

StartWithString:	pshs	a,y

_StartWithString:	lda		,x+
					cmpa	,y+
					bne		_StartWithfailed
					
					cmpa	#0                      ;   end if null termintated
					beq		_StartWithdone
                    
                    cmpa	#' '                    ;   end if space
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
;	Convert the LSB content of register A to ASCI representation and call PutChar to display it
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
;	Write on the terminal, the content of the last byte of the buffer (4-bytes) pointed by X
;	Print only 2 digit on this end byte
;	Number at that location is destroyed by the process.

WriteDecimal2D:		pshs	a,b,x,y,u
							
					lbsr 	bin2bcd             ;	Convert to bcd

        			ldx 	#bcdbuf             ;	Traverse 5-byte buffer.
					leax	4,x					;	Point to the last byte
					
					lda 	,x
                    
					lbsr	WriteHexByte		;	FIX: More quick to reuse this routine
					
					;pshs    a
					;lsra
					;lsra
					;lsra
					;lsra                        ;	Extract higher digit from bcd byte.
					;adda 	#'0'								
					;lbsr	PutChar				;	A contents a character > '0'
					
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
;	Write on the terminal, the content of the buffer (4-bytes) pointed by X
;	Print double number (including leading zeros)  pointed to by X.
;	Number at that location is destroyed by the process 
;   Works ONLY WITH X POINTING RAM ZONE !!

WriteDecimalBytes:	pshs	a,b,x,y,u
							
					bsr 	bin2bcd             ;	Convert to bcd

        			ldx 	#bcdbuf             ;	Traverse 5-byte buffer.
					ldb		#5
					stb		save1_reg8bits
					clr		save3_reg8bits		;	count of digit printed
				
					ldb		#'0'				;	set '0' to say previous BCD was '0'
pdloop:				lda 	,x+
                    pshs    a

					lsra
					lsra
					lsra
					lsra                        ;	Extract higher digit from bcd byte.

					adda 	#'0'				
					cmpa	#'0'
					beq		_WriteDecimalByte1	;	A contents the '0' to display
					
					lbsr	PutChar				;	A contents a character > '0'
					inc		save3_reg8bits
					tfr		a,b					;	Memorize the new previous is not '0'
					bra		_WriteDecimalByte2
					
_WriteDecimalByte1:	cmpb	#'0'				;	If B contents '0', previous char was '0' too. Not display A
					beq		_WriteDecimalByte2				
					lbsr     PutChar			;	Display the '0' in A, because previous char was not '0'
					inc		save3_reg8bits
						
_WriteDecimalByte2: puls    a

					anda 	#$0F				;	Extract lower digit.
					adda 	#'0'	
                    cmpa    #'0'
                    beq     _WriteDecimalByte3
					
					lbsr 	PutChar
					tfr		a,b					;	FIX 
					inc		save3_reg8bits
					
                    bra     _WriteDecimalByte4

_WriteDecimalByte3: cmpb	#'0'				;	If B contents '0', previous char was '0' too. Not display A
					beq		_WriteDecimalByte4				
					lbsr     PutChar			;	Display the '0' in A, because previous char was not '0'
					inc		save3_reg8bits

_WriteDecimalByte4:	dec	 	save1_reg8bits				
					bne 	pdloop
															
													
					;clra	
					;sta		0,x
					;sta		1,x
					;sta		2,x
					;sta		3,x
							
					lda		save3_reg8bits		;	how many digit printed
					cmpa	#0					;	Zero ?
					bne		_WriteDecimalByte7	;	no, >= 1
					
					lda		#'0'
					lbsr     PutChar			;	Print at least one Zero 
						
_WriteDecimalByte7:	lda 	#4	
                    leax    -4,x
                    
_WriteDecimalByte8:	clr 	,x+					;	Clear the 4-byte buffer.
					deca
					bne 	_WriteDecimalByte8
										
					puls	a,b,x,y,u
										
					rts
					
;	----------------------------------------------------------------------------------------------------
;	Convert 4-byte number pointed to by X to 5-byte (10 digit) bcd.

bin2bcd:			ldu 	#bcdbuf

					ldb 	#5				
bbclr:				clr 	,u+				;Clear the 5-byte bcd buffer.
					decb
					bne 	bbclr
					
					ldb 	#4				;traverse 4 bytes of bin number 
					stb 	save1_reg8bits
					
bbloop:				ldb 	#8				;and 8 bits of each byte. (msb to lsb)
					stb 	save2_reg8bits
bbl1:				rol 	,x				;Extract next bit from binary number.

					ldb 	#5
					ldu 	#bcdbuf+5
bbl2:				lda 	,-u				;multiply bcd number by 2 and add extracted bit
					adca 	,u				;into it. 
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
; send to the UART the content of register A
PutChar				pshs	a
_PutChar1			lda		Uart
					bita	#$02
					beq		_PutChar1
					puls	a
					sta		UartTDR
					rts

;	----------------------------------------------------------------------------------------------------
; Wait and get from the Uart a new char in register A
GetCharUntil:		lda		Uart
					bita	#$01
					beq		GetCharUntil
					
                    lda		UartRDR                 ;   read the char
                    
                    cmpa    #'a'                    ;   is the char >= 'a' ?
                    bge     _GetCharUntil1          ;   yes
                    bra     GetCharUntilEnd
                        
_GetCharUntil1:     cmpa    #'z'                    ;   is the char <= 'z'
                    ble     _GetCharUntil2          ;   yes
                    bra     GetCharUntilEnd
                    
_GetCharUntil2:     suba    #32                     ;   usbstract 32 to have uppercase
                    
GetCharUntilEnd:	rts

;	----------------------------------------------------------------------------------------------------
; Try to get from the Uart a new char in register A 
;	CCR.Z = 1 if new char

GetChar:			lda		Uart				
					bita	#$01
					beq		GetCharFailed
										
					lda		Uart+1
					orcc	#$04					;	set bit Z	
					rts
					
GetCharFailed:		andcc	#$FB					;	clear bit Z	
					rts

;	----------------------------------------------------------------------------------------------------
;;; read hex digits from the string in X into a 16-bit integer
;;; stops after the first invalid character
;;; arguments:	string pointer in X
;;; returns:	value in D
;;; destroys:	X advanced
ReadHexFromString:	ldd		#$0000
					pshs	d			;	temporary result is on stack
readhexdigit:		ldb		,x+			;	get a character
					cmpb	#'0'		;	is it a decimal digit?
					blo		nothex
					cmpb	#'9'
					bhi		testaf
					subb	#'0'		;	it's a decimal digit
					bra		addhexdigit	;	we're good
testaf:				cmpb	#'A'		;	is it between A and F?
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
addhexdigit:		lsl		1,s		;	multiply temporary by 16
					rol		,s
					lsl		1,s
					rol		,s
					lsl		1,s
					rol		,s
					lsl		1,s
					rol		,s
					orb		1,s			;	or digit into lower nibble
					stb		1,s
					bra		readhexdigit
nothex:				leax	-1,x		;	back up x
					puls	d			;	pop result into D
					andcc	#$FD		;	clear V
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
                    ; Mode classique : affichage séquentiel à gauche

_MemTestProgressOutput:
                    ; Nombre de caractères à afficher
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
;	Load code from text hex. file on serial port
;	Y = start address
LoadCodeSerial:		bsr		GetHexDigit							;	first byte MSB for length 
					lsla
					lsla
					lsla
					lsla
					sta		save1_reg8bits						;	save 
					
					bsr		GetHexDigit							;	first byte LSB for length
					ora		save1_reg8bits
					sta		save1_reg8bits						;	save 
					
                    lbsr    WriteHexByte

					bsr		GetHexDigit							;	second byte MSB for length 
					lsla
					lsla
					lsla
					lsla
					sta		save2_reg8bits						;	save 
					
                    
					bsr		GetHexDigit							;	second byte LSB for length
					ora		save2_reg8bits
					
                    lbsr    WriteHexByte
                    
					tfr		a,b
					lda		save1_reg8bits						;	read back the MSB
					
					tfr		d,x									;	X contents now the length
					
_LoadCodeSerial1:	cmpx	#$0000
					beq		_LoadCodeSerial2
					
					bsr		GetHexDigit							;	first byte MSB for byte data 
					lsla
					lsla
					lsla
					lsla
					sta		save1_reg8bits						;	save 
					
					bsr		GetHexDigit							;	first byte LSB for byte data 
					ora		save1_reg8bits						;	Now A content the complete byte
					
                    lbsr    WriteHexByte

					sta		0,y+								;	store the byte to the location
					
					leax	-1,x								;	count to upload - 1
					bra		_LoadCodeSerial1
					
_LoadCodeSerial2:	ldx		#STRNewLine
					lbsr	WriteString
                    
					rts

;	----------------------------------------------------------------------------------------------------
;	SWI Software Interrupt: Display registers on Console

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

STRVT100HelpInfo:	fcc 	"HELP available\0"

;	----------------------------------------------------------------------------------------------------
; VT-100 HELP strings

STRVT100HelpHeader: fcc 	"ALIX-32 MONITOR - HELP\0"
STRHelpSystem:		fcc 	"SYSTEM                              "
					fcc 	"\0"
STRHelpSystemCmd:	fcc 	"HELP      CLS       VER      MEMSIZE\0"

STRHelpMemory:		fcc 	"MEMORY                              "
					fcc 	"\0"
STRHelpMemoryCmd1:	fcc 	"PEEK      POKE      DUMP      COPY\0"
STRHelpMemoryCmd2:	fcc 	"ORI       ANDI      BSET      BCLR\0"

STRHelpPrograms:	fcc 	"PROGRAMS                            "
					fcc 	"\0"
STRHelpProgramsCmd:	fcc 	"LIST      RUN       LOAD\0"
STRHelpHardware:	
					fcc 	"HARDWARE                            "
					fcc 	"\0"
STRHelpHardwareCmd1:fcc 	"SETPIA    RDPIA     WRPIA\0"
STRHelpHardwareCmd2:fcc 	"SW1       SW2       SW3      MEMTEST\0"
STRHelpTerminal:	fcc 	"TERMINAL                            "
					fcc 	"\0"

STRHelpTerminalCmd:	fcc 	"VT100 ON            VT100 OFF\0"
STRHelpGames:		fcc 	"GAMES                               "
					fcc 	"\0"
STRHelpGamesCmd:	fcc 	"TICTACTOE\0"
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
                    fcc     " > ^ <    HELP available\015\012\0"

;	----------------------------------------------------------------------------------------------------
STRPromptCLI		fcc		"CLI>\0"
STRPromptVT100   	fcc 	"ALIX>\0"
;	----------------------------------------------------------------------------------------------------

STRNewLine			fcc		"\015\012\0"
STRMemCalculated	fcc		"End of memory: $\0"
STRMemSize1			fcc 	"Available: \0"
STRMemSize2			fcc 	" bytes\015\012\0"
STRVersion			fcc		"Alix Version: \0"
STRDiagCartOk		fcc		"DiagCardridge inserted\015\012\0"
STRAutCartOk		fcc		"AutoCardridge inserted\015\012\0"
STRAppCartOk		fcc		"AppCardridge inserted\015\012\0"
STRMemTest			fcc 	"Test running...\015\012\0"
STRList				fcc		"List of applications:\015\012\0"
STRListFailed		fcc		"No application cardridge\015\012\0"
STRCountApp			fcc		"Count: \0"
STRLoading			fcc		"Loading: at $\0"
STRVT100On          fcc 	"ON\0"
STRVT100Off         fcc 	"OFF\0"
;	----------------------------------------------------------------------------------------------------
; 	VT-100 DUMP screen

STRVT100DumpTitle:
                    fcc 	"ALIX-32 MONITOR - DUMP\0"
STRDumpContinuePrompt:
                    fcc 	"SPACE: CONTINUE  Q: QUIT\0"
STRTicRequiresVT100:
                    fcc     "TICTACTOE requires VT100 mode\015\012\0"
STRVT100TicTitle:
                    fcc     "ALIX-32 MONITOR - TIC-TAC-TOE\0"
STRVT100TicInstructions:
                    fcc     "U/L/R/D MOVE  ENTER PLACES X  Q: QUIT\0"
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
STRSorry            fcc		"Sorry ?\015\012\0"
STRSyntErr       	fcc		"Error\015\012\0"
STRHow				fcc		"How ?\015\012\0"
STRWhat				fcc		"What ?\015\012\0"
STRFailed			fcc		"Failed\015\012\0"
;	----------------------------------------------------------------------------------------------------
system_irq			fcc		"IRQ !015\012\0"
system_firq			fcc		"FIRQ !\015\012\0"
system_nmi			fcc		"NMI !\015\012\0"
system_sw1			fcc		"SW1 !\015\012\0"
system_sw2			fcc		"SW2 !\015\012\0"
system_sw3			fcc		"SW3 !\015\012\0"
;	----------------------------------------------------------------------------------------------------
;	Classic terminal mode HELP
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
; Addresse..........Size..........Signal CS.........Peripheral
; 
; $0000 - $7FFF.....32 KB......../CSRAM.............RAM
; $8000 - $BBFF.....15 KB........Not decoded (*)
; $BC00 - $BC0F.....16 bytes...../CSUSB.............UART-1 USB
; $BC10 - $BC1F.....16 bytes...../CSC64.............UART-2 Optionnal
; $BC20 - $BC2F.....16 bytes...../CSPIA.............PIA
; $BC30 - $BC3F.....16 bytes...../CSPTM.............PTM
; $BC40 - $BEFF.....704 bytes....Not decoded
; $BF00 - $BF3F.....64 bytes...../CSFREE0...........Free 0
; $BF40 - $BF7F.....64 bytes...../CSFREE1...........Free 1
; $BF80 - $BFBF.....64 bytes...../CSFREE2...........Free 2
; $BFC0 - $BFFF.....64 bytes...../CSFREE3...........Free 3
; $C000 - $FFFF.....16 KB......../CSROM.............ROM
; 
; (*) Will be partially decoded with a second GAL and a monitor ready to use a part of this space for cardridge.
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
;      | C64    /CSC64        |  UART 6850 2 Optionnal.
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
; ## Extend memory map with cardridge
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
;      |     CARDRIDGE        |  CARD 4Kb added
; 8000 |                      |
; 7FFF +----------------------+
;      |                      |
; 0000 | RAM      /CSRAM      |
;      +----------------------+
; 
; 
