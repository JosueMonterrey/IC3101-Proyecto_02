.MODEL small
.STACK 100h

.DATA

; [DATOS]
spriteJugador   DB '..\PLAYER.BIN', 0
spriteEnemigo   DB '..\ENEMY.BIN',  0
spriteBala      DB '..\BULLET.BIN', 0
spriteBarrera   DB '..\WALL.BIN',   0
handle          DW ?                    ; Handle del archivo a leer

buffPantalla    DB 64000 DUP (?)
buffJugador     DB 261 DUP (?) ; Buffer para leer bytes del jugador
buffEnemigo     DB 261 DUP (?) ; Buffer para leer bytes del enemigo
buffBala        DB 32 DUP (?) ; Buffer para leer bytes de la bala
buffBarrera     DB 69 DUP (?) ; Buffer para leer bytes de las barreras
buffTexto       DB 9 DUP (?)   ; buffer para leer bytes de texto

; Informacion de cada bala en la escena [posX (WORD), posY (WORD), direccion (BYTE), desplazamiento (BYTE)]
arrayBalas      DB 120 DUP (0)

; Informacion de cada enemigo en la escena [posX (WORD), posY (WORD), estaVivo (BYTE), puedeDisparar (BYTE)]
arrayEnemigos   DB 330 DUP (0)

; Informacion de cada barrera en la escena [posX (WORD), posY (WORD), destruida (BYTE)]
arrayBarreras   DB 160 DUP (0)

; [GRAFICOS]
pantallaX   DW 320
pantallaY   DW 200
x           DW 0
y           DW 0

puntosText      DB "Puntos: $"
vidasText       DB " Vidas: $"
gameOverText    DB "GAME OVER!", 0Dh, 0Ah, 0Ah, "$"

; [GAMEPLAY]
frameCounter        DW  0000h
fps                 DB  30
tamUnidad           DW  0008h
difficultyIncrease  EQU 5

puntos              DW  0000h
vidas               DB  03h     ; 3 vidas como maximo

arrayBalasLen       EQU 0014h   ; 50 en decimal (pueden haber maximo 50 balas en escena)
balaDataLen         EQU 0006h   ; cada bala en el array de balas tiene 6 bytes de informacion
jugadorBalaOffset   EQU 06h     ; sin offset la bala spawnea en la esquina del sprite del jugador en vez del centro
enemigoBalaOffset   EQU 02h     ; sin offset la bala spawnea en la esquina del sprite del jugador en vez del centro

tiempoDeDisparo     EQU 10      ; 10 frames entre disparo del jugador
disparoCoolDown     DB  0

arrayEnemigosLen    EQU 002Ch   ; hay 44 enemigos en escena max
enemigoDataLen      EQU 0006h   ; cada enemigo en el array de enemigos tiene 6 bytes de informacion
enemigosPorFila     EQU 11      ; van a haber n enemigos por fila en la escena. (MAX=16, FFh)
distanciaEnemigosX  EQU 24      ; pixeles que separan horizontalmente a dos enemigos
distanciaEnemigosY  EQU 16      ; pixeles que separan vertical a dos enemigos
velocidadEnemigos   EQU 8       ; cuantos pixeles por actualizacion se mueven los enemigos?
dirEnemigos         DB  0       ; 0 -> se mueven a la derecha, 1 -> izquierda
dirEnemigosTemp     DB  0       ; variable temporal para evitar que algunos enemigos se desfacen cuando cambia la direccion
pantallaBorderSpace EQU 8       ; cantidad de pixeles a los lados de los bordes para que los enemigos no se salgan de la pantalla
enemigoDisparoProb  EQU 60      ; (255 / enemigoDisparoProb)%
enemigosMovX        DW  000Ah   ; la posicion inicial de los enemigos
enemigosMovY        DW  0020h   ; la posicion inicial de los enemigos (Se rompe todo si es menos que 000Ah!!!)
movYPasos           EQU 000Ah   ; cuando se acercan los enemigos
limiteEnemigosMovY  EQU 0100    ; momento en el que el jugador pierde porque los enemigos se acercaron mucho
enemigosSeAcercan   DB  0       ; booleano. para saber si los enemigos deberian de acercarse
enemigosEliminados  DB  0       ; booleano. para saber si hay que spawnear mas enemigos

