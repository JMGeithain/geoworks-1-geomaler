; SPDX-License-Identifier: MIT
; fdlg.inc - the GeoWorks file dialogs "Öffnen" and "Speichern unter" with
; the real file selector of GeoWorks (GenFileSelector, UI class 99), as in
; the PDF-Betrachter 1.0 and the Font-Installer (there read from the Viewer
; and GeoWrite). icon/postbuild.pl builds in the interface block:
;   GenSummons OD_DLG  "Bild zum Öffnen wählen"
;     GenFileSelector OD_FS (mask *.PCX, folders, DOS files)
;     reply bar: "Öffnen" (default) and "Abbruch" (Esc)
;   GenSummons SD_DLG  "Bild speichern unter"
;     GenFileSelector SD_FS (mask *.PCX: the folder to save in)
;     GenText SD_NAME (name, up to 8 characters; .PCX is added)
;     reply bar: "Speichern" (default) and "Abbruch" (Esc)
; Both selectors and all buttons send 0x0C0D to the process (fs_action);
; V_FSD says which dialog is open (1 Öffnen, 2 Speichern unter).
;   - from a button: CX:DX = the button (interface block, chunk)
;   - from a selector: BP = entry flags; 0x2000 = opened (double click or
;     the Öffnen button via 0x421A), 0xC000 = folder or disk, 0x1000 = empty
;   - CX = DX = 0xFFFF: queued by ourselves after closing the dialog:
;     now load or save (the selector may still wait for our handler)
; Selector messages: 0x4200 current entry (CX:DX buffer for the name, 36
; bytes; CX = 0: flags only -> BP), 0x4202 folder (CX:DX, 104 bytes -> BP
; disk), 0x4203 set the folder (CX:DX, BP disk), 0x421A open entry (CX).
; Text: 0x2200 set (DX:BP), 0x2204 copy out (-> AX block, CX length).
; Dialogs: 0x4197 open, 0x419B dismiss.
; Both start in the folder of the current picture, the first time in
; GEOWORKS\DOCUMENT.

%define UI_RES    3         ; interface block
%define OD_DLG    0xB0      ; chunks: icon/postbuild.pl checks them
%define OD_FS     0xB8
%define OD_OPEN   0xC0
%define SD_DLG    0xCA
%define SD_FS     0xD2
%define SD_NAME   0xD6
%define SD_SAVE   0xE0
%define SD_CANCEL 0xE6

; AX message, SI object in the interface block, CX DX BP -> AX CX DX BP
fd_call:
 push bx
 push di
 push ax
 push cx
 push dx
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle -> BX
 pop dx
 pop cx
 pop ax
 mov di,0x8080                    ; call, fix up DS
 KCALL 169                        ; ObjMessage
 pop di
 pop bx
 ret
; same, sent (no answer)
fd_send:
 push bx
 push di
 push ax
 mov bx,UI_RES
 KCALL 150
 pop ax
 xor di,di
 KCALL 169
 pop di
 pop bx
 ret

; folder to start in -> CX:DX path, BP disk: the folder of the picture,
; the first time GEOWORKS\DOCUMENT (SP_TOP + "\DOCUMENT")
fd_start:
 mov es,[V_LSEG]
 cmp byte [es:L_DIRSET],0
 je .doc
 mov cx,[V_LSEG]
 mov dx,L_DIR
 mov bp,[V_DISK]
 clc
 ret
.doc:
 KCALL 73                         ; FilePushDir
 mov ax,0                         ; SP_TOP: the GEOWORKS directory
 KCALL 76                         ; FileSetStandardPath
 push ds
 mov ds,[V_LSEG]
 mov si,L_DIR
 mov byte [si],0
 mov cx,100
 KCALL 75                         ; FileGetCurrentPath DS:SI -> BX disk
 pop ds
 pushf
 push bx
 KCALL 74                         ; FilePopDir
 pop bp
 popf
 jc .r
 mov [V_DISK],bp
 mov es,[V_LSEG]
 mov di,L_DIR
.e:
 cmp byte [es:di],0
 je .e2
 inc di
 jmp .e
.e2:
 cmp di,L_DIR
 je .e3
 cmp byte [es:di-1],'\'
 jne .e3
 dec di
.e3:
 mov si,s_docdir                  ; "\DOCUMENT"
