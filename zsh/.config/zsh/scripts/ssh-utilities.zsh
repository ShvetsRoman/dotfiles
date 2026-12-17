# ============================================================
# SSH MANAGER — ZSH
# Керування SSH, ключами та SSH Agent
# ============================================================

# Команди:
#   ssh-list                  Список SSH-підключень
#   ssh-check [host ...]      Перевірка SSH-підключень
#   ssh-info                  Інформація про SSH-ключі
#   ssh-copy-key <host> [key] Копіювання публічного ключа
#   ssh-agent-status          Стан SSH Agent
#
# SSH, SCP, SFTP, SSH-COPY-ID:
#   Автоматичний запуск Agent під час першого виклику.
#
# Agent:
#   - Не запускається під час завантаження Zsh.
#   - Не замінює справний зовнішній Agent.
#   - Створюється окремо для поточного Zsh-сеансу.
#   - Завершується при штатному виході із Zsh.
#
# ============================================================

# ============================================================
# КОЛЬОРИ
# ============================================================

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    SSH_COLOR_RESET=$'\033[0m'
    SSH_COLOR_RED=$'\033[31m'
    SSH_COLOR_GREEN=$'\033[32m'
    SSH_COLOR_YELLOW=$'\033[33m'
    SSH_COLOR_BLUE=$'\033[34m'
    SSH_COLOR_CYAN=$'\033[36m'
    SSH_COLOR_GRAY=$'\033[90m'
    SSH_COLOR_BOLD=$'\033[1m'
else
    SSH_COLOR_RESET=''
    SSH_COLOR_RED=''
    SSH_COLOR_GREEN=''
    SSH_COLOR_YELLOW=''
    SSH_COLOR_BLUE=''
    SSH_COLOR_CYAN=''
    SSH_COLOR_GRAY=''
    SSH_COLOR_BOLD=''
fi

# ============================================================
# ДОПОМІЖНІ ФУНКЦІЇ
# ============================================================

_ssh_success() {
    printf '%s\n' "${SSH_COLOR_GREEN}[OK]${SSH_COLOR_RESET} $*"
}

_ssh_warning() {
    printf '%s\n' "${SSH_COLOR_YELLOW}[WARN]${SSH_COLOR_RESET} $*"
}

_ssh_error() {
    printf '%s\n' "${SSH_COLOR_RED}[ERROR]${SSH_COLOR_RESET} $*" >&2
}

_ssh_info() {
    printf '%s\n' "${SSH_COLOR_CYAN}[INFO]${SSH_COLOR_RESET} $*"
}

# ============================================================
# ПЕРЕВІРКИ
# ============================================================

_ssh_require_client() {
    if ! command -v ssh >/dev/null 2>&1; then
        _ssh_error "SSH-клієнт не встановлений."
        return 1
    fi
}

_ssh_require_config() {
    if [[ ! -f "$HOME/.ssh/config" ]]; then
        _ssh_error "Файл ~/.ssh/config не знайдений."
        return 1
    fi
}

_ssh_validate_host() {
    local host="$1"

    if [[ -z "$host" || "$host" == -* || "$host" == *[[:space:]]* ]]; then
        _ssh_error "Некоректне ім'я SSH-хоста: $host"
        return 1
    fi
}

# ============================================================
# ОТРИМАННЯ SSH-ХОСТІВ
# ============================================================

# Читає Host із основного ~/.ssh/config.
# Виключає wildcard та заперечення.
#
# Примітка:
# Host з окремих Include-файлів тут не інвентаризуються.