barreraDataLen      EQU 5       ; cada barrear en el array de barreras tiene 5 bytes de informacion
arrayBarrerasLen    EQU 32
barreasCantGrupos   EQU 4       ; cuantos grupos de barreras hay
barreraGrupoCantX   EQU 4       ; cada grupo de barreas es
barreraGrupoCantY   EQU 2       ; de 4 columnas * 2 filas
barreraGrupoSep     EQU 30      ; cuantos pixeles separan una barrera de la otra

golpeadoCooldown    EQU 10      ; cuanto tiempo desaparece el jugador
tiempoGolpeado      DB  0

.CODE

byteAleatorio PROC  ; ret: AL = byte aleatorio
    in al, 40h       ; lee el contador del temporizador
    mov ah, al
    in al, 40h       ; léelo de nuevo (más mezcla)
    xor al, ah

    ret
byteAleatorio ENDP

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
            ; Calcular coordenadas (DX = y*320 + x)
            mov AX, y
            mul pantallaX         ; AX *= 320
            add AX, x
            mov DX, AX

            ; Dibujar píxel
            mov AL, [SI + BX + 5] ; Color del píxel
            ; stosb
            lea DI, buffPantalla
            add DI, DX
            mov [DI], AL
            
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
    
    cmp AH, 4Dh                 ; flecha derecha
    je  .inputTeclaDerecha

    cmp AL, 64h                 ; tecla 'd'
    je  .inputTeclaDerecha

    cmp AH, 4Bh                 ; flecha izquierda
    je  .inputTeclaIzquierda
    
    cmp AL, 61h                 ; tecla 'a'
    je  .inputTeclaIzquierda

    cmp AH, 48h                 ; flecha arriba
    je  .inputTeclaDisparar

    cmp AL, 77h                 ; tecla 'w'
    je  .inputTeclaDisparar

    cmp AL, 20h                 ; barra espaciadora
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
        cmp disparoCoolDown, 0
        jne .return                 ; solo disparar si el cooldown terminó
        
        mov disparoCoolDown, tiempoDeDisparo    ; resetear cooldown

        lea DI, buffJugador
        mov AX, [DI]
        mov DX, [DI + 2]
        mov CH, 1
        mov CL, 8
        mov SI, jugadorBalaOffset
        call dispararBala   ; AX = posX, DX = posY, CH = dir, CL = disp, SI = spawnOffset
        jmp .return

    .return:
        ret
procesarInput ENDP

dibujarPantalla PROC
    lea SI, buffPantalla
    
    mov AX, 0A000h           ; segmento de memoria de video
    mov ES, AX

    xor DI, DI              ; destino = inicio de VRAM
    mov CX, 320*200/2   ; 320*200 = 64000 bytes → 32000 palabras
    rep movsw               ; copiar buffer (64 KB aprox)
    
    ret
dibujarPantalla ENDP

limpiarPantalla PROC
    mov AH, 02h
    mov DL, 0Dh
    int 21h

    mov AX, @data
    mov ES, AX
    mov AL, 00h

    lea DI, buffPantalla

    mov CX, 320*200         ; recorrer todos los pixeles
    rep stosb               ; llenar el buffer
    ret
limpiarPantalla ENDP

vSync PROC
    mov dx, 03DAh
    esperar_fuera:
        in al, dx
        test al, 08h
        jnz esperar_fuera
    esperar_dentro:
        in al, dx
        test al, 08h
        jz esperar_dentro
    ret
vSync ENDP

dispararBala PROC   ; AX = posX, DX = posY, CH = dir, CL = disp, SI = spawnOffset
    ; la idea es iterar por todo el array de balas hasta encontrar un campo libre
    ; si no encuentra uno en porque ya hay 50 balas en pantalla (demasiadas)
    mov BX, -balaDataLen
    dispararBala_siguienteBala:
        add BX, balaDataLen

        cmp BX, balaDataLen * arrayBalasLen
        jge dispararBala_return     ; si ya iteramos por todas la balas y no encontramos un espacio libre: return

        lea DI, arrayBalas

        push AX
        mov AH, [DI + BX + 4]       ; AH = bala.dir
        cmp AH, 0
        pop AX
        jne  dispararBala_siguienteBala     ; if (espacio_en_uso) continue

        add AX, SI
        mov [DI + BX], AX       ; arrayBalas[indexBala].posX = posX

        mov [DI + BX + 2], DX   ; arrayBalas[indexBala].posY = posY

        ; dir=1 -> sube, dir=2 -> baja
        mov [DI + BX + 4], CH
        mov [DI + BX + 5], CL
    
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
        cmp AX, pantallaBorderSpace
        jl  dibujarBalas_desactivarBala ; if (bala.posY < 10) desactivar.
        mov DX, pantallaY
        sub DX, pantallaBorderSpace
        cmp AX, DX
        jg  dibujarBalas_desactivarBala ; if (bala.posY > 200) desactivar.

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

