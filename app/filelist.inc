; SPDX-License-Identifier: MIT
; GeoMaler: file list (FileEnum, GeoWorks 1.28 kernel ordinal 65), taken over
; from the PDF-Betrachter and switched to *.PCX.
;
; FileEnum parameter block on the stack (FileEnum removes the 0x30 bytes):
;   +0 byte search flags  +1 word 0x4000  +3 byte 0x20
;   +4 fptr directory path   +8 word disk handle
;   +12h fptr result buffer  +16h word max entries   +2Ah word skip count
; returns CF = error, BX = entries stored (ENT_SIZE bytes each), DX = more

; list the last folder again, or look for DOCUMENT the first time
relist:
 mov es,[V_LSEG]
 cmp byte [es:L_DIRSET],0
 je .first
 call list_dir
 jnc .r
.first:
 call enum_docs
.r:
 ret

; DOCUMENT next to the start folder or up to two levels above it
enum_docs:
 push ds
 mov ds,[V_LSEG]
 mov si,L_CUR
 mov byte [si],0
 mov cx,120
 KCALL 75                         ; FileGetCurrentPath DS:SI, CX -> BX disk
 pop ds
 jnc .gotcur
 stc
 ret
.gotcur:
 mov [V_DISK],bx
 mov word [V_NENT],0
 mov word [V_NROW],0
 mov word [V_LSEL],0
 mov word [V_LTOP],0
 xor cx,cx
.level:
 push cx
 call build_docdir
 mov es,[V_LSEG]
 mov word [es:L_SKIP],0
 call file_enum
 pop cx
 jnc .ok
 inc cx
 cmp cx,3
 jb .level
 stc
 ret
.ok:
 mov es,[V_LSEG]
 mov byte [es:L_DIRSET],1
 ; fall through

; list L_DIR: "[..]", folders, then the PCX files, each group sorted
list_dir:
 mov word [V_NROW],0
 mov word [V_LSEL],0
 mov word [V_LTOP],0
 mov es,[V_LSEG]
 mov si,L_DIR
.ln:
 cmp byte [es:si],0
 je .le
 inc si
 jmp .ln
.le:
 sub si,L_DIR
 cmp si,1
 jbe .noparent
 mov di,L_NAMES
 mov word [es:di],'[.'
 mov word [es:di+2],'.]'
 mov byte [es:di+4],0
 mov byte [es:di+NAME_TY],2
 mov word [V_NROW],1
.noparent:
 mov al,1
 call enum_pass
 jc .r
 mov al,2
 call enum_pass
.r:
 ret

; AL = pass (1 folders, 2 pictures)
enum_pass:
 mov es,[V_LSEG]
 mov [es:L_PASS],al
 push word [V_NROW]
 mov word [es:L_SKIP],0
 call file_enum
 jc .err
.more:
 mov [V_NENT],bx
 push dx
 call collect_rows
 pop dx
 or dx,dx
 jz .sort
 mov es,[V_LSEG]
 mov ax,[es:L_SKIP]
 add ax,[V_NENT]
 mov [es:L_SKIP],ax
 call file_enum
 jnc .more
.sort:
 pop bx
 mov dx,[V_NROW]
 call sort_rows
 clc
 ret
.err:
 pop bx
 stc
 ret

; sort rows BX .. DX-1 by name
sort_rows:
 push ds
 mov ds,[V_LSEG]
 push ds
 pop es
.outer:
 mov ax,bx
 inc ax
 cmp ax,dx
 jae .done
.inner:
 cmp ax,dx
 jae .next
 push ax
 push bx
 push dx
 mov cl,4
 shl ax,cl
 shl bx,cl
 add ax,L_NAMES
 add bx,L_NAMES
 mov si,bx
 mov di,ax
.cmp:
 mov cl,[si]
 cmp cl,[di]
 ja .swap
 jb .keep
 or cl,cl
 jz .keep
 inc si
 inc di
 jmp .cmp
.swap:
 mov si,bx
 mov di,ax
 mov cx,NAME_SZ/2
.sw:
 mov ax,[si]
 xchg ax,[di]
 mov [si],ax
 inc si
 inc si
 inc di
 inc di
 loop .sw
.keep:
 pop dx
 pop bx
 pop ax
 inc ax
 jmp .inner
.next:
 inc bx
 jmp .outer
.done:
 pop ds
 ret

; L_DIR = current path with CX trailing parts removed + "\DOCUMENT"
build_docdir:
 push ds
 mov ds,[V_LSEG]
 push ds
 pop es
 mov si,L_CUR
 mov di,L_DIR
.cp:
 lodsb
 stosb
 or al,al
 jnz .cp
 dec di
