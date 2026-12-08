; SPDX-License-Identifier: MIT
; GeoMaler: drawing primitives (spans, brush, line, rectangle, ellipse with
; rubber band preview) and the panel with toolbar, palette and colour fields.

; ----------------------------------------------------------------------
; one horizontal run AX..CX in row BX (image coordinates, clipped here).
; L_PLOT = 0: picture and screen, 1: screen only (preview).
; Colour: L_DCOL (picture), area colour of the gstate (screen).
; DI = gstate. Keeps all registers.
; ----------------------------------------------------------------------
hspan:
 push ax
 push bx
 push cx
 push dx
 push si
 push es
 cmp bx,[V_H]
 jae .r
 or ax,ax
 jge .a
 xor ax,ax
.a:
 mov dx,[V_W]
 dec dx
 cmp cx,dx
 jle .b
 mov cx,dx
.b:
 cmp ax,cx
 jg .r
 mov es,[V_LSEG]
 cmp word [es:L_PLOT],0
 jne .scr
 push di
 push cx
 push ax
 mov si,ax
 mov ax,bx
 mul word [V_W]
 add ax,si
 mov di,ax
 sub cx,si
 inc cx
 mov al,[es:L_DCOL]
 mov es,[V_ISEG]
 rep stosb
 mov word [V_DIRTY],1
 pop ax
 pop cx
 pop di
.scr:
 call span_screen
.r:
 pop es
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; AX..CX (already inside the picture) in row BX on the canvas and preview
span_screen:
 push ax
 push bx
 push cx
 mov es,[V_LSEG]
 mov si,bx
 sub si,[V_SY]
 jl .pv
 cmp si,[es:L_NR]
 jge .pv
 mov dx,[V_SX]
 cmp ax,dx
 jge .c1
 mov ax,dx
.c1:
 add dx,[es:L_NC]
 dec dx
 cmp cx,dx
 jle .c2
 mov cx,dx
.c2:
 cmp ax,cx
 jg .pv
 push ax
 mov ax,bx
 call y_of
 mov [es:G_Y],ax
 mov ax,bx
 inc ax
 call y_of
 mov [es:G_Y1],ax
 pop ax
.whole:
 mov [es:G_X],ax                  ; columns for the grid
 mov [es:G_N],cx
 push ax
 mov ax,cx
 inc ax
 call x_of
 mov cx,ax
 pop ax
 call x_of
 mov bx,[es:G_Y]
 mov dx,[es:G_Y1]
 call fill
 call grid_span
.pv:
 pop cx
 pop bx
 pop ax
 mov es,[V_LSEG]
 cmp word [es:L_PW],0
 je .r
 cmp bx,[es:L_PH]
 jae .r
 mov dx,[es:L_PW]
 dec dx
 cmp cx,dx
 jle .p1
 mov cx,dx
.p1:
 cmp ax,cx
 jg .r
 add ax,[es:L_PVX]
 add cx,[es:L_PVX]
 inc cx
 add bx,CY0
 mov dx,bx
 inc dx
 call fill
.r:
 ret

; coarse grid (L_GRID): a line every GRID_STEP picture points (lighter),
; every GRID_BIG darker - for orientation, at every magnification. The line
; lies on the left / top edge of the point.
; over the part just drawn by draw_image on the canvas (not the preview)
draw_grid:
 mov es,[V_LSEG]
 cmp word [es:L_GRID],0
 je .r
 cmp word [es:D_X0],CX0
 jne .r
 mov ax,[es:D_SY]
 call dpos_y
 mov [es:D_Y],ax                  ; top
 mov ax,[es:D_SY]
 add ax,[es:D_NR]
 call dpos_y
 mov [es:D_YP],ax                 ; bottom
 mov ax,[es:D_SX]
 call dpos_x
 mov [es:D_XC],ax                 ; left
 mov ax,[es:D_SX]
 add ax,[es:D_NC]
 call dpos_x
 mov [es:D_XFR],ax                ; right
 ; columns
 mov ax,[es:D_SX]
 call grid_first
 mov [es:D_XF],ax
