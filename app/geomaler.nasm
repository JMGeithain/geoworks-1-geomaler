; SPDX-License-Identifier: MIT
; GeoMaler 0.6 - Bitmap-Malprogramm fuer GeoWorks Ensemble 1.2 (Kernel 1.28)
; 8086, NASM, SDK pcgeos-1-sdk-v2 (ensemble12). Idee nach dem Symbol-Editor:
; links Palette und Werkzeuge, rechts die vergroesserte Leinwand (Lupe) und
; daneben das Bild in Originalgroesse.
;
; Bild: bis 64000 Punkte, 1 Byte je Punkt, 256er-Palette (wie PCX 8 Bit).
; Anzeige: 64K-/TrueColor-Treiber -> 24-Bit-Bitmap je Zeile (Typ 03h),
;          sonst Rechtecke mit RGB-Farbe (der Kernel rundet auf 16 Farben).
; Datei: PCX 8 Bit, 1 Ebene, RLE, Palette am Ende.
%include "ensemble12.inc"
%define PROCESS_CLASS 0x40
; Own Vis class (subclass of VisContentClass, UI export A3h, as KIDSDRAW and
; GWTEST): postbuild.pl places its class record at DGROUP 0x100 from the
; table "G1VISCLS", exports it as entry 0 and puts the object (chunk 22h)
; into resource 11. The view sends mouse, keys and drawing to this object;
; it takes the mouse while a button is held (UI export 213 / 204).
%define VIS_CLASS 0x100
%define VIS_RES   11
%define VIS_CHUNK 0x22
%define V_ODS     0x9A      ; object block segment of the current Vis message
%define V_OSI     0x9C      ; its chunk
%define V_GRAB    0x9E      ; 1 = we hold the mouse grab

; ---- DGROUP: method table 0x52..0x99 (at most 12 methods), Vis 0x9A..0x9F, variables 0xB2..0xFF ----
%define V_WIN     0xB2      ; 1 = the object has been drawn once (window open)
%define V_INIT    0xB4
%define V_LSEG    0xB6      ; state block (paths, palette, buffers)
%define V_LHAN    0xB8
%define V_ISEG    0xBA      ; image block
%define V_IHAN    0xBC
%define V_USEG    0xBE      ; undo block (same size)
%define V_UHAN    0xC0
%define V_W       0xC2      ; image size
%define V_H       0xC4
%define V_ZOOM    0xC6      ; magnification in eighths: 8 = 1x, 12 = 1.5x .. 256 = 32x
%define V_SX      0xC8      ; first shown image column / row
%define V_SY      0xCA
%define V_VW      0xCC      ; window size in pixels
%define V_VH      0xCE
%define V_MODE    0xD0      ; 0 paint, 1 file list, 2 name entry, 4 info, 5 save question
%define V_TOOL    0xD2      ; T_PEN .. T_PIP
%define V_COL     0xD4      ; current colour index
%define V_DOWN    0xD6      ; 1 while painting with the pen
%define V_LX      0xD8      ; last painted image point
%define V_LY      0xDA
%define V_TC      0xDC      ; 1 = true colour driver
%define V_DIRTY   0xDE
%define V_DISK    0xE0
%define V_LSEL    0xE2
%define V_LTOP    0xE4
%define V_NROW    0xE6
%define V_NENT    0xE8
%define V_ALB     0xEA      ; copy of the launch block (document), 0 = none
%define V_HASNAME 0xEC      ; L_FULL names the current picture
%define V_MSG     0xEE      ; 1 = status bar shows L_MSG
%define V_UNDO    0xF0      ; undo block holds the previous picture
%define V_OX      0xF2      ; window origin (document coordinates)
%define V_OY      0xF4
%define V_BG      0xF6      ; background colour (eraser)
%define V_ACT     0xF8      ; active colour field: 0 painting colour, 1 background
%define V_TMP     0xFA
%define V_TMP2    0xFC
%define V_TMP3    0xFE

; ---- state block ----
%define L_CUR     0         ; current path
%define L_DIR     128       ; list folder
%define L_FULL    256       ; full path of the picture
%define L_MSG     384       ; 96 bytes message
%define L_STAT    480       ; 160 bytes status / scratch text
%define L_NAME    640       ; 16 bytes name entry
%define L_PAL     656       ; 768 bytes palette r,g,b
%define L_NPAL    1424      ; 768 bytes palette read from a file
%define L_ENT     2192      ; FileEnum entries
%define ENT_SIZE  22
%define ENT_NAME  9
%define MAX_ENT   120
%define L_NAMES   (L_ENT+ENT_SIZE*MAX_ENT+16)
%define NAME_SZ   16
%define NAME_TY   15        ; 0 = picture, 1 = folder, 2 = parent
%define MAX_ROW   100
%define L_VARS    (L_NAMES+NAME_SZ*MAX_ROW+16)
%define L_PASS    (L_VARS+0)    ; byte
%define L_DIRSET  (L_VARS+1)    ; byte
%define L_SKIP    (L_VARS+2)
%define L_NC      (L_VARS+4)    ; shown columns / rows of the canvas
%define L_NR      (L_VARS+6)
%define L_PVX     (L_VARS+8)    ; preview left, width, height (0 = none)
%define L_PW      (L_VARS+10)
%define L_PH      (L_VARS+12)
%define L_POX     (L_VARS+14)
%define L_POY     (L_VARS+16)
%define L_FH      (L_VARS+18)   ; file handle while loading / saving
%define L_IOP     (L_VARS+20)
%define L_IOL     (L_VARS+22)
%define L_ERR     (L_VARS+24)
%define L_HASPAL  (L_VARS+26)
%define D_X0      (L_VARS+30)   ; parameters of draw_image
%define D_Y0      (L_VARS+32)
%define D_Z       (L_VARS+34)
%define D_SX      (L_VARS+36)
%define D_SY      (L_VARS+38)
%define D_NC      (L_VARS+40)
%define D_NR      (L_VARS+42)
%define D_W       (L_VARS+44)
%define D_TC      (L_VARS+46)
%define D_GS      (L_VARS+48)
%define D_ISEG    (L_VARS+50)
%define D_Y       (L_VARS+52)
%define D_XC      (L_VARS+54)
%define D_BX      (L_VARS+56)   ; column / row that lies at D_X0 / D_Y0
%define D_BY      (L_VARS+58)
%define D_XP      (L_VARS+178)  ; draw_image: x of the first column, fraction
%define D_XF      (L_VARS+180)
%define D_YP      (L_VARS+182)
%define D_YF      (L_VARS+184)
%define D_H       (L_VARS+186)
%define D_XFR     (L_VARS+188)
%define F_W       (L_VARS+60)   ; flood fill
%define F_H       (L_VARS+62)
%define F_T       (L_VARS+64)   ; byte: target colour
%define F_C       (L_VARS+65)   ; byte: new colour
%define F_ROW     (L_VARS+66)
%define F_XL      (L_VARS+68)
%define F_XR      (L_VARS+70)
%define F_Y       (L_VARS+72)
%define G_X       (L_VARS+74)   ; grid cells in span_screen
%define G_N       (L_VARS+76)
%define G_Y       (L_VARS+78)
%define G_Y1      (L_VARS+190)
%define P_W       (L_VARS+80)   ; PCX
%define P_H       (L_VARS+82)
%define P_BPL     (L_VARS+84)
%define P_ROW     (L_VARS+86)
%define L_GRID    (L_VARS+88)   ; 1 = fine grid at magnification 4 and more
%define L_FIT     (L_VARS+90)   ; 1 = magnification follows the window size
%define L_LVW     (L_VARS+92)   ; window size of the last fit
%define L_LVH     (L_VARS+94)
%define L_PLOT    (L_VARS+96)   ; 0 picture + screen, 1 screen only
%define L_BRUSH   (L_VARS+98)   ; 1 or 3 (eraser)
%define L_DCOL    (L_VARS+100)  ; colour written into the picture
%define L_SHX     (L_VARS+102)  ; shape start / end (image)
%define L_SHY     (L_VARS+104)
%define L_SHEX    (L_VARS+106)
%define L_SHEY    (L_VARS+108)
%define L_PBV     (L_VARS+110)  ; preview box valid, box x0,y0,x1,y1
%define L_PB0     (L_VARS+112)
%define L_PB1     (L_VARS+114)
%define L_PB2     (L_VARS+116)
%define L_PB3     (L_VARS+118)
%define L_HX      (L_VARS+120)  ; hand: mouse and scroll position at the start
%define L_HY      (L_VARS+122)
%define L_HSX     (L_VARS+124)
%define L_HSY     (L_VARS+126)
%define S_X0      (L_VARS+128)  ; shape_draw
%define S_Y0      (L_VARS+130)
%define S_X1      (L_VARS+132)
%define S_Y1      (L_VARS+134)
%define S_KIND    (L_VARS+136)
%define S_FILL    (L_VARS+138)
%define S_C2      (L_VARS+140)
%define S_A2      (L_VARS+142)
%define S_B2      (L_VARS+144)
%define S_Y       (L_VARS+146)
%define S_N       (L_VARS+148)
%define H_BTN     (L_VARS+150)  ; top of the button row (save question)
%define L_LCLK    (L_VARS+152)  ; file list: row+1 of the last click (double click)
%define L_LTIM    (L_VARS+154)  ; file list: BIOS tick of the last click
%define DCLK_T    9             ; double click: at most 9 ticks (about 0.5 s)
%define L_PEND    (L_VARS+160)  ; action waiting for the save question: 1 new, 2 open
%define L_PSIZE   (L_VARS+162)  ; brush size index pen / line, eraser
%define L_ESIZE   (L_VARS+164)
%define L_HOVV    (L_VARS+166)  ; point under the mouse is marked
%define L_HOVX    (L_VARS+168)
%define L_HOVY    (L_VARS+170)
%define L_ASKX    (L_VARS+172)  ; save question box left / top
%define L_ASKY    (L_VARS+174)
%define L_NFRESH  (L_VARS+176)  ; name entry: suggestion not touched yet
%define L_ROW     (L_VARS+192)  ; one bitmap row: 6 + 3*2048 bytes
%define ROW_SIZE  6200
%define L_IO      (L_ROW+ROW_SIZE)
%define IO_SIZE   4096
%define L_FSTK    (L_IO+IO_SIZE+16)
%define FSTK_SIZE 8000
%define L_SPL     (L_FSTK+FSTK_SIZE)  ; shape spans, 1024 rows
%define L_SPR     (L_SPL+2048)
%define L_SIZE    (L_SPR+2048)

%define IMG_MAX   64000
%define NEW_W     320
%define NEW_H     200
%define MAX_ROWPX 2040      ; widest drawn row (row buffer)

; ---- layout ----
%define BAR_H     18
%define TB_X      6         ; toolbar (like the Symbol-Editor)
%define TB_Y      (BAR_H+8)
%define TB_W      26
%define TB_H      24
%define PX        40        ; palette
%define PY        (BAR_H+8)
%define CELL      8
%define SW_Y      (PY+16*CELL+8)  ; colour fields
%define SW_W      60
%define SW_H      20
%define HINT_Y    (SW_Y+SW_H+40)
%define SIZE_Y    (HINT_Y+66)     ; brush sizes
%define SIZE_B    20
%define NSIZE     5
%define GRID_COL  7         ; fine grid: light grey, cells of 3 pixels and more
%define GRID_MIN  24
%define PANEL_W   (PX+16*CELL+8)
%define CX0       (PANEL_W+8)   ; canvas
%define CY0       (BAR_H+8)
%define T_PEN     0
%define T_LINE    1
%define T_ELL     2
%define T_ELLF    3
%define T_RECT    4
%define T_RECTF   5
%define T_FILL    6
%define T_ERASE   7
%define T_HAND    8
%define T_PIP     9
%define NTOOL     10
%define ROW_H     16        ; file list
%define LIST_Y    (BAR_H+52)
%define MRF_PROCESSED 0x8000