.strip:
 jcxz .trail
.back:
 cmp di,L_DIR
 je .trail
 dec di
 cmp byte [di],'\'
 jne .back
 dec cx
 jmp .strip
.trail:
 cmp di,L_DIR
 je .app
 cmp byte [di-1],'\'
 jne .app
 dec di
.app:
 mov si,s_docdir
.cp2:
 mov al,[cs:si]
 stosb
 inc si
 or al,al
 jnz .cp2
 pop ds
 ret
s_docdir: db '\DOCUMENT',0

; FileEnum of L_DIR into L_ENT. CF = error, BX = entries
file_enum:
 push bp
 sub sp,0x30
 mov bp,sp
 push ss
 pop es
 mov di,sp
 xor ax,ax
 mov cx,0x18
 rep stosw
 mov byte [bp+0],0xfc             ; all files
 mov word [bp+1],0x4000
 mov byte [bp+3],0x20
 mov word [bp+4],L_DIR
 mov ax,[V_LSEG]
 mov [bp+6],ax
 mov ax,[V_DISK]
 mov [bp+8],ax
 mov word [bp+0x12],L_ENT
 mov ax,[V_LSEG]
 mov [bp+0x14],ax
 mov word [bp+0x16],MAX_ENT
 mov es,[V_LSEG]
 mov ax,[es:L_SKIP]
 mov [bp+0x2a],ax
 KCALL 65                         ; FileEnum (pops the block)
 pop bp
 ret

; AX = entry index, DS = state block -> AX = offset of its name
name_ofs:
 push bx
 push cx
 push dx
 mov cx,ENT_SIZE
 mul cx
 add ax,L_ENT+ENT_NAME
 mov bx,ax
 cmp byte [bx],0
 jne .k
 inc ax
.k:
 pop dx
 pop cx
 pop bx
 ret

; append the FileEnum entries of this pass to the list rows
collect_rows:
 push ds
 mov cx,[V_NENT]
 cmp cx,MAX_ENT
 jbe .c1
 xor cx,cx
.c1:
 mov dx,[V_NROW]
 mov ds,[V_LSEG]
 push ds
 pop es
 xor si,si
.e:
 cmp si,cx
 jae .d
 cmp dx,MAX_ROW
 jae .d
 push si
 push cx
 mov ax,si
 call name_ofs
 mov bx,ax
 cmp byte [bx],'.'
 je .no
 cmp byte [bx],0
 je .no
 mov ax,si
 push dx
 mov cx,ENT_SIZE
 mul cx
 pop dx
 mov di,ax
 xor ax,ax
 test byte [L_ENT+di],0x10
 jz .f
 inc al
.f:
 xor di,di
.n:
 cmp di,12
 jae .end
 cmp byte [bx+di],0
 je .end
 inc di
 jmp .n
.end:
 cmp byte [L_PASS],1
 jne .pic
 or al,al
 jz .no
 jmp .take
.pic:
 or al,al
 jnz .no
 cmp di,5
 jb .no
 mov ax,[bx+di-4]
 and ah,0xdf
 cmp ax,'.P'
 jne .no
 mov ax,[bx+di-2]
 and ax,0xdfdf
 cmp ax,'CX'
 jne .no
 xor al,al
.take:
 push ax
 mov cx,di
 mov ax,dx
 push cx
 mov cl,4
 shl ax,cl
 pop cx
 add ax,L_NAMES
 mov di,ax
 pop ax
 mov [di+NAME_TY],al
 or al,al
 jz .cp
 mov byte [di],'['
 inc di
.cp:
 mov si,bx
 rep movsb
 or al,al
 jz .z
 mov byte [di],']'
 inc di
.z:
 mov byte [di],0
 inc dx
.no:
 pop cx
 pop si
 inc si
 jmp .e
.d:
 pop ds
 mov [V_NROW],dx
 ret

; ----------------------------------------------------------------------
; drawing of the list (DI = gstate)
; ----------------------------------------------------------------------
paint_list:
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
 push di
 mov cx,0x1200
 mov dx,12
 xor ah,ah
 KCALL 366                        ; URW Sans 12
 pop di
 mov si,s_ltitle
 mov ax,16
 mov bx,BAR_H+12
 call text_cs
 mov si,L_DIR
 mov ax,80
 mov bx,BAR_H+12
 call text_l
 call set_font
 mov al,8
 call set_tcol
 mov si,s_lhint
 mov ax,16
 mov bx,BAR_H+32
 call text_cs
 push di
 mov cx,0x1200
 mov dx,12
 xor ah,ah
 KCALL 366
 pop di
 cmp word [V_NROW],0
 jne .rows
 xor al,al
 call set_tcol
 mov si,s_none
 mov ax,16
 mov bx,LIST_Y
 call text_cs
 jmp .done