posicionarBarreras PROC
    lea SI, buffBarrera

    mov AX, [SI]
    mov x, AX

    mov AX, [SI + 2]
    mov y, AX

    xor AX, AX
    mov AL, [SI + 4]
    mov BX, AX              ; BX = tamaño sprite barrera

    lea DI, arrayBarreras

    mov CX, barreraGrupoCantY
    posicionarBarreras_fila:
        push CX
        mov CX, barreasCantGrupos
        posicionarBarreras_grupos:
            push CX
            mov CX, barreraGrupoCantX
            posicionarBarreras_columnas:
                mov AX, x
                mov [DI], AX    ; arrayBarreras[barreraIndex].posX = x

                mov AX, y
                mov [DI + 2], AX    ; arrayBarreras[barreraIndex].posY = y

                add x, BX
                add DI, barreraDataLen ; apuntar a la siguiente barrera en el array
            loop posicionarBarreras_columnas

            add x, barreraGrupoSep  ;   separar los dos grupos
            pop CX
        loop posicionarBarreras_grupos

        mov AX, [SI]
        mov x, AX       ; reiniciar posX
        add y, BX       ; bajar una fila
        pop CX
    loop posicionarBarreras_fila

    ret
posicionarBarreras ENDP

dibujarBarreras PROC
    mov CX, -1
    dibujarBarreras_forEach_barrera:
        inc CX
        cmp CX, arrayBarrerasLen
        jge dibujarBarreras_return          ; salir del ciclo si ya iteramos sobre todas las barreras del array

        mov AX, barreraDataLen
        mov BX, CX
        mul BX
        mov BX, AX                          ; BX = barreraIndex

        lea DI, arrayBarreras
        lea SI, buffBarrera

        mov AH, [DI + BX + 4]               ; AH = barrera.destruida
        cmp AH, 1
        je  dibujarBarreras_forEach_barrera

        mov AX, [DI + BX]                   ; AX = arrayBarreras[barreraIndex].posX
        mov [SI], AX                        ; buffBarrera.posX = AX

        mov AX, [DI + BX + 2]               ; AX = arrayBarreras[barreraIndex].posY
        mov [SI + 2], AX                    ; buffBarrera.posY = AX

        push CX
        call dibujarObjeto
        pop CX

        jmp dibujarBarreras_forEach_barrera
    
    dibujarBarreras_return:
    ret
dibujarBarreras ENDP

posicionarEnemigos PROC
    lea SI, buffEnemigo

    mov AX, enemigosMovX
    mov [SI], AX
    mov x, AX               ; x = posInicialX

    mov AX, enemigosMovY
    mov [SI + 2], AX
    mov y, AX               ; y = posInicialY

    lea DI, arrayEnemigos


    xor DX, DX
    mov AX, arrayEnemigosLen
    mov BX, enemigosPorFila
    div BX
    mov CH, AL
    dec CH                  ; cantEnemigos/enemigosPorFila = cantFilas. -1 para hacerlo 0-based
    mov CL, 0               ; contador de columnas
    
    mov BX, -enemigoDataLen
    posicionarEnemigos_forEach_enemigo:
        add BX, enemigoDataLen
        cmp BX, enemigoDataLen * arrayEnemigosLen
        jge posicionarEnemigos_return

        mov AX, x
        mov [BX + DI], AX       ; enemigo.posX = posActualX

        mov AX, y
        mov [BX + DI + 2], AX   ; enemigo.posY = posActualY

        mov AH, 1
        mov [BX + DI + 4], AH   ; enemigo.estaVivo = true

        mov AX, distanciaEnemigosX
        add x, AX               ; posicion del siguiente enemigo

        mov AL, 0
        mov [BX + DI + 5], AL   ; enemigos.puedeDisparar = true

        cmp CH, 0
        jg  posicionarEnemigos_siguienteColumna

        mov AL, 1
        mov [BX + DI + 5], AL   ; enemigos.puedeDisparar = true

        posicionarEnemigos_siguienteColumna:
        inc CL                      ; siguiente columnas
        cmp CL, enemigosPorFila
        jl  posicionarEnemigos_forEach_enemigo ; si no ha llegado al final de la fila continuar iterando normalmente

        mov CL, 0               ; reiniciar contador de columnas

        mov AX, [SI]            
        mov x, AX               ; posActualX = posInicialX 

        mov AX, distanciaEnemigosY
        add y, AX               ; siguiente fila

        dec CH                  ; siguiente fila contador
        

        jmp posicionarEnemigos_forEach_enemigo

    posicionarEnemigos_return:
    ret