.e4:
 mov al,[cs:si]
 stosb
 inc si
 or al,al
 jnz .e4
 mov byte [es:L_DIRSET],1
 mov cx,[V_LSEG]
 mov dx,L_DIR
 clc
.r:
 ret
s_docdir: db '\DOCUMENT',0

; Datei > Öffnen (after the question about changes)
open_dialog:
 mov word [V_FSD],1
 push bp
 call fd_start
 jc .go
 mov ax,0x4203                    ; set the folder
 mov si,OD_FS
 call fd_call
.go:
 pop bp
 mov ax,0x4197                    ; open the dialog
 mov si,OD_DLG
 jmp fd_send

; Datei > Speichern unter (also Speichern without a name): the name field
; holds the name of the picture, else BILD
save_dialog:
 mov word [V_FSD],2
 call name_stem
 push bp
 mov ax,0x2200
 xor cx,cx
 mov dx,[V_LSEG]
 mov bp,L_NAME
 mov si,SD_NAME
 call fd_call
 call fd_start
 jc .go
 mov ax,0x4203
 mov si,SD_FS
 call fd_call
.go:
 pop bp
 mov ax,0x4197
 mov si,SD_DLG
 jmp fd_send

; L_NAME = name of the picture without .PCX, else BILD
name_stem:
 mov es,[V_LSEG]
 mov di,L_NAME
 cmp word [V_HASNAME],0
 je .def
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
 ret
.def:
 mov si,s_defname
 call copy_cs
 mov byte [es:di],0
 ret
s_defname: db 'BILD',0

; ---- method 0x0C0D: selectors and buttons of both dialogs ----
fs_action:
 cmp word [V_INIT],0
 jne .ok
 retf
.ok:
 cmp cx,0xffff                    ; queued by ourselves: load / save now
 jne .notq
 cmp dx,0xffff
 jne .notq
 jmp .doit
.notq:
 push cx
 push dx
 mov bx,UI_RES
 KCALL 150
 pop dx
 pop cx
 cmp cx,bx                        ; from a button?
 jne .fromfs
 cmp dx,OD_OPEN
 je .openbtn
 cmp dx,SD_SAVE
 jne .nsave
 jmp .savebtn
.nsave:
 cmp dx,SD_CANCEL
 jne .fromfs
 mov word [V_FSD],0               ; Abbruch: no waiting action
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
 retf
.openbtn:
 xor cx,cx
 mov ax,0x4200                    ; current entry -> BP flags
 mov si,OD_FS
 call fd_call
 test bp,0x1000                   ; empty folder
 jnz .r
 mov cx,bp
 and ch,0x07
 mov ax,0x421a                    ; open it (folder: enter; file: back here)
 mov si,OD_FS
 call fd_call
.r:
 retf
 ; ---- from a selector ----
.fromfs:
 test bp,0x2000                   ; opened?
 jz .r
 test bp,0xc000                   ; folder or disk: the selector goes there
 jnz .r
 cmp word [V_FSD],2
 jne .openfile
 ; Speichern unter: a picture double clicked -> its name into the field
 mov si,SD_FS
 call fs_entry                    ; L_NAME = name of the entry, without .PCX
 mov ax,0x2200
 xor cx,cx
 mov dx,[V_LSEG]
 push bp
 mov bp,L_NAME
 mov si,SD_NAME
 call fd_call
 pop bp
 retf
.openfile:
 cmp word [V_FSD],1
 jne .r
 mov si,OD_FS
 call fs_folder
 call fs_entry_full
 mov si,OD_DLG
 jmp .queue
 ; ---- "Speichern": folder of the selector, name from the field ----
.savebtn:
 call fetch_name
 mov es,[V_LSEG]
 cmp byte [es:L_NAME],0
 jne .named
 mov si,s_noname
 call set_msg
 call refresh_bar
 retf
.named:
 mov si,SD_FS
 call fs_folder
 ; L_FULL = folder \ NAME.PCX
 mov es,[V_LSEG]
 mov di,L_FULL
 call put_dir
 push ds
 mov ds,[V_LSEG]
 mov si,L_NAME
 call cat_str
 pop ds
 mov si,s_pcx
 call copy_cs
 mov byte [es:di],0
 mov si,SD_DLG