.rows:
 call list_clamp
 mov si,[V_LTOP]
.r:
 cmp si,[V_NROW]
 jae .done
 mov ax,si
 sub ax,[V_LTOP]
 mov cx,ROW_H
 mul cx
 add ax,LIST_Y
 mov bx,ax
 mov dx,bx
 add dx,ROW_H
 add dx,ROW_H
 cmp dx,[V_VH]
 ja .done
 push si
 push bx
 cmp si,[V_LSEL]
 jne .plain
 mov al,1
 call set_area
 pop bx
 push bx
 mov ax,12
 mov cx,[V_VW]
 sub cx,12
 mov dx,bx
 add dx,ROW_H
 call fill
 mov al,15
 call set_tcol
 jmp .name
.plain:
 xor al,al
 call set_tcol
.name:
 pop bx
 pop si
 push si
 mov ax,si
 mov cl,4
 shl ax,cl
 add ax,L_NAMES
 mov si,ax
 mov ax,20
 call text_l
 pop si
 inc si
 jmp .r
.done:
 call set_font
 ret
s_ltitle: db 'Ordner:',0
s_none:   db 'Keine Ordner und PCX-Dateien gefunden.',0
s_lhint:  db 'Klick oder Eingabe ',0x9a,'ffnet  -  [..] oder R',0x9f,'cktaste: Ordner h',0x9a,'her  -  Esc: zur',0x9f,'ck',0

; keep the selection visible
list_clamp:
 mov ax,[V_VH]
 sub ax,LIST_Y+ROW_H
 jg .p
 mov ax,ROW_H
.p:
 xor dx,dx
 mov cx,ROW_H
 div cx
 or ax,ax
 jnz .v
 inc ax
.v:
 mov bx,[V_LSEL]
 cmp bx,[V_LTOP]
 jae .t1
 mov [V_LTOP],bx
.t1:
 mov cx,[V_LTOP]
 add cx,ax
 cmp bx,cx
 jb .t2
 sub bx,ax
 inc bx
 mov [V_LTOP],bx
.t2:
 ret

; open the selected entry: picture, folder or parent folder
open_selected:
 cmp word [V_NROW],0
 jne .go
 ret
.go:
 mov ax,[V_LSEL]
 mov cl,4
 shl ax,cl
 add ax,L_NAMES
 mov bx,ax
 mov es,[V_LSEG]
 mov al,[es:bx+NAME_TY]
 cmp al,1
 je .folder
 cmp al,2
 jne .file
 jmp go_parent
.file:
 push ds
 mov ds,[V_LSEG]
 mov si,L_DIR
 mov di,L_FULL
.c1:
 lodsb
 stosb
 or al,al
 jnz .c1
 dec di
 cmp byte [di-1],'\'
 je .c2
 mov al,'\'
 stosb
.c2:
 mov si,bx
.c3:
 lodsb
 stosb
 or al,al
 jnz .c3
 pop ds
 call pcx_load
 jc .r                            ; message in the status bar, list stays
 call refit
 mov word [V_MODE],0
.r:
 ret
.folder:
 mov di,L_DIR
.f1:
 cmp byte [es:di],0
 je .f2
 inc di
 jmp .f1
.f2:
 cmp di,L_DIR+110
 ja .r
 mov dx,di
 cmp byte [es:di-1],'\'
 je .f3
 mov byte [es:di],'\'
 inc di
.f3:
 inc bx
.f4:
 mov al,[es:bx]
 cmp al,']'
 je .f5
 or al,al
 je .f5
 mov [es:di],al
 inc di
 inc bx
 jmp .f4
.f5:
 mov byte [es:di],0
 push dx
 call list_dir
 pop dx
 jnc .r
 mov es,[V_LSEG]
 mov di,dx
 mov byte [es:di],0
 call list_dir
 ret

; L_DIR one level up and list it
go_parent:
 mov es,[V_LSEG]
 mov di,L_DIR
 xor bx,bx
.p1:
 mov al,[es:di]
 or al,al
 jz .p2
 cmp al,'\'
 jne .p3
 mov bx,di
.p3:
 inc di
 jmp .p1
.p2:
 or bx,bx
 jnz .p5
 cmp byte [es:L_DIR],0
 je .r
 mov word [es:L_DIR],'\'
 jmp .p6
.p5:
 cmp bx,L_DIR
 jne .p4
 cmp byte [es:L_DIR+1],0
 je .r
 inc bx
.p4:
 mov byte [es:bx],0
.p6:
 call list_dir
.r:
 ret