posicionarEnemigos ENDP

dibujarEnemigos PROC
    mov CX, -1
    mov AL, dirEnemigos
    mov dirEnemigosTemp, AL
    dibujarEnemigos_forEach_enemigo:
        inc CX
        cmp CX, arrayEnemigosLen
        jge dibujarEnemigos_return          ; salir del ciclo si ya iteramos sobre todos los enemigos del array

        mov AX, enemigoDataLen
        mov BX, CX
        mul BX
        mov BX, AX                          ; BX = enemigoIndex

        lea DI, arrayEnemigos
        lea SI, buffEnemigo

        mov AH, [DI + BX + 4]               ; AH = enemigo.estaVivo
        cmp AH, 0
        je  dibujarEnemigos_forEach_enemigo

        mov AX, [DI + BX]                   ; AX = arrayEnemigos[enemigoIndex].posX
        mov [SI], AX                        ; buffEnemigo.posX = AX

        mov AX, [DI + BX + 2]               ; AX = arrayEnemigos[enemigoIndex].posY
        mov [SI + 2], AX                    ; buffEnemigo.posY = AX

        push CX
        call dibujarObjeto
        pop CX

        jmp dibujarEnemigos_forEach_enemigo
    
    dibujarEnemigos_return:
    ret
dibujarEnemigos ENDP

moverEnemigos PROC
    mov CX, -1
    mov AL, dirEnemigos
    mov dirEnemigosTemp, AL
    mov enemigosEliminados, 1
    moverEnemigos_forEach_enemigo:
        inc CX
        cmp CX, arrayEnemigosLen
        jge moverEnemigos_return          ; salir del ciclo si ya iteramos sobre todos los enemigos del array

        mov AX, enemigoDataLen
        mov BX, CX
        mul BX
        mov BX, AX                          ; BX = enemigoIndex

        lea SI, buffEnemigo
        lea DI, arrayEnemigos

        mov AH, [DI + BX + 4]               ; AH = enemigo.estaVivo
        cmp AH, 0
        je  moverEnemigos_forEach_enemigo

        mov enemigosEliminados, 0           ; no estan todos los enemigos eliminados puesto que llegamos a este punto

        mov AL, dirEnemigosTemp
        cmp AL, 0
        je  moverEnemigos_moverDerecha

        moverEnemigos_moverIzquierda:
            mov AX, [DI + BX]                   ; AX = arrayEnemigos[enemigoIndex].posX
            sub AX, velocidadEnemigos
            mov [DI + BX], AX

            cmp AX, pantallaBorderSpace
            jg  moverEnemigos_calcularDisparo  ; si la posicion del enemigo es 0, hay que ir hacia la otra direccion
            mov dirEnemigos, 0            ; ahora se mueven a la derecha
            mov enemigosSeAcercan, 1
            
            jmp moverEnemigos_calcularDisparo

        moverEnemigos_moverDerecha:
            mov AX, [DI + BX]                   ; AX = arrayEnemigos[enemigoIndex].posX
            add AX, velocidadEnemigos
            mov [DI + BX], AX

            xor DX, DX
            mov DL, [SI + 4]
            mov AX, [DI + BX]
            add AX, DX
            add AX, pantallaBorderSpace

            cmp AX, pantallaX
            jl  moverEnemigos_calcularDisparo  ; si la posicion del enemigo es 0, hay que ir hacia la otra direccion
            mov dirEnemigos, 1            ; ahora se mueven a la izquierda
            mov enemigosSeAcercan, 1

        moverEnemigos_calcularDisparo:
        mov AH, [DI + BX + 5]               ; AH = enemigo.puedeDisparar
        cmp AH, 0
        je  moverEnemigos_forEach_enemigo

        call byteAleatorio
        cmp AL, enemigoDisparoProb
        jae moverEnemigos_forEach_enemigo ; rng para para disparar

        push CX
        mov AX, [DI + BX]       ; AX = enemigo.posX
        mov DX, [DI + BX + 2]   ; DX = enemigo.posY
        add DX, 0Fh       ; añadir un poco de offset para que no spawneen dentro de los enemigos y se maten solos
        mov CH, 2               ; la bala va para abajo
        mov CL, 8               ; y se mueve a 8 unidades por frame
        mov SI, enemigoBalaOffset
        call dispararBala   ; AX = posX, DX = posY, CH = dir, CL = disp, SI = balaOffset
        pop CX

        jmp moverEnemigos_forEach_enemigo
    
    moverEnemigos_return:

    mov AL, enemigosSeAcercan
    cmp AL, 0
    je  moverEnemigos_return_final
    mov AL, 0
    mov enemigosSeAcercan, AL
    call acercarEnemigos

    moverEnemigos_return_final:
    mov AL, enemigosEliminados
    cmp AL, 0
    je  moverEnemigos_return_final_final

    sub fps, difficultyIncrease
    call posicionarEnemigos

    moverEnemigos_return_final_final:
    ret