.v:
 mov es,[V_LSEG]
 mov ax,[es:D_XF]
 mov cx,[es:D_SX]
 add cx,[es:D_NC]
 cmp ax,cx
 jae .hz
 add word [es:D_XF],GRID_STEP
 call grid_colour
 mov es,[V_LSEG]
 mov ax,[es:D_XF]
 sub ax,GRID_STEP
 call dpos_x
 mov cx,ax
 inc cx
 mov bx,[es:D_Y]
 mov dx,[es:D_YP]
 call fill
 jmp .v
.hz:
 mov es,[V_LSEG]
 mov ax,[es:D_SY]
 call grid_first
 mov [es:D_XF],ax
.h:
 mov es,[V_LSEG]
 mov ax,[es:D_XF]
 mov cx,[es:D_SY]
 add cx,[es:D_NR]
 cmp ax,cx
 jae .r
 add word [es:D_XF],GRID_STEP
 call grid_colour
 mov es,[V_LSEG]
 mov ax,[es:D_XF]
 sub ax,GRID_STEP
 call dpos_y
 mov bx,ax
 mov dx,ax
 inc dx
 mov ax,[es:D_XC]
 mov cx,[es:D_XFR]
 call fill
 jmp .h
.r:
 ret

; AX -> first multiple of GRID_STEP >= AX
grid_first:
 push cx
 push dx
 add ax,GRID_STEP-1
 xor dx,dx
 mov cx,GRID_STEP
 div cx
 mul cx
 pop dx
 pop cx
 ret

; area colour for the grid line at picture coordinate AX (multiple of
; GRID_STEP): every GRID_BIG darker. Keeps BX..DX.
grid_colour:
 push bx
 push cx
 push dx
 xor dx,dx
 mov cx,GRID_BIG
 div cx
 mov al,GRID_COL
 or dx,dx
 jnz .c
 mov al,GRID_COL2
.c:
 call set_area
 pop dx
 pop cx
 pop bx
 ret

; grid lines in the span just painted by span_screen: columns G_X..G_N of
; the picture row BX, window rows G_Y..G_Y1 (ES = state block)
grid_span:
 mov es,[V_LSEG]
 cmp word [es:L_GRID],0
 je .r
 push bx
 ; horizontal line: the row is a multiple of GRID_STEP
 mov ax,bx
 xor dx,dx
 mov cx,GRID_STEP
 div cx
 or dx,dx
 jnz .cols
 mov ax,bx
 call grid_colour
 mov es,[V_LSEG]
 mov ax,[es:G_N]
 inc ax
 call x_of
 mov cx,ax
 mov ax,[es:G_X]
 call x_of
 mov bx,[es:G_Y]
 mov dx,bx
 inc dx
 call fill
.cols:
 mov es,[V_LSEG]
 mov ax,[es:G_X]
 call grid_first
.c1:
 mov es,[V_LSEG]
 cmp ax,[es:G_N]
 ja .done
 push ax
 call grid_colour
 pop ax
 push ax
 call x_of
 mov cx,ax
 inc cx
 mov es,[V_LSEG]
 mov bx,[es:G_Y]
 mov dx,[es:G_Y1]
 call fill
 pop ax
 add ax,GRID_STEP
 jmp .c1
.done:
 mov es,[V_LSEG]                  ; the painting colour again
 mov al,[es:L_DCOL]
 call set_pal_area
 pop bx
.r:
 ret

; brush point AX,BX: square of L_BRUSH x L_BRUSH pixels. Keeps registers.
plot:
 push ax
 push bx
 push cx
 push dx
 push es
 mov es,[V_LSEG]
 mov dx,[es:L_BRUSH]
 pop es
 cmp dx,1
 ja .big
 mov cx,ax
 call hspan
 jmp .r
.big:
 mov cx,dx
 dec cx
 shr cx,1
 sub ax,cx
 sub bx,cx
 mov cx,ax
 add cx,dx
 dec cx
.l:
 call hspan
 inc bx
 dec dx
 jnz .l
.r:
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; colour for drawing: AL = index -> L_DCOL and area colour
set_dcol:
 push es
 mov es,[V_LSEG]
 xor ah,ah
 mov [es:L_DCOL],ax
 pop es
 jmp set_pal_area

