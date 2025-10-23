.MODEL small
.STACK 100h

.DATA
; [DATOS]
filename DB '..\PLAYER.BIN',0     ; Nombre del archivo (usa \ en lugar de /)
buffPantalla DB 320*200 DUP(0)            ; Buffer de pantalla
buffJugador  DB 256 DUP(?)                ; Buffer para leer bytes del jugador
handle      DW ?                          ; Handle del archivo

; [GRAFICOS]
pantallaX   DW 320
pantallaY   DW 200
x       DW 0
y       DW 0

; [GAMEPLAY]
tamUnidad DW 8

.CODE

Delay60 PROC
    MOV CX, 200  ; ajustar según velocidad del CPU
    D1:
        MOV DX, 200
    D2:
        DEC DX
        JNZ D2
        DEC CX
        JNZ D1
    RET
Delay60 ENDP

cargarObjeto PROC
    ;---------------------------------
    ; Abrir archivo
    ;---------------------------------
    mov AH, 3Dh          ; Función: Abrir archivo
    mov AL, 0            ; Modo lectura
    pop DX
    int 21h
    jc  error_open
    mov handle, AX       ; Guardar handle

    ;---------------------------------
    ; Leer archivo
    ;---------------------------------
    mov AH, 3Fh          ; Función: Leer archivo
    mov BX, handle
    mov CX, 256          ; Leer hasta 256 bytes
    lea DX, buffJugador
    int 21h
    jc  error_read
    mov SI, 0            ; Índice para el buffer
    mov DX, AX           ; Cantidad de bytes leídos

    ;---------------------------------
    ; Cerrar archivo
    ;---------------------------------
    close_file:
        mov AH, 3Eh
        mov BX, handle
        int 21h
        ret

    error_open:
    error_read:
        ; Si hay error, terminar
        jmp close_file

cargarObjeto ENDP

dibujarJugador PROC
    mov AX, 0A000h       ; Segmento de video
    mov ES, AX

    lea SI, buffJugador   ; Inicio del buffer de datos del jugador

    mov BX, 0             ; Contador de píxeles
    mov CX, [SI + 4]      ; Filas por recorrer

    mov AX, [SI + 2]
    mov y, AX             ; Fila inicial

    cld                   ; Incrementos positivos
    dibujarJugador_filas:
        push CX
        mov CX, [SI + 4]      ; Columnas por recorrer

        mov AX, [SI]
        mov x, AX             ; Columna inicial

        dibujarJugador_columnas:
            ; Calcular coordenadas (DI = y*320 + x)
            mov AX, y
            mul pantallaX         ; AX *= 320
            add AX, x
            mov DI, AX

            ; Dibujar píxel
            mov AL, [SI + BX + 5] ; Color del píxel
            stosb
            inc BX
            inc x
        loop dibujarJugador_columnas

        inc y
        pop CX
    loop dibujarJugador_filas
    ret
dibujarJugador ENDP

procesarInput PROC
    mov AH, 1h
    int 16h     ; verifica si hay una tecla presionada

    jz  .return  ; si no hay tecla, return

    mov AH, 00h
    int 16h     ; leer la tecla presionada. Se guarda en AL
    
    cmp AH, 4Dh
    je  .inputTeclaDerecha

    cmp AH, 4Bh
    je  .inputTeclaIzquierda

    cmp AH, 48h
    je  .inputTeclaDisparar

    jmp .return

    .inputTeclaDerecha:
        lea SI, buffJugador
        mov AX, [SI]

        ; todo eso es: si x >= tamañoPantallaX - largoSprite (con un ligero offset) : no puede seguir moviendose
        mov BX, pantallaX
        xor DX, DX
        mov DL, [SI + 4]
        sub BX, DX
        sub BX, tamUnidad
        cmp AX, BX
        jge .return         

        add AX, tamUnidad
        mov [SI], AX
        jmp .return

    .inputTeclaIzquierda:
        lea SI, buffJugador
        mov AX, [SI]

        cmp AX, 0
        jle .return             ; si el jugador está en el borde izquierdo (x <= 0) no puede seguir moviendose

        sub AX, tamUnidad
        mov [SI], AX
        jmp .return
    
    .inputTeclaDisparar:
        mov AH, 02
        mov DL, 5Eh
        int 21h
        jmp .return

    .return:
        ret
procesarInput ENDP

limpiarPantalla PROC
    mov AX, 0A000h
    mov ES, AX              ; apuntar a memoria de video
    xor DI, DI
    mov CX, 320*200 / 2     ; limpia 2 píxeles por iteración (usa MOVSW)
    xor AX, AX              ; color = 0 (negro)
    rep stosw               ; llenar la memoria con 0
    ret
limpiarPantalla ENDP

main PROC
    mov AX, @data
    mov DS, AX


    ; Cambiar a modo de video 13h (320x200, 256 colores)
    mov AX, 0013h
    int 10h

    lea AX, filename
    push AX
    call cargarObjeto

    main_loop:
        call procesarInput
        call limpiarPantalla
        call dibujarJugador
        call Delay60
    jmp main_loop

    ; Terminar programa
    mov AH, 4Ch
    int 21h
main ENDP

END main