moverEnemigos ENDP

acercarEnemigos PROC
    mov CX, -1
    acercarEnemigos_forEach_enemigo:
        inc CX
        cmp CX, arrayEnemigosLen
        jge acercarEnemigos_return          ; salir del ciclo si ya iteramos sobre todos los enemigos del array

        mov AX, enemigoDataLen
        mov BX, CX
        mul BX
        mov BX, AX                          ; BX = enemigoIndex

        lea DI, arrayEnemigos

        mov AH, [DI + BX + 4]
        cmp AH, 0
        je  acercarEnemigos_forEach_enemigo ; no moverlo si está muerto

        mov AX, [DI + BX + 2]
        add AX, movYPasos
        mov [DI + BX + 2], AX               ; bajar enemigo

        cmp AX, limiteEnemigosMovY
        cmp AX, 170
        jae acercarEnemigos_perderPorAcercamiento   ; si ya se acercaron mucho perder

        jmp acercarEnemigos_forEach_enemigo

    acercarEnemigos_perderPorAcercamiento:
    mov AL, 0
    mov vidas, AL       ; set vidas a 0

    acercarEnemigos_return:
    ret
acercarEnemigos ENDP

colisionConJugador PROC     ; SI = indexBala
    mov AL, tiempoGolpeado
    cmp tiempoGolpeado, 0
    jne colisionConJugador_return   ; no calcular colisiones si el jugador acaba de ser golpeado

    lea DI, buffJugador
    xor BX, BX
    mov BL, [DI + 4]    ; BX = tamaño del sprite del jugador

    mov AX, [SI]    ; bala.posX
    mov DX, [DI]    ; jugador.posX

    cmp AX, DX
    jl  colisionConJugador_return ; si la bala está más a la izquierda del jugador no hay colision

    add DX, BX  ; posX de la esquina derecha del sprite del jugador
    cmp AX, DX
    jg  colisionConJugador_return ; si la bala está más a la derecha del jugador no hay colision

    mov AX, [SI + 2]    ; bala.posY
    mov DX, [DI + 2]    ; jugador.posY

    cmp AX, DX
    jl  colisionConJugador_return ; si la bala está más arriba del jugador no hay colision

    add DX, BX  ; posY del lado inferior del sprite del jugador
    cmp AX, DX
    jg  colisionConJugador_return ; si la bala está más abajo del jugador no hay colision

    ; sí hay colision!
    mov AL, golpeadoCooldown
    mov tiempoGolpeado, AL

    mov AL, vidas
    dec AL
    mov vidas, AL          ; -1 hp

    mov AL, 0
    mov [SI + 4], AL       ; set bala desactivada

    colisionConJugador_return:
    ret
colisionConJugador ENDP