; ----------------------------------------------------------------------
; shapes: rectangle / ellipse in S_X0..S_Y1 (normalised), S_KIND 0 = rect,
; 1 = ellipse, S_FILL. Spans of every row first, then outline or fill.
; ----------------------------------------------------------------------
%define MAX_SROW 1024
shape_draw:
 push bp
 mov es,[V_LSEG]
 mov ax,[es:S_Y1]
 sub ax,[es:S_Y0]
 cmp ax,MAX_SROW-1
 jbe .h
 mov ax,MAX_SROW-1
 add ax,[es:S_Y0]
 mov [es:S_Y1],ax
 sub ax,[es:S_Y0]
.h:
 inc ax
 mov [es:S_N],ax
 mov ax,[es:S_X1]
 sub ax,[es:S_X0]
 mov [es:S_A2],ax                 ; doubled radii and centre
 mov ax,[es:S_Y1]
 sub ax,[es:S_Y0]
 mov [es:S_B2],ax
 mov ax,[es:S_X0]
 add ax,[es:S_X1]
 mov [es:S_C2],ax
 xor bp,bp                        ; row index
.spans:
 cmp bp,[es:S_N]
 jae .draw
 mov ax,[es:S_X0]
 mov cx,[es:S_X1]
 cmp word [es:S_KIND],0
 je .store
 ; ellipse through the outer edges of the box (flat tops, no spikes):
 ; B = b2+1, A = a2+1 (doubled radii to the edges), dy2 = 2i - b2,
 ; pixels with |2x - c2| <= w2 = A sqrt((B-dy2)(B+dy2)) / B
 mov bx,[es:S_B2]
 inc bx                           ; B
 mov ax,bp
 shl ax,1
 sub ax,[es:S_B2]                 ; dy2
 mov dx,bx
 sub dx,ax                        ; B - dy2
 add ax,bx                        ; B + dy2
 mul dx                           ; DX:AX = m
 mov cx,6
.sh:
 shl ax,1
 rcl dx,1
 loop .sh
 call isqrt32                     ; AX = 8 sqrt(m)
 mov cx,[es:S_A2]
 inc cx
 mul cx                           ; * A
 mov cx,[es:S_B2]
 inc cx
 shl cx,1
 shl cx,1
 shl cx,1
 div cx                           ; / (8 B), rounded down
 mov cx,ax                        ; w2
 mov ax,[es:S_C2]
 sub ax,cx
 inc ax
 shr ax,1                         ; left
 add cx,[es:S_C2]
 shr cx,1                         ; right
 cmp ax,cx
 jle .store
 xchg ax,cx
.store:
 mov bx,bp
 shl bx,1
 mov [es:bx+L_SPL],ax
 mov [es:bx+L_SPR],cx
 inc bp
 jmp .spans
.draw:
 xor bp,bp
.row:
 mov es,[V_LSEG]
 cmp bp,[es:S_N]
 jb .r1
 pop bp
 ret
.r1:
 mov bx,bp
 shl bx,1
 mov ax,[es:bx+L_SPL]
 mov cx,[es:bx+L_SPR]
 mov dx,[es:S_Y0]
 add dx,bp
 mov [es:S_Y],dx
 cmp word [es:S_FILL],0
 jne .full
 or bp,bp
 jz .full
 mov si,[es:S_N]
 dec si
 cmp bp,si
 je .full
 ; outline: left part up to the neighbour rows, right part likewise
 mov si,[es:bx+L_SPL-2]
 cmp si,[es:bx+L_SPL+2]
 jge .l1
 mov si,[es:bx+L_SPL+2]
.l1:
 dec si                           ; lhi
 cmp si,ax
 jge .l2
 mov si,ax
.l2:
 cmp si,cx
 jle .l3
 mov si,cx
.l3:
 push cx
 mov cx,si
 push bx
 mov bx,dx
 call hspan
 pop bx
 pop cx
 mov si,[es:bx+L_SPR-2]
 cmp si,[es:bx+L_SPR+2]
 jle .q1
 mov si,[es:bx+L_SPR+2]
.q1:
 inc si                           ; rlo
 cmp si,cx
 jle .q2
 mov si,cx
.q2:
 cmp si,ax
 jge .q3
 mov si,ax
.q3:
 mov ax,si
 mov bx,dx
 call hspan
 inc bp
 jmp .row