_ssh_config_hosts() {
    awk '
        /^[[:space:]]*#/ { next }

        tolower($1) == "host" {
            for (i = 2; i <= NF; i++) {
                if ($i ~ /^#/) break

                if ($i !~ /[*?!]/ && $i !~ /^!/) {
                    print $i
                }
            }
        }
    ' "$HOME/.ssh/config" | sort -u
}

# ============================================================
# SSH AGENT — LAZY INITIALIZATION
# ============================================================

_ssh_ensure_agent() {
    local runtime_dir
    local socket
    local agent_output
    local agent_pid
    local agent_status
    local runtime_mode

    # --------------------------------------------------------
    # 1. Перевірка вже активного Agent
    # --------------------------------------------------------

    if [[ -n "${SSH_AUTH_SOCK:-}" && -S "$SSH_AUTH_SOCK" ]]; then

        command ssh-add -l >/dev/null 2>&1
        agent_status=$?

        # 0 — Agent доступний, є ключі.
        # 1 — Agent доступний, ключів немає.

        if ((agent_status == 0 || agent_status == 1)); then
            return 0
        fi
    fi

    # --------------------------------------------------------
    # 2. Перевірка XDG_RUNTIME_DIR
    # --------------------------------------------------------

    runtime_dir="${XDG_RUNTIME_DIR:-}"

    if [[ -z "$runtime_dir" ||
        ! -d "$runtime_dir" ||
        -L "$runtime_dir" ||
        ! -O "$runtime_dir" ||
        ! -w "$runtime_dir" ]]; then

        _ssh_error "XDG_RUNTIME_DIR відсутній або небезпечний."
        return 1
    fi

    runtime_mode="$(command stat -c '%a' -- "$runtime_dir" 2>/dev/null)" || {
        _ssh_error "Не вдалося перевірити права runtime-каталогу."
        return 1
    }

    if [[ "$runtime_mode" != "700" ]]; then
        _ssh_error "XDG_RUNTIME_DIR повинен мати права 700."
        return 1
    fi

    # --------------------------------------------------------
    # 3. Унікальний сокет поточного Zsh-сеансу
    # --------------------------------------------------------

    socket="${runtime_dir}/ssh-agent-${UID}-$$.sock"

    # Якщо сокет існує, перевіряємо, чи це наш Agent.

    if [[ -e "$socket" ]]; then

        if [[ -n "${_SSH_LAZY_AGENT_PID:-}" &&
            "${_SSH_LAZY_AGENT_SOCKET:-}" == "$socket" ]]; then

            _ssh_agent_cleanup
        else
            _ssh_error "Шлях SSH Agent вже зайнятий."
            return 1
        fi
    fi

    # --------------------------------------------------------
    # 4. Запуск Agent
    # --------------------------------------------------------

    agent_output="$(command ssh-agent -a "$socket" -s 2>/dev/null)"
    local launch_status=$?

    if ((launch_status != 0)); then
        _ssh_error "Не вдалося запустити SSH Agent."
        return 1
    fi

    agent_pid="$(
        printf '%s\n' "$agent_output" |
            sed -n 's/^SSH_AGENT_PID=\([0-9][0-9]*\);.*/\1/p' |
            head -n 1
    )"

    # --------------------------------------------------------
    # 5. Перевірка результату запуску
    # --------------------------------------------------------

    if [[ -z "$agent_pid" ||
        ! "$agent_pid" =~ '^[0-9]+$' ||
        ! -S "$socket" ]]; then

        # Якщо PID отриманий, намагаємося завершити саме
        # процес, створений цим викликом.

        if [[ "$agent_pid" =~ '^[0-9]+$' ]]; then
            command kill "$agent_pid" 2>/dev/null
        fi

        if [[ -S "$socket" ]]; then
            command rm -f -- "$socket"
        fi

        _ssh_error "SSH Agent запущений некоректно."
        return 1
    fi

    # --------------------------------------------------------
    # 6. Збереження стану
    # --------------------------------------------------------

    export SSH_AUTH_SOCK="$socket"
    export SSH_AGENT_PID="$agent_pid"

    typeset -g _SSH_LAZY_AGENT_SOCKET="$socket"
    typeset -g _SSH_LAZY_AGENT_PID="$agent_pid"
    typeset -g _SSH_LAZY_AGENT_OWNED=1

    # Реєструємо очищення при штатному виході.

    autoload -Uz add-zsh-hook

    if ((${+functions[_ssh_agent_cleanup]})); then
        add-zsh-hook -d zshexit _ssh_agent_cleanup 2>/dev/null
        add-zsh-hook zshexit _ssh_agent_cleanup
    fi

    _ssh_success "SSH Agent запущений."
}

# ============================================================
# SSH AGENT — CLEANUP
# ============================================================

