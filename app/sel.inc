; SPDX-License-Identifier: MIT
; GeoMaler: Markieren, Ausschneiden, Kopieren, Einfuegen, Alles markieren.
;
; The selection is a box of picture points (L_SX0..L_SY1, inclusive).
; L_SEL: 0 = none, 1 = marked, 2 = pasted ("floating": it can be moved
; with the mouse while L_SEL = 2; the undo block holds the picture without
; it, so moving = take the old place back from the undo block and paste
; the clipboard at the new place).
; The clipboard is GeoMaler's own memory block (L_CSEG): +0 width,
; +2 height, +4 the points row by row. It lives as long as GeoMaler runs,
; so pictures can be copied into other pictures.
; While dragging (tool T_SEL): V_DOWN = 1 marking (rubber band in L_PB0..3),
; V_DOWN = 2 moving the pasted block (grip offset L_MVX/L_MVY).

; ---- mouse ----
; button pressed on the picture with the tool Markieren: AX,BX = point
sel_start:
 mov es,[V_LSEG]
 cmp word [es:L_SEL],2
 jne .new
 cmp ax,[es:L_SX0]
 jl .new
 cmp ax,[es:L_SX1]
 jg .new
 cmp bx,[es:L_SY0]
 jl .new
 cmp bx,[es:L_SY1]
 jg .new
 ; grip the pasted block
 sub ax,[es:L_SX0]
 mov [es:L_MVX],ax
 sub bx,[es:L_SY0]
 mov [es:L_MVY],bx
 mov word [V_DOWN],2
 jmp grab_mouse
.new:
 push ax
 push bx
 call sel_drop
 pop bx
 pop ax
 mov es,[V_LSEG]
 mov [es:L_SHX],ax
 mov [es:L_SHY],bx
 mov [es:L_SHEX],ax
 mov [es:L_SHEY],bx
 mov word [es:L_PBV],0
 mov word [V_DOWN],1
 call grab_mouse
 call begin_direct
 jc .r
 call sel_rubber
 call end_direct
.r:
 ret

; mouse moved with the button held: AX,BX = point (may be off the picture)
sel_drag:
 cmp word [V_DOWN],2
 je sel_move
 call clamp_xy
 mov es,[V_LSEG]
 cmp ax,[es:L_SHEX]
 jne .ch
 cmp bx,[es:L_SHEY]
 je .r
.ch:
 mov [es:L_SHEX],ax
 mov [es:L_SHEY],bx
 call begin_direct
 jc .r
 call sel_rubber
 call end_direct
.r:
 ret

; button released (finish_drag): AX = V_DOWN before
sel_finish:
 cmp ax,1
 jne .r
 call begin_direct
 jc .r
 call restore_frame
 call shape_box                   ; AX..DX, normalised
 mov es,[V_LSEG]
 mov [es:L_SX0],ax
 mov [es:L_SY0],bx
 mov [es:L_SX1],cx
 mov [es:L_SY1],dx
 cmp ax,cx                        ; a mere click: nothing marked
 jne .box
 cmp bx,dx
 je .end
.box:
 mov word [es:L_SEL],1
 call draw_sel
 call set_font
 push di                          ; gstate (set_msg uses DI)
 call sel_status
 pop di
 call draw_status
.end:
 call end_direct
.r:
 ret

; rubber band: old frame away, new one (screen only)
sel_rubber:
 call restore_frame
 call shape_box
 mov es,[V_LSEG]
 mov [es:L_PB0],ax
 mov [es:L_PB1],bx
 mov [es:L_PB2],cx
 mov [es:L_PB3],dx
 mov word [es:L_PBV],1
 jmp draw_frame_box

; move the pasted block so that the grip is at AX,BX
sel_move:
 mov es,[V_LSEG]
 sub ax,[es:L_MVX]
 sub bx,[es:L_MVY]
 call clamp_paste
 mov es,[V_LSEG]
 cmp ax,[es:L_SX0]
 jne .mv
 cmp bx,[es:L_SY0]
 jne .mv
 ret
