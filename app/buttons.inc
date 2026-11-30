; SPDX-License-Identifier: MIT
; GeoMaler: raised buttons for the save question (once part of the self-drawn help)

%define H_BTNW    116
%define H_BTNH    22

; button with label CS:SI at x = AX, y = H_BTN
help_button:
 push si
 mov es,[V_LSEG]
 mov bx,[es:H_BTN]
 mov cx,ax
 add cx,H_BTNW
 mov dx,bx
 add dx,H_BTNH
 call bevel
 push ax
 xor al,al
 call set_line
 pop ax
 call frame4
 ; label roughly centred (about 6 pixels per character)
 pop si
 push ax
 push bx
 xor cx,cx
.len:
 cmp byte [cs:si],0
 je .lend
 inc si
 inc cx
 jmp .len
.lend:
 sub si,cx
 mov ax,cx
 mov cl,6
 mul cl
 mov cx,H_BTNW
 sub cx,ax
 sar cx,1
 pop bx
 pop ax
 add ax,cx
 add bx,5
 push ax
 push bx
 xor al,al
 call set_tcol
 pop bx
 pop ax
 jmp text_cs

; raised box AX,BX - CX,DX (grey face, white top/left, dark bottom/right).
; Keeps AX..DX.
bevel:
 push ax
 push bx
 push cx
 push dx
 push ax
 mov al,7
 call set_area
 pop ax
 call fill4
 push ax
 mov al,15
 call set_area
 pop ax
 push dx
 mov dx,bx
 inc dx
 call fill4
 pop dx
 push cx
 mov cx,ax
 inc cx
 call fill4
 pop cx
 push ax
 mov al,8
 call set_area
 pop ax
 push bx
 mov bx,dx
 dec bx
 call fill4
 pop bx
 push ax
 mov ax,cx
 dec ax
 call fill4
 pop ax
 pop dx
 pop cx
 pop bx
 pop ax
 ret
fill4:
 push ax
 push bx
 push cx
 push dx
 call fill
 pop dx
 pop cx
 pop bx
 pop ax
 ret