; copy of AppLaunchBlock bytes 0x9F..0x17E (as built by GeoManager 1.2)
%define ALB_FROM  0x9f
%define ALB_LEN   0xe0
%define S_DISK    0
%define S_PATH    2
%define S_NAME    0x6a
%define S_HAN     0xfe

G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0c00, menu_new
G1_METHOD 0x0c01, menu_open
G1_METHOD 0x0c02, menu_save
G1_METHOD 0x0c03, menu_saveas
G1_METHOD 0x0c05, menu_info
G1_METHOD 0x0c06, menu_grid
G1_METHOD 0x0c07, menu_fit
G1_METHOD 0x0c08, menu_undo

; ======================================================================
; lifecycle
; ======================================================================
app_open:
 push es
 pop ds
 call grab_alb
 mov di,PROCESS_CLASS
 KCALL 489                        ; ObjCallSuperNoLock
 ; start here, in the process thread with a short call chain (not inside
 ; MSG_VIS_DRAW, which arrives deeply nested); the real window size
 ; follows with the first MSG_VIS_DRAW
 push es
 pop ds
 cmp word [V_INIT],0
 jne .r
 mov word [V_VW],640
 mov word [V_VH],440
 call startup
.r:
 retf

app_close:
 push es
 pop ds
 call rescue_save
 call shutdown
 xor cx,cx
 retf

; DX = AppLaunchBlock handle: keep the document part
grab_alb:
 push ax
 push bx
 push cx
 push dx
 push si
 push di
 push es
 push ds
 or dx,dx
 jz .r
 test dl,0x0f
 jnz .r
 cmp word [V_ALB],0
 jne .r
 mov bx,dx
 KCALL 5                          ; MemLock
 jc .r
 push bx
 push ax
 mov ax,0x100
 mov cx,0xc000
 KCALL 0                          ; MemAlloc (zeroed, locked)
 pop si
 jc .un
 mov [V_ALB],ax
 mov es,ax
 mov [es:S_HAN],bx
 mov ds,si
 mov si,ALB_FROM
 xor di,di
 mov cx,ALB_LEN
 rep movsb
.un:
 pop bx
 KCALL 6                          ; MemUnlock
.r:
 pop ds
 pop es
 pop di
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; ======================================================================
; drawing
; ======================================================================
; ======================================================================
; the Vis class: message table read by postbuild.pl
; ======================================================================
vis_class_table:
 db 'G1VISCLS'
 dw 7
 dw 0x2071, 0x00c3, 0x00cb, 0x00c4, 0x007a, 0x007b, 0x0049
 dw vis_draw, start_select, drag_select, end_select, mouse_ptr, kbd_char, vis_exposed

; Vis messages arrive with *DS:SI = our object, ES:DI = our class
; (ES = DGROUP). Remember the object, then work with DS = DGROUP.
%macro VIS_ENTER 0
 mov [es:V_ODS],ds
 mov [es:V_OSI],si
 push es
 pop ds
%endmacro

; back to the caller with *DS:SI = our object again: the kernel unlocks
; the object block through DS after the method (AX = return value)
vis_ret:
 mov si,[V_OSI]
 mov ds,[V_ODS]
 retf

; pass the message in AX to VisContentClass (DS = DGROUP, CX/DX/BP kept)
vis_super:
 push ds
 pop es
 mov si,[V_OSI]
 mov ds,[V_ODS]
 mov di,VIS_CLASS
 KCALL 489                        ; ObjCallSuperNoLock
 retf

; MSG_META_EXPOSED (49h): VisContentClass makes the gstate and sends
; MSG_VIS_DRAW to us
vis_exposed:
 mov word [es:V_WIN],1
 VIS_ENTER
 mov ax,0x0049
 jmp vis_super

; MSG_VIS_DRAW (2071h): BP = gstate (VisContentClass did the update)
vis_draw:
 VIS_ENTER
 push bp
 mov word [V_WIN],1
 mov di,bp
 call get_bounds
 cmp word [V_LSEG],0
 je .p
 call check_fit                   ; window size changed: new magnification
.p:
 call paint
 pop bp
 jmp vis_ret

; UI export 213 / 204 on our object, as KIDSDRAW calls them in its
; START_SELECT and END_SELECT: take and give back the mouse
grab_mouse:
 cmp word [V_GRAB],0
 jne .r
 mov word [V_GRAB],1
 push ds
 push si
 mov si,[V_OSI]
 mov ds,[V_ODS]
 LC 0,213
 pop si
 pop ds
.r:
 ret
release_mouse:
 cmp word [V_GRAB],0
 je .r
 mov word [V_GRAB],0
 push ds
 push si
 mov si,[V_OSI]
 mov ds,[V_ODS]
 LC 0,204
 pop si
 pop ds
.r:
 ret

repaint:
 call begin_direct
 jc .no
 call paint
 call end_direct
.no:
 ret

; gstate for drawing outside MSG_VIS_DRAW -> DI, CF = no window
begin_direct:
 cmp word [V_WIN],0
 je .no
 cmp word [V_INIT],0
 je .no
 push si
 push bp
 mov bx,VIS_RES
 KCALL 150                        ; GeodeGetResourceHandle
 mov si,VIS_CHUNK
 mov ax,0x2063                    ; MSG_VIS_VUP_CREATE_GSTATE -> BP
 mov di,0x8080                    ; call (as KIDSDRAW)
 KCALL 169                        ; ObjMessage
 mov di,bp
 pop bp
 pop si
 or di,di
 jz .no
 call get_bounds
 call calc_layout
 clc
 ret
.no:
 stc
 ret
end_direct:
 KCALL 212
 ret

; DI = gstate: window origin and size, origin -> 0,0
get_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
 mov [V_OX],ax
 mov [V_OY],bx
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                        ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [V_VW],cx
 mov [V_VH],dx
 ret

; canvas columns / rows that fit, scroll limits, preview place
calc_layout:
 cmp word [V_LSEG],0
 jne .go
 ret
.go:
 push es
 mov es,[V_LSEG]
 ; columns
 mov ax,[V_VW]
 sub ax,CX0+8
 jg .w1
 xor ax,ax
.w1:
 cmp ax,MAX_ROWPX
 jbe .w2
 mov ax,MAX_ROWPX
.w2:
 mov cx,8
 mul cx
 div word [V_ZOOM]                ; columns that fit
 mov bx,[V_W]
 sub bx,ax                        ; largest start column
 jge .w3
 xor bx,bx
.w3:
 cmp [V_SX],bx
 jle .w4
 mov [V_SX],bx
.w4:
 cmp word [V_SX],0
 jge .w5
 mov word [V_SX],0
.w5:
 mov bx,[V_W]
 sub bx,[V_SX]
 cmp ax,bx
 jbe .w6
 mov ax,bx
.w6:
 mov [es:L_NC],ax
 ; rows
 mov ax,[V_VH]
 sub ax,CY0+8
 jg .h1
 xor ax,ax
.h1:
 mov cx,8
 mul cx
 div word [V_ZOOM]
 mov bx,[V_H]
 sub bx,ax
 jge .h3
 xor bx,bx
.h3:
 cmp [V_SY],bx
 jle .h4
 mov [V_SY],bx
.h4:
 cmp word [V_SY],0
 jge .h5
 mov word [V_SY],0
.h5:
 mov bx,[V_H]
 sub bx,[V_SY]
 cmp ax,bx
 jbe .h6
 mov ax,bx
.h6:
 mov [es:L_NR],ax
 ; preview (original size) right of the canvas, only when magnified
 mov word [es:L_PW],0
 mov word [es:L_PH],0
 cmp word [V_ZOOM],16              ; only from 2x
 jb .done
 mov ax,[es:L_NC]
 mul word [V_ZOOM]
 call sar3
 add ax,CX0+16
 mov [es:L_PVX],ax
 mov bx,[V_VW]
 sub bx,ax
 sub bx,8
 jle .done
 cmp bx,[V_W]
 jbe .p1
 mov bx,[V_W]
.p1:
 mov [es:L_PW],bx
 mov bx,[V_VH]
 sub bx,CY0+8
 jle .nopv
 cmp bx,[V_H]
 jbe .p2
 mov bx,[V_H]
.p2:
 mov [es:L_PH],bx
 jmp .done
.nopv:
 mov word [es:L_PW],0
.done:
 pop es
 ret

; DI = gstate, DS = dgroup
paint:
 cmp word [V_INIT],0
 jne .ok
 mov al,7
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,[V_VW]
 mov dx,[V_VH]
 jmp fill
.ok:
 mov es,[V_LSEG]
 mov word [es:L_HOVV],0
 call calc_layout
 mov al,7
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,[V_VW]
 mov dx,[V_VH]
 call fill
 call set_font
 mov ax,[V_MODE]
 or ax,ax
 jnz .other
 call draw_panel
 call draw_canvas
 jmp .bar
.other:
 cmp ax,1
 jne .o2
 call paint_list
 jmp .bar
.o2:
 cmp ax,2
 jne .o3
 call paint_name
 jmp .bar
.o3:
 cmp ax,5
 jne .o35
 call draw_panel
 call draw_canvas
 call paint_ask
 jmp .bar
.o35:
 call paint_text
.bar:
 call draw_status
 ret

; ---- small drawing helpers (DI = gstate, DS = dgroup) ----
set_area:                         ; AL = palette index of the system colours
 push di
 xor ah,ah
 KCALL 355                        ; GrSetAreaColor
 pop di
 ret
set_tcol:
 push di
 xor ah,ah
 KCALL 359                        ; GrSetTextColor
 pop di
 ret
set_line:
 push di
 xor ah,ah
 KCALL 346                        ; GrSetLineColor
 pop di
 ret
; AL = picture colour index -> area colour as RGB
set_pal_area:
 push ds
 mov ds,[V_LSEG]
 call pal_ds
 pop ds
 mov ah,0x80
 push di
 KCALL 355
 pop di
 ret
; DS = state block: AL index -> AL red, BL green, BH blue
pal_ds:
 push si
 xor ah,ah
 mov si,ax
 shl si,1
 add si,ax
 mov al,[si+L_PAL]
 mov bx,[si+L_PAL+1]
 pop si
 ret
fill:                             ; AX,BX,CX,DX = left,top,right,bottom
 push di
 KCALL 336                        ; GrFillRect
 pop di
 ret
frame:
 push di
 KCALL 316                        ; GrDrawRect
 pop di
 ret
set_font:
 push di
 mov cx,0x1200                    ; URW Sans 10
 mov dx,10
 xor ah,ah
 KCALL 366
 pop di
 push di
 mov ax,0xff00
 KCALL 362                        ; plain style
 pop di
 ret
text_ds:                          ; DS:SI NUL terminated at AX,BX
 push di
 push si
 xor cx,cx
 KCALL 330                        ; GrDrawText
 pop si
 pop di
 ret