.mv:
 push ax
 push bx
 ; old place: the picture without the block (undo block)
 mov ax,[es:L_SX0]
 mov bx,[es:L_SY0]
 mov cx,[es:L_SX1]
 mov dx,[es:L_SY1]
 mov [es:L_PB0],ax
 mov [es:L_PB1],bx
 mov [es:L_PB2],cx
 mov [es:L_PB3],dx
 call copy_back
 pop bx
 pop ax
 call paste_at
 mov word [V_DIRTY],1
 ; redraw the union of the old and the new place
 mov es,[V_LSEG]
 mov ax,[es:L_SX0]
 cmp ax,[es:L_PB0]
 jge .u0
 mov [es:L_PB0],ax
.u0:
 mov ax,[es:L_SY0]
 cmp ax,[es:L_PB1]
 jge .u1
 mov [es:L_PB1],ax
.u1:
 mov ax,[es:L_SX1]
 cmp ax,[es:L_PB2]
 jle .u2
 mov [es:L_PB2],ax
.u2:
 mov ax,[es:L_SY1]
 cmp ax,[es:L_PB3]
 jle .u3
 mov [es:L_PB3],ax
.u3:
 mov word [es:L_PBV],1
 call begin_direct
 jc .r
 call restore_prev
 call draw_sel
 call end_direct
.r:
 ret

; ---- drawing ----
; frame of the selection (DI = gstate), after the canvas
draw_sel:
 mov es,[V_LSEG]
 cmp word [es:L_SEL],0
 je .r
 mov ax,[es:L_SX0]
 mov bx,[es:L_SY0]
 mov cx,[es:L_SX1]
 mov dx,[es:L_SY1]
 jmp draw_frame_box
.r:
 ret

; frame around the picture box AX,BX - CX,DX (inclusive) on the canvas:
; black outside, white inside; clipped to the shown part
draw_frame_box:
 mov es,[V_LSEG]
 mov si,[V_SX]
 add si,[es:L_NC]
 dec si                           ; last shown column
 cmp ax,si
 jg .r
 cmp cx,[V_SX]
 jl .r
 cmp cx,si
 jle .c1
 mov cx,si
.c1:
 cmp ax,[V_SX]
 jge .c2
 mov ax,[V_SX]
.c2:
 mov si,[V_SY]
 add si,[es:L_NR]
 dec si
 cmp bx,si
 jg .r
 cmp dx,[V_SY]
 jl .r
 cmp dx,si
 jle .c3
 mov dx,si
.c3:
 cmp bx,[V_SY]
 jge .c4
 mov bx,[V_SY]
.c4:
 ; window coordinates: left/top edge of the first, right/bottom edge
 ; after the last point (exclusive, as GrFillRect)
 push dx
 push cx
 push bx
 call x_of
 mov [es:S_X0],ax
 pop ax
 call y_of
 mov [es:S_Y0],ax
 pop ax
 inc ax
 call x_of
 mov [es:S_X1],ax
 pop ax
 inc ax
 call y_of
 mov [es:S_Y1],ax
 xor al,al
 call set_area
 xor si,si
 call .four
 mov es,[V_LSEG]
 mov ax,[es:S_X1]
 sub ax,[es:S_X0]
 cmp ax,4
 jl .r
 mov ax,[es:S_Y1]
 sub ax,[es:S_Y0]
 cmp ax,4
 jl .r
 mov al,15
 call set_area
 mov si,1
 jmp .four
.r:
 ret
; the four sides, SI pixels inside the box
.four:
 mov es,[V_LSEG]
 mov ax,[es:S_X0]
 add ax,si
 mov bx,[es:S_Y0]
 add bx,si
 mov cx,[es:S_X1]
 sub cx,si
 mov dx,bx
 inc dx
 call fill4                       ; top
 mov es,[V_LSEG]
 mov dx,[es:S_Y1]
 sub dx,si
 mov bx,dx
 dec bx
 call fill4                       ; bottom
 mov es,[V_LSEG]
 mov bx,[es:S_Y0]
 add bx,si
 mov cx,ax
 inc cx
 call fill4                       ; left
 mov es,[V_LSEG]
 mov ax,[es:S_X1]
 sub ax,si
 mov cx,ax
 dec ax
 jmp fill4                        ; right