.full:
 mov bx,dx
 call hspan
 inc bp
 jmp .row

; DX:AX -> AX = floor(sqrt), result < 65536
isqrt32:
 push bx
 push cx
 push si
 push di
 push dx
 mov si,ax
 mov di,dx
 xor bx,bx
 mov cx,0x8000
.l:
 mov ax,bx
 or ax,cx
 push ax
 mul ax
 cmp dx,di
 ja .no
 jb .yes
 cmp ax,si
 ja .no
.yes:
 pop bx
 jmp .n
.no:
 pop ax
.n:
 shr cx,1
 jnz .l
 mov ax,bx
 pop dx
 pop di
 pop si
 pop cx
 pop bx
 ret

; ----------------------------------------------------------------------
; shape tools while dragging
; ----------------------------------------------------------------------
; is V_TOOL a shape (line, ellipse, rectangle)?  ZF = yes
is_shape:
 mov ax,[V_TOOL]
 cmp ax,T_LINE
 jb .no
 cmp ax,T_RECTF
 ja .no
 cmp ax,ax
 ret
.no:
 or ax,0x100                      ; clears ZF
 ret

; draw the shape from L_SHX,L_SHY to L_SHEX,L_SHEY (DI = gstate, colour set)
draw_tool_shape:
 mov es,[V_LSEG]
 mov word [es:L_BRUSH],1
 cmp word [V_TOOL],T_LINE
 jne .box
 call brush_size
 mov [es:L_BRUSH],ax
 mov ax,[es:L_SHX]
 mov bx,[es:L_SHY]
 mov [V_LX],ax
 mov [V_LY],bx
 call plot
 mov es,[V_LSEG]
 mov ax,[es:L_SHEX]
 mov bx,[es:L_SHEY]
 jmp line_to
.box:
 call shape_box                   ; S_X0..S_Y1
 mov es,[V_LSEG]
 mov ax,[V_TOOL]
 sub ax,T_ELL                     ; 0 ell, 1 ell filled, 2 rect, 3 rect filled
 mov bx,ax
 and bx,1
 mov [es:S_FILL],bx
 shr ax,1
 xor ax,1                         ; 1 = ellipse
 mov [es:S_KIND],ax
 jmp shape_draw

; normalised box of the shape -> S_X0..S_Y1 (and AX..DX)
shape_box:
 mov es,[V_LSEG]
 mov ax,[es:L_SHX]
 mov cx,[es:L_SHEX]
 cmp ax,cx
 jle .x
 xchg ax,cx
.x:
 mov bx,[es:L_SHY]
 mov dx,[es:L_SHEY]
 cmp bx,dx
 jle .y
 xchg bx,dx
.y:
 mov [es:S_X0],ax
 mov [es:S_Y0],bx
 mov [es:S_X1],cx
 mov [es:S_Y1],dx
 ret

; rubber band: old preview away, new one on the screen only
shape_preview:
 call restore_prev
 call shape_box
 mov es,[V_LSEG]
 mov [es:L_PB0],ax
 mov [es:L_PB1],bx
 mov [es:L_PB2],cx
 mov [es:L_PB3],dx
 mov word [es:L_PBV],1
 mov word [es:L_PLOT],1
 mov al,[V_COL]
 call set_dcol
 call draw_tool_shape
 mov es,[V_LSEG]
 mov word [es:L_PLOT],0
 ret

; redraw the picture where the last preview was
restore_prev:
 mov es,[V_LSEG]
 cmp word [es:L_PBV],0
 je .r
 mov word [es:L_PBV],0
 ; canvas
 mov ax,[es:L_PB0]
 cmp ax,[V_SX]
 jge .c0
 mov ax,[V_SX]
.c0:
 mov cx,[V_SX]
 add cx,[es:L_NC]
 dec cx
 cmp cx,[es:L_PB2]
 jle .c1
 mov cx,[es:L_PB2]
.c1:
 mov bx,[es:L_PB1]
 cmp bx,[V_SY]
 jge .c2
 mov bx,[V_SY]
.c2:
 mov dx,[V_SY]
 add dx,[es:L_NR]
 dec dx
 cmp dx,[es:L_PB3]
 jle .c3
 mov dx,[es:L_PB3]