colisionConEnemigo PROC     ; DI = indexEnemigo, SI = indexBala, BX = tamaño sprite enemigo
    mov AL, [DI + 4]
    cmp AL, 0
    je  colisionConEnemigo_return ; si el enemigo está muerto no chequear colisiones con él

    mov AX, [SI]    ; bala.posX
    mov DX, [DI]    ; enemigo.posX

    cmp AX, DX
    jl  colisionConEnemigo_return ; si la bala está más a la izquierda del enemigo no hay colision

    add DX, BX  ; posX de la esquina derecha del sprite del enemigo
    cmp AX, DX
    jg  colisionConEnemigo_return ; si la bala está más a la derecha del enemigo no hay colision

    mov AX, [SI + 2]    ; bala.posY
    mov DX, [DI + 2]    ; enemigo.posY

    cmp AX, DX
    jl  colisionConEnemigo_return ; si la bala está más arriba del enemigo no hay colision

    add DX, BX  ; posY del lado inferior del sprite del enemigo
    cmp AX, DX
    jg  colisionConEnemigo_return ; si la bala está más abajo del enemigo no hay colision

    ; sí hay colision!
    mov AX, puntos
    inc AX
    mov puntos, AX          ; aumentar puntos

    mov AL, 0
    mov [SI + 4], AL       ; set bala desactivada
    mov [DI + 4], AL       ; set enemigo muerto


    ; TODO ESTO CALCULA SI HAY UN ENEMIGO DETRAS DEL QUE ACABA DE MORIR.
    ; Y SI HAY OBTENEMOS SU INDICE EN MEMORIA Y LE PONEMOS QUE PUEDA DISPARAR
    ; DI = arrayEnemigos[enemigoIndex]
    push DI
    mov AX, DI
    lea DI, arrayEnemigos   ; DI = arrayEnemigos
    sub AX, DI              ; AX = enemigoIndex
    pop DI

    cmp AX, enemigosPorFila ; Si el enemigo esta en la ultima fila, continuar
    jl colisionConEnemigo_return

    mov AL, [DI + 5]    ; AL = enemigo.puedeDisparar
    sub DI, enemigosPorFila * enemigoDataLen
    mov [DI + 5], AL  ; enemigoAtras = enemigo.puedeDisparar

    colisionConEnemigo_return:
    ret
colisionConEnemigo ENDP

colisionConBarrera PROC     ; DI = indexBarrera, SI = indexBala, BX = tamaño sprite barrera
    mov AL, [DI + 4]
    cmp AL, 1
    je  colisionConBarrera_return ; si la berrera está destruida no chequear colisiones con ella

    mov AX, [SI]    ; bala.posX
    mov DX, [DI]    ; barrera.posX

    cmp AX, DX
    jl  colisionConBarrera_return ; si la bala está más a la izquierda de la barrera no hay colision

    add DX, BX  ; posX de la esquina derecha del sprite de la barrera
    cmp AX, DX
    jg  colisionConBarrera_return ; si la bala está más a la derecha de la barrera no hay colision

    mov AX, [SI + 2]    ; bala.posY
    mov DX, [DI + 2]    ; barrera.posY

    cmp AX, DX
    jl  colisionConBarrera_return ; si la bala está más arriba de la barrera no hay colision

    add DX, BX  ; posY del lado inferior del sprite de la barrera
    cmp AX, DX
    jg  colisionConBarrera_return ; si la bala está más abajo de la barrera no hay colision

    ; sí hay colision!
    mov AL, 0
    mov [SI + 4], AL       ; set bala desactivada
    mov AL, 1
    mov [DI + 4], AL       ; set barrera destruida
    
    colisionConBarrera_return:
    ret
colisionConBarrera ENDP

