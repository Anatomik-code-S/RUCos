; ============================================================================
; RUC-OS Kernel (kernel.asm)
; ----------------------------------------------------------------------------
; Ядро микро-ОС RUC-OS. Инициализирует сегменты, выводит приветствие,
; запускает CLI с поддержкой команд: help, clear, reboot, color, calc.
; ============================================================================

[BITS 16]
[ORG 0x0000]                    ; Загружаемся по 0x1000:0x0000

; ---- Точка входа ядра ----
kernel_start:
    ; Настройка сегментов
    mov ax, cs                  ; CS = 0x1000 (установлен загрузчиком)
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFF              ; Стек у верхнего края сегмента

    ; Начальный цвет текста: светло-серый (0x07)
    mov byte [text_color], 0x07

    ; Очистка экрана
    call clear_screen

    ; Вывод красивого приветствия
    mov si, msg_welcome
    call print_colored

    ; ---- Главный цикл CLI ----
main_loop:
    ; Вывод приглашения "RUC-OS> "
    mov si, msg_prompt
    call print_colored

    ; Чтение строки от пользователя
    call read_line

    ; Если пустая строка — просто повторяем
    cmp byte [input_buf], 0
    je main_loop

    ; ---- Парсинг команд ----
    ; Проверка команды "help"
    mov si, input_buf
    mov di, cmd_help
    call strcmp
    je do_help

    ; "clear"
    mov si, input_buf
    mov di, cmd_clear
    call strcmp
    je do_clear

    ; "reboot"
    mov si, input_buf
    mov di, cmd_reboot
    call strcmp
    je do_reboot

    ; "color"
    mov si, input_buf
    mov di, cmd_color
    call strcmp
    je do_color

    ; "calc" — проверяем первые 4 символа + пробел
    mov si, input_buf
    mov di, cmd_calc
    call starts_with
    je do_calc

    ; Неизвестная команда
    mov si, msg_unknown
    call print_colored
    jmp main_loop

; ============================================================================
; КОМАНДА: help
; ============================================================================
do_help:
    mov si, msg_help
    call print_colored
    jmp main_loop

; ============================================================================
; КОМАНДА: clear
; ============================================================================
do_clear:
    call clear_screen
    jmp main_loop

; ============================================================================
; КОМАНДА: reboot
; ============================================================================
do_reboot:
    mov si, msg_reboot_txt
    call print_colored
    ; Перезагрузка через BIOS: прыжок на вектор сброса
    jmp 0xFFFF:0x0000

; ============================================================================
; КОМАНДА: color
; Циклически меняет цвет текста
; ============================================================================
do_color:
    mov al, [text_color]
    inc al
    and al, 0x0F                ; Только нижний нибл (цвет символа)
    cmp al, 0                   ; Чёрный на чёрном — пропускаем
    jne .ok
    inc al
.ok:
    mov [text_color], al

    mov si, msg_color_changed
    call print_colored
    jmp main_loop

; ============================================================================
; КОМАНДА: calc <num1> <op> <num2>
; Поддерживает +, -, *, / для целых 0..65535
; ============================================================================
do_calc:
    ; Пропускаем "calc "
    mov si, input_buf
    add si, 5                   ; SI указывает после "calc "

    ; Парсим первое число
    call atoi                   ; AX = число, SI обновлён
    mov [calc_num1], ax

    ; Пропускаем пробелы
    call skip_spaces

    ; Читаем оператор
    lodsb                       ; AL = оператор
    mov [calc_op], al

    ; Пропускаем пробелы
    call skip_spaces

    ; Парсим второе число
    call atoi
    mov [calc_num2], ax

    ; Выполняем операцию
    mov ax, [calc_num1]
    mov bx, [calc_num2]
    mov cl, [calc_op]

    cmp cl, '+'
    je .do_add
    cmp cl, '-'
    je .do_sub
    cmp cl, '*'
    je .do_mul
    cmp cl, '/'
    je .do_div

    ; Неизвестный оператор
    mov si, msg_calc_err
    call print_colored
    jmp main_loop