text_cs:
 push ds
 push cs
 pop ds
 call text_ds
 pop ds
 ret
text_l:                           ; string in the state block
 push ds
 mov ds,[V_LSEG]
 call text_ds
 pop ds
 ret

; copy NUL string CS:SI -> ES:DI (without NUL)
copy_cs:
 mov al,[cs:si]
 or al,al
 jz .d
 mov [es:di],al
 inc si
 inc di
 jmp copy_cs
.d:
 ret

; AX unsigned -> decimal at ES:DI
put_num:
 push bx
 push cx
 push dx
 mov cx,10
 xor bx,bx
.div:
 xor dx,dx
 div cx
 push dx
 inc bx
 or ax,ax
 jnz .div
.out:
 pop ax
 add al,'0'
 mov [es:di],al
 inc di
 dec bx
 jnz .out
 pop dx
 pop cx
 pop bx
 ret

put_hex:                          ; AL -> two hex digits at ES:DI
 push ax
 push cx
 mov ah,al
 mov cl,4
 shr al,cl
 call .dig
 mov al,ah
 and al,15
 call .dig
 pop cx
 pop ax
 ret
.dig:
 add al,'0'
 cmp al,'9'
 jbe .o
 add al,7
.o:
 mov [es:di],al
 inc di
 ret

; ----------------------------------------------------------------------
; canvas and preview
; ----------------------------------------------------------------------
draw_canvas:
 mov es,[V_LSEG]
 cmp word [es:L_NC],0
 je .r
 cmp word [es:L_NR],0
 je .r
 ; black frame
 xor al,al
 call set_line
 mov es,[V_LSEG]
 mov ax,[V_SX]
 add ax,[es:L_NC]
 call x_of
 mov cx,ax
 mov es,[V_LSEG]
 mov ax,[V_SY]
 add ax,[es:L_NR]
 call y_of
 mov dx,ax
 mov ax,CX0-1
 mov bx,CY0-1
 call frame
 mov es,[V_LSEG]
 mov word [es:D_X0],CX0
 mov word [es:D_Y0],CY0
 mov ax,[V_ZOOM]
 mov [es:D_Z],ax
 mov ax,[V_SX]
 mov [es:D_SX],ax
 mov [es:D_BX],ax
 mov ax,[V_SY]
 mov [es:D_SY],ax
 mov [es:D_BY],ax
 mov ax,[es:L_NC]
 mov [es:D_NC],ax
 mov ax,[es:L_NR]
 mov [es:D_NR],ax
 call draw_image
 ; preview in original size
 mov es,[V_LSEG]
 cmp word [es:L_PW],0
 je .r
 cmp word [es:L_PH],0
 je .r
 xor al,al
 call set_line
 mov es,[V_LSEG]
 mov ax,[es:L_PVX]
 dec ax
 mov bx,CY0-1
 mov cx,[es:L_PVX]
 add cx,[es:L_PW]
 mov dx,CY0
 add dx,[es:L_PH]
 call frame
 mov es,[V_LSEG]
 mov ax,[es:L_PVX]
 mov [es:D_X0],ax
 mov word [es:D_Y0],CY0
 mov word [es:D_Z],8
 xor ax,ax
 mov [es:D_SX],ax
 mov [es:D_SY],ax
 mov [es:D_BX],ax
 mov [es:D_BY],ax
 mov ax,[es:L_PW]
 mov [es:D_NC],ax
 mov ax,[es:L_PH]
 mov [es:D_NR],ax
 call draw_image
.r:
 ret

; ---- magnification in eighths ----
; DX:AX >> 3 (signed) -> AX
sar3:
 sar dx,1
 rcr ax,1
 sar dx,1
 rcr ax,1
 sar dx,1
 rcr ax,1
 ret
; image column AX -> window x of its left edge on the canvas
x_of:
 push dx
 sub ax,[V_SX]
 imul word [V_ZOOM]
 call sar3
 add ax,CX0
 pop dx
 ret
; image row AX -> window y of its top edge on the canvas
y_of:
 push dx
 sub ax,[V_SY]
 imul word [V_ZOOM]
 call sar3
 add ax,CY0
 pop dx
 ret
; same with the draw_image parameters (ES = state block)
dpos_x:
 push dx
 sub ax,[es:D_BX]
 imul word [es:D_Z]
 call sar3
 add ax,[es:D_X0]
 pop dx
 ret
dpos_y:
 push dx
 sub ax,[es:D_BY]
 imul word [es:D_Z]
 call sar3
 add ax,[es:D_Y0]
 pop dx
 ret

; draw D_NR rows of D_NC pixels from image (D_SX,D_SY). Column c lies at
; D_X0 + (c - D_BX) * D_Z / 8 (rows likewise): cells 1 or more pixels wide,
; for whole and in-between magnifications. DI = gstate, DS = dgroup (kept).
draw_image:
 push bp
 mov es,[V_LSEG]
 mov ax,[V_W]
 mov [es:D_W],ax
 mov ax,[V_TC]
 mov [es:D_TC],ax
 mov [es:D_GS],di
 mov ax,[V_ISEG]
 mov [es:D_ISEG],ax
 mov ax,[es:D_SX]
 sub ax,[es:D_BX]
 imul word [es:D_Z]
 mov bx,ax
 and bx,7
 mov [es:D_XF],bx
 call sar3
 add ax,[es:D_X0]
 mov [es:D_XP],ax
 mov ax,[es:D_SY]
 sub ax,[es:D_BY]
 imul word [es:D_Z]
 mov bx,ax
 and bx,7
 mov [es:D_YF],bx
 call sar3
 add ax,[es:D_Y0]
 mov [es:D_YP],ax
 push ds
 xor bp,bp
.row:
 cmp bp,[es:D_NR]
 jb .r1
 jmp .done
.r1:
 mov ax,[es:D_YF]
 add ax,[es:D_Z]
 mov bx,ax
 and bx,7
 mov [es:D_YF],bx
 mov cl,3
 shr ax,cl
 mov [es:D_H],ax
 mov ax,[es:D_YP]
 mov [es:D_Y],ax
 mov ax,[es:D_SY]
 add ax,bp
 mul word [es:D_W]
 add ax,[es:D_SX]
 mov si,ax
 mov ds,[es:D_ISEG]
 cmp word [es:D_TC],0
 jne .tc
 jmp .runs
.tc:
 mov di,L_ROW+6
 mov cx,[es:D_NC]
 mov dx,[es:D_XF]
.px:
 lodsb
 xor ah,ah
 mov bx,ax
 shl bx,1
 add bx,ax
 add bx,L_PAL
 push cx
 mov ax,dx
 add ax,[es:D_Z]
 mov dx,ax
 and dx,7
 mov cl,3
 shr ax,cl
 mov cx,ax
 jcxz .pz
.rep:
 mov al,[es:bx]
 stosb
 mov al,[es:bx+1]
 stosb
 mov al,[es:bx+2]
 stosb
 loop .rep
.pz:
 pop cx
 loop .px
 mov ax,di
 sub ax,L_ROW+6
 xor dx,dx
 mov bx,3
 div bx
 mov [es:L_ROW],ax
 mov word [es:L_ROW+2],1
 mov word [es:L_ROW+4],0x0300
 push es
 pop ds
 mov cx,[D_H]
 mov bx,[D_Y]
.dr:
 push cx
 push bx
 mov si,L_ROW
 mov ax,[D_XP]
 mov di,[D_GS]
 xor cx,cx
 xor dx,dx
 KCALL 326                        ; GrDrawBitmap
 pop bx
 pop cx
 inc bx
 loop .dr
 push ds
 pop es
 jmp .rnext
.runs:
 mov cx,[es:D_NC]
 mov ax,[es:D_XP]
 mov [es:D_XC],ax
 mov ax,[es:D_XF]
 mov [es:D_XFR],ax
.run:
 jcxz .rnext
 lodsb
 mov ah,al
 mov bx,1
.same:
 cmp bx,cx
 jae .rend
 cmp [si],ah
 jne .rend
 inc si
 inc bx
 jmp .same
.rend:
 sub cx,bx
 push cx
 push si
 push ds
 push es
 pop ds
 push bx
 mov al,ah
 call pal_ds
 mov ah,0x80
 mov di,[D_GS]
 KCALL 355                        ; GrSetAreaColor RGB
 pop ax
 mul word [D_Z]
 add ax,[D_XFR]
 adc dx,0
 mov bx,ax
 and bx,7
 mov [D_XFR],bx
 call sar3
 mov cx,[D_XC]
 add cx,ax
 mov ax,[D_XC]
 mov [D_XC],cx
 mov bx,[D_Y]
 mov dx,bx
 add dx,[D_H]
 mov di,[D_GS]
 KCALL 336                        ; GrFillRect
 push ds
 pop es
 pop ds
 pop si
 pop cx
 jmp .run
.rnext:
 mov ax,[es:D_H]
 add [es:D_YP],ax
 inc bp
 jmp .row
.done:
 pop ds
 mov di,[es:D_GS]
 pop bp
 jmp draw_grid

; line from V_LX,V_LY to AX,BX (start point excluded), V_LX/LY follow
line_to:
 push bp
 mov bp,sp
 sub sp,14
 mov [bp-2],ax                    ; x1
 mov [bp-4],bx                    ; y1
 mov cx,ax
 sub cx,[V_LX]
 mov word [bp-10],1               ; sx
 jge .p1
 neg cx
 mov word [bp-10],-1
.p1:
 mov [bp-6],cx                    ; dx
 mov cx,bx
 sub cx,[V_LY]
 mov word [bp-12],1               ; sy
 jge .p2
 neg cx
 mov word [bp-12],-1
.p2:
 neg cx
 mov [bp-8],cx                    ; dy = -|dy|
 mov ax,[bp-6]
 add ax,cx
 mov [bp-14],ax                   ; err
.loop:
 mov ax,[V_LX]
 cmp ax,[bp-2]
 jne .step
 mov ax,[V_LY]
 cmp ax,[bp-4]
 je .end
.step:
 mov dx,[bp-14]
 shl dx,1                         ; e2
 cmp dx,[bp-8]
 jl .nx
 mov ax,[bp-8]
 add [bp-14],ax
 mov ax,[bp-10]
 add [V_LX],ax
.nx:
 cmp dx,[bp-6]
 jg .ny
 mov ax,[bp-6]
 add [bp-14],ax
 mov ax,[bp-12]
 add [V_LY],ax
.ny:
 mov ax,[V_LX]
 mov bx,[V_LY]
 call plot
 jmp .loop
.end:
 mov sp,bp
 pop bp
 ret

; status bar
draw_status:
 mov al,7
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,[V_VW]
 mov dx,BAR_H
 call fill
 mov al,8
 call set_area
 xor ax,ax
 mov bx,BAR_H-1
 mov cx,[V_VW]
 mov dx,BAR_H
 call fill
 xor al,al
 call set_tcol
 cmp word [V_LSEG],0
 jne .go
 ret
.go:
 cmp word [V_MSG],0
 je .build
 mov si,L_MSG
 jmp .show
.build:
 push di
 mov es,[V_LSEG]
 mov di,L_STAT
 call put_name
 cmp word [V_DIRTY],0
 je .nd
 mov al,'*'
 stosb