calcularColisiones PROC
    mov CX, arrayBalasLen
    calcularColisiones_forEach_bala:
        mov AX, CX
        dec AX
        mov BX, balaDataLen
        mul BX
        lea SI, arrayBalas
        add SI, AX                      ; SI = index de la bala actual en el array de balas

        mov AL, [SI + 4]
        cmp AL, 0
        je calcularColisiones_forEach_bala_continue ; si la bala esta desactivada no chequear colisiones con ella

        call colisionConJugador ; SI = indexBala

        push CX
        
        ; ESTO CALCULA LAS COLISIONES DE LAS BALAS ACTIVAS CON LOS ENEMIGOS
        calcularColisiones_colisionesConEnemigos:
            lea DI, buffEnemigo
            xor BX, BX
            mov BL, [DI + 4]

            mov CX, arrayEnemigosLen
            calcularColisiones_forEach_enemigo:
                mov AX, CX
                dec AX
                mov DX, enemigoDataLen
                mul DX
                lea DI, arrayEnemigos
                add DI, AX                      ; DI = index del enemigo actual en el array de enemigos

                call colisionConEnemigo         ; DI = indexEnemigo, SI = indexBala, BX = tamaño sprite enemigo
            loop calcularColisiones_forEach_enemigo

        ; ESTO CALCULA LAS COLISIONES DE LAS BALAS ACTIVAS CON LAS BARRERAS
        calcularColisiones_colisionesConBarreras:
            lea DI, buffBarrera
            xor BX, BX
            mov BL, [DI + 4]

            mov CX, arrayBarrerasLen
            calcularColisiones_forEach_barrera:
                mov AX, CX
                dec AX
                mov DX, barreraDataLen
                mul DX
                lea DI, arrayBarreras
                add DI, AX                      ; DI = index de la barrera actual en el array de barreras

                call colisionConBarrera         ; DI = indexBarrera, SI = indexBala, BX = tamaño sprite barrera
            loop calcularColisiones_forEach_barrera

        pop CX
    calcularColisiones_forEach_bala_continue:
    loop calcularColisiones_forEach_bala
    ret
calcularColisiones ENDP

calcDisparoCoolDown PROC
    cmp disparoCoolDown, 0
    je  calcDisparoCoolDown_return

    dec disparoCoolDown

    calcDisparoCoolDown_return:
    ret
calcDisparoCoolDown ENDP

updateGUI PROC
    mov AH, 09
    lea DX, puntosText
    int 21h

    mov AX, puntos
    call writeInt

    ; mov AH, 02
    ; mov DL, 0Dh
    ; int 21h             ; carriage return
    ; mov DL, 0Ah
    ; int 21h             ; line feed

    mov AH, 09
    lea DX, vidasText
    int 21h

    xor AX, AX
    mov AL, vidas
    call writeInt

    ret
updateGUI ENDP

writeInt PROC   ; AX = numero
    lea SI, buffTexto
    mov CX, 0       ; contador de digitos
    writeInt_forEach_digito:
        xor DX, DX
        mov BX, 10
        div BX      ; numero % 10 (obtener el ultimo digito)
        
        add DX, 30h ; sumar 30h para alinear al codigo ascii de los numeros

        mov BX, CX
        mov [SI + BX], DL   ; añadir numero al buffer de texto

        inc CX              ; countDigitos++

        cmp AX, 0
        jne writeInt_forEach_digito ; si todavia quedan digitos continuar procesandolos

    mov AH, 02h
    writeInt_escribir:
        mov BX, CX
        dec BX
        mov DL, [SI + BX]   ; obtener digito del buffer de texto
        int 21h             ; imprimir digito
    loop writeInt_escribir
    ret

writeInt ENDP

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

    lea DI, spriteBarrera
    lea SI, buffBarrera
    call cargarObjeto

    call posicionarEnemigos
    call posicionarBarreras

    main_loop:
        mov AL, vidas
        cmp vidas, 0
        je game_over

        inc frameCounter

        call vSync
        call dibujarPantalla

        call updateGUI

        call limpiarPantalla

        call procesarInput

        mov AL, tiempoGolpeado
        cmp AL, 0
        je  main_dibujar_jugador

        dec tiempoGolpeado

        jmp main_no_dibujar_jugador

        main_dibujar_jugador:
        lea SI, buffJugador
        call dibujarObjeto

        main_no_dibujar_jugador:

        lea SI, buffBarrera
        call dibujarObjeto

        call dibujarBarreras
        call dibujarEnemigos
        call dibujarBalas

        call calcularColisiones

        call calcDisparoCoolDown

        xor AX, AX
        mov AL, fps
        cmp frameCounter, AX
        jl  main_loop
        mov frameCounter, 0

        ; TODO AQUI ABAJO SE EJECUTA CADA 60 CICLOS

        call moverEnemigos

    jmp main_loop
    game_over:

    ; limpiar todo para el menu de game over
    call limpiarPantalla
    call dibujarPantalla

    mov AH, 00h   ; volver al modo texto
    mov AL, 03h
    int 10h

    ; menú de game over
    mov AH, 09
    lea DX, gameOverText
    int 21h
    call updateGUI

    ; Terminar programa
    mov AH, 4Ch
    int 21h
main ENDP

END main

; viva saprissa!