; SPDX-License-Identifier: MIT
; GeoMaler 0.3: brush sizes, mark under the mouse, save question,
; rescue copy in STATE when the program is left with a changed picture.

; ----------------------------------------------------------------------
; brush sizes (pen and line share one, the eraser has its own)
; ----------------------------------------------------------------------
size_tab: db 1,2,3,5,8

; AX = index of the size for the current tool, BX = its variable
size_var:
 mov bx,L_PSIZE
 cmp word [V_TOOL],T_ERASE
 jne .r
 mov bx,L_ESIZE
.r:
 ret

; AX = brush size in pixels for the current tool
brush_size:
 push bx
 push es
 mov es,[V_LSEG]
 call size_var
 mov bx,[es:bx]
 mov al,[cs:size_tab+bx]
 xor ah,ah
 pop es
 pop bx
 ret

; AX = size index for the current tool
set_size:
 push bx
 push es
 mov es,[V_LSEG]
 call size_var
 mov [es:bx],ax
 pop es
 pop bx
 ret

; AX = -1 / +1
step_size:
 push bx
 push es
 mov es,[V_LSEG]
 call size_var
 add ax,[es:bx]
 jge .a
 xor ax,ax
.a:
 cmp ax,NSIZE-1
 jbe .b
 mov ax,NSIZE-1
.b:
 mov [es:bx],ax
 pop es
 pop bx
 ret

draw_sizes:
 xor al,al
 call set_tcol
 mov si,s_size
 mov ax,PX
 mov bx,SIZE_Y-14
 call text_cs
 xor si,si
.box:
 cmp si,NSIZE
 jb .b1
 ret
.b1:
 mov [V_TMP3],si
 call size_box
 call bevel
 mov es,[V_LSEG]
 call size_var
 mov bx,[es:bx]
 cmp bx,[V_TMP3]
 jne .plain
 mov al,8                         ; selected: dark face, white square
 call set_area
 call size_box
 inc ax
 inc bx
 dec cx
 dec dx
 call fill
 mov al,15
 call set_area
 jmp .dot
.plain:
 xor al,al
 call set_area
.dot:
 mov si,[V_TMP3]
 mov dl,[cs:size_tab+si]
 xor dh,dh
 shl dx,1
 cmp dx,14
 jbe .d1
 mov dx,14
.d1:
 mov [V_TMP2],dx
 call size_box
 mov cx,SIZE_B
 sub cx,[V_TMP2]
 shr cx,1
 add ax,cx
 add bx,cx
 mov cx,ax
 add cx,[V_TMP2]
 mov dx,bx
 add dx,[V_TMP2]
 call fill
 mov si,[V_TMP3]
 inc si
 jmp .box

; box of size button [V_TMP3] -> AX,BX,CX,DX
size_box:
 mov ax,[V_TMP3]
 mov cx,SIZE_B+4
 mul cx
 add ax,PX
 mov bx,SIZE_Y
 mov cx,ax
 add cx,SIZE_B
 mov dx,bx
 add dx,SIZE_B
 ret

s_size: db 'Strichst',0x8a,'rke',0

; ----------------------------------------------------------------------
; the point under the mouse: its coordinates in the status bar
; ----------------------------------------------------------------------
; CX,DX window coordinates (mouse moved, no button)
hover_move:
 cmp cx,CX0
 jl hover_off
 cmp dx,CY0
 jl hover_off
 call to_image
 mov es,[V_LSEG]
 mov cx,ax
 sub cx,[V_SX]
 cmp cx,[es:L_NC]
 jae hover_off
 mov cx,bx
 sub cx,[V_SY]
 cmp cx,[es:L_NR]
 jae hover_off
 cmp word [es:L_HOVV],0
 je .new
 cmp ax,[es:L_HOVX]
 jne .new
 cmp bx,[es:L_HOVY]
 je .r
.new:
 push ax
 push bx
 call begin_direct
 pop bx
 pop ax
 jc .r
 push ax
 push bx
 call hover_erase
 pop bx
 pop ax
 mov es,[V_LSEG]
 mov [es:L_HOVX],ax
 mov [es:L_HOVY],bx
 mov word [es:L_HOVV],1
 ; no frame under the mouse pointer any more: the screen driver keeps what
 ; lies under the pointer and put old pixels back (white trail in the
 ; grid); the position is shown in the status bar only
 call set_font
 call draw_status
 call end_direct
.r:
 ret

; DI = gstate: picture back where the mark was
hover_erase:
 mov es,[V_LSEG]
 mov word [es:L_HOVV],0
 ret

; remove the mark (mouse left the picture, or a click)
hover_off:
 mov es,[V_LSEG]
 cmp word [es:L_HOVV],0
 je .r
 call begin_direct
 jc .r
 call hover_erase
 call set_font
 call draw_status
 call end_direct
.r:
 ret

; ----------------------------------------------------------------------
; save question before "Neu" / "Oeffnen" (mode 5)
; ----------------------------------------------------------------------
%define ASK_W 440
%define ASK_H 120
paint_ask:
 mov ax,[V_VW]
 sub ax,ASK_W
 sar ax,1
 jge .x
 xor ax,ax
