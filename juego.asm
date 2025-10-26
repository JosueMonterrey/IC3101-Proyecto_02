.MODEL small
.STACK 100h

.DATA

; [DATOS]
spriteJugador   DB '..\PLAYER.BIN', 0
spriteEnemigo   DB '..\ENEMY.BIN', 0
spriteBala      DB '..\BULLET.BIN', 0
handle          DW ?                    ; Handle del archivo a leer

buffJugador     DB 264 DUP (?) ; Buffer para leer bytes del jugador
buffEnemigo     DB 264 DUP (?) ; Buffer para leer bytes del enemigo
buffBala        DB 264 DUP (?) ; Buffer para leer bytes de la bala

arrayBalas      DB 300 DUP (0)  ; Informacion de cada bala en la escena [posX, posY, estaActiva, desplazamiento]

; [GRAFICOS]
pantallaX   DW 320
pantallaY   DW 200
x           DW 0
y           DW 0

; [GAMEPLAY]
tamUnidad           DW  8
arrayBalasLen       EQU 0032h   ; 50 en decimal
balaDataLen         EQU 0006h
balaJugadorOffsetX  EQU 05h     ; sin offset la bala spawnea en la esquina del sprite del jugador en vez del centro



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

cargarObjeto PROC ; DI = filename, SI = buffer
    ;---------------------------------
    ; Abrir archivo
    ;---------------------------------
    mov AH, 3Dh          ; Función: Abrir archivo
    mov AL, 0            ; Modo lectura
    mov DX, DI
    int 21h
    jc  error_open
    mov handle, AX       ; Guardar handle

    ;---------------------------------
    ; Leer archivo
    ;---------------------------------
    mov AH, 3Fh          ; Función: Leer archivo
    mov BX, handle
    mov CX, 1024          ; Leer hasta 256 bytes
    mov DX, SI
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

dibujarObjeto PROC ; SI = buffer
    mov AX, 0A000h       ; Segmento de video
    mov ES, AX

    mov BX, 0             ; Contador de píxeles
    mov CX, 0
    mov CL, [SI + 4]      ; Filas por recorrer

    mov AX, [SI + 2]
    mov y, AX             ; Fila inicial

    cld                   ; Incrementos positivos
    dibujarObjeto_filas:
        push CX
        mov CL, [SI + 4]      ; Columnas por recorrer

        mov AX, [SI]
        mov x, AX             ; Columna inicial

        dibujarObjeto_columnas:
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
        loop dibujarObjeto_columnas

        inc y
        pop CX
    loop dibujarObjeto_filas
    ret
dibujarObjeto ENDP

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

        cmp AX, tamUnidad
        jle .return             ; si el jugador está en el borde izquierdo (x <= tamUnidad) no puede seguir moviendose.
        ; se compara con x <= tamUnidad y no x <= 0 para tener un pequeño offset

        sub AX, tamUnidad
        mov [SI], AX
        jmp .return
    
    .inputTeclaDisparar:
        lea DI, buffJugador
        mov SI, [DI]
        mov DX, [DI + 2]
        ; mov CL, -8
        call dispararBala   ; SI = posX, DX = poxY, CL = displazamiento
        jmp .return

    .return:
        ret
procesarInput ENDP

limpiarPantalla PROC
    mov AH, 02h
    mov DL, 0Dh
    int 21h

    mov AX, 0A000h
    mov ES, AX              ; apuntar a memoria de video
    xor DI, DI
    mov CX, 320*200 / 2     ; limpia 2 píxeles por iteración (usa MOVSW)
    xor AX, AX              ; color = 0 (negro)
    rep stosw               ; llenar la memoria con 0
    ret
limpiarPantalla ENDP