.nd:
 mov si,s_sp
 call copy_cs
 mov ax,[V_W]
 call put_num
 mov al,'x'
 stosb
 mov ax,[V_H]
 call put_num
 mov si,s_lupe
 call copy_cs
 call put_zoom
 mov si,s_sp
 call copy_cs
 mov si,[V_TOOL]
 shl si,1
 mov si,[cs:tool_name+si]
 call copy_cs
 mov si,s_tc0
 cmp word [V_TC],0
 je .tc
 mov si,s_tc1
.tc:
 call copy_cs
 cmp word [es:L_HOVV],0
 je .nh
 mov si,s_pos
 call copy_cs
 mov ax,[es:L_HOVX]
 call put_num
 mov al,','
 stosb
 mov ax,[es:L_HOVY]
 call put_num
.nh:
 mov byte [es:di],0
 pop di
 mov si,L_STAT
.show:
 mov ax,6
 mov bx,3
 call text_l
 ret

; magnification as "2,3x" at ES:DI
put_zoom:
 mov ax,[V_ZOOM]
 mov cl,3
 shr ax,cl
 call put_num
 mov ax,[V_ZOOM]
 and ax,7
 jz .zw
 mov cx,10
 mul cx
 add ax,4
 mov cl,3
 shr ax,cl
 mov ah,al
 mov al,','
 stosb
 mov al,ah
 add al,'0'
 stosb
.zw:
 mov al,'x'
 stosb
 ret

; current picture name (last part of L_FULL) or "Unbenannt" at ES:DI
put_name:
 cmp word [V_HASNAME],0
 jne .n
 mov si,s_unnamed
 jmp copy_cs
.n:
 push ds
 mov ds,[V_LSEG]
 mov si,L_FULL
 mov bx,si
.f:
 lodsb
 or al,al
 jz .e
 cmp al,'\'
 jne .f
 mov bx,si
 jmp .f
.e:
 mov si,bx
.c:
 lodsb
 or al,al
 jz .d
 stosb
 jmp .c
.d:
 pop ds
 ret

s_sp:      db '   ',0
s_lupe:    db '   Lupe ',0
s_tc0:     db '   16 Farben',0
s_tc1:     db '   Echtfarben',0
s_unnamed: db 'Unbenannt',0
s_pos:     db '      Punkt ',0

; ======================================================================
; mouse
; ======================================================================
; window -> image coordinates: CX,DX -> AX,BX (rounded down)
to_image:
 mov ax,cx
 sub ax,CX0
 call div_z
 add ax,[V_SX]
 push ax
 mov ax,dx
 sub ax,CY0
 call div_z
 add ax,[V_SY]
 mov bx,ax
 pop ax
 ret
; window offset AX -> cell c with x_of(c) <= AX < x_of(c+1): floor((8 AX + 7) / Z)
div_z:
 push cx
 push dx
 mov cl,3
 sal ax,cl
 add ax,7
 cwd
 idiv word [V_ZOOM]
 or dx,dx
 jz .d
 jns .d
 dec ax
.d:
 pop dx
 pop cx
 ret
; distance in window pixels AX -> image pixels (hand), 8 AX / Z
hand_div:
 push cx
 push dx
 mov cl,3
 sal ax,cl
 cwd
 idiv word [V_ZOOM]
 pop dx
 pop cx
 ret

; MSG_META_START_SELECT: CX,DX = position (document)
start_select:
 VIS_ENTER
 cmp word [V_INIT],0
 jne .go
 jmp .done
.go:
 sub cx,[V_OX]
 sub dx,[V_OY]
 call clear_msg
 mov ax,[V_MODE]
 or ax,ax
 jz .paintmode
 cmp ax,1
 jne .nl
 jmp .list
.nl:
 cmp ax,5
 jne .ni
 call ask_click
 jmp .done
.ni:
 cmp ax,2
 jne .back
 jmp .done
.back:
 mov word [V_MODE],0              ; info: back
 call repaint
 jmp .done
.paintmode:
 cmp dx,BAR_H
 jge .p1
 jmp .done
.p1:
 push cx
 push dx
 call hover_off
 pop dx
 pop cx
 cmp cx,PANEL_W
 jge .canvas
 call panel_click
 jmp .done
 ; ---- canvas ----
.canvas:
 mov es,[V_LSEG]
 cmp word [V_TOOL],T_HAND
 jne .nohand
 mov [es:L_HX],cx
 mov [es:L_HY],dx
 mov ax,[V_SX]
 mov [es:L_HSX],ax
 mov ax,[V_SY]
 mov [es:L_HSY],ax
 mov word [V_DOWN],1
 call grab_mouse
 jmp .done
.nohand:
 call to_image
 mov cx,ax
 sub cx,[V_SX]
 jl .done
 cmp cx,[es:L_NC]
 jge .done
 mov cx,bx
 sub cx,[V_SY]
 jl .done
 cmp cx,[es:L_NR]
 jge .done
 mov si,[V_TOOL]
 cmp si,T_PIP
 jne .np
 jmp .pipette
.np:
 cmp si,T_FILL
 jne .nf
 jmp .fill
.nf:
 push ax
 push bx
 call save_undo
 pop bx
 pop ax
 mov word [V_DOWN],1
 call grab_mouse                  ; every movement and the release reach us
 call is_shape_keep
 jne .pen
 ; line, ellipse, rectangle: rubber band from here
 mov es,[V_LSEG]
 mov [es:L_SHX],ax
 mov [es:L_SHY],bx
 mov [es:L_SHEX],ax
 mov [es:L_SHEY],bx
 mov word [es:L_PBV],0
 call begin_direct
 jc .done
 call shape_preview
 call end_direct
 jmp .done
.pen:
 mov [V_LX],ax
 mov [V_LY],bx
 push ax
 push bx
 call begin_direct
 pop bx
 pop ax
 jc .done
 call pen_colour
 call plot
 call end_direct
 jmp .done
.fill:
 push ax
 push bx
 call save_undo
 pop bx
 pop ax
 call flood
 call repaint
 jmp .done
.pipette:
 xchg ax,bx                       ; offset = y*W + x
 mul word [V_W]
 add ax,bx
 mov si,ax
 mov es,[V_ISEG]
 mov al,[es:si]
 xor ah,ah
 call act_var
 mov [bx],ax
 mov word [V_TOOL],T_PEN          ; back to the pen
 call refresh_ui
 jmp .done
 ; ---- file list: click opens ----
.list:
 cmp dx,LIST_Y
 jl .done
 mov ax,dx
 sub ax,LIST_Y
 xor dx,dx
 mov cx,ROW_H
 div cx
 add ax,[V_LTOP]
 cmp ax,[V_NROW]
 jae .done
 ; a single click only selects (one can move around in the list),
 ; a double click (second click on the same row within DCLK_T BIOS
 ; ticks) opens it
 call bios_ticks
 mov es,[V_LSEG]
 mov bx,ax
 inc bx
 xchg dx,[es:L_LTIM]
 cmp ax,[V_LSEL]
 jne .sel
 cmp bx,[es:L_LCLK]
 jne .sel
 neg dx
 add dx,[es:L_LTIM]
 cmp dx,DCLK_T
 ja .sel
 mov word [es:L_LCLK],0
 call open_selected
 call repaint
 jmp .done
.sel:
 mov [es:L_LCLK],bx
 mov [V_LSEL],ax
 call repaint
.done:
 mov ax,MRF_PROCESSED
 jmp vis_ret

; BIOS timer ticks (0040:006C, 18.2 per second) -> DX; keeps the rest
bios_ticks:
 push es
 xor dx,dx
 mov es,dx
 mov dx,[es:0x046c]
 pop es
 ret

; pen: painting colour, 1 pixel; eraser: background colour, 3 x 3
pen_colour:
 push ax
 push bx
 mov es,[V_LSEG]
 mov word [es:L_PLOT],0
 call brush_size
 mov [es:L_BRUSH],ax
 mov al,[V_COL]
 cmp word [V_TOOL],T_ERASE
 jne .c
 mov al,[V_BG]
.c:
 call set_dcol
 pop bx
 pop ax
 ret

; MSG_META_DRAG_SELECT (CBh): moving with the button held; PTR draws
drag_select:
 VIS_ENTER
 mov ax,MRF_PROCESSED
 jmp vis_ret

; MSG_META_END_SELECT: button released
end_select:
 VIS_ENTER
 call finish_drag
 mov ax,MRF_PROCESSED
 jmp vis_ret

; end of painting / dragging (END_SELECT, or PTR without button)
finish_drag:
 call release_mouse
 cmp word [V_DOWN],0
 je .r
 mov word [V_DOWN],0
 cmp word [V_MODE],0
 jne .r
 call is_shape
 jne .bar
 ; draw the shape into the picture
 call begin_direct
 jc .r
 call restore_prev
 mov es,[V_LSEG]
 mov word [es:L_PLOT],0
 mov al,[V_COL]
 call set_dcol
 call draw_tool_shape
 call set_font
 call draw_status
 call end_direct
 ret
.bar:
 call refresh_bar
.r:
 ret

; 7Ah = MSG_META_PTR (confirmed in GeoWorks 1.28)
mouse_ptr:
 VIS_ENTER
 cmp word [V_INIT],0
 je .super
 cmp word [V_DOWN],0
 je .up
 test bp,0x803c                   ; button still held? (8104h left down)
 jnz .down
 call finish_drag                 ; released without END_SELECT
.up:
 cmp word [V_MODE],0
 jne .super
 push cx
 push dx
 sub cx,[V_OX]
 sub dx,[V_OY]
 call hover_move
 pop dx
 pop cx
 jmp .super
.down:
 cmp word [V_MODE],0
 jne .super
 sub cx,[V_OX]
 sub dx,[V_OY]
 cmp word [V_TOOL],T_HAND
 jne .nohand
 ; hand: move the shown part with the mouse
 mov es,[V_LSEG]
 mov ax,cx
 sub ax,[es:L_HX]
 call hand_div
 neg ax
 add ax,[es:L_HSX]
 mov bx,dx
 push ax
 mov ax,bx
 sub ax,[es:L_HY]
 call hand_div
 neg ax
 add ax,[es:L_HSY]
 mov bx,ax
 pop ax
 cmp ax,[V_SX]
 jne .move
 cmp bx,[V_SY]
 je .ok
.move:
 mov [V_SX],ax
 mov [V_SY],bx
 call repaint
 jmp .ok
.nohand:
 call to_image
 call is_shape_keep
 jne .pen
 call clamp_xy
 mov es,[V_LSEG]
 cmp ax,[es:L_SHEX]
 jne .sh
 cmp bx,[es:L_SHEY]
 je .ok
.sh:
 mov [es:L_SHEX],ax
 mov [es:L_SHEY],bx
 call begin_direct
 jc .ok
 call shape_preview
 call end_direct
 jmp .ok
.pen:
 cmp ax,[V_LX]
 jne .draw
 cmp bx,[V_LY]
 je .ok
.draw:
 push ax
 push bx
 call begin_direct
 pop bx
 pop ax
 jc .ok
 call pen_colour
 call line_to
 call end_direct
.ok:
 mov ax,0x8800                    ; as KIDSDRAW answers MSG_META_PTR
 jmp vis_ret
.super:
 mov ax,0x007a
 jmp vis_super

; is_shape without touching AX
is_shape_keep:
 push ax
 call is_shape
 pop ax
 ret