.x:
 mov es,[V_LSEG]
 mov [es:L_ASKX],ax
 mov word [es:L_ASKY],BAR_H+50
 ; shadow, box, title
 push ax
 xor al,al
 call set_area
 pop ax
 mov bx,BAR_H+50+4
 add ax,4
 mov cx,ax
 add cx,ASK_W
 mov dx,bx
 add dx,ASK_H
 call fill
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 mov bx,[es:L_ASKY]
 mov cx,ax
 add cx,ASK_W
 mov dx,bx
 add dx,ASK_H
 call bevel
 push ax
 xor al,al
 call set_line
 pop ax
 call frame4
 push ax
 mov al,8
 call set_area
 pop ax
 inc ax
 inc bx
 dec cx
 mov dx,bx
 add dx,18
 call fill
 mov al,15
 call set_tcol
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 add ax,10
 mov bx,[es:L_ASKY]
 add bx,3
 mov si,s_ask_t
 call text_cs
 xor al,al
 call set_tcol
 ; "Das Bild NAME wurde geaendert."
 push di
 mov es,[V_LSEG]
 mov di,L_STAT
 mov si,s_ask_1
 call copy_cs
 call put_name
 mov si,s_ask_2
 call copy_cs
 mov byte [es:di],0
 pop di
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 add ax,16
 mov bx,[es:L_ASKY]
 add bx,30
 mov si,L_STAT
 call text_l
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 add ax,16
 mov bx,[es:L_ASKY]
 add bx,46
 mov si,s_ask_3
 call text_cs
 ; buttons (help_button draws at H_BTN)
 mov es,[V_LSEG]
 mov ax,[es:L_ASKY]
 add ax,ASK_H-34
 mov [es:H_BTN],ax
 mov ax,[es:L_ASKX]
 add ax,14
 mov si,s_ask_b0
 call help_button
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 add ax,(ASK_W-H_BTNW)/2
 mov si,s_ask_b1
 call help_button
 mov es,[V_LSEG]
 mov ax,[es:L_ASKX]
 add ax,ASK_W-14-H_BTNW
 mov si,s_ask_b2
 jmp help_button

; click in the question: CX,DX
ask_click:
 mov es,[V_LSEG]
 mov ax,[es:L_ASKY]
 add ax,ASK_H-34
 cmp dx,ax
 jl .r
 add ax,H_BTNH
 cmp dx,ax
 jge .r
 mov ax,[es:L_ASKX]
 add ax,14
 cmp cx,ax
 jl .r
 add ax,H_BTNW
 cmp cx,ax
 jl ask_save
 mov ax,[es:L_ASKX]
 add ax,(ASK_W-H_BTNW)/2
 cmp cx,ax
 jl .r
 add ax,H_BTNW
 cmp cx,ax
 jl ask_discard
 mov ax,[es:L_ASKX]
 add ax,ASK_W-14-H_BTNW
 cmp cx,ax
 jl .r
 add ax,H_BTNW
 cmp cx,ax
 jl ask_cancel
.r:
 ret

; Eingabe / S = speichern, N = nicht speichern, Esc = abbrechen
ask_key:
 cmp cl,0x0d
 je ask_save
 cmp cl,0x1b
 je ask_cancel
 mov al,cl
 or al,0x20
 cmp al,'s'
 je ask_save
 cmp al,'n'
 je ask_discard
 cmp al,'a'
 je ask_cancel
 ret

ask_save:
 mov word [V_MODE],0
 cmp word [V_HASNAME],0
 je .name
 call pcx_save
 jc .fail
 jmp do_pending
.fail:
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
 jmp repaint
.name:
 call repaint
 jmp save_dialog                  ; fs_action carries out L_PEND
ask_discard:
 mov word [V_MODE],0
 jmp do_pending
ask_cancel:
 mov word [V_MODE],0
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
 jmp repaint

s_ask_t:  db 'GeoMaler',0
s_ask_1:  db 'Das Bild ',0xe3,0
s_ask_2:  db 0xd2,' wurde ge',0x8a,'ndert.',0
s_ask_3:  db 'Sollen die ',0x80,'nderungen gespeichert werden?',0
s_ask_b0: db 'Speichern',0
s_ask_b1: db 'Nicht speichern',0
s_ask_b2: db 'Abbrechen',0

; ----------------------------------------------------------------------
; rescue copy: STATE\GMRETTE.PCX
; ----------------------------------------------------------------------
; current folder = GEOWORKS\STATE (as the Schnecke does for its high score)
goto_state:
 mov ax,0
 KCALL 76                         ; FileSetStandardPath SP_TOP
 push ds
 push cs
 pop ds
 mov bx,0
 mov dx,s_statedir
 KCALL 51                         ; FileSetCurrentPath
 pop ds
 ret

rescue_name:
 mov es,[V_LSEG]
 mov di,L_FULL
 mov si,s_rescue
 call copy_cs
 mov byte [es:di],0
 ret

; leaving with a changed picture: write the rescue copy
rescue_save:
 cmp word [V_INIT],0
 je .r
 cmp word [V_DIRTY],0
 je .r
 KCALL 73                         ; FilePushDir
 call goto_state
 call rescue_name
 call pcx_save
 KCALL 74                         ; FilePopDir
.r:
 ret

; at the start: a rescue copy there?  load it, then empty the file
rescue_load:
 KCALL 73
 call goto_state
 call rescue_name
 call pcx_load
 jc .none
 mov word [V_HASNAME],0
 mov word [V_DIRTY],1
 push ds
 mov ds,[V_LSEG]
 mov dx,L_FULL
 mov ax,0x00c1
 xor cx,cx
 KCALL 53                         ; FileCreate: empty the rescue file
 pop ds
 jc .msg
 mov bx,ax
 mov al,0
 KCALL 54
.msg:
 call refit
 mov si,s_rescued
 call set_msg
 jmp .out
.none:
 mov word [V_MSG],0
.out:
 mov es,[V_LSEG]
 mov byte [es:L_FULL],0
 KCALL 74
 ret

s_statedir: db 'STATE',0
s_rescue:   db 'GMRETTE.PCX',0
s_rescued:  db 'Ungespeichertes Bild vom letzten Mal wiederhergestellt (Datei / Speichern unter)',0