.c3:
 cmp ax,cx
 jg .pv
 cmp bx,dx
 jg .pv
 mov [es:D_SX],ax
 mov [es:D_SY],bx
 sub cx,ax
 inc cx
 mov [es:D_NC],cx
 sub dx,bx
 inc dx
 mov [es:D_NR],dx
 mov word [es:D_X0],CX0
 mov ax,[V_SX]
 mov [es:D_BX],ax
 mov word [es:D_Y0],CY0
 mov ax,[V_SY]
 mov [es:D_BY],ax
 mov ax,[V_ZOOM]
 mov [es:D_Z],ax
 call draw_image
.pv:
 mov es,[V_LSEG]
 cmp word [es:L_PW],0
 je .r
 mov cx,[es:L_PW]
 dec cx
 cmp cx,[es:L_PB2]
 jle .p1
 mov cx,[es:L_PB2]
.p1:
 mov dx,[es:L_PH]
 dec dx
 cmp dx,[es:L_PB3]
 jle .p2
 mov dx,[es:L_PB3]
.p2:
 mov ax,[es:L_PB0]
 mov bx,[es:L_PB1]
 cmp ax,cx
 jg .r
 cmp bx,dx
 jg .r
 mov [es:D_SX],ax
 mov [es:D_SY],bx
 sub cx,ax
 inc cx
 mov [es:D_NC],cx
 sub dx,bx
 inc dx
 mov [es:D_NR],dx
 mov ax,[es:L_PVX]
 mov [es:D_X0],ax
 mov word [es:D_Y0],CY0
 mov word [es:D_BX],0
 mov word [es:D_BY],0
 mov word [es:D_Z],8
 call draw_image
.r:
 ret

; image point AX,BX clamped into the picture
clamp_xy:
 or ax,ax
 jge .a
 xor ax,ax
.a:
 cmp ax,[V_W]
 jl .b
 mov ax,[V_W]
 dec ax
.b:
 or bx,bx
 jge .c
 xor bx,bx
.c:
 cmp bx,[V_H]
 jl .d
 mov bx,[V_H]
 dec bx
.d:
 ret

; ----------------------------------------------------------------------
; panel: toolbar, palette, colour fields, hints
; ----------------------------------------------------------------------
draw_panel:
 mov al,7
 call set_area
 xor ax,ax
 mov bx,BAR_H
 mov cx,PANEL_W
 mov dx,[V_VH]
 call fill
 xor si,si
.tb:
 cmp si,NTOOL
 jae .tbd
 push si
 call draw_button
 pop si
 inc si
 jmp .tb
.tbd:
 ; palette 16 x 16
 mov al,8
 call set_area
 mov ax,PX-1
 mov bx,PY-1
 mov cx,PX+16*CELL
 mov dx,PY+16*CELL
 call fill
 xor si,si
.cell:
 cmp si,256
 jae .celld
 mov ax,si
 push si
 call set_pal_area
 pop si
 mov ax,si
 and ax,15
 mov cl,3
 shl ax,cl
 add ax,PX
 mov bx,si
 mov cl,4
 shr bx,cl
 mov cl,3
 shl bx,cl
 add bx,PY
 mov cx,ax
 add cx,CELL-1
 mov dx,bx
 add dx,CELL-1
 push si
 call fill
 pop si
 inc si
 jmp .cell
