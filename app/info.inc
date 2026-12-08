; SPDX-License-Identifier: MIT
; info.inc - "Info über GeoMaler", taken over from GeoZeit 1.4 / BeispielApp /
; Zeichensatz Tabelle.
;
; The dialog is a real GenSummons (built by icon/postbuild.pl) in an
; invisible group at the end of the Datei menu; the menu item "Info über GeoMaler"
; (method 0x0C05) opens it, GeoWorks centres it on the screen. It holds a GenView of fixed size
; INFO_W x INFO_H whose output is the process (method 0x49 below): name,
; version, JME logo, copyright and notes, every line centred with the
; Berkeley widths (berkwidth.inc). Below it the reply bar with "OK" (state
; 0x80 closes the dialog, moniker byte 0xFE + accelerator 0x0F1B = ESC).
; The main view has our Vis object as output, so every exposure the process
; gets belongs to the info view.

%define I_DLG      0x9A     ; GenSummons "Info über GeoMaler" (icon/postbuild.pl)
%define INFO_W     360      ; drawing area of the info dialog (also postbuild.pl)
%define INFO_H     300
%define INFO_FONT  0x0202   ; Berkeley (bitmap: 9, 10, 12, 14, 18 point)

; Datei > Info über GeoMaler: open the dialog (MSG_GEN_INTERACTION_INITIATE)
menu_info:
 cmp word [V_INIT],0
 je .r
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle -> BX
 mov ax,0x4197                    ; open
 mov si,I_DLG
 mov di,0x80c0
 KCALL 169                        ; ObjMessage (call)
.r:
 retf

; MSG_META_EXPOSED (0x49), CX = window
info_exposed:
 mov di,cx
 KCALL 211                        ; GrCreateState
 KCALL 446                        ; GrBeginUpdate
 call info_bounds
 call paint_info
 KCALL 447                        ; GrEndUpdate
 KCALL 212                        ; GrDestroyState
 retf

; DI = gstate: size to V_IW/V_IH, origin on the visible corner
info_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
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
 mov [V_IW],cx
 mov [V_IH],dx
 ret

; everything centred, like "Info über FreeGEOS Test" / BeispielApp
paint_info:
 mov al,7                         ; dialog grey (Motif)
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,[V_IW]
 mov dx,[V_IH]
 call fill
 xor al,al
 call set_tcol
 mov ax,18
 call info_font
 mov si,s_iname
 mov bx,8
 call center_cs
 mov ax,12
 call info_font
 mov si,s_iver
 mov bx,34
 call center_cs
 mov si,s_ifor
 mov bx,52
 call center_cs
 ; logo 72x72 centred
 mov ax,[V_IW]
 sub ax,72
 sar ax,1
 mov bx,76
 push di
 push ds
 push cs
 pop ds
 mov si,logo_bmp
 xor dx,dx                        ; no callback
 xor cx,cx
 KCALL 326                        ; GrDrawBitmap
 pop ds
 pop di
 mov si,s_icopy
 mov bx,158
 call center_cs
 mov si,s_iauth
 mov bx,176
 call center_cs
 mov si,s_ilic
 mov bx,200
 call center_cs
 mov si,s_idesc
 mov bx,218
 call center_cs
 mov si,s_ifile
 mov bx,236
 call center_cs
 mov si,s_istate
 mov bx,254
 call center_cs
 mov ax,10
 call info_font
 mov si,s_ibuild
 mov bx,280
 jmp center_cs

; AX = point size (9, 10, 12, 14, 18): Berkeley, plain; width table -> V_WTAB
info_font:
 push di
 mov bx,bw9
 cmp ax,10
 jb .t
 mov bx,bw10
 cmp ax,12
 jb .t
 mov bx,bw12
 cmp ax,14
 jb .t
 mov bx,bw14
 cmp ax,18
 jb .t
 mov bx,bw18
.t:
 mov [V_WTAB],bx
 mov dx,ax
 mov cx,INFO_FONT
 xor ah,ah
 KCALL 366                        ; GrSetFont
 pop di
 push di
 mov ax,0xff00
 KCALL 362                        ; plain style
 pop di
 ret

; CS:SI NUL text, centred horizontally in the info view at line BX
center_cs:
 push bx
 xor dx,dx                        ; width in pixels
 push si
.w:
 mov al,[cs:si]
 or al,al
 jz .e
 inc si
 sub al,0x20
 jb .w
 xor ah,ah
 mov bx,ax
 add bx,[V_WTAB]
 mov al,[cs:bx]
 xor ah,ah
 add dx,ax
 jmp .w
.e:
 pop si
 pop bx
 mov ax,[V_IW]
 sub ax,dx
 sar ax,1
 jns .x
 xor ax,ax
.x:
 jmp text_cs

; GEOS character set: 0x9F u, 0x9A o umlaut, 0xA9 copyright
s_iname:  db 'GeoMaler',0
s_iver:   db 'Version 1.0',0
s_ifor:   db 'f',0x9f,'r GeoWorks 1.*',0
s_icopy:  db '2026 ',0xa9,' by M',0x9a,'llerjaner',0
s_iauth:  db 'Johannes M',0x9a,'ller, Syhra',0
s_ilic:   db 'MIT-Lizenz',0
s_idesc:  db 'Bitmap-Malprogramm mit 256 Farben',0
s_ifile:  db 'PCX-Bilder bis 64000 Punkte (z. B. 320 x 200)',0
s_istate: db 'Rettungskopie in STATE\GMRETTE.PCX',0
s_ibuild: db 'Build: 20261208-GM10',0