.do_add:
    add ax, bx
    jmp .show_result

.do_sub:
    sub ax, bx
    jmp .show_result

.do_mul:
    mul bx                      ; DX:AX = AX * BX
    jmp .show_result            ; Берём только AX (16 бит)

.do_div:
    cmp bx, 0
    je .div_zero
    xor dx, dx
    div bx                      ; AX = AX / BX, DX = остаток
    jmp .show_result

.div_zero:
    mov si, msg_div_zero
    call print_colored
    jmp main_loop

.show_result:
    ; Преобразуем AX в строку и выводим
    mov si, msg_result_prefix
    call print_colored

    call itoa                   ; Конвертирует AX → строку в itoa_buf
    mov si, itoa_buf
    call print_colored

    ; Новая строка
    mov si, msg_newline
    call print_colored
    jmp main_loop

; ============================================================================
; Функция: print_colored
; Печатает строку с текущим цветом через INT 10h
; Вход: SI = указатель на строку (null-terminated)
; ============================================================================
print_colored:
    pusha
.loop:
    lodsb
    or al, al
    jz .done
    cmp al, 10                  ; Line Feed
    je .newline
    cmp al, 13                  ; Carriage Return
    je .cr
    ; Обычный символ — используем INT 10h AH=09 для цвета
    mov ah, 0x09
    mov bh, 0x00                ; Страница 0
    mov bl, [text_color]        ; Цвет из переменной
    mov cx, 1                   ; Один символ
    int 0x10
    ; Двигаем курсор вправо
    call advance_cursor
    jmp .loop
.newline:
    call cursor_newline
    jmp .loop
.cr:
    call cursor_cr
    jmp .loop
.done:
    popa
    ret

; ============================================================================
; Функция: advance_cursor
; Перемещает курсор на одну позицию вправо; при достижении конца строки —
; переходит на новую строку с прокруткой экрана при необходимости.
; ============================================================================
advance_cursor:
    pusha
    ; Получаем текущую позицию курсора
    mov ah, 0x03
    mov bh, 0x00
    int 0x10                    ; DH=строка, DL=столбец

    inc dl                      ; Столбец +1
    cmp dl, 80                  ; Конец строки?
    jb .set
    ; Переход на новую строку
    xor dl, dl                  ; Столбец = 0
    inc dh                      ; Строка +1
    cmp dh, 25                  ; Конец экрана?
    jb .set
    ; Скроллинг на одну строку вверх
    dec dh                      ; Остаёмся на строке 24
    call scroll_up
.set:
    mov ah, 0x02
    mov bh, 0x00
    int 0x10
    popa
    ret

; ============================================================================
; Функция: cursor_newline
; Переводит курсор на новую строку (LF)
; ============================================================================
cursor_newline:
    pusha
    mov ah, 0x03
    mov bh, 0x00
    int 0x10
    inc dh
    cmp dh, 25
    jb .set
    dec dh
    call scroll_up
.set:
    mov ah, 0x02
    mov bh, 0x00
    int 0x10
    popa
    ret

; ============================================================================
; Функция: cursor_cr
; Возвращает курсор в начало строки (CR)
; ============================================================================
cursor_cr:
    pusha
    mov ah, 0x03
    mov bh, 0x00
    int 0x10
    xor dl, dl
    mov ah, 0x02
    mov bh, 0x00
    int 0x10
    popa
    ret

; ============================================================================
; Функция: scroll_up
; Прокручивает экран на одну строку вверх
; ============================================================================
scroll_up:
    pusha
    mov ah, 0x06                ; Прокрутка вверх
    mov al, 1                   ; 1 строка
    mov bh, [text_color]        ; Атрибут для пустой строки
    mov ch, 0                   ; Верхний левый угол: строка
    mov cl, 0                   ; столбец
    mov dh, 24                  ; Нижний правый угол: строка
    mov dl, 79                  ; столбец
    int 0x10
    popa
    ret