; take the rubber band (L_PB0..3, if L_PBV) away: its four sides
; (2 points wide) are drawn from the picture again
restore_frame:
 mov es,[V_LSEG]
 cmp word [es:L_PBV],0
 je .r
 push bp
 mov ax,[es:L_PB0]
 mov bx,[es:L_PB1]
 mov cx,[es:L_PB2]
 mov dx,[es:L_PB3]
 push ax
 push bx
 push cx
 push dx
 ; top
 mov dx,bx
 inc dx
 call .side
 ; bottom
 mov bp,sp
 mov ax,[bp+6]
 mov cx,[bp+2]
 mov dx,[bp]
 mov bx,dx
 dec bx
 call .side
 ; left
 mov bp,sp
 mov ax,[bp+6]
 mov bx,[bp+4]
 mov dx,[bp]
 mov cx,ax
 inc cx
 call .side
 ; right
 mov bp,sp
 mov bx,[bp+4]
 mov cx,[bp+2]
 mov dx,[bp]
 mov ax,cx
 dec ax
 call .side
 add sp,8
 pop bp
.r:
 ret
.side:
 mov es,[V_LSEG]
 mov [es:L_PB0],ax
 mov [es:L_PB1],bx
 mov [es:L_PB2],cx
 mov [es:L_PB3],dx
 mov word [es:L_PBV],1
 push bp
 call restore_prev
 pop bp
 ret

; status bar: "Markiert: W x H Punkte"
sel_status:
 mov si,s_marked
 call set_msg
 jmp put_sel_size
put_sel_size:                     ; ES:DI = text end, ES = state block
 mov ax,[es:L_SX1]
 sub ax,[es:L_SX0]
 inc ax
 call put_num
 mov si,s_x
 call copy_cs
 mov ax,[es:L_SY1]
 sub ax,[es:L_SY0]
 inc ax
 call put_num
 mov si,s_points
 call copy_cs
 mov byte [es:di],0
 ret

; ---- selection state ----
; drop the selection (other tool on the picture, undo, other picture);
; its frame goes with a repaint
sel_drop:
 mov es,[V_LSEG]
 cmp word [es:L_SEL],0
 je .r
 mov word [es:L_SEL],0
 call repaint
.r:
 ret

; box of the selection or the whole picture -> L_SX0..L_SY1
sel_or_all:
 mov es,[V_LSEG]
 cmp word [es:L_SEL],0
 je sel_whole
 ret
sel_whole:
 mov es,[V_LSEG]
 mov word [es:L_SX0],0
 mov word [es:L_SY0],0
 mov ax,[V_W]
 dec ax
 mov [es:L_SX1],ax
 mov ax,[V_H]
 dec ax
 mov [es:L_SY1],ax
 ret

; ---- commands (menu Bearbeiten and Ctrl keys) ----
sel_all:
 call sel_whole
 mov word [es:L_SEL],1
 mov word [V_TOOL],T_SEL
 call sel_status
 jmp repaint

sel_copy:
 call sel_or_all
 call clip_alloc
 jc .r
 call copy_out
 mov si,s_copied
 call set_msg
 call put_sel_size
 call refresh_ui
.r:
 ret

sel_cut:
 mov es,[V_LSEG]
 cmp word [es:L_SEL],0
 jne .go
 mov si,s_nosel
 call set_msg
 jmp refresh_bar
.go:
 call clip_alloc
 jc .r
 call copy_out
 call save_undo
 ; fill the box with the background colour
 mov es,[V_LSEG]
 mov word [es:L_SEL],1
 mov bx,[es:L_SY0]
.row:
 mov es,[V_LSEG]
 cmp bx,[es:L_SY1]
 jg .done
 push bx
 mov ax,bx
 mul word [V_W]
 add ax,[es:L_SX0]
 mov di,ax
 mov cx,[es:L_SX1]
 sub cx,[es:L_SX0]
 inc cx
 mov al,[V_BG]
 mov es,[V_ISEG]
 cld
 rep stosb
 pop bx
 inc bx
 jmp .row
.done:
 mov word [V_DIRTY],1
 mov si,s_cut
 call set_msg
 call put_sel_size
 call repaint
.r:
 ret

sel_paste:
 mov es,[V_LSEG]
 cmp word [es:L_CSEG],0
 jne .go
 mov si,s_empty
 call set_msg
 jmp refresh_bar
.go:
 ; place: the selection, otherwise the top left of the shown part
 mov ax,[V_SX]
 mov bx,[V_SY]
 cmp word [es:L_SEL],0
 je .p
 mov ax,[es:L_SX0]
 mov bx,[es:L_SY0]