.celld:
 ; mark the active colour in the palette
 call act_col
 mov si,ax
 and ax,15
 mov cl,3
 shl ax,cl
 add ax,PX-1
 mov bx,si
 mov cl,4
 shr bx,cl
 mov cl,3
 shl bx,cl
 add bx,PY-1
 push ax
 push bx
 mov al,15
 call set_line
 pop bx
 pop ax
 mov cx,ax
 add cx,CELL
 mov dx,bx
 add dx,CELL
 push ax
 push bx
 push cx
 push dx
 call frame
 xor al,al
 call set_line
 pop dx
 pop cx
 pop bx
 pop ax
 dec ax
 dec bx
 inc cx
 inc dx
 call frame
 ; colour fields
 mov al,[V_COL]
 mov si,PX
 mov dx,0
 call draw_field
 mov al,[V_BG]
 mov si,PX+SW_W+8
 mov dx,1
 call draw_field
 xor al,al
 call set_tcol
 mov si,s_fg
 mov ax,PX
 mov bx,SW_Y+SW_H+3
 call text_cs
 mov si,s_bg
 mov ax,PX+SW_W+8
 mov bx,SW_Y+SW_H+3
 call text_cs
 ; "Nr n  R g G g B b" of the active colour
 push di
 mov es,[V_LSEG]
 mov di,L_STAT
 mov si,s_nr
 call copy_cs
 call act_col
 push ax
 call put_num
 mov si,s_sp2
 call copy_cs
 pop ax
 push ds
 mov ds,[V_LSEG]
 mov si,ax
 shl si,1
 add si,ax
 add si,L_PAL
 mov byte [es:di],'R'
 inc di
 lodsb
 xor ah,ah
 call put_num
 mov word [es:di],' G'
 inc di
 inc di
 lodsb
 xor ah,ah
 call put_num
 mov word [es:di],' B'
 inc di
 inc di
 lodsb
 xor ah,ah
 call put_num
 mov byte [es:di],0
 pop ds
 pop di
 mov si,L_STAT
 mov ax,PX
 mov bx,SW_Y+SW_H+17
 call text_l
 ; hints
 mov si,s_hint1
 mov ax,PX
 mov bx,HINT_Y
 call text_cs
 mov si,s_hint2
 mov ax,PX
 mov bx,HINT_Y+12
 call text_cs
 mov si,s_hint3
 mov ax,PX
 mov bx,HINT_Y+24
 call text_cs
 mov si,s_hint4
 mov ax,PX
 mov bx,HINT_Y+36
 call text_cs
 jmp draw_sizes

; colour field: AL = colour, SI = left, DX = field number (0 painting, 1 background)
draw_field:
 push dx
 push si
 call set_pal_area
 pop ax
 push ax
 mov bx,SW_Y
 mov cx,ax
 add cx,SW_W
 mov dx,SW_Y+SW_H
 call fill
 xor al,al
 call set_line
 pop ax
 dec ax
 mov bx,SW_Y-1
 mov cx,ax
 add cx,SW_W+1
 mov dx,SW_Y+SW_H
 call frame4
 pop si
 cmp si,[V_ACT]
 jne .r
 dec ax
 dec bx
 inc cx
 inc dx
 call frame4
 dec ax
 dec bx
 inc cx
 inc dx
 call frame4
.r:
 ret
; frame that keeps AX..DX
frame4:
 push ax
 push bx
 push cx
 push dx
 call frame
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; AX = active colour (painting colour or background)
act_col:
 mov ax,[V_COL]
 cmp word [V_ACT],0
 je .r
 mov ax,[V_BG]
.r:
 xor ah,ah
 ret
; BX = address of the active colour variable
act_var:
 mov bx,V_COL
 cmp word [V_ACT],0
 je .r
 mov bx,V_BG
.r:
 ret

; toolbar button SI (0..NTOOL-1), raised; the selected one sunken and dark
draw_button:
 mov ax,si
 mov cx,TB_H
 mul cx
 add ax,TB_Y
 mov [V_TMP2],ax
 mov [V_TMP3],si
 mov al,7
 cmp si,[V_TOOL]
 jne .c
 mov al,8
.c:
 call set_area
 mov ax,TB_X
 mov bx,[V_TMP2]
 mov cx,TB_X+TB_W
 mov dx,bx
 add dx,TB_H-1
 call fill
 mov al,15
 mov ah,0
 call btn_col
 mov ax,TB_X
 mov bx,[V_TMP2]
 mov cx,TB_X+TB_W
 mov dx,bx
 inc dx
 call fill
 mov ax,TB_X
 mov bx,[V_TMP2]
 mov cx,TB_X+1
 mov dx,bx
 add dx,TB_H-1
 call fill
 mov al,0
 mov ah,15
 call btn_col
 mov ax,TB_X
 mov bx,[V_TMP2]
 add bx,TB_H-2
 mov cx,TB_X+TB_W
 mov dx,bx
 inc dx
 call fill
 mov ax,TB_X+TB_W-1
 mov bx,[V_TMP2]
 mov cx,TB_X+TB_W
 mov dx,bx
 add dx,TB_H-1
 call fill
 mov al,0
 mov ah,15
 call btn_col
 mov si,[V_TMP3]
 mov ax,TB_X+5
 mov bx,[V_TMP2]
 add bx,4
 jmp draw_icon