.queue:
 ; close the dialog, then go on from our own queue
 mov ax,0x419b
 call fd_send
 KCALL 149                        ; GeodeGetProcessHandle -> BX
 mov ax,0x0c0d
 mov cx,0xffff
 mov dx,0xffff
 mov di,0x4000                    ; force queue
 KCALL 169
 retf
 ; ---- now: open or save L_FULL in the folder L_DIR of V_DISK ----
.doit:
 push ds
 mov bx,[V_DISK]
 mov ds,[V_LSEG]
 mov dx,L_DIR
 KCALL 51                         ; FileSetCurrentPath BX, DS:DX
 pop ds
 mov ax,[V_FSD]
 mov word [V_FSD],0
 mov word [V_MODE],0
 cmp ax,2
 je .save
 call pcx_load                    ; error: message in the status bar
 jc .shown
 call refit
.shown:
 call repaint
 retf
.save:
 mov word [V_HASNAME],1
 call pcx_save
 jc .fail
 call do_pending
 call repaint
 retf
.fail:
 mov es,[V_LSEG]
 mov word [es:L_PEND],0
 call repaint
 retf

; folder of the selector SI -> L_DIR, V_DISK
fs_folder:
 push bp
 mov ax,0x4202
 mov cx,[V_LSEG]
 mov dx,L_DIR
 call fd_call
 mov [V_DISK],bp
 mov es,[V_LSEG]
 mov byte [es:L_DIR+104],0
 mov byte [es:L_DIRSET],1
 pop bp
 ret

; ES:DI = L_DIR with a "\" at the end (ES = state block)
put_dir:
 push ds
 mov ds,[V_LSEG]
 mov si,L_DIR
 call cat_str
 pop ds
 cmp di,L_FULL
 je .r
 cmp byte [es:di-1],'\'
 je .r
 mov al,'\'
 stosb
.r:
 ret

; name of the current entry of selector SI -> L_FULL = L_DIR \ name
fs_entry_full:
 call fs_name
 mov es,[V_LSEG]
 mov di,L_FULL
 call put_dir
 push ds
 mov ds,[V_LSEG]
 mov si,L_IO
 call cat_str
 pop ds
 mov byte [es:di],0
 ret
; name of the current entry -> L_IO (NUL terminated, at most 36 bytes)
fs_name:
 push bp
 mov ax,0x4200
 mov cx,[V_LSEG]
 mov dx,L_IO
 call fd_call
 mov es,[V_LSEG]
 mov byte [es:L_IO+36],0
 pop bp
 ret
; ... and its stem (without the extension, 8 characters) -> L_NAME
fs_entry:
 call fs_name
 push ds
 mov ds,[V_LSEG]
 push ds
 pop es
 mov si,L_IO
 mov di,L_NAME
 mov cx,8
.c:
 lodsb
 or al,al
 jz .e
 cmp al,'.'
 je .e
 stosb
 loop .c
.e:
 mov byte [di],0
 pop ds
 ret

; the name field -> L_NAME: up to 8 letters, digits, _ and -, in capitals;
; a "." ends the name (.PCX is added anyway)
fetch_name:
 mov es,[V_LSEG]
 mov byte [es:L_NAME],0
 push bp
 mov ax,0x2204
 xor cx,cx
 mov si,SD_NAME
 call fd_call                     ; AX = block (0 = empty), CX = length
 pop bp
 or ax,ax
 jz .r
 push ax
 push cx
 mov bx,ax
 KCALL 5                          ; MemLock -> AX segment
 pop cx
 mov es,[V_LSEG]
 mov di,L_NAME
 xor si,si
 push ds
 mov ds,ax
.cp:
 jcxz .done
 dec cx
 lodsb
 cmp al,'.'
 je .done
 cmp al,'a'
 jb .up
 cmp al,'z'
 ja .up
 sub al,32
.up:
 cmp al,'A'
 jb .dig
 cmp al,'Z'
 jbe .take
.dig:
 cmp al,'0'
 jb .oth
 cmp al,'9'
 jbe .take
.oth:
 cmp al,'_'
 je .take
 cmp al,'-'
 jne .cp                          ; other characters are left out
.take:
 cmp di,L_NAME+8
 jae .done
 stosb
 jmp .cp
.done:
 mov byte [es:di],0
 pop ds
 pop bx
 KCALL 2                          ; MemFree
.r:
 ret

s_pcx:    db '.PCX',0
s_noname: db 'Bitte einen Namen f',0x9f,'r das Bild eingeben',0