.p:
 call clamp_paste
 push ax
 push bx
 call clip_palette
 call save_undo
 pop bx
 pop ax
 call paste_at
 mov es,[V_LSEG]
 mov word [es:L_SEL],2
 mov word [V_TOOL],T_SEL
 mov word [V_DIRTY],1
 mov si,s_pasted
 call set_msg
 jmp repaint

; ---- colours ----
; the clipboard keeps the palette of its picture. Pasting into a new,
; untouched picture takes that palette over; otherwise every colour of the
; clipboard becomes the nearest colour of the picture (sum of the red,
; green and blue differences) -> translation table CLIP_XL
clip_palette:
 push ds
 push bp
 cmp word [V_DIRTY],0
 jne .map
 cmp word [V_HASNAME],0
 jne .map
 ; new picture: its palette = the clipboard's
 mov es,[V_LSEG]
 mov ds,[es:L_CSEG]
 mov si,CLIP_PAL
 mov di,L_PAL
 mov cx,768/2
 cld
 rep movsw
 push ds
 pop es
 mov di,CLIP_XL
 xor al,al
.id:
 stosb
 inc al
 jnz .id
 jmp .r
.map:
 mov es,[V_LSEG]                  ; ES: picture palette
 mov ds,[es:L_CSEG]               ; DS: clipboard
 xor bx,bx                        ; clipboard colour
.c:
 mov si,bx
 add si,bx
 add si,bx
 add si,CLIP_PAL
 mov di,L_PAL
 mov ax,bx                        ; same colour at the same index: keep it
 add di,bx
 add di,bx
 add di,bx
 mov dl,[si]
 cmp dl,[es:di]
 jne .scan
 mov dx,[si+1]
 cmp dx,[es:di+1]
 jne .scan
 jmp .set
.scan:
 mov di,L_PAL
 xor cx,cx                        ; candidate
 mov bp,0xffff                    ; best distance
.j:
 xor dx,dx
 mov al,[si]
 sub al,[es:di]
 jnc .a0
 neg al
.a0:
 mov dl,al
 mov al,[si+1]
 sub al,[es:di+1]
 jnc .a1
 neg al
.a1:
 xor ah,ah
 add dx,ax
 mov al,[si+2]
 sub al,[es:di+2]
 jnc .a2
 neg al
.a2:
 xor ah,ah
 add dx,ax
 cmp dx,bp
 jae .nb
 mov bp,dx
 mov [CLIP_XL+bx],cl
 or dx,dx
 jz .found
.nb:
 add di,3
 inc cx
 cmp cx,256
 jb .j
.found:
 jmp .next
.set:
 mov [CLIP_XL+bx],bl
.next:
 inc bx
 cmp bx,256
 jb .c
.r:
 pop bp
 pop ds
 ret

; ---- memory ----
; clipboard block (allocated at the first copy) -> L_CSEG; CF = no memory
clip_alloc:
 mov es,[V_LSEG]
 cmp word [es:L_CSEG],0
 jne .ok
 mov ax,CLIP_SIZE
 mov cx,0xc000
 KCALL 0                          ; MemAlloc zeroed + locked
 jc .no
 mov es,[V_LSEG]
 mov [es:L_CSEG],ax
 mov [es:L_CHAN],bx
.ok:
 clc
 ret
.no:
 mov si,s_clipmem
 call set_msg
 call refresh_bar
 stc
 ret

clip_free:
 cmp word [V_LSEG],0
 je .r
 mov es,[V_LSEG]
 mov bx,[es:L_CHAN]
 or bx,bx
 jz .r
 mov word [es:L_CHAN],0
 mov word [es:L_CSEG],0
 KCALL 2                          ; MemFree
.r:
 ret

; box L_SX0..L_SY1 of the picture -> clipboard
copy_out:
 push ds
 mov es,[V_LSEG]
 mov ax,[es:L_SY0]
 mul word [V_W]
 add ax,[es:L_SX0]
 mov si,ax                        ; first point in the picture
 mov cx,[es:L_SX1]
 sub cx,[es:L_SX0]
 inc cx                           ; width
 mov bx,[es:L_SY1]
 sub bx,[es:L_SY0]
 inc bx                           ; rows
 mov dx,[V_W]
 mov es,[es:L_CSEG]
 mov [es:0],cx
 mov [es:2],bx
 mov di,4
 push word [V_LSEG]
 mov ds,[V_ISEG]
 cld