; area colour AL, or AH on the selected button
btn_col:
 mov si,[V_TMP3]
 cmp si,[V_TOOL]
 jne .s
 mov al,ah
.s:
 jmp set_area

; icon SI at AX,BX in the area colour: runs of set bits as rectangles
draw_icon:
 push bp
 mov bp,si
 mov cl,5
 shl bp,cl                        ; 32 bytes per icon
 add bp,tool_icons
 mov [V_TMP],ax
 xor si,si                        ; row
.row:
 cmp si,16
 jae .done
 mov dx,[cs:bp]
 add bp,2
 xor cx,cx                        ; column
.col:
 cmp cx,16
 jae .nrow
 test dx,0x8000
 jnz .on
 shl dx,1
 inc cx
 jmp .col
.on:
 push cx                          ; run start
.run:
 shl dx,1
 inc cx
 cmp cx,16
 jae .end
 test dx,0x8000
 jnz .run
.end:
 pop ax
 push cx
 push dx
 push bx
 push si
 add cx,[V_TMP]
 add ax,[V_TMP]
 add bx,si
 mov dx,bx
 inc dx
 call fill
 pop si
 pop bx
 pop dx
 pop cx
 jmp .col
.nrow:
 inc si
 jmp .row
.done:
 pop bp
 ret

; click into the panel: CX,DX window coordinates
panel_click:
 cmp cx,TB_X
 jl .pal
 cmp cx,TB_X+TB_W
 jge .pal
 cmp dx,TB_Y
 jl .r
 mov ax,dx
 sub ax,TB_Y
 xor dx,dx
 mov bx,TB_H
 div bx
 cmp ax,NTOOL
 jae .r
 mov [V_TOOL],ax
 jmp refresh_ui
.pal:
 cmp cx,PX
 jl .r
 cmp cx,PX+16*CELL
 jge .r
 cmp dx,PY
 jl .r
 cmp dx,PY+16*CELL
 jge .fields
 mov ax,dx
 sub ax,PY
 and ax,0xfff8
 shl ax,1
 mov bx,cx
 sub bx,PX
 mov cl,3
 shr bx,cl
 add ax,bx
 call act_var
 mov [bx],ax
 jmp refresh_ui
.fields:
 cmp dx,SIZE_Y
 jl .fl
 cmp dx,SIZE_Y+SIZE_B
 jge .r
 mov ax,cx
 sub ax,PX
 xor dx,dx
 mov bx,SIZE_B+4
 div bx
 cmp ax,NSIZE
 jae .r
 call set_size
 jmp refresh_ui
.fl:
 cmp dx,SW_Y
 jl .r
 cmp dx,SW_Y+SW_H
 jge .r
 xor ax,ax
 cmp cx,PX+SW_W+4
 jl .f
 inc ax
.f:
 mov [V_ACT],ax
 jmp refresh_ui
.r:
 ret

tool_name: dw s_n0,s_n1,s_n2,s_n3,s_n4,s_n5,s_n6,s_n7,s_n8,s_n9,s_n10
s_n0: db 'Stift',0
s_n1: db 'Linie',0
s_n2: db 'Ellipse',0
s_n3: db 'Ellipse gef',0x9f,'llt',0
s_n4: db 'Rechteck',0
s_n5: db 'Rechteck gef',0x9f,'llt',0
s_n6: db 'F',0x9f,'llen',0
s_n7: db 'Radierer',0
s_n8: db 'Hand',0
s_n9: db 'Pipette',0
s_n10: db 'Markieren',0
s_fg: db 'Malfarbe',0
s_bg: db 'Hintergrund',0
s_nr: db 'Nr. ',0
s_sp2: db '   ',0
s_hint1: db '+ / -  Lupe      #  Raster',0
s_hint2: db 'A  ans Fenster anpassen',0
s_hint3: db 'U  R',0x9f,'ckg',0x8a,'ngig',0
s_hint4: db ', .   r R g G b B   Farbe',0

%include "icons.inc"