; panel and status bar again
refresh_ui:
 call begin_direct
 jc .r
 call set_font
 call draw_panel
 call draw_status
 call end_direct
.r:
 ret
refresh_bar:
 call begin_direct
 jc .r
 call set_font
 call draw_status
 call end_direct
.r:
 ret

; hide a message: the next action shows the normal status again
clear_msg:
 cmp word [V_MSG],0
 je .r
 mov word [V_MSG],0
 push cx
 push dx
 call refresh_bar
 pop dx
 pop cx
.r:
 ret

; CS:SI -> message in the status bar
set_msg:
 mov es,[V_LSEG]
 mov di,L_MSG
 call copy_cs
 mov byte [es:di],0
 mov word [V_MSG],1
 ret
; same with " (code xxxx)" for AX
set_msg_code:
 push ax
 call set_msg
 mov si,s_code
 call copy_cs
 pop ax
 push ax
 mov al,ah
 call put_hex
 pop ax
 call put_hex
 mov byte [es:di],')'
 mov byte [es:di+1],0
 ret
s_code: db ' (Code ',0

; ======================================================================
; undo, fill
; ======================================================================
save_undo:
 push ds
 mov ax,[V_W]
 mul word [V_H]
 mov cx,ax
 inc cx
 shr cx,1
 mov es,[V_USEG]
 mov ds,[V_ISEG]
 xor si,si
 xor di,di
 rep movsw
 pop ds
 mov word [V_UNDO],1
 ret

; undo = swap picture and undo block
undo:
 cmp word [V_UNDO],0
 je .r
 mov ax,[V_ISEG]
 xchg ax,[V_USEG]
 mov [V_ISEG],ax
 mov ax,[V_IHAN]
 xchg ax,[V_UHAN]
 mov [V_IHAN],ax
 mov word [V_DIRTY],1
.r:
 ret

; flood fill (4 neighbours, spans) at AX,BX with V_COL
flood:
 push bp
 mov cx,[V_W]
 mov dx,[V_H]
 mov si,[V_COL]
 mov es,[V_ISEG]
 push ds
 mov ds,[V_LSEG]
 mov [F_W],cx
 mov [F_H],dx
 xchg ax,si
 mov [F_C],al
 mov ax,bx
 mul cx
 mov cx,si                        ; x
 mov si,ax
 add si,cx
 mov dl,[es:si]
 mov [F_T],dl
 cmp dl,[F_C]
 je .fin
 mov bp,L_FSTK                    ; fill stack in the state block (DS:BP)
 mov [ds:bp],cx
 mov [ds:bp+2],bx
 add bp,4
.pop:
 cmp bp,L_FSTK
 jne .p1
 jmp .fin
.p1:
 sub bp,4
 mov ax,[ds:bp]
 mov bx,[ds:bp+2]
 push ax
 mov ax,bx
 mul word [F_W]
 mov [F_ROW],ax
 pop ax
 mov si,[F_ROW]
 add si,ax
 mov dl,[F_T]
 cmp [es:si],dl
 jne .pop
 mov cx,ax                        ; scan left
.lft:
 or cx,cx
 jz .lfd
 cmp [es:si-1],dl
 jne .lfd
 dec si
 dec cx
 jmp .lft
.lfd:
 mov [F_XL],cx
 mov si,[F_ROW]
 add si,ax
 mov cx,ax                        ; scan right
.rgt:
 inc cx
 cmp cx,[F_W]
 jae .rgd
 inc si
 cmp [es:si],dl
 je .rgt
.rgd:
 dec cx
 mov [F_XR],cx
 mov di,[F_ROW]
 add di,[F_XL]
 sub cx,[F_XL]
 inc cx
 mov al,[F_C]
 rep stosb
 mov [F_Y],bx
 or bx,bx
 jz .nobove
 dec bx
 call .scan
.nobove:
 mov bx,[F_Y]
 inc bx
 cmp bx,[F_H]
 jae .pop
 call .scan
 jmp .pop
.fin:
 pop ds
 pop bp
 mov word [V_DIRTY],1
 ret
; push the start of each target run of row BX within F_XL..F_XR
.scan:
 mov ax,bx
 mul word [F_W]
 mov si,ax
 add si,[F_XL]
 mov cx,[F_XL]
 xor dh,dh
 mov dl,[F_T]
.sc:
 cmp cx,[F_XR]
 ja .scd
 cmp [es:si],dl
 jne .notar
 or dh,dh
 jnz .nx
 mov dh,1
 cmp bp,L_FSTK+FSTK_SIZE-4
 jae .nx
 mov [ds:bp],cx
 mov [ds:bp+2],bx
 add bp,4
 jmp .nx
.notar:
 xor dh,dh
.nx:
 inc si
 inc cx
 jmp .sc
.scd:
 ret

; ======================================================================
; keyboard
; ======================================================================
kbd_char:
 VIS_ENTER
 test dl,1                        ; key release
 jz .k0
 jmp .super
.k0:
 cmp word [V_INIT],0
 jne .k1
 jmp .super
.k1:
 push cx
 call clear_msg
 pop cx
 mov ax,[V_MODE]
 or ax,ax
 jnz .k2
 jmp .paintkeys
.k2:
 cmp ax,1
 jne .k3
 jmp .listkeys
.k3:
 cmp ax,2
 jne .k4
 jmp .namekeys
.k4:
 cmp ax,5
 jne .k45
 call ask_key
 jmp .done
.k45:
 mov word [V_MODE],0              ; info: any key returns
 jmp .redraw
; ---- name entry ----
.namekeys:
 cmp cl,0x0d
 jne .n1
 call do_saveas
 jmp .redraw
.n1:
 cmp cl,0x1b
 jne .n2
 mov word [V_MODE],0
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
 jmp .redraw
.n2:
 mov es,[V_LSEG]
 mov di,L_NAME
.nend:
 cmp byte [es:di],0
 je .nat
 inc di
 jmp .nend
.nat:
 cmp cl,0x08
 jne .n3
 mov word [es:L_NFRESH],0
 cmp di,L_NAME
 je .done
 mov byte [es:di-1],0
 jmp .redraw
.n3:
 cmp ch,0xff
 je .done
 mov al,cl
 cmp al,'a'
 jb .n4
 cmp al,'z'
 ja .n4
 sub al,32
.n4:
 cmp al,'A'
 jb .n5
 cmp al,'Z'
 jbe .nok
.n5:
 cmp al,'0'
 jb .n6
 cmp al,'9'
 jbe .nok
.n6:
 cmp al,'_'
 je .nok
 cmp al,'-'
 je .nok
 jmp .done
.nok:
 cmp word [es:L_NFRESH],0         ; first letter replaces the suggestion
 je .nok2
 mov word [es:L_NFRESH],0
 mov di,L_NAME
.nok2:
 cmp di,L_NAME+8
 jae .done
 mov [es:di],al
 mov byte [es:di+1],0
 jmp .redraw
; ---- file list ----
.listkeys:
 cmp cl,0x0d
 je .lopen
 cmp cl,0x1b
 je .lesc
 cmp cl,0x08
 je .lback
 cmp ch,0xff
 jne .lnc
 cmp cl,0x90
 je .lup
 cmp cl,0x91
 je .ldown
.lnc:
 cmp cl,'8'
 je .lup
 cmp cl,'2'
 je .ldown
 jmp .super
.lopen:
 call open_selected
 jmp .redraw
.lback:
 call go_parent
 jmp .redraw
.lesc:
 mov word [V_MODE],0
 jmp .redraw
.lup:
 cmp word [V_LSEL],0
 je .done
 dec word [V_LSEL]
 jmp .lmoved
.ldown:
 mov ax,[V_LSEL]
 inc ax
 cmp ax,[V_NROW]
 jae .done
 mov [V_LSEL],ax
.lmoved:
 mov es,[V_LSEG]                  ; moved by key: the next click is a first click
 mov word [es:L_LCLK],0
 jmp .redraw
; ---- painting ----
.paintkeys:
 test dh,0x30                     ; Ctrl (ShiftState, as in GEOS 2)
 jz .noctrl
 mov al,cl
 or al,0x20
 cmp al,'z'
 jne .c1
 jmp .undo
.c1:
 cmp al,'s'
 jne .c2
 call do_save
 jmp .done
.c2:
 cmp al,'n'
 jne .c3
 mov ax,1
 call guard
 jmp .done
.c3:
 cmp al,'o'
 jne .noctrl
 mov ax,2
 call guard
 jmp .done
.noctrl:
 cmp ch,0xff
 jne .ascii
 cmp cl,0x90
 je .up
 cmp cl,0x91
 je .down
 cmp cl,0x92
 je .right
 cmp cl,0x93
 je .left
 cmp cl,'8'                       ; numeric keypad (GeoWorks 1.28)
 je .up
 cmp cl,'2'
 je .down
 cmp cl,'6'
 je .right
 cmp cl,'4'
 je .left
 cmp cl,'+'
 je .zin
 cmp cl,'-'
 je .zout
 jmp .super
.ascii:
 mov al,cl
 cmp al,'+'
 je .zin
 cmp al,'='
 je .zin
 cmp al,'-'
 je .zout
 mov si,tool_keys                  ; tool keys
.tk:
 mov ah,[cs:si]
 or ah,ah
 jz .tkd
 cmp al,ah
 je .tool
 add si,2
 jmp .tk
.tool:
 mov al,[cs:si+1]
 xor ah,ah
 mov [V_TOOL],ax
 jmp .ui
.tkd:
 mov al,cl
 cmp al,'u'
 je .undo
 cmp al,'U'
 je .undo
 cmp al,'e'
 je .tc
 cmp al,'1'
 jb .nsz
 cmp al,'5'
 ja .nsz
 sub al,'1'
 xor ah,ah
 call set_size
 jmp .ui
.nsz:
 cmp al,'<'
 jne .nsz2
 mov ax,-1
 call step_size
 jmp .ui
.nsz2:
 cmp al,'>'
 jne .nsz3
 mov ax,1
 call step_size
 jmp .ui
.nsz3:
 cmp al,'#'
 je .grid
 cmp al,'a'
 je .fit
 cmp al,'A'
 je .fit
 cmp al,','
 je .cprev
 cmp al,'.'
 je .cnext
 mov si,0
 cmp al,'r'
 je .cdec
 cmp al,'R'
 je .cinc
 inc si
 cmp al,'g'
 je .cdec
 cmp al,'G'
 je .cinc
 inc si
 cmp al,'b'
 je .cdec
 cmp al,'B'
 je .cinc
 jmp .super
.cprev:
 call act_var
 dec byte [bx]
 jmp .ui
.cnext:
 call act_var
 inc byte [bx]
.ui:
 call refresh_ui
 jmp .done
.undo:
 call do_undo
 jmp .redraw
.tc:
 xor word [V_TC],1
 jmp .redraw
.grid:
 call grid_toggle
 jmp .redraw
.fit:
 call fit_now
 jmp .redraw
.cdec:
 mov word [V_TMP],0
 jmp .cadj
.cinc:
 mov word [V_TMP],1
.cadj:
 mov es,[V_LSEG]
 call act_col
 mov bx,ax
 mov di,bx
 shl di,1
 add di,bx
 add di,si
 add di,L_PAL
 mov al,[es:di]
 cmp word [V_TMP],0
 jne .cup
 sub al,16
 jnc .cset
 xor al,al
 jmp .cset