_ssh_agent_cleanup() {
    ((${_SSH_LAZY_AGENT_OWNED:-0})) || return 0

    local pid="${_SSH_LAZY_AGENT_PID:-}"
    local socket="${_SSH_LAZY_AGENT_SOCKET:-}"
    local process_args
    local process_uid

    # Завершуємо лише процес, який відповідає нашому Agent.

    if [[ -n "$pid" && -n "$socket" &&
        "$pid" =~ '^[0-9]+$' ]]; then

        if [[ -r "/proc/$pid/cmdline" ]]; then

            process_args="$(command ps -p "$pid" -o args= 2>/dev/null)"
            process_uid="$(command ps -p "$pid" -o uid= 2>/dev/null)"
            process_uid="${process_uid//[[:space:]]/}"

            if [[ "$process_uid" == "$EUID" &&
                "$process_args" == *ssh-agent* &&
                "$process_args" == *"$socket"* ]]; then

                command kill "$pid" 2>/dev/null
            fi
        fi
    fi

    # Видаляємо лише власний сокет.

    if [[ -n "$socket" &&
        "${SSH_AUTH_SOCK:-}" == "$socket" ]]; then

        unset SSH_AUTH_SOCK
        unset SSH_AGENT_PID
    fi

    if [[ -n "$socket" && -S "$socket" ]]; then
        command rm -f -- "$socket"
    fi

    unset _SSH_LAZY_AGENT_SOCKET
    unset _SSH_LAZY_AGENT_PID
    unset _SSH_LAZY_AGENT_OWNED
}

# ============================================================
# 1. SSH-LIST
# ============================================================

ssh-list() {
    _ssh_require_client || return 1
    _ssh_require_config || return 1

    local host
    local details
    local hostname
    local username
    local port
    local count=0

    printf '\n'
    printf '%s\n' "${SSH_COLOR_BOLD}${SSH_COLOR_CYAN}SSH CONNECTIONS${SSH_COLOR_RESET}"
    printf '%s\n' "${SSH_COLOR_GRAY}Налаштовані SSH-підключення${SSH_COLOR_RESET}"
    printf '\n'

    while IFS= read -r host; do
        [[ -z "$host" ]] && continue

        details="$(command ssh -G "$host" 2>/dev/null)"
        [[ -n "$details" ]] || continue

        hostname="$(printf '%s\n' "$details" |
            awk '$1 == "hostname" {print $2; exit}')"

        username="$(printf '%s\n' "$details" |
            awk '$1 == "user" {print $2; exit}')"

        port="$(printf '%s\n' "$details" |
            awk '$1 == "port" {print $2; exit}')"

        printf '  %s%-20s%s %s\n' \
            "$SSH_COLOR_GREEN" "$host" "$SSH_COLOR_RESET" "$hostname"

        printf '  %s%-20s%s %s\n' \
            "$SSH_COLOR_GRAY" "User:" "$SSH_COLOR_RESET" "$username"

        printf '  %s%-20s%s %s\n' \
            "$SSH_COLOR_GRAY" "Port:" "$SSH_COLOR_RESET" "$port"

        printf '\n'

        ((count += 1))

    done < <(_ssh_config_hosts)

    if ((count == 0)); then
        _ssh_warning "SSH-підключення не знайдені."
    else
        _ssh_success "Знайдено підключень: $count"
    fi

    return 0
}

# ============================================================
# 2. SSH-CHECK
# ============================================================

_ssh_check_cleanup() {
    local tmpdir="$1"
    shift

    local pid

    for pid in "$@"; do
        [[ -n "$pid" ]] && command kill "$pid" 2>/dev/null
    done

    command rm -rf -- "$tmpdir"
}