; ============================================================================
; Функция: clear_screen
; Очищает экран и ставит курсор в (0, 0)
; ============================================================================
clear_screen:
    pusha
    ; Скролл всего экрана вверх на 25 строк = очистка
    mov ah, 0x06
    mov al, 0                   ; 0 = весь экран
    mov bh, [text_color]        ; Атрибут
    mov ch, 0
    mov cl, 0
    mov dh, 24
    mov dl, 79
    int 0x10
    ; Установить курсор в (0,0)
    mov ah, 0x02
    mov bh, 0x00
    xor dx, dx
    int 0x10
    popa
    ret

; ============================================================================
; Функция: read_line
; Читает строку от пользователя в input_buf
; Поддерживает Backspace и Enter
; ============================================================================
read_line:
    pusha
    xor cx, cx                  ; CX = длина введённых символов
    mov di, input_buf

.key_loop:
    ; Ожидание нажатия клавиши
    mov ah, 0x00
    int 0x16                    ; AH = скан-код, AL = ASCII

    ; Проверка Enter
    cmp al, 13
    je .enter

    ; Проверка Backspace
    cmp al, 8
    je .backspace

    ; Проверяем длину буфера (макс. 78 символов)
    cmp cx, 78
    jae .key_loop               ; Игнорируем, если буфер полон

    ; Сохраняем символ
    mov [di], al
    inc di
    inc cx

    ; Эхо-вывод символа
    push cx
    mov ah, 0x09
    mov bh, 0x00
    mov bl, [text_color]
    mov cx, 1
    int 0x10
    call advance_cursor
    pop cx

    jmp .key_loop

.backspace:
    cmp cx, 0
    je .key_loop                ; Нечего удалять

    dec di
    dec cx

    ; Двигаем курсор назад
    pusha
    mov ah, 0x03
    mov bh, 0x00
    int 0x10
    cmp dl, 0
    je .bs_prev_line
    dec dl
    jmp .bs_set
.bs_prev_line:
    cmp dh, 0
    je .bs_set
    dec dh
    mov dl, 79
.bs_set:
    mov ah, 0x02
    mov bh, 0x00
    int 0x10
    ; Затираем символ пробелом
    mov ah, 0x09
    mov al, ' '
    mov bh, 0x00
    mov bl, [text_color]
    mov cx, 1
    int 0x10
    popa

    jmp .key_loop

.enter:
    ; Завершаем строку нулём
    mov byte [di], 0

    ; Перевод строки
    push cx
    mov si, msg_newline
    call print_colored
    pop cx

    popa
    ret

; ============================================================================
; Функция: strcmp
; Сравнивает строки SI и DI (null-terminated)
; Устанавливает ZF=1 если равны
; ============================================================================
strcmp:
    pusha
.loop:
    mov al, [si]
    mov bl, [di]
    cmp al, bl
    jne .not_equal
    or al, al                   ; Оба = 0? => строки равны
    jz .equal
    inc si
    inc di
    jmp .loop
.equal:
    popa
    ; Устанавливаем ZF=1
    cmp ax, ax
    ret
.not_equal:
    popa
    ; Сбрасываем ZF
    or sp, sp                   ; SP != 0, но нам нужно ZF=0
    push ax
    mov al, 1
    cmp al, 0                   ; ZF = 0
    pop ax
    ret

; ============================================================================
; Функция: starts_with
; Проверяет, начинается ли строка SI с подстроки DI
; ZF=1 если да
; ============================================================================
starts_with:
    pusha
.loop:
    mov bl, [di]
    or bl, bl                   ; Конец шаблона? => match
    jz .match
    mov al, [si]
    cmp al, bl
    jne .no_match
    inc si
    inc di
    jmp .loop
.match:
    popa
    cmp ax, ax                  ; ZF=1
    ret
.no_match:
    popa
    push ax
    mov al, 1
    cmp al, 0                   ; ZF=0
    pop ax
    ret

; ============================================================================
; Функция: skip_spaces
; Пропускает пробелы в строке, на которую указывает SI
; ============================================================================
skip_spaces:
.loop:
    cmp byte [si], ' '
    jne .done
    inc si
    jmp .loop