.cup:
 add al,16
 jnc .cset
 mov al,255
.cset:
 mov [es:di],al
 mov word [V_DIRTY],1
 jmp .redraw
.up:
 call scroll_step_y
 sub [V_SY],ax
 jmp .redraw
.down:
 call scroll_step_y
 add [V_SY],ax
 jmp .redraw
.left:
 call scroll_step_x
 sub [V_SX],ax
 jmp .redraw
.right:
 call scroll_step_x
 add [V_SX],ax
 jmp .redraw
.zin:
 call fit_off
 mov ax,[V_ZOOM]
 mov si,zooms
.zi:
 mov bx,[cs:si]
 or bx,bx
 jz .done
 add si,2
 cmp bx,ax
 jbe .zi
 mov [V_ZOOM],bx
 jmp .redraw
.zout:
 call fit_off
 mov ax,[V_ZOOM]
 mov si,zooms_down
.zo:
 mov bx,[cs:si]
 or bx,bx
 jz .done
 add si,2
 cmp bx,ax
 jae .zo
 mov [V_ZOOM],bx
.redraw:
 call repaint
.done:
 jmp vis_ret
.super:
 mov ax,0x007b
 jmp vis_super

zooms:      dw 8,12,16,24,32,48,64,96,128,192,256,0
tool_keys:  db 's',T_PEN,'S',T_PEN,'l',T_LINE,'L',T_LINE,'k',T_ELL,'K',T_ELLF
            db 'q',T_RECT,'Q',T_RECTF,'f',T_FILL,'F',T_FILL,'x',T_ERASE,'X',T_ERASE
            db 'h',T_HAND,'H',T_HAND,'p',T_PIP,'P',T_PIP,0
zooms_down: dw 256,192,128,96,64,48,32,24,16,12,8,0

fit_off:
 mov es,[V_LSEG]
 mov word [es:L_FIT],0
 ret

; a quarter of the shown columns / rows, at least 1
scroll_step_x:
 mov es,[V_LSEG]
 mov ax,[es:L_NC]
 jmp short scroll_q
scroll_step_y:
 mov es,[V_LSEG]
 mov ax,[es:L_NR]
scroll_q:
 shr ax,1
 shr ax,1
 jnz .r
 inc ax
.r:
 ret

; ======================================================================
; menu "Datei" / "Hilfe" (GenTriggers -> process)
; ======================================================================
menu_new:
 cmp word [V_INIT],0
 je .r
 call clear_msg
 mov ax,1
 call guard
.r:
 retf

menu_open:
 cmp word [V_INIT],0
 je .r
 call clear_msg
 mov ax,2
 call guard
.r:
 retf

; AX = action (1 new, 2 open): ask first if the picture was changed
guard:
 cmp word [V_DIRTY],0
 je do_action
 mov es,[V_LSEG]
 mov [es:L_PEND],ax
 mov word [V_MODE],5
 jmp repaint
do_action:
 cmp ax,1
 jne .open
 call new_picture
 call refit
 mov word [V_MODE],0
 jmp repaint
.open:
 call relist
 mov word [V_MODE],1
 jmp repaint
; carry out a waiting action (after saving or "nicht speichern")
do_pending:
 mov es,[V_LSEG]
 xor ax,ax
 xchg ax,[es:L_PEND]
 or ax,ax
 jnz do_action
 ret

menu_save:
 cmp word [V_INIT],0
 je .r
 call clear_msg
 call do_save
.r:
 retf

; save under the current name, or ask for one
do_save:
 cmp word [V_HASNAME],0
 je .ask
 call pcx_save
 mov word [V_MODE],0
 jmp repaint
.ask:
 call start_saveas
 jmp repaint

menu_saveas:
 cmp word [V_INIT],0
 je .r
 call clear_msg
 call start_saveas
 call repaint
.r:
 retf

menu_info:
 mov ax,4
show_text:
 cmp word [V_INIT],0
 je .r
 mov [V_MODE],ax
 call repaint
.r:
 retf

; name entry: folder known (DOCUMENT the first time), name prefilled
start_saveas:
 mov es,[V_LSEG]
 cmp byte [es:L_DIRSET],0
 jne .dir
 call enum_docs
.dir:
 mov es,[V_LSEG]
 mov di,L_NAME
 cmp word [V_HASNAME],0
 je .def
 ; stem of the current name
 push ds
 mov ds,[V_LSEG]
 mov si,L_FULL
 mov bx,si
.f:
 lodsb
 or al,al
 jz .e
 cmp al,'\'
 jne .f
 mov bx,si
 jmp .f
.e:
 mov si,bx
 mov cx,8
.c:
 lodsb
 or al,al
 jz .ce
 cmp al,'.'
 je .ce
 stosb
 loop .c
.ce:
 pop ds
 mov byte [es:di],0
 jmp .m
.def:
 mov si,s_defname
 call copy_cs
 mov byte [es:di],0
.m:
 mov word [V_MODE],2
 mov es,[V_LSEG]
 mov word [es:L_NFRESH],1
 ret
s_defname: db 'BILD',0

; Enter in the name entry: L_FULL = L_DIR \ NAME.PCX, save
do_saveas:
 mov es,[V_LSEG]
 cmp byte [es:L_NAME],0
 je .r
 push ds
 mov ds,[V_LSEG]
 mov si,L_DIR
 mov di,L_FULL
 cmp byte [si],0
 je .name
.c1:
 lodsb
 stosb
 or al,al
 jnz .c1
 dec di
 cmp byte [es:di-1],'\'
 je .name
 mov al,'\'
 stosb
.name:
 mov si,L_NAME
.c2:
 lodsb
 or al,al
 jz .ext
 stosb
 jmp .c2
.ext:
 pop ds
 mov si,s_pcx
 call copy_cs
 mov byte [es:di],0
 mov word [V_HASNAME],1
 mov word [V_MODE],0
 call pcx_save
 jc .fail
 jmp do_pending
.fail:
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
.r:
 ret
s_pcx: db '.PCX',0

; name entry page
paint_name:
 mov al,15
 call set_area
 mov ax,8
 mov bx,BAR_H+8
 mov cx,[V_VW]
 sub cx,8
 mov dx,BAR_H+120
 call fill
 xor al,al
 call set_tcol
 mov si,s_sa_t
 mov ax,20
 mov bx,BAR_H+16
 call text_cs
 mov si,s_sa_d
 mov ax,20
 mov bx,BAR_H+40
 call text_cs
 mov si,L_DIR
 mov ax,90
 mov bx,BAR_H+40
 call text_l
 mov si,s_sa_n
 mov ax,20
 mov bx,BAR_H+60
 call text_cs
 push di
 mov es,[V_LSEG]
 mov di,L_STAT
 push ds
 mov ds,[V_LSEG]
 mov si,L_NAME
.c:
 lodsb
 or al,al
 jz .e
 stosb
 jmp .c
.e:
 pop ds
 mov al,'_'
 stosb
 mov si,s_pcx
 call copy_cs
 mov byte [es:di],0
 pop di
 mov si,L_STAT
 mov ax,90
 mov bx,BAR_H+60
 call text_l
 mov si,s_sa_h
 mov ax,20
 mov bx,BAR_H+88
 call text_cs
 ret
s_sa_t: db 'Speichern unter (PCX, 256 Farben)',0
s_sa_d: db 'Ordner:',0
s_sa_n: db 'Name:',0
s_sa_h: db 'Buchstaben, Ziffern, _ und -   Eingabe speichert, Esc bricht ab',0

; info page
paint_text:
 mov al,15
 call set_area
 mov ax,8
 mov bx,BAR_H+8
 mov cx,[V_VW]
 sub cx,8
 mov dx,[V_VH]
 sub dx,8
 call fill
 xor al,al
 call set_tcol
 mov si,t_info
 mov bx,BAR_H+14
.line:
 mov al,[cs:si]
 or al,al
 jz .done
 inc si
 xor ah,ah
 push bx
 push si
 push di
 mov dx,ax
 mov cx,0x1200
 xor ah,ah
 KCALL 366
 pop di
 pop si
 pop bx
 push bx
 push si
 mov ax,20
 call text_cs
 pop si
 pop bx
 mov al,[cs:si-1]
 xor ah,ah
 add bx,ax
 add bx,6
.skip:
 cmp byte [cs:si],0
 je .nx
 inc si
 jmp .skip
.nx:
 inc si
 jmp .line
.done:
 call set_font
 ret

; GEOS character set: 0x9F u, 0x8A a, 0x9A o, 0x85 O umlaut, 0xA7 sz
t_info:
 db 18,'GeoMaler',0
 db 12,'Version 0.6 f',0x9f,'r GeoWorks Ensemble 1.2',0
 db 10,' ',0
 db 11,'Bitmap-Malprogramm mit 256 Farben (Palette frei einstellbar),',0
 db 11,'Lupe bis 16fach und Bild in Originalgr',0x9a,0xa7,'e daneben.',0
 db 11,'Dateien: PCX mit 256 Farben, bis 64000 Punkte (z. B. 320 x 200).',0
 db 11,'Mit 64K-/TrueColor-Treibern in Echtfarben, sonst 16 Farben.',0
 db 10,' ',0
 db 11,'Geschrieben in Assembler mit dem pcgeos-1-sdk-v2.',0
 db 0
; ======================================================================
; picture handling
; ======================================================================
startup:
 mov word [V_INIT],1
 mov word [V_ZOOM],16
 mov word [V_MODE],0
 mov ax,L_SIZE
 mov cx,0xc000
 KCALL 0                          ; MemAlloc zeroed + locked
 jc .nomem
 mov [V_LHAN],bx
 mov [V_LSEG],ax
 mov ax,IMG_MAX
 mov cx,0xc000
 KCALL 0
 jc .nomem
 mov [V_IHAN],bx
 mov [V_ISEG],ax
 mov ax,IMG_MAX
 mov cx,0xc000
 KCALL 0
 jc .nomem
 mov [V_UHAN],bx
 mov [V_USEG],ax
 call detect_tc
 call new_picture
 mov es,[V_LSEG]
 mov word [es:L_FIT],1
 mov word [es:L_ESIZE],2          ; eraser 3 x 3
 call fit_zoom
 call open_launch
 or ax,ax                         ; a document was given: no rescue copy now
 jnz .r
 call rescue_load
.r:
 ret
.nomem:
 mov word [V_INIT],0
 ret

shutdown:
 mov bx,[V_UHAN]
 or bx,bx
 jz .n1
 KCALL 2
 mov word [V_UHAN],0
.n1:
 mov bx,[V_IHAN]
 or bx,bx
 jz .n2
 KCALL 2
 mov word [V_IHAN],0
.n2:
 mov bx,[V_LHAN]
 or bx,bx
 jz .n3
 KCALL 2
 mov word [V_LHAN],0
 mov word [V_LSEG],0
.n3:
 mov bx,[V_ALB]
 or bx,bx
 jz .n4
 mov es,bx
 mov bx,[es:S_HAN]
 KCALL 2
 mov word [V_ALB],0
.n4:
 mov word [V_INIT],0
 ret

; standard palette, white picture NEW_W x NEW_H, no name
new_picture:
 call default_palette
 mov word [V_W],NEW_W
 mov word [V_H],NEW_H
 mov es,[V_ISEG]
 xor di,di
 mov cx,IMG_MAX/2
 mov ax,0x0f0f
 rep stosw
 xor ax,ax
 mov [V_SX],ax
 mov [V_SY],ax
 mov [V_DIRTY],ax
 mov [V_UNDO],ax
 mov [V_HASNAME],ax
 mov [V_DOWN],ax
 mov word [V_COL],0
 mov word [V_BG],15
 mov word [V_ACT],0
 mov es,[V_LSEG]
 mov word [es:L_BRUSH],1
 mov word [es:L_PBV],0
 ret

; 0-15 GEOS colours, 16-231 6x6x6 cube, 232-255 grey
default_palette:
 mov es,[V_LSEG]
 mov di,L_PAL
 mov si,ega
 mov cx,48
.e:
 mov al,[cs:si]
 stosb
 inc si
 loop .e
 xor bx,bx                        ; r
.r:
 xor dx,dx                        ; g
.g:
 xor cx,cx                        ; b
.b:
 mov al,51
 mul bl
 stosb
 mov al,51
 mul dl
 stosb
 mov al,51
 mul cl
 stosb
 inc cx
 cmp cx,6
 jb .b
 inc dx
 cmp dx,6
 jb .g
 inc bx
 cmp bx,6
 jb .r
 mov al,8
 mov cx,24
.gr:
 stosb
 stosb
 stosb
 add al,10
 loop .gr
 ret
ega: db 0,0,0, 0,0,170, 0,170,0, 0,170,170, 170,0,0, 170,0,170, 170,85,0, 170,170,170
     db 85,85,85, 85,85,255, 85,255,85, 85,255,255, 255,85,85, 255,85,255, 255,255,85, 255,255,255

; ----------------------------------------------------------------------
; PCX: 8 bit, 1 plane, RLE, 256 colour palette at the end
; ----------------------------------------------------------------------
; load L_FULL into the undo block; on success the blocks are swapped.
; CF = failed (message set)
pcx_load:
 push ds
 mov ds,[V_LSEG]
 mov dx,L_FULL
 mov al,0x40                      ; deny none, read
 KCALL 52                         ; FileOpen
 pop ds
 jnc .op
 mov si,s_eopen
 call set_msg_code
 stc
 ret
.op:
 mov es,[V_LSEG]
 mov [es:L_FH],ax
 push ds
 mov ds,[V_LSEG]
 mov bx,[L_FH]
 mov cx,128
 mov dx,L_IO
 mov al,0
 KCALL 58                         ; FileRead header
 pop ds
 jnc .hdr
 jmp .bad
.hdr:
 mov es,[V_LSEG]
 cmp byte [es:L_IO],0x0a
 je .h1
 jmp .bad
.h1:
 cmp byte [es:L_IO+2],1
 je .h2
 jmp .bad
.h2:
 cmp byte [es:L_IO+3],8
 je .h3
 jmp .fmt
.h3:
 cmp byte [es:L_IO+65],1
 je .h4
 jmp .fmt
.h4:
 mov ax,[es:L_IO+8]
 sub ax,[es:L_IO+4]
 inc ax
 mov bx,[es:L_IO+10]
 sub bx,[es:L_IO+6]
 inc bx
 or ax,ax
 jg .h5
 jmp .bad
.h5:
 or bx,bx
 jg .h6
 jmp .bad
.h6:
 cmp ax,MAX_ROWPX
 jbe .h7
 jmp .big
.h7:
 mov [es:P_W],ax
 mov [es:P_H],bx
 mul bx
 or dx,dx
 jz .h8
 jmp .big
.h8:
 cmp ax,IMG_MAX
 jbe .h9
 jmp .big
.h9:
 mov ax,[es:L_IO+66]
 cmp ax,[es:P_W]
 jae .h10
 jmp .bad
.h10:
 cmp ax,4096
 jbe .h11
 jmp .bad
.h11:
 mov [es:P_BPL],ax
 ; palette: last 769 bytes, 0Ch and 768 bytes
 mov word [es:L_HASPAL],0
 push ds
 mov ds,[V_LSEG]
 mov bx,[L_FH]
 mov cx,0xffff
 mov dx,-769
 mov al,2                         ; from the end
 KCALL 60                         ; FilePos
 mov bx,[L_FH]
 mov cx,769
 mov dx,L_IO
 mov al,0
 KCALL 58
 jc .nopal
 cmp byte [L_IO],0x0c
 jne .nopal
 push ds
 pop es
 mov si,L_IO+1
 mov di,L_NPAL
 mov cx,768
 rep movsb
 mov word [L_HASPAL],1
.nopal:
 mov bx,[L_FH]
 xor cx,cx
 mov dx,128
 mov al,0
 KCALL 60                         ; back to the pixel data
 pop ds
 ; white undo block, then decode into it
 mov es,[V_USEG]
 xor di,di
 mov cx,IMG_MAX/2
 mov ax,0x0f0f
 rep stosw
 push ds
 mov ds,[V_LSEG]
 mov word [L_IOP],0
 mov word [L_IOL],0
 mov word [P_ROW],0
 xor di,di
 xor dx,dx                        ; column in the file line
.next:
 call get_byte
 jc .eof
 mov cx,1
 cmp al,0xc0
 jb .put
 and al,0x3f
 mov cl,al
 call get_byte
 jc .eof
 jcxz .next
.put:
 cmp dx,[P_W]
 jae .skip
 stosb
.skip:
 inc dx
 cmp dx,[P_BPL]
 jb .c
 xor dx,dx
 inc word [P_ROW]
 mov bx,[P_ROW]
 cmp bx,[P_H]
 jae .eof
.c:
 loop .put
 jmp .next
.eof:                             ; complete, or a short file: keep what came
 pop ds
 call close_fh
 mov es,[V_LSEG]
 cmp word [es:L_HASPAL],0
 je .keep
 push ds
 mov ds,[V_LSEG]
 push ds
 pop es
 mov si,L_NPAL
 mov di,L_PAL
 mov cx,768
 rep movsb
 pop ds
.keep:
 mov es,[V_LSEG]
 mov ax,[es:P_W]
 mov [V_W],ax
 mov ax,[es:P_H]
 mov [V_H],ax
 mov ax,[V_ISEG]                  ; new picture is in the undo block
 xchg ax,[V_USEG]
 mov [V_ISEG],ax
 mov ax,[V_IHAN]
 xchg ax,[V_UHAN]
 mov [V_IHAN],ax
 xor ax,ax
 mov [V_UNDO],ax
 mov [V_DIRTY],ax
 mov [V_SX],ax
 mov [V_SY],ax
 mov word [V_HASNAME],1
 clc
 ret
.bad:
 call close_fh
 mov si,s_ebad
 call set_msg
 stc
 ret
.fmt:
 call close_fh
 mov si,s_efmt
 call set_msg
 stc
 ret
.big:
 call close_fh
 mov si,s_ebig
 call set_msg
 stc
 ret

close_fh:
 mov es,[V_LSEG]
 mov bx,[es:L_FH]
 mov al,0
 KCALL 54                         ; FileClose
 ret

; DS = state block: next file byte -> AL, CF = end of file
get_byte:
 mov bx,[L_IOP]
 cmp bx,[L_IOL]
 jb .have
 call io_fill
 mov bx,[L_IOP]
 cmp bx,[L_IOL]
 jb .have
 stc
 ret
.have:
 mov al,[bx+L_IO]
 inc bx
 mov [L_IOP],bx
 clc
 ret
io_fill:
 push ax
 push bx
 push cx
 push dx
 push es
 mov bx,[L_FH]
 mov cx,IO_SIZE
 mov dx,L_IO
 mov al,0
 KCALL 58                         ; FileRead
 jnc .full
 cmp cx,IO_SIZE                   ; short read: CX = bytes read
 jbe .set
 xor cx,cx
 jmp .set
.full:
 mov cx,IO_SIZE
.set:
 mov [L_IOL],cx
 mov word [L_IOP],0
 pop es
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; save the picture as PCX to L_FULL. CF = failed (message set)
pcx_save:
 push ds
 mov ds,[V_LSEG]
 mov dx,L_FULL
 mov ax,0x00c1                    ; create/truncate, deny none, write (like DUMP)
 xor cx,cx
 KCALL 53                         ; FileCreate
 pop ds
 jnc .ok
 mov si,s_ecreate
 call set_msg_code
 stc
 ret
.ok:
 mov es,[V_LSEG]
 mov [es:L_FH],ax
 mov word [es:L_ERR],0
 mov ax,[V_W]
 mov [es:P_W],ax
 inc ax
 and al,0xfe                      ; bytes per line: even
 mov [es:P_BPL],ax
 mov ax,[V_H]
 mov [es:P_H],ax
 ; header
 mov di,L_IO
 xor ax,ax
 mov cx,64
 rep stosw
 mov word [es:L_IO],0x050a        ; manufacturer, version 5
 mov word [es:L_IO+2],0x0801      ; RLE, 8 bit
 mov ax,[V_W]
 dec ax
 mov [es:L_IO+8],ax
 mov ax,[V_H]
 dec ax
 mov [es:L_IO+10],ax
 mov word [es:L_IO+12],72
 mov word [es:L_IO+14],72
 mov byte [es:L_IO+65],1
 mov ax,[es:P_BPL]
 mov [es:L_IO+66],ax
 mov word [es:L_IO+68],1
 mov word [es:L_IOP],128
 ; lines
 push ds
 mov ax,[V_ISEG]
 mov ds,[V_LSEG]
 mov es,ax                        ; ES = picture
 xor si,si
 mov word [P_ROW],0
.row:
 mov ax,[P_ROW]
 cmp ax,[P_H]
 jae .rowsd
 xor dx,dx
.x:
 cmp dx,[P_BPL]
 jae .rowe
 mov bx,dx
 call img_val
 mov ah,al
 mov cx,1
.cnt:
 mov bx,dx
 add bx,cx
 cmp bx,[P_BPL]
 jae .emit
 cmp cx,63
 jae .emit
 call img_val
 cmp al,ah
 jne .emit
 inc cx
 jmp .cnt
.emit:
 cmp cx,1
 ja .rle
 cmp ah,0xc0
 jb .lit
.rle:
 mov al,cl
 or al,0xc0
 call put_byte
.lit:
 mov al,ah
 call put_byte
 add dx,cx
 jmp .x
.rowe:
 add si,[P_W]
 inc word [P_ROW]
 jmp .row
.rowsd:
 mov al,0x0c
 call put_byte
 xor bx,bx
.pal:
 mov al,[bx+L_PAL]
 call put_byte
 inc bx
 cmp bx,768
 jb .pal
 call io_flush
 mov bx,[L_FH]
 mov al,0
 KCALL 54                         ; FileClose
 jnc .cl
 mov word [L_ERR],1
.cl:
 mov ax,[L_ERR]
 pop ds
 or ax,ax
 jnz .werr
 mov word [V_DIRTY],0
 mov es,[V_LSEG]
 mov di,L_MSG
 mov si,s_saved
 call copy_cs
 call put_name
 mov byte [es:di],0
 mov word [V_MSG],1
 clc
 ret
.werr:
 mov si,s_ewrite
 call set_msg
 stc
 ret

; picture byte of the line at ES:SI, column BX (0 past the width) -> AL
img_val:
 cmp bx,[P_W]
 jae .z
 mov al,[es:si+bx]
 ret
.z:
 xor al,al
 ret