ssh-check() {
    setopt localoptions localtraps no_monitor no_notify

    _ssh_require_client || return 1
    _ssh_ensure_agent || return 1

    local host
    local host_arg
    local exit_code
    local pid
    local checked=0
    local failed=0
    local index=0
    local tmpdir
    local limit=5
    local batch_count
    local -a hosts
    local -a job_pids

    # --------------------------------------------------------
    # Отримання хостів
    # --------------------------------------------------------

    if (($# > 0)); then

        for host_arg in "$@"; do
            _ssh_validate_host "$host_arg" || return 1
        done

        hosts=("$@")

    else
        _ssh_require_config || return 1
        hosts=("${(@f)$(_ssh_config_hosts)}")
    fi

    if ((${#hosts[@]} == 0)); then
        _ssh_warning "Немає підключень для перевірки."
        return 1
    fi

    # --------------------------------------------------------
    # Тимчасовий каталог
    # --------------------------------------------------------

    tmpdir="$(command mktemp -d "${TMPDIR:-/tmp}/ssh-check.XXXXXXXX")" || {
        _ssh_error "Не вдалося створити тимчасовий каталог."
        return 1
    }

    # При перериванні очищаємо дочірні процеси та файли.

    trap '_ssh_check_cleanup "$tmpdir" "${job_pids[@]}"; return 130' INT TERM

    printf '\n'
    printf '%s\n' "${SSH_COLOR_BOLD}${SSH_COLOR_CYAN}SSH CONNECTIVITY CHECK${SSH_COLOR_RESET}"
    printf '%s\n' "${SSH_COLOR_GRAY}Одночасних перевірок: $limit${SSH_COLOR_RESET}"
    printf '\n'

    # --------------------------------------------------------
    # Паралельні перевірки пакетами
    # --------------------------------------------------------

    while ((index < ${#hosts[@]})); do

        job_pids=()
        batch_count=0

        while ((batch_count < limit && index < ${#hosts[@]})); do

            ((index += 1))
            ((batch_count += 1))

            host="${hosts[$index]}"

            (
                command ssh \
                    -o BatchMode=yes \
                    -o ConnectTimeout=5 \
                    -o ConnectionAttempts=1 \
                    -o LogLevel=ERROR \
                    "$host" true >/dev/null 2>&1

                printf '%d\n' "$?" >"$tmpdir/$index"
            ) &

            job_pids+=($!)
        done

        for pid in "${job_pids[@]}"; do
            wait "$pid" 2>/dev/null
        done

    done

    # --------------------------------------------------------
    # Результати
    # --------------------------------------------------------

    index=0

    for host in "${hosts[@]}"; do

        ((index += 1))
        ((checked += 1))

        printf '  %-24s ' "$host"

        if [[ -f "$tmpdir/$index" ]]; then
            exit_code="$(<"$tmpdir/$index")"
        else
            exit_code=255
        fi

        if [[ "$exit_code" == 0 ]]; then
            printf '%s\n' "${SSH_COLOR_GREEN}PASS${SSH_COLOR_RESET}"
        else
            printf '%s\n' \
                "${SSH_COLOR_RED}FAIL${SSH_COLOR_RESET} ${SSH_COLOR_GRAY}(код: $exit_code)${SSH_COLOR_RESET}"

            ((failed += 1))
        fi
    done

    # --------------------------------------------------------
    # Очищення
    # --------------------------------------------------------

    command rm -rf -- "$tmpdir"
    trap - INT TERM

    # --------------------------------------------------------
    # Підсумок
    # --------------------------------------------------------

    printf '\n'
    printf 'Перевірено: %d\n' "$checked"
    printf 'Успішно:    %d\n' "$((checked - failed))"
    printf 'Помилок:    %d\n' "$failed"
    printf '\n'

    if ((failed == 0)); then
        _ssh_success "Усі SSH-підключення доступні."
        return 0
    fi

    _ssh_warning "Є недоступні SSH-підключення."
    return 1
}

# ============================================================
# 3. SSH-INFO
# ============================================================

ssh-info() {
    _ssh_require_client || return 1

    local key
    local fingerprint
    local key_count=0
    local agent_status
    local key_locked

    printf '\n'
    printf '%s\n' "${SSH_COLOR_BOLD}${SSH_COLOR_CYAN}SSH KEY INFORMATION${SSH_COLOR_RESET}"
    printf '\n'

    # --------------------------------------------------------
    # SSH Agent
    # --------------------------------------------------------

    printf '%s\n' "${SSH_COLOR_BOLD}SSH Agent:${SSH_COLOR_RESET}"

    if [[ -n "${SSH_AUTH_SOCK:-}" && -S "$SSH_AUTH_SOCK" ]]; then

        _ssh_success "SSH Agent доступний."
        printf '  Socket: %s\n' "$SSH_AUTH_SOCK"

        command ssh-add -l >/dev/null 2>&1
        agent_status=$?

        if ((agent_status == 1)); then
            _ssh_warning "Завантажених ключів немає."
        elif ((agent_status == 2)); then
            _ssh_error "Не вдалося отримати список ключів."
        else
            command ssh-add -l
        fi

    else
        _ssh_info "SSH Agent ще не запущений."
    fi

    printf '\n'

    # --------------------------------------------------------
    # SSH Keys
    # --------------------------------------------------------

    printf '%s\n' "${SSH_COLOR_BOLD}SSH Keys:${SSH_COLOR_RESET}"

    for key in \
        "$HOME"/.ssh/*(N) \
        "$HOME"/.ssh/keys/*(N); do

        [[ -f "$key" ]] || continue
        [[ -r "$key" ]] || continue
        [[ "$key" == *.pub ]] && continue

        case "${key:t}" in
            config | known_hosts | known_hosts.* | authorized_keys*)
                continue
                ;;
        esac

        key_locked=0

        if ! command ssh-keygen -y -P '' -f "$key" >/dev/null 2>&1; then

            if command ssh-keygen -lf "$key" >/dev/null 2>&1; then
                key_locked=1
            else
                continue
            fi
        fi

        fingerprint="$(command ssh-keygen -lf "$key" 2>/dev/null)" || continue

        printf '  %s%s%s\n' \
            "$SSH_COLOR_GREEN" "${key:t}" "$SSH_COLOR_RESET"

        printf '  %s\n' "$fingerprint"

        if ((key_locked)); then
            _ssh_info "Можливо, ключ захищений парольної фразою."
        fi

        if [[ -f "${key}.pub" ]]; then
            _ssh_success "Публічний ключ існує."
        else
            _ssh_warning "Публічний файл відсутній."
        fi

        ((key_count += 1))

        printf '\n'
    done

    if ((key_count == 0)); then
        _ssh_warning "SSH-ключі не знайдені."
    else
        _ssh_success "Перевірено ключів: $key_count"
    fi

    return 0
}

# ============================================================
# 4. SSH-COPY-KEY
# ============================================================

ssh-copy-key() {
    _ssh_require_client || return 1

    if (($# < 1 || $# > 2)); then
        _ssh_error "Використання: ssh-copy-key <host> [public-key]"
        return 1
    fi

    local host="$1"
    local public_key="${2:-$HOME/.ssh/id_ed25519.pub}"

    _ssh_validate_host "$host" || return 1

    if ! command -v ssh-copy-id >/dev/null 2>&1; then
        _ssh_error "ssh-copy-id не встановлений."
        return 1
    fi

    if [[ ! -f "$public_key" || ! -r "$public_key" ]]; then
        _ssh_error "Публічний ключ не знайдений або недоступний."
        return 1
    fi

    if ! command ssh-keygen -lf "$public_key" >/dev/null 2>&1; then
        _ssh_error "Некоректний публічний ключ."
        return 1
    fi

    printf '\n'
    _ssh_info "Сервер: $host"
    _ssh_info "Ключ: $public_key"
    printf '\n'

    _ssh_warning "Для MikroTik RouterOS використовуй окремий механізм імпорту ключів."

    _ssh_ensure_agent || return 1

    command ssh-copy-id -i "$public_key" "$host"
}

# ============================================================
# 5. SSH-AGENT-STATUS
# ============================================================

ssh-agent-status() {
    printf '\n'
    printf '%s\n' "${SSH_COLOR_BOLD}${SSH_COLOR_CYAN}SSH AGENT STATUS${SSH_COLOR_RESET}"
    printf '\n'

    if [[ -z "${SSH_AUTH_SOCK:-}" ]]; then
        _ssh_info "SSH Agent ще не запускався."
        return 0
    fi

    if [[ ! -S "$SSH_AUTH_SOCK" ]]; then
        _ssh_warning "SSH_AUTH_SOCK встановлений, але сокет недоступний."
        printf '  Socket: %s\n' "$SSH_AUTH_SOCK"
        return 1
    fi

    _ssh_success "SSH Agent доступний."
    printf '  Socket: %s\n' "$SSH_AUTH_SOCK"

    if [[ -n "${SSH_AGENT_PID:-}" ]]; then
        printf '  PID:    %s\n' "$SSH_AGENT_PID"
    fi

    printf '\n'

    local agent_output
    local exit_code

    agent_output="$(command ssh-add -l 2>&1)"
    exit_code=$?

    case "$exit_code" in
        0)
            _ssh_success "Завантажені ключі:"
            printf '%s\n' "$agent_output"
            ;;
        1)
            _ssh_warning "Agent працює, але ключів немає."
            ;;
        *)
            _ssh_error "Не вдалося отримати стан SSH Agent."
            printf '%s\n' "$agent_output"
            return 1
            ;;
    esac

    return 0
}

# ============================================================
# ОБГОРТКИ SSH-КОМАНД
# ============================================================

# Запуск Agent тільки перед реальними SSH-операціями.

ssh() {
    _ssh_ensure_agent || return 1
    command ssh "$@"
}

scp() {
    _ssh_ensure_agent || return 1
    command scp "$@"
}

sftp() {
    _ssh_ensure_agent || return 1
    command sftp "$@"
}

ssh-copy-id() {
    _ssh_ensure_agent || return 1
    command ssh-copy-id "$@"
}

# ============================================================
# КІНЕЦЬ SSH MANAGER
# ============================================================