.row:
 push si
 push cx
 rep movsb
 pop cx
 pop si
 add si,dx
 dec bx
 jnz .row
 ; the palette of the picture goes with it
 pop ds                           ; state block
 mov si,L_PAL
 mov di,CLIP_PAL
 mov cx,768/2
 rep movsw
 pop ds
 ret

; the clipboard into the picture at AX,BX (clamp_paste done); sets the
; selection box to the pasted part (cut at the picture edge)
paste_at:
 push ds
 mov es,[V_LSEG]
 mov [es:L_SX0],ax
 mov [es:L_SY0],bx
 mov ds,[es:L_CSEG]
 mov cx,[0]                       ; clipboard width / height
 mov si,[2]
 pop ds
 push ds
 mov dx,[V_W]                     ; width to copy: min(clip, W - x)
 sub dx,ax
 cmp cx,dx
 jbe .w
 mov cx,dx
.w:
 mov dx,[V_H]                     ; rows: min(clip, H - y)
 sub dx,bx
 cmp si,dx
 jbe .h
 mov si,dx
.h:
 mov dx,ax
 add dx,cx
 dec dx
 mov [es:L_SX1],dx
 mov dx,bx
 add dx,si
 dec dx
 mov [es:L_SY1],dx
 push cx
 push ax
 mov ax,bx
 mul word [V_W]
 pop dx
 add ax,dx
 mov di,ax                        ; first point in the picture
 pop cx
 push bp
 mov bp,si                        ; rows
 mov dx,[V_W]                     ; picture width
 mov ax,[es:L_CSEG]
 mov es,[V_ISEG]
 mov ds,ax
 mov ax,[0]                       ; clipboard row length
 mov si,4
 mov bx,CLIP_XL                   ; colour translation (clip_palette)
 cld
.row:
 push si
 push di
 push cx
.px:
 push ax
 lodsb
 xlat
 stosb
 pop ax
 loop .px
 pop cx
 pop di
 pop si
 add si,ax
 add di,dx
 dec bp
 jnz .row
 pop bp
 pop ds
 ret

; the box L_PB0..L_PB3 of the picture back from the undo block
copy_back:
 push ds
 mov es,[V_LSEG]
 mov ax,[es:L_PB1]
 mul word [V_W]
 add ax,[es:L_PB0]
 mov si,ax
 mov cx,[es:L_PB2]
 sub cx,[es:L_PB0]
 inc cx
 mov bx,[es:L_PB3]
 sub bx,[es:L_PB1]
 inc bx
 mov dx,[V_W]
 mov es,[V_ISEG]
 mov ds,[V_USEG]
 cld
.row:
 push si
 push cx
 mov di,si
 rep movsb
 pop cx
 pop si
 add si,dx
 dec bx
 jnz .row
 pop ds
 ret

; place AX,BX for the clipboard: the block stays inside the picture where
; it fits (0 <= x <= W - width), otherwise at 0
clamp_paste:
 push ds
 mov es,[V_LSEG]
 mov ds,[es:L_CSEG]
 mov cx,[0]
 mov dx,[2]
 pop ds
 mov si,[V_W]
 sub si,cx
 jge .x
 xor si,si
.x:
 cmp ax,si
 jle .x1
 mov ax,si
.x1:
 or ax,ax
 jge .x2
 xor ax,ax
.x2:
 mov si,[V_H]
 sub si,dx
 jge .y
 xor si,si
.y:
 cmp bx,si
 jle .y1
 mov bx,si
.y1:
 or bx,bx
 jge .y2
 xor bx,bx
.y2:
 ret

s_marked:  db 'Markiert: ',0
s_copied:  db 'Kopiert: ',0
s_cut:     db 'Ausgeschnitten: ',0
s_x:       db ' x ',0
s_points:  db ' Punkte',0
s_pasted:  db 'Eingef',0x9f,'gt - mit der Maus an die richtige Stelle ziehen',0
s_nosel:   db 'Erst einen Bereich markieren (Werkzeug Markieren, Taste M)',0
s_empty:   db 'Die Zwischenablage ist leer - erst etwas kopieren',0
s_clipmem: db 'Zu wenig Speicher f',0x9f,'r die Zwischenablage',0