dispararBala PROC   ; SI = posX, DX = poxY, CL = displazamiento
    ; la idea es iterar por todo el array de balas hasta encontrar un campo libre
    ; si no encuentra uno en porque ya hay 50 balas en pantalla (demasiadas)
    mov CX, -1                      ; balaIndex
    dispararBala_siguienteBala:
        inc CX                      ; balaIndex++

        cmp CX, arrayBalasLen
        jge dispararBala_return     ; si ya iteramos por todas la balas y no encontramos un espacio libre: return

        mov AX, CX
        mov BX, balaDataLen
        mul BX
        mov BX, AX                  ; offset bala

        lea DI, arrayBalas
        lea SI, buffJugador

        mov AH, [DI + BX + 4]       ; AH = bala.dir
        cmp AH, 0
        jne  dispararBala_siguienteBala     ; if (espacio_en_uso) continue

        mov AX, [SI]            ; AX = jugador.posX
        add AX, balaJugadorOffsetX
        mov [DI + BX], AX       ; arrayBalas[indexBala].posX = jugador.posX

        mov AX, [SI + 2]        ; AX = jugador.posY
        mov [DI + BX + 2], AX   ; arrayBalas[indexBala].posY = jugador.posY

        ; dir=1 -> sube, dir=2 -> baja
        mov AH, 1               ; dir = 1
        mov AL, 8               ; desp = 1
        mov [DI + BX + 4], AH
        mov [DI + BX + 5], AL
    
    dispararBala_return:
    ret
dispararBala ENDP

dibujarBalas PROC
    mov CX, -1
    dibujarBalas_forEach_bala:
        inc CX                      ; balaIndex++

        cmp CX, arrayBalasLen
        jge dibujarBalas_return     ; si ya iteramos por todas la balas y no encontramos un espacio libre: return

        mov AX, CX
        mov BX, balaDataLen
        mul BX
        mov BX, AX                  ; offset bala

        lea DI, arrayBalas
        lea SI, buffBala

        mov AH, [DI + BX + 4]   ; AH = bala.dir
        mov AL, [DI + BX + 5]   ; AL = bala.desp

        cmp AH, 0
        je  dibujarBalas_forEach_bala
        
        cmp AH, 1
        je  dibujarBalas_subir

        ; aplicar desplazamiento cuando bala.dir = 2
        dibujarBalas_bajar:
        mov AH, 0
        add [DI + BX + 2], AX
        jmp dibujarBalas_actualizarBuffer

        ; aplicar desplazamiento cuando bala.dir = 1
        dibujarBalas_subir:
        mov AH, 0
        sub [DI + BX + 2], AX
        jmp dibujarBalas_actualizarBuffer

        dibujarBalas_actualizarBuffer:
        mov AX, [DI + BX]       ; AX = bala.posX
        mov [SI], AX            ; buffBala.posX = bala.posX

        mov AX, [DI + BX + 2]   ; AX = bala.posY
        cmp AX, 0
        jl  dibujarBalas_desactivarBala ; if (bala.posY < 10) desactivar.
        cmp AX, 200
        jg  dibujarBalas_desactivarBala ; if (bala.posY > 310) desactivar.

        mov [SI + 2], AX        ; buffBala.posY = bala.posY

        push CX
        call dibujarObjeto
        pop CX

        jmp dibujarBalas_forEach_bala

        dibujarBalas_desactivarBala:
        mov [DI + BX + 4], 0000h

    jmp dibujarBalas_forEach_bala

    dibujarBalas_return:
    ret
dibujarBalas ENDP

main PROC
    mov AX, @data
    mov DS, AX

    ; Cambiar a modo de video 13h (320x200, 256 colores)
    mov AX, 0013h
    int 10h

    lea DI, spriteJugador
    lea SI, buffJugador
    call cargarObjeto

    lea DI, spriteEnemigo
    lea SI, buffEnemigo
    call cargarObjeto

    lea DI, spriteBala
    lea SI, buffBala
    call cargarObjeto

    main_loop:
        call procesarInput
        call limpiarPantalla

        lea SI, buffJugador
        call dibujarObjeto          ; dibujar jugador

        lea SI, buffEnemigo
        call dibujarObjeto          ; dibujar enemigo.s

        call dibujarBalas

        call Delay60
    jmp main_loop

    ; Terminar programa
    mov AH, 4Ch
    int 21h
main ENDP

END main