; DS = state block
put_byte:
 push bx
 mov bx,[L_IOP]
 mov [bx+L_IO],al
 inc bx
 mov [L_IOP],bx
 cmp bx,IO_SIZE
 pop bx
 jb .r
 call io_flush
.r:
 ret
io_flush:
 push ax
 push bx
 push cx
 push dx
 push es
 mov cx,[L_IOP]
 jcxz .r
 mov bx,[L_FH]
 mov dx,L_IO
 mov al,0
 KCALL 59                         ; FileWrite
 jnc .ok
 mov word [L_ERR],1
.ok:
 mov word [L_IOP],0
.r:
 pop es
 pop dx
 pop cx
 pop bx
 pop ax
 ret

s_eopen:   db 'Datei nicht ge',0x9a,'ffnet',0
s_ebad:    db 'Keine g',0x9f,'ltige PCX-Datei',0
s_efmt:    db 'Nur PCX mit 256 Farben (8 Bit, 1 Ebene) wird gelesen',0
s_ebig:    db 'Bild zu gro',0xa7,': h',0x9a,'chstens 64000 Punkte (z. B. 320 x 200)',0
s_ecreate: db 'Datei nicht angelegt',0
s_ewrite:  db 'Fehler beim Schreiben',0
s_saved:   db 'Gespeichert: ',0

; ----------------------------------------------------------------------
; started by a double click on a PCX file?
; ----------------------------------------------------------------------
open_launch:
 mov ax,[V_ALB]
 or ax,ax
 jnz .have
 ret                              ; AX = 0: no document given
.have:
 push ds
 mov ds,ax
 cmp byte [S_NAME],0
 jne .doc
 pop ds
 xor ax,ax
 ret
.doc:
 pop ds
 ; 1. folder \ name
 mov bx,0
 call launch_path
 call pcx_load
 jnc .ok
 ; 2. \ folder \ name (folder given without the leading backslash)
 mov bx,1
 call launch_path
 call pcx_load
 jnc .ok
 ; 3. the name alone (GeoManager made the folder current)
 mov bx,2
 call launch_path
 call pcx_load
 jnc .ok
 ; 4. the folder field as the whole path
 mov bx,3
 call launch_path
 call pcx_load
 jnc .ok
 ; failed: show what was received
 mov es,[V_LSEG]
 mov di,L_MSG
 mov si,s_lfail
 call copy_cs
 push ds
 mov ds,[V_ALB]
 mov si,S_PATH
 call cat_str
 mov al,'|'
 stosb
 mov si,S_NAME
 call cat_str
 pop ds
 mov byte [es:di],0
 mov word [V_MSG],1
 mov ax,1
 ret
.ok:
 mov word [V_MSG],0
 ; list folder = path of the picture without its name
 mov es,[V_LSEG]
 mov si,L_FULL
 xor bx,bx
.f:
 mov al,[es:si]
 or al,al
 jz .fe
 cmp al,'\'
 jne .fn
 mov bx,si
.fn:
 inc si
 jmp .f
.fe:
 or bx,bx
 jz .nodir
 mov si,L_FULL
 mov di,L_DIR
.cp:
 cmp si,bx
 jae .cpe
 mov al,[es:si]
 mov [es:di],al
 inc si
 inc di
 jmp .cp
.cpe:
 cmp di,L_DIR                     ; "\name": the root
 jne .cpz
 mov byte [es:di],'\'
 inc di
.cpz:
 mov byte [es:di],0
 push ds
 mov ds,[V_ALB]
 mov ax,[S_DISK]
 pop ds
 mov [V_DISK],ax
 mov byte [es:L_DIRSET],1
.nodir:
 call refit
 mov ax,1
 ret

; L_FULL from the launch block, BX = variant (see open_launch)
launch_path:
 mov es,[V_LSEG]
 mov di,L_FULL
 push ds
 mov ds,[V_ALB]
 cmp bx,2
 je .name
 cmp bx,1
 jne .p
 cmp byte [S_PATH],'\'
 je .p
 mov al,'\'
 stosb
.p:
 mov si,S_PATH
 call cat_str
 cmp bx,3
 je .end
 cmp di,L_FULL
 je .name
 cmp byte [es:di-1],'\'
 je .name
 mov al,'\'
 stosb
.name:
 mov si,S_NAME
 call cat_str
.end:
 pop ds
 mov byte [es:di],0
 ret

s_lfail: db 'Start-Datei nicht ge',0x9a,'ffnet: ',0

; largest whole magnification that fills the window (1..32); the original
; size is shown beside it only if that costs no magnification
fit_zoom:
 push es
 mov es,[V_LSEG]
 mov ax,[V_VW]
 mov [es:L_LVW],ax
 mov ax,[V_VH]
 mov [es:L_LVH],ax
 pop es
 mov ax,[V_VW]
 sub ax,CX0+8
 cmp ax,MAX_ROWPX
 jle .w
 mov ax,MAX_ROWPX
.w:
 mov bx,[V_W]
 call .q
 mov cx,ax
 mov ax,[V_VH]
 sub ax,CY0+8
 mov bx,[V_H]
 call .q
 cmp ax,cx
 jbe .m
 mov ax,cx
.m:
 cmp ax,8
 jge .s1
 mov ax,8
.s1:
 cmp ax,256
 jbe .s2
 mov ax,256
.s2:
 mov [V_ZOOM],ax
 mov word [V_SX],0
 mov word [V_SY],0
 ret
; AX pixels, BX picture size -> eighths 8 AX / BX
.q:
 or ax,ax
 jg .q1
 xor ax,ax
 ret
.q1:
 mov dx,8
 mul dx
 div bx
 ret

; window size changed and the magnification follows it?  -> fit, CF = changed
refit:
 mov es,[V_LSEG]
 cmp word [es:L_FIT],0
 je .r
 call fit_zoom
.r:
 ret

check_fit:
 mov es,[V_LSEG]
 cmp word [es:L_FIT],0
 je .no
 mov ax,[V_VW]
 cmp ax,[es:L_LVW]
 jne .yes
 mov ax,[V_VH]
 cmp ax,[es:L_LVH]
 je .no
.yes:
 mov ax,[V_ZOOM]
 push ax
 call fit_zoom
 pop ax
 cmp ax,[V_ZOOM]
 je .no
 stc
 ret
.no:
 clc
 ret

menu_grid:
 cmp word [V_INIT],0
 je .r
 mov word [V_MODE],0
 call grid_toggle
 call repaint
.r:
 retf

menu_fit:
 cmp word [V_INIT],0
 je .r
 mov word [V_MODE],0
 call fit_now
 call repaint
.r:
 retf

menu_undo:
 cmp word [V_INIT],0
 je .r
 mov word [V_MODE],0
 call do_undo
 call repaint
.r:
 retf

; grid on / off; below 3x it could not be seen: magnification to 3x
grid_toggle:
 mov es,[V_LSEG]
 xor word [es:L_GRID],1
 mov si,s_grid0
 jz .msg
 mov si,s_grid1
 cmp word [V_ZOOM],GRID_MIN
 jae .msg
 mov word [V_ZOOM],GRID_MIN
 mov word [es:L_FIT],0
 mov si,s_grid3
.msg:
 jmp set_msg

; magnification follows the window again (with a note in the status bar)
fit_now:
 mov es,[V_LSEG]
 mov word [es:L_FIT],1
 call fit_zoom
 mov es,[V_LSEG]
 mov di,L_MSG
 mov si,s_fitted
 call copy_cs
 call put_zoom
 mov byte [es:di],0
 mov word [V_MSG],1
 ret

do_undo:
 cmp word [V_UNDO],0
 jne undo
 mov si,s_noundo
 jmp set_msg

s_grid0:  db 'Raster aus',0
s_grid1:  db 'Raster ein',0
s_grid3:  db 'Raster ein - Lupe auf 3fach gestellt (das Raster erscheint ab 3fach)',0
s_fitted: db 'Malfeld an das Fenster angepasst: Lupe ',0
s_noundo: db 'Nichts zum R',0x9f,'ckg',0x8a,'ngigmachen',0

; copy NUL terminated DS:SI to ES:DI (without the NUL), at most 100 bytes
cat_str:
 mov cx,100
.c:
 lodsb
 or al,al
 jz .d
 stosb
 loop .c
.d:
 ret

; ----------------------------------------------------------------------
; true colour driver? GEOS.INI [screen 0] device line names 64K, 32K, ...
; (read into the undo block, which is still free at startup)
; ----------------------------------------------------------------------
TC_BUF equ 30000
detect_tc:
 mov word [V_TC],0
 KCALL 73                         ; FilePushDir
 mov ax,0
 KCALL 76                         ; FileSetStandardPath SP_TOP
 jc .pop
 push ds
 push cs
 pop ds
 mov dx,s_ini
 mov al,0x40
 KCALL 52                         ; FileOpen
 pop ds
 jc .pop
 mov bx,ax
 push bx
 push ds
 mov ds,[V_USEG]
 xor dx,dx
 mov cx,TC_BUF
 mov al,0
 KCALL 58
 jc .short
 mov cx,TC_BUF
.short:
 cmp cx,TC_BUF
 jbe .s1
 xor cx,cx
.s1:
 mov si,cx
 mov byte [si],0
 pop ds
 pop bx
 mov al,0
 KCALL 54
 push es
 mov es,[V_USEG]
 xor di,di
.findsec:
 cmp byte [es:di],0
 je .no
 cmp byte [es:di],'['
 jne .nosec
 mov si,k_screen
 call line_has
 jnc .insec
.nosec:
 call next_line
 jmp .findsec
.insec:
 call next_line
 cmp byte [es:di],0
 je .no
 cmp byte [es:di],'['
 je .no
 cmp byte [es:di],';'
 je .insec
 mov si,k_device
 call line_has
 jc .insec
 mov si,k_list
.key:
 cmp byte [cs:si],0
 je .no
 call line_has
 jnc .yes
.skip:
 mov al,[cs:si]
 inc si
 or al,al
 jnz .skip
 jmp .key
.yes:
 mov word [V_TC],1
.no:
 pop es
.pop:
 KCALL 74                         ; FilePopDir
 ret

; does the line at ES:DI contain CS:SI (upper case)? CF clear = yes
line_has:
 push di
.outer:
 mov al,[es:di]
 or al,al
 jz .not
 cmp al,13
 je .not
 cmp al,10
 je .not
 push di
 push si
.inner:
 mov ah,[cs:si]
 or ah,ah
 jz .found
 mov al,[es:di]
 cmp al,'a'
 jb .cmp
 cmp al,'z'
 ja .cmp
 sub al,32
.cmp:
 cmp al,ah
 jne .miss
 inc si
 inc di
 jmp .inner
.miss:
 pop si
 pop di
 inc di
 jmp .outer
.found:
 pop si
 pop di
 pop di
 clc
 ret
.not:
 pop di
 stc
 ret

next_line:
 mov al,[es:di]
 or al,al
 jz .e
 inc di
 cmp al,10
 jne next_line
.e:
 ret

s_ini:    db 'GEOS.INI',0
k_screen: db '[SCREEN 0]',0
k_device: db 'DEVICE',0
k_list:   db '64K',0,'32K',0,'65536',0,'32768',0,'TRUECOLOR',0,'16M',0,'-BIT RGB',0,0

%include "filelist.inc"
%include "tools.inc"
%include "buttons.inc"
%include "extra.inc"
G1_FINISH