.done:
    ret

; ============================================================================
; Функция: atoi
; Конвертирует ASCII-строку (десятичное число) в число 16-бит
; Вход: SI = указатель на строку
; Выход: AX = число, SI обновлён (указывает за число)
; ============================================================================
atoi:
    xor ax, ax                  ; Результат = 0
.loop:
    mov bl, [si]
    cmp bl, '0'
    jb .done
    cmp bl, '9'
    ja .done
    ; AX = AX * 10 + digit
    mov cx, 10
    mul cx                      ; DX:AX = AX * 10
    sub bl, '0'
    xor bh, bh
    add ax, bx
    inc si
    jmp .loop
.done:
    ret

; ============================================================================
; Функция: itoa
; Конвертирует 16-битное число в ASCII-строку
; Вход: AX = число
; Выход: itoa_buf содержит строку (null-terminated)
; ============================================================================
itoa:
    pusha
    mov di, itoa_buf
    add di, 6                   ; Макс. "65535" + null = 6 символов
    mov byte [di], 0            ; Null-терминатор
    mov cx, 10

    cmp ax, 0
    jne .convert
    ; Особый случай: число ноль
    dec di
    mov byte [di], '0'
    jmp .move

.convert:
    cmp ax, 0
    je .move
    xor dx, dx
    div cx                      ; AX = AX/10, DX = остаток
    add dl, '0'
    dec di
    mov [di], dl
    jmp .convert

.move:
    ; Копируем результат в начало itoa_buf
    mov si, di
    mov di, itoa_buf
.copy:
    lodsb
    stosb
    or al, al
    jnz .copy

    popa
    ret

; ============================================================================
; Данные ядра
; ============================================================================

; --- Приветственное сообщение ---
msg_welcome:
    db 13, 10
    db '  ============================================', 13, 10
    db '  ||                                        ||', 13, 10
    db '  ||        Welcome to RUC-OS v1.0!         ||', 13, 10
    db '  ||     16-bit Real Mode Micro Kernel      ||', 13, 10
    db '  ||                                        ||', 13, 10
    db '  ============================================', 13, 10
    db 13, 10
    db '  Type "help" for list of commands.', 13, 10
    db 13, 10, 0

; --- Приглашение CLI ---
msg_prompt:         db 'RUC-OS> ', 0

; --- Сообщения команд ---
msg_help:
    db 13, 10
    db '  Available commands:', 13, 10
    db '  -------------------', 13, 10
    db '  help             - Show this help message', 13, 10
    db '  clear            - Clear the screen', 13, 10
    db '  reboot           - Reboot the system', 13, 10
    db '  color            - Change text color', 13, 10
    db '  calc X op Y      - Calculator (+,-,*,/)', 13, 10
    db '                     Example: calc 100 + 250', 13, 10
    db 13, 10, 0

msg_unknown:        db 'Unknown command. Type "help".', 13, 10, 0
msg_reboot_txt:     db 'Rebooting...', 13, 10, 0
msg_color_changed:  db 'Text color changed!', 13, 10, 0
msg_calc_err:       db 'Calc error: unknown operator. Use +,-,*,/', 13, 10, 0
msg_div_zero:       db 'Error: division by zero!', 13, 10, 0
msg_result_prefix:  db 'Result: ', 0
msg_newline:        db 13, 10, 0

; --- Имена команд ---
cmd_help:           db 'help', 0
cmd_clear:          db 'clear', 0
cmd_reboot:         db 'reboot', 0
cmd_color:          db 'color', 0
cmd_calc:           db 'calc ', 0          ; С пробелом для starts_with

; --- Переменные ---
text_color:         db 0x07               ; Цвет (светло-серый на чёрном)
calc_num1:          dw 0
calc_num2:          dw 0
calc_op:            db 0

; --- Буферы ---
input_buf:          times 80 db 0         ; Буфер ввода (80 символов)
itoa_buf:           times 8 db 0          ; Буфер для вывода чисел
