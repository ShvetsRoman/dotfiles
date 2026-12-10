#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOTM="$ROOT/dotm"
T=$(mktemp -d)
trap 'rm -rf -- "$T"' EXIT
R="$T/repo"
H="$T/home"
mkdir -p "$R" "$H"
run() { DOTFILES_DIR="$R" DOTM_TARGET="$H" DOTM_BACKUP="$T/backup" "$DOTM" "$@"; }
pass() { printf '[УСПІШНО] %s\n' "$1"; }
fail() {
    printf '[ПОМИЛКА] %s\n' "$1" >&2
    exit 1
}
SKIP_COUNT=0
skip() {
    printf '[ПРОПУЩЕНО] %s\n' "$1"
    SKIP_COUNT=$((SKIP_COUNT + 1))
}

# Перевіряємо, що запуск без аргументів показує коротку, а --help — повну довідку.
short_help=$("$DOTM")
full_help=$("$DOTM" --help)
grep -Fq 'Повна довідка: dotm --help' <<<"$short_help" || fail 'short help missing full-help hint'
for description in \
    'Підключити пакети до цільового HOME' \
    'Безпечно відключити символічні посилання' \
    'Перевірити стан підключення пакетів' \
    'Створити новий пакет із файлів HOME' \
    'Доповнити наявний пакет новими файлами з HOME' \
    'Показати доступні пакети репозиторію' \
    'Показати шляхи репозиторію' \
    'Перевірити залежності, доступи'; do
    grep -Fq "$description" <<<"$short_help" || fail "short help missing command description: $description"
done
for option in '-f, --file' '-d, --dir' '-b, --backup' '--no-backup' '-n, --dry-run' '-a, --all' '-h, --help' '-V, --version' '--color' '--no-color'; do
    grep -Fq -- "$option" <<<"$short_help" || fail "short help missing option: $option"
done
grep -Fq 'БЕЗПЕКА ТА ПОВЕДІНКА' <<<"$full_help" || fail 'full help missing capabilities'
grep -Fq 'DOTM_NOFOLD' <<<"$full_help" || fail 'full help missing environment settings'
! grep -Fq 'БЕЗПЕКА ТА ПОВЕДІНКА' <<<"$short_help" || fail 'short help unexpectedly verbose'
pass 'short and full help are distinct'

# Перевіряємо, що порожня DOTFILES_DIR автоматично замінюється каталогом скрипта.
resolved_empty=$(env DOTFILES_DIR='' DOTM_TARGET="$H" DOTM_BACKUP="$T/empty-dir-backup" "$DOTM" where)
grep -Fq "DOTFILES_DIR=$ROOT" <<<"$resolved_empty" || fail 'empty DOTFILES_DIR fallback'
pass 'empty DOTFILES_DIR falls back to script directory'

# Перевіряємо, що порожні DOTM_TARGET і DOTM_BACKUP використовують значення за замовчуванням.
resolved_defaults=$(env HOME="$H" DOTFILES_DIR="$R" DOTM_TARGET='' DOTM_BACKUP='' "$DOTM" where)
grep -Fq "TARGET=$H" <<<"$resolved_defaults" || fail 'empty DOTM_TARGET fallback'
grep -Eq "^BACKUP=$H/\.dotfiles-backup/[0-9]{8}-[0-9]{6}$" <<<"$resolved_defaults" || fail 'empty DOTM_BACKUP fallback'
pass 'empty DOTM_TARGET and DOTM_BACKUP fallbacks'
# Файловий режим зберігає окреме керування кожним файлом.
mkdir -p "$R/editor/.config/nvim" "$H/.config/nvim"
printf 'init\n' >"$R/editor/.config/nvim/init.lua"
printf 'old\n' >"$H/.config/nvim/init.lua"
run -b link editor
[[ -L "$H/.config/nvim/init.lua" ]] || fail 'file-mode link'
[[ -f "$T/backup/editor/.config/nvim/init.lua" ]] || fail 'conflict backup'
pass 'file mode and conflict backup'

# --no-backup видаляє конфлікт без резервної копії, а -b разом із ним заборонено.
mkdir -p "$R/plain/.config/plain" "$H/.config/plain"
printf 'repo\n' >"$R/plain/.config/plain/item"
printf 'user\n' >"$H/.config/plain/item"
run --no-backup link plain
[[ -L "$H/.config/plain/item" ]] || fail '--no-backup link failed'
[[ ! -e "$T/backup/plain/.config/plain/item" ]] || fail '--no-backup created a backup copy'
if run -b --no-backup link plain >/dev/null 2>&1; then fail '--backup and --no-backup accepted together'; fi
pass '--no-backup replaces conflict without backup'

# Каталожний режим підключає керований каталог, а .config залишається контейнером.
rm -rf "$H/.config/nvim"
mkdir -p "$H/.config"
run -d link editor
[[ -L "$H/.config/nvim" ]] || fail 'directory-mode link'
[[ $(readlink "$H/.config/nvim") == "$R/editor/.config/nvim" ]] || fail 'directory link target'
pass 'directory mode and NOFOLD container'

# Режим визначення має відключати цілісний symlink каталогу, не чіпаючи сторонні файли.
mkdir -p "$H/.config/other"
echo keep >"$H/.config/other/keep"
run unlink editor
[[ ! -L "$H/.config/nvim" ]] || fail 'unlink directory symlink'
[[ -f "$H/.config/other/keep" ]] || fail 'unrelated target preserved'
pass 'unlink detects directory links safely'

# Сторонній symlink не повинен видалятися.
mkdir -p "$T/foreign"
ln -s "$T/foreign" "$H/.config/nvim"
run unlink editor >/dev/null 2>&1 || true
[[ -L "$H/.config/nvim" && $(readlink "$H/.config/nvim") == "$T/foreign" ]] || fail 'foreign symlink preserved'
pass 'foreign symlink protection'

# Невідповідний symlink каталогу показується одним конфліктом, а не хибними станами дочірніх файлів.
run status editor >"$T/status.txt"
grep -q '^\[КОНФЛІКТ\] .config/nvim$' "$T/status.txt" || fail 'directory symlink conflict status'
pass 'directory-link conflict detection'

# Add переносить файл у пакет і створює зворотний symlink.
mkdir -p "$H/.config/zsh"
echo zsh >"$H/.config/zsh/.zshrc"
add_out=$(run add shell "$H/.config/zsh/.zshrc")
[[ -L "$H/.config/zsh/.zshrc" ]] || fail 'add symlink'
[[ -f "$R/shell/.config/zsh/.zshrc" ]] || fail 'add repository file'
grep -Fq 'перенесено до пакета' <<<"$add_out" || fail 'add success message missing'
grep -Fq 'створено символічне посилання' <<<"$add_out" || fail 'add symlink message missing'
pass 'add file'

# Повторний add у наявний пакет заборонено: підказка взяти інше ім’я або extend.
rm -f "$H/.config/zsh/.zshrc"
echo again >"$H/.config/zsh/.zshrc"
if add_err=$(run add shell "$H/.config/zsh/.zshrc" 2>&1); then fail 'add into existing package unexpectedly succeeded'; fi
grep -Fq 'у dotfiles уже існує «shell»' <<<"$add_err" || fail 'add message does not name the existing package'
grep -Fq 'extend' <<<"$add_err" || fail 'add message does not suggest extend'
[[ -f "$H/.config/zsh/.zshrc" ]] || fail 'failed add moved the source file'
pass 'add refuses an existing package'

# extend доповнює наявний пакет новим шляхом.
echo profile >"$H/.config/zsh/.zprofile"
ext_out=$(run extend shell "$H/.config/zsh/.zprofile")
[[ -L "$H/.config/zsh/.zprofile" ]] || fail 'extend link'
[[ -f "$R/shell/.config/zsh/.zprofile" ]] || fail 'extend repository file'
grep -Fq 'перенесено до пакета «shell»' <<<"$ext_out" || fail 'extend success message missing'
pass 'extend adds a new path to an existing package'

# extend не створює новий пакет.
if run extend ghost "$H/.config/zsh/.zprofile" >/dev/null 2>&1; then fail 'extend created a missing package'; fi
[[ ! -e "$R/ghost" ]] || fail 'extend left a package directory'
pass 'extend refuses a missing package'

# extend на шлях, який уже є в пакеті, дає зрозуміле попередження.
if ext_err=$(run extend shell "$H/.config/zsh/.zshrc" 2>&1); then fail 'extend path conflict unexpectedly succeeded'; fi
grep -Fq 'у dotfiles уже існує «shell»' <<<"$ext_err" || fail 'extend conflict message does not name the package'
grep -Fq 'виберіть інше' <<<"$ext_err" || fail 'extend conflict message is not clear'
[[ -f "$H/.config/zsh/.zshrc" ]] || fail 'extend conflict moved the source file'
pass 'extend suggests another package name on path conflict'

# add --update працює як extend, а --update з іншими командами заборонено.
echo rc >"$H/.config/zsh/.zshrc-alias"
run add --update shell "$H/.config/zsh/.zshrc-alias"
[[ -L "$H/.config/zsh/.zshrc-alias" ]] || fail 'add --update alias failed'
if run --update link shell >/dev/null 2>&1; then fail '--update accepted for non-add command'; fi
pass 'add --update alias equals extend'

# Невдалий add не залишає порожній каталог пакета.
if run add empty-pkg "$H/.config/does-not-exist" >/dev/null 2>&1; then fail 'add with missing source succeeded'; fi
[[ ! -e "$R/empty-pkg" ]] || fail 'failed add left an empty package directory'
pass 'failed add leaves no package directory'

# Пробіли та символи нового рядка в іменах обробляються через NUL-розділення.
mkdir -p "$R/odd/.config/test"
printf 'x' >"$R/odd/.config/test/file with spaces"
run link odd
[[ -L "$H/.config/test/file with spaces" ]] || fail 'space filename'
pass 'NUL-safe paths'

# Ім’я з новим рядком і пакет із початковим дефісом (через --) теж працюють.
printf 'nl' >"$R/odd/.config/test/$'line\nbreak'"
run link odd >/dev/null
[[ -L "$H/.config/test/$'line\nbreak'" ]] || fail 'newline filename'
mkdir -p "$R/-dashpkg/.config/dash"
printf 'dash\n' >"$R/-dashpkg/.config/dash/file"
run link -- -dashpkg >/dev/null
[[ -L "$H/.config/dash/file" ]] || fail 'leading-dash package link'
run unlink -- -dashpkg >/dev/null
[[ ! -e "$H/.config/dash/file" ]] || fail 'leading-dash package unlink'
pass 'newline filenames and leading-dash packages'

# Dry-run не повинен змінювати файлову систему.
rm -f "$H/.config/test/file with spaces"
dry_out=$(run -n link odd 2>&1)
[[ ! -e "$H/.config/test/file with spaces" ]] || fail 'dry-run mutated target'
grep -Fq '[попередній перегляд]' <<<"$dry_out" || fail 'dry-run action is not labeled'
grep -Fq 'створити символічне посилання:' <<<"$dry_out" || fail 'dry-run link plan is unclear'
pass 'dry-run'

# Symlink замість каталогу пакета має відхилятися.
ln -s "$T/foreign" "$R/badpkg"
if run link badpkg >/dev/null 2>&1; then fail 'package symlink accepted'; fi
pass 'package symlink rejected'

# Якщо ln завершується помилкою, резервна копія конфлікту має повертатися.
mkdir -p "$R/fail/.config/fail" "$H/.config/fail"
echo source >"$R/fail/.config/fail/item"
echo original >"$H/.config/fail/item"
mkdir -p "$T/fakebin"
printf '#!/usr/bin/env bash\nexit 1\n' >"$T/fakebin/ln"
chmod +x "$T/fakebin/ln"
if PATH="$T/fakebin:$PATH" DOTFILES_DIR="$R" DOTM_TARGET="$H" DOTM_BACKUP="$T/fail-backup" "$DOTM" -b link fail >/dev/null 2>&1; then fail 'link failure injection unexpectedly succeeded'; fi
[[ -f "$H/.config/fail/item" && $(cat "$H/.config/fail/item") == original ]] || fail 'backup not restored after ln failure'
pass 'link rollback restores conflict'

# Помилка ln під час add має відновити оригінальний файл і не видалити сторонній symlink.
mkdir -p "$H/.config/rollback"
echo restore >"$H/.config/rollback/file"
if PATH="$T/fakebin:$PATH" DOTFILES_DIR="$R" DOTM_TARGET="$H" DOTM_BACKUP="$T/backup" "$DOTM" add rollback "$H/.config/rollback/file" >/dev/null 2>&1; then fail 'add failure injection unexpectedly succeeded'; fi
[[ -f "$H/.config/rollback/file" && $(cat "$H/.config/rollback/file") == restore ]] || fail 'add rollback did not restore source'
pass 'add rollback restores source'

# Забороняємо батьківські symlink цільового шляху, які виходять за TARGET.
mkdir -p "$T/outside" "$R/escape/.config/escape"
echo protected >"$R/escape/.config/escape/file"
ln -s "$T/outside" "$H/.config-escape"
mkdir -p "$H/.config"
rm -rf "$H/.config"
ln -s "$T/outside" "$H/.config"
if run link escape >/dev/null 2>&1; then fail 'target symlink escape accepted'; fi
[[ ! -e "$T/outside/escape/file" ]] || fail 'write escaped TARGET'
pass 'target symlink escape rejected'

# Unlink не повинен переходити за батьківським symlink поза TARGET.
mkdir -p "$T/outside-unlink"
ln -s "$R/escape/.config/escape/file" "$T/outside-unlink/file"
rm -f "$H/.config"
ln -s "$T/outside-unlink" "$H/.config"
if run unlink escape >/dev/null 2>&1; then fail 'unlink followed parent symlink outside TARGET'; fi
[[ -L "$T/outside-unlink/file" ]] || fail 'unlink removed external symlink'
pass 'unlink target-boundary protection'

# Відхиляємо symlink підкаталогу пакета до того, як add запише щось за його межами.
mkdir -p "$R/unsafe" "$T/outside-package" "$H/.config/unsafe"
ln -s "$T/outside-package" "$R/unsafe/.config"
if run extend unsafe "$H/.config/unsafe/file" >/dev/null 2>&1; then fail 'package subdirectory symlink accepted'; fi
[[ ! -e "$T/outside-package/unsafe/file" ]] || fail 'add escaped package root'
pass 'package subdirectory symlink rejected'

# Під root зміни мають залишатися в домашньому каталозі root, а не в HOME користувача.
if command -v unshare >/dev/null 2>&1 && unshare -r -m true 2>/dev/null; then
    NS_REPO="$T/root-ns-repo"
    NS_HOME="$T/root-ns-home"
    NS_ROOT="$T/root-ns-root"
    mkdir -p "$NS_REPO/rootpkg/.config/rootpkg" "$NS_REPO/externalpkg/.config/externalpkg" \
        "$NS_HOME" "$NS_ROOT/repo/rootpkg/.config/rootpkg"
    printf 'root\n' >"$NS_REPO/rootpkg/.config/rootpkg/file"
    printf 'external\n' >"$NS_REPO/externalpkg/.config/externalpkg/file"
    printf 'root-repo\n' >"$NS_ROOT/repo/rootpkg/.config/rootpkg/file"

    if ! unshare -r -m bash -c 'mount --bind "$1" /root' _ "$NS_ROOT" 2>/dev/null; then
        skip 'root confinement (bind mount недоступний)'
    else
        # link під root не може використовувати репозиторій поза /root.
        if link_err=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR="$NS_REPO" DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" link externalpkg 2>&1); then
            fail 'root link accepted a repository outside /root'
        fi
        grep -Fq 'root: DOTFILES_DIR має бути в /root' <<<"$link_err" ||
            fail 'root link repository error is not clear'
        [[ ! -e "$NS_ROOT/.config/externalpkg/file" ]] || fail 'failed root link created a link'
        pass 'root link refuses a repository outside /root'

        # link під root: TARGET/BACKUP автоматично /root, репозиторій теж у /root.
        root_out=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR=/root/repo DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" link rootpkg 2>&1) || fail "root link failed: $root_out"
        [[ -L "$NS_ROOT/.config/rootpkg/file" ]] || fail 'root link was not created in /root'
        [[ ! -e "$NS_HOME/.config/rootpkg/file" ]] || fail 'root link touched the invoking user HOME'
        [[ -d "$NS_ROOT/.cache/dotm/locks" ]] || fail 'root lock file is not in /root'
        [[ ! -e "$NS_HOME/.cache/dotm" ]] || fail 'root lock directory was created in user HOME'
        pass 'root link is confined to /root'

        # unlink під root працює з репозиторієм у /root.
        unlink_out=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR=/root/repo DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" unlink rootpkg 2>&1) || fail "root unlink failed: $unlink_out"
        [[ ! -e "$NS_ROOT/.config/rootpkg/file" ]] || fail 'root unlink did not remove the link'
        pass 'root unlink works with a repository in /root'

        # unlink під root не може використовувати репозиторій поза /root.
        mkdir -p "$NS_ROOT/.config/externalpkg"
        ln -s "$NS_REPO/externalpkg/.config/externalpkg/file" "$NS_ROOT/.config/externalpkg/file"
        if unlink_err=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR="$NS_REPO" DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" unlink externalpkg 2>&1); then
            fail 'root unlink accepted a repository outside /root'
        fi
        grep -Fq 'root: DOTFILES_DIR має бути в /root' <<<"$unlink_err" ||
            fail 'root unlink repository error is not clear'
        [[ -L "$NS_ROOT/.config/externalpkg/file" ]] || fail 'refused root unlink removed a link'
        pass 'root unlink refuses a repository outside /root'

        # Явно чужий TARGET під root заборонено.
        if root_err=$(unshare -r -m env -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR=/root/repo DOTM_TARGET="$NS_HOME" \
            DOTM_BACKUP=/root/backup DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" link rootpkg 2>&1); then
            fail 'root link accepted a foreign TARGET'
        fi
        grep -Fq 'root: зміни дозволені лише в /root' <<<"$root_err" ||
            fail 'root foreign TARGET error is not clear'
        [[ ! -e "$NS_HOME/.config/rootpkg/file" ]] || fail 'failed root link touched user HOME'
        pass 'root refuses a foreign TARGET'

        # BACKUP поза /root під root теж заборонений.
        if backup_err=$(unshare -r -m env -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR=/root/repo DOTM_TARGET=/root \
            DOTM_BACKUP="$NS_HOME/backup" DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" link rootpkg 2>&1); then
            fail 'root link accepted a BACKUP outside /root'
        fi
        grep -Fq 'root: BACKUP має бути в /root' <<<"$backup_err" ||
            fail 'root foreign BACKUP error is not clear'
        [[ ! -e "$NS_HOME/backup" ]] || fail 'failed root link created a backup outside /root'
        pass 'root refuses a BACKUP outside /root'

        # status може читати чужий TARGET, але lock і TMPDIR усе одно в /root.
        status_out=$(unshare -r -m env -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR="$NS_REPO" DOTM_TARGET="$NS_HOME" \
            DOTM_BACKUP=/root/backup DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" status rootpkg 2>&1) || fail "root status failed: $status_out"
        grep -Fq '[ВІДСУТНЄ]' <<<"$status_out" || fail 'root status did not read the requested TARGET'
        [[ ! -e "$NS_HOME/.cache/dotm" ]] || fail 'root status wrote a lock directory to user HOME'
        pass 'root status reads a foreign TARGET without writing there'

        # add під root не може змінювати репозиторій поза /root.
        printf 'add\n' >"$NS_ROOT/source"
        if add_err=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR="$NS_REPO" DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" add rootadd /root/source 2>&1); then
            fail 'root add accepted a repository outside /root'
        fi
        grep -Fq 'root: DOTFILES_DIR має бути в /root' <<<"$add_err" ||
            fail 'root add repository error is not clear'
        [[ ! -e "$NS_REPO/rootadd" ]] || fail 'failed root add left a package outside /root'
        pass 'root add refuses a repository outside /root'

        # add під root працює, якщо і TARGET, і репозиторій у /root.
        printf 'allowed\n' >"$NS_ROOT/item"
        add_out=$(unshare -r -m env -u DOTM_TARGET -u DOTM_BACKUP -u DOTM_ALLOW_ROOT \
            HOME="$NS_HOME" DOTFILES_DIR=/root/repo DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" add rootok /root/item 2>&1) || fail "root add inside /root failed: $add_out"
        [[ -f "$NS_ROOT/repo/rootok/item" ]] || fail 'root add did not write the repository in /root'
        [[ -L "$NS_ROOT/item" ]] || fail 'root add did not create the reverse link'
        pass 'root add is allowed inside /root'

        # Свідомий обхід для нестандартних сценаріїв.
        bypass_out=$(unshare -r -m env HOME="$NS_HOME" DOTFILES_DIR="$NS_REPO" \
            DOTM_TARGET="$NS_HOME" DOTM_BACKUP="$T/root-ns-bypass" DOTM_ALLOW_ROOT=1 \
            DOTM_COLOR=never FAKE_ROOT="$NS_ROOT" \
            bash -c 'mount --bind "$FAKE_ROOT" /root || exit 99; exec "$@"' _ \
            "$DOTM" link rootpkg 2>&1) || fail "DOTM_ALLOW_ROOT bypass failed: $bypass_out"
        [[ -L "$NS_HOME/.config/rootpkg/file" ]] || fail 'DOTM_ALLOW_ROOT did not bypass the sandbox'
        pass 'DOTM_ALLOW_ROOT bypasses the root sandbox'
    fi
else
    skip 'root confinement (unshare недоступний)'
fi

# Status без назви пакета перевіряє всі пакети.
run status >/dev/null
pass 'status all packages'

# Status сортує пакети й елементи всередині пакета за алфавітом без урахування регістру.
ST_R="$T/status-sort-repo"
ST_H="$T/status-sort-home"
mkdir -p "$ST_R/Alpha/.config/alpha" "$ST_R/beta/.config/beta" "$ST_R/zeta/.config/zeta" "$ST_H"
printf 'a\n' >"$ST_R/Alpha/.config/alpha/a"
printf 'b\n' >"$ST_R/beta/.config/beta/b"
# Створюємо файли в неалфавітному порядку, щоб перевірити саме сортування виводу.
printf 'z\n' >"$ST_R/zeta/.config/zeta/z"
printf 'y\n' >"$ST_R/zeta/.config/zeta/y"
status_sorted=$(DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" DOTM_BACKUP="$T/status-sort-backup" \
    "$DOTM" --no-color status)
expected_status=$(printf '%s\n' \
    '[ВІДСУТНЄ] .config/alpha/a' \
    '[ВІДСУТНЄ] .config/beta/b' \
    '[ВІДСУТНЄ] .config/zeta/y' \
    '[ВІДСУТНЄ] .config/zeta/z')
[[ "$status_sorted" == "$expected_status" ]] || fail "status output is not sorted: $status_sorted"
pass 'status sorts packages and items alphabetically'

# Явно вказані пакети для link, unlink і status теж обробляються за алфавітом.
link_sorted=$(DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" DOTM_BACKUP="$T/status-sort-backup" \
    "$DOTM" --no-color link zeta beta Alpha) || fail "link sorting failed: $link_sorted"
expected_link=$(printf '%s\n' \
    "dotm: створено символічне посилання: $ST_H/.config/alpha/a -> $ST_R/Alpha/.config/alpha/a" \
    "dotm: створено символічне посилання: $ST_H/.config/beta/b -> $ST_R/beta/.config/beta/b" \
    "dotm: створено символічне посилання: $ST_H/.config/zeta/y -> $ST_R/zeta/.config/zeta/y" \
    "dotm: створено символічне посилання: $ST_H/.config/zeta/z -> $ST_R/zeta/.config/zeta/z")
[[ "$link_sorted" == "$expected_link" ]] || fail "link output is not sorted: $link_sorted"

status_explicit=$(DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" DOTM_BACKUP="$T/status-sort-backup" \
    "$DOTM" --no-color status zeta Alpha beta) || fail "explicit status failed: $status_explicit"
expected_status_connected=$(printf '%s\n' \
    '[ПІДКЛЮЧЕНО] .config/alpha/a' \
    '[ПІДКЛЮЧЕНО] .config/beta/b' \
    '[ПІДКЛЮЧЕНО] .config/zeta/y' \
    '[ПІДКЛЮЧЕНО] .config/zeta/z')
[[ "$status_explicit" == "$expected_status_connected" ]] ||
    fail "explicit status output is not sorted: $status_explicit"

unlink_sorted=$(DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" DOTM_BACKUP="$T/status-sort-backup" \
    "$DOTM" --no-color unlink zeta Alpha beta) || fail "unlink sorting failed: $unlink_sorted"
expected_unlink=$(printf '%s\n' \
    "dotm: відключено символічне посилання: $ST_H/.config/alpha/a" \
    "dotm: відключено символічне посилання: $ST_H/.config/beta/b" \
    "dotm: відключено символічне посилання: $ST_H/.config/zeta/y" \
    "dotm: відключено символічне посилання: $ST_H/.config/zeta/z")
[[ "$unlink_sorted" == "$expected_unlink" ]] || fail "unlink output is not sorted: $unlink_sorted"
pass 'link, unlink and explicit status sort packages alphabetically'

# Дубльовані явні пакети обробляються один раз, у тому самому алфавітному порядку.
dup_status=$(DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" DOTM_BACKUP="$T/status-sort-backup" \
    "$DOTM" --no-color status zeta Alpha zeta beta) || fail "duplicate status failed: $dup_status"
[[ "$dup_status" == "$expected_status" ]] || fail "duplicate explicit packages were not deduped: $dup_status"
pass 'duplicate explicit packages are processed once'

# status бере спільний лок: паралельний shared holder не блокує status, але блокує link.
LOCK_RUN="$T/lock-run"
mkdir -p "$LOCK_RUN"
lock_id=$(printf '%s' "$ST_R" | cksum)
lock_id=${lock_id%% *}
lockfile="$LOCK_RUN/dotm-${UID}-${lock_id}.lock"
( flock -s "$lockfile" sleep 2 ) & lock_holder=$!
sleep 0.3
XDG_RUNTIME_DIR="$LOCK_RUN" DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" \
    DOTM_BACKUP="$T/lock-backup" "$DOTM" --no-color status beta >/dev/null ||
    fail 'status did not accept a shared lock'
if XDG_RUNTIME_DIR="$LOCK_RUN" DOTFILES_DIR="$ST_R" DOTM_TARGET="$ST_H" \
    DOTM_BACKUP="$T/lock-backup" "$DOTM" link beta >/dev/null 2>&1; then
    fail 'link succeeded while a shared lock was held'
fi
wait "$lock_holder" || true
pass 'status uses a shared lock incompatible with link'

# add сортує як аргументи, так і файли всередині розгорнутих каталогів.
ADD_R="$T/add-sort-repo"
ADD_H="$T/add-sort-home"
mkdir -p "$ADD_R" "$ADD_H/.local/share/fonts" "$ADD_H/.config/fontconfig" "$ADD_H/.config/sortdir"
printf 'font\n' >"$ADD_H/.local/share/fonts/f"
printf 'conf\n' >"$ADD_H/.config/fontconfig/fonts.conf"
printf 'z\n' >"$ADD_H/.config/sortdir/z"
printf 'a\n' >"$ADD_H/.config/sortdir/a"
add_sorted=$(DOTFILES_DIR="$ADD_R" DOTM_TARGET="$ADD_H" DOTM_BACKUP="$T/add-sort-backup" \
    "$DOTM" --no-color add fonts "$ADD_H/.local/share/fonts" \
    "$ADD_H/.config/sortdir" "$ADD_H/.config/fontconfig") || fail "add sorting failed: $add_sorted"
expected_add=$(printf '%s\n' \
    "dotm: перенесено до пакета «fonts»: $ADD_H/.config/fontconfig/fonts.conf -> $ADD_R/fonts/.config/fontconfig/fonts.conf" \
    "dotm: створено символічне посилання: $ADD_H/.config/fontconfig/fonts.conf -> $ADD_R/fonts/.config/fontconfig/fonts.conf" \
    "dotm: перенесено до пакета «fonts»: $ADD_H/.config/sortdir/a -> $ADD_R/fonts/.config/sortdir/a" \
    "dotm: створено символічне посилання: $ADD_H/.config/sortdir/a -> $ADD_R/fonts/.config/sortdir/a" \
    "dotm: перенесено до пакета «fonts»: $ADD_H/.config/sortdir/z -> $ADD_R/fonts/.config/sortdir/z" \
    "dotm: створено символічне посилання: $ADD_H/.config/sortdir/z -> $ADD_R/fonts/.config/sortdir/z" \
    "dotm: перенесено до пакета «fonts»: $ADD_H/.local/share/fonts/f -> $ADD_R/fonts/.local/share/fonts/f" \
    "dotm: створено символічне посилання: $ADD_H/.local/share/fonts/f -> $ADD_R/fonts/.local/share/fonts/f")
[[ "$add_sorted" == "$expected_add" ]] || fail "add output is not sorted: $add_sorted"
pass 'add sorts paths and expanded files alphabetically'

# Регресії аудиту 0–3: HOME не потрібен для довідки/версії, звітні команди
# толерантні до відсутнього TARGET, BACKUP не чіпає чужі права, add відхиляє
# шляхи, що зводяться до самого TARGET, а невідомі опції називаються прямо.
home_unset_version=$(env -u HOME -u DOTM_TARGET -u DOTM_BACKUP "$DOTM" -V) ||
    fail "version failed without HOME: $home_unset_version"
grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' <<<"$home_unset_version" || fail 'version without HOME is malformed'
home_unset_help=$(env -u HOME -u DOTM_TARGET -u DOTM_BACKUP "$DOTM" --help) ||
    fail "help failed without HOME: $home_unset_help"
grep -Fq 'ВИКОРИСТАННЯ' <<<"$home_unset_help" || fail 'help without HOME is incomplete'
pass 'help and version do not require HOME'

MISS_TARGET="$T/no-such-target"
where_missing=$(DOTFILES_DIR="$R" DOTM_TARGET="$MISS_TARGET" DOTM_BACKUP="$T/backup" "$DOTM" where) ||
    fail "where failed for a missing TARGET: $where_missing"
grep -Fq "TARGET=$MISS_TARGET" <<<"$where_missing" || fail 'where did not show the missing TARGET path'
list_missing=$(DOTFILES_DIR="$R" DOTM_TARGET="$MISS_TARGET" DOTM_BACKUP="$T/backup" "$DOTM" list) ||
    fail "list failed for a missing TARGET: $list_missing"
grep -Fxq 'editor' <<<"$list_missing" || fail 'list output missing editor package'
if doctor_missing=$(DOTFILES_DIR="$R" DOTM_TARGET="$MISS_TARGET" DOTM_BACKUP="$T/backup" \
    "$DOTM" --no-color doctor 2>&1); then
    fail 'doctor succeeded with a missing TARGET'
fi
grep -Fq '[ПОМИЛКА] Цільовий каталог:' <<<"$doctor_missing" || fail 'doctor did not report the missing TARGET'
grep -Fq 'Репозиторій:' <<<"$doctor_missing" || fail 'doctor report is incomplete for a missing TARGET'
pass 'doctor, where and list tolerate a missing TARGET'

BK_R="$T/backup-audit-repo"
BK_H="$T/backup-audit-home"
BK_BACKUP="$T/backup-audit-dir"
mkdir -p "$BK_R/pkg/.config/pkg" "$BK_H/.config/pkg" "$BK_BACKUP"
chmod 755 -- "$BK_BACKUP"
printf 'repo\n' >"$BK_R/pkg/.config/pkg/file"
printf 'conflict\n' >"$BK_H/.config/pkg/file"
DOTFILES_DIR="$BK_R" DOTM_TARGET="$BK_H" DOTM_BACKUP="$BK_BACKUP" "$DOTM" -b link pkg >/dev/null ||
    fail 'backup permission fixture link failed'
[[ $(stat -c %a -- "$BK_BACKUP") == 755 ]] || fail 'dotm chmodded a pre-existing BACKUP directory'
[[ -f "$BK_BACKUP/pkg/.config/pkg/file" ]] || fail 'backup copy missing in the custom BACKUP directory'
if DOTFILES_DIR="$BK_R" DOTM_TARGET="$BK_H" DOTM_BACKUP="$BK_H" "$DOTM" link pkg >/dev/null 2>&1; then
    fail 'BACKUP equal to TARGET accepted'
fi
pass 'BACKUP scope is validated and pre-existing permissions are preserved'

DOT_R="$T/add-dot-repo"
DOT_H="$T/add-dot-home"
mkdir -p "$DOT_R" "$DOT_H/.config" "$T/add-dot-run"
printf 'x\n' >"$DOT_H/.config/file"
dot_run() {
    HOME="$DOT_H" XDG_RUNTIME_DIR="$T/add-dot-run" DOTFILES_DIR="$DOT_R" \
        DOTM_TARGET="$DOT_H" DOTM_BACKUP="$T/add-dot-backup" "$DOTM" "$@"
}
if dot_run -d add dotpkg . >/dev/null 2>&1; then fail 'add accepted TARGET itself via dot'; fi
[[ ! -e "$DOT_R/dotpkg" ]] || fail 'refused dot add created a package'
if dot_run -d add dotpkg "$DOT_H/.config/file/.." >/dev/null 2>&1; then
    fail 'add accepted a dot-dot path resolving to TARGET'
fi
if dot_run add wholehome "$DOT_H" >/dev/null 2>&1; then fail 'add accepted absolute TARGET'; fi
[[ ! -e "$DOT_R/wholehome" ]] || fail 'refused whole-home add created a package'
pass 'add refuses dot components resolving to TARGET'

NF_R="$T/nofold-empty-repo"
NF_H="$T/nofold-empty-home"
mkdir -p "$NF_R/pkg/.config/app" "$NF_H"
printf 'app\n' >"$NF_R/pkg/.config/app/file"
DOTM_NOFOLD='' DOTFILES_DIR="$NF_R" DOTM_TARGET="$NF_H" DOTM_BACKUP="$T/nofold-empty-backup" \
    "$DOTM" -d link pkg >/dev/null || fail 'empty DOTM_NOFOLD link failed'
[[ -L "$NF_H/.config" && $(readlink -- "$NF_H/.config") == "$NF_R/pkg/.config" ]] ||
    fail 'empty DOTM_NOFOLD did not disable default containers'
pass 'empty DOTM_NOFOLD disables default containers'

if unknown_err=$(run --bogus link editor 2>&1); then fail 'unknown option accepted'; fi
grep -Fq 'невідома опція: --bogus' <<<"$unknown_err" || fail 'unknown option error is not clear'
if unknown_err=$(run link --bogus 2>&1); then fail 'unknown trailing option accepted'; fi
grep -Fq 'невідома опція: --bogus' <<<"$unknown_err" || fail 'unknown trailing option error is not clear'
pass 'unknown options are rejected clearly'

# Під час запуску через symlink dotm має знаходити справжній каталог репозиторію.
mkdir -p "$T/bin"
ln -s "$DOTM" "$T/bin/dotm-link"
resolved=$(env -u DOTFILES_DIR DOTM_TARGET="$H" DOTM_BACKUP="$T/link-backup" "$T/bin/dotm-link" where)
grep -Fq "DOTFILES_DIR=$ROOT" <<<"$resolved" || fail 'symlink invocation repository resolution'
pass 'symlink invocation resolves repository'

# Dry-run add до ще неіснуючого пакета не повинен створювати його.
rm -f "$H/.config"
mkdir -p "$H/.config/dryrun"
echo preview >"$H/.config/dryrun/file"
run -n add newpkg "$H/.config/dryrun/file" >/dev/null
[[ ! -e "$R/newpkg" && -f "$H/.config/dryrun/file" ]] || fail 'dry-run add mutated filesystem'
pass 'dry-run add'

# IGNORE виключає метадані репозиторію та елементи з відповідними назвами.
IR="$T/ignore-repo"
IH="$T/ignore-home"
mkdir -p "$IR/.git" "$IR/README-private" "$IR/visible" "$IH"
echo git >"$IR/.git/config"
echo ignored >"$IR/.gitignore"
echo hidden >"$IR/README-private/file"
echo visible >"$IR/visible/file"
ignore_run() { DOTFILES_DIR="$IR" DOTM_TARGET="$IH" DOTM_BACKUP="$T/ignore-backup" "$DOTM" "$@"; }
ignore_run list >"$T/packages.txt"
! grep -Fxq '.git' "$T/packages.txt" || fail 'git directory listed'
! grep -Fxq 'README-private' "$T/packages.txt" || fail 'README pattern not ignored'
grep -Fxq 'visible' "$T/packages.txt" || fail 'normal package missing from list'
ignore_run -b link --all
[[ ! -e "$IH/config" ]] || fail 'ignored git package linked into HOME'
[[ -L "$IH/file" ]] || fail 'link --all did not link visible package'
if ignore_run link .git >/dev/null 2>&1; then fail 'explicit ignored package accepted'; fi
if ignore_run add .git "$IH/some-file" >/dev/null 2>&1; then fail 'add accepted ignored package name'; fi
pass 'IGNORE list: exact names, globs, all and explicit package protection'

# Локалізація статусів і діагностики.
localized=$(run --no-color status editor || true)
grep -Eq '^\[(ПІДКЛЮЧЕНО|КОНФЛІКТ|ВІДСУТНЄ)\] ' <<<"$localized" || fail 'status output is not Ukrainian'
doctor=$(run --no-color doctor || true)
grep -Fq 'Репозиторій:' <<<"$doctor" || fail 'doctor output is not Ukrainian'
grep -Fq 'Цільовий каталог:' <<<"$doctor" || fail 'doctor target label is not Ukrainian'
doctor_deps=$(printf '%s\n' "$doctor" | grep -E '^\[(Є|НЕМАЄ)\] ' | cut -d' ' -f2-)
expected_doctor_deps=$(printf '%s\n' awk basename bash cat chmod cksum date dirname find flock ln mkdir mktemp mv readlink realpath rm rmdir sort)
[[ "$doctor_deps" == "$expected_doctor_deps" ]] || fail "doctor utility list is not sorted/complete: $doctor_deps"
pass 'українська локалізація статусу та doctor'

# Кольори можна примусово ввімкнути або вимкнути; NO_COLOR має пріоритет.
colored=$(run --color status editor || true)
[[ "$colored" == *$'\033[1;32m[ПІДКЛЮЧЕНО]'* || "$colored" == *$'\033[1;33m[КОНФЛІКТ]'* || "$colored" == *$'\033[1;31m[ВІДСУТНЄ]'* ]] || fail 'forced colors missing'
plain=$(run --no-color status editor || true)
[[ "$plain" != *$'\033['* ]] || fail '--no-color did not disable colors'
plain=$(NO_COLOR=1 DOTFILES_DIR="$R" DOTM_TARGET="$H" DOTM_BACKUP="$T/backup" "$DOTM" --color status editor || true)
[[ "$plain" != *$'\033['* ]] || fail 'NO_COLOR did not disable colors'
pass 'керування кольорами та NO_COLOR'

# Повідомлення «символічне посилання вже існує» має жовтий префікс dotm:.
mkdir -p "$R/notice/.config/notice" "$H/.config/notice"
printf 'notice\n' >"$R/notice/.config/notice/file"
run link notice >/dev/null
notice_out=$(run --color link notice)
[[ "$notice_out" == *$'\033[1;33mdotm:'* ]] || fail 'existing link notice prefix is not yellow'
[[ "$notice_out" == *'символічне посилання вже існує'* ]] || fail 'existing link notice text missing'
notice_plain=$(run --no-color link notice)
[[ "$notice_plain" != *$'\033['* ]] || fail 'existing link notice ignored --no-color'
pass 'existing link notice uses a yellow prefix'

# Повідомлення «символічне посилання вже відсутнє» теж має жовтий префікс.
run unlink notice >/dev/null
notice_gone=$(run --color unlink notice)
[[ "$notice_gone" == *$'\033[1;33mdotm:'* ]] || fail 'missing link notice prefix is not yellow'
[[ "$notice_gone" == *'символічне посилання вже відсутнє'* ]] || fail 'missing link notice text missing'
pass 'missing link notice uses a yellow prefix'

# add пропускає шлях, який уже веде до репозиторію, і теж попереджає жовтим.
run link notice >/dev/null
notice_skip=$(run --color add noticedup "$H/.config/notice/file") ||
    fail 'add of an already linked path failed'
[[ "$notice_skip" == *$'\033[1;33mdotm:'* ]] || fail 'add skip notice prefix is not yellow'
[[ "$notice_skip" == *'посилання вже веде до репозиторію'* ]] || fail 'add skip notice text missing'
[[ ! -e "$R/noticedup" ]] || fail 'add skip created an empty package'
pass 'add skip notice uses a yellow prefix'

# Список пакетів має сортуватися за алфавітом без урахування регістру.
SR="$T/sort-repo"
SH="$T/sort-home"
mkdir -p "$SR"/{zsh,starship,kitty,bat,eza,fzf,helix,Kvantum,mc,wezterm} "$SH"
sort_run() { DOTFILES_DIR="$SR" DOTM_TARGET="$SH" DOTM_BACKUP="$T/sort-backup" "$DOTM" "$@"; }
expected_sorted=$(printf '%s\n' bat eza fzf helix kitty Kvantum mc starship wezterm zsh)
actual_sorted=$(sort_run list)
[[ "$actual_sorted" == "$expected_sorted" ]] || fail "package list is not alphabetically sorted: $actual_sorted"
pass 'алфавітне сортування списку пакетів без урахування регістру'

if ((SKIP_COUNT)) && [[ ${DOTM_REQUIRE_ROOT_TESTS:-0} == 1 ]]; then
    fail "пропущено тестів: $SKIP_COUNT (DOTM_REQUIRE_ROOT_TESTS=1)"
fi
if ((SKIP_COUNT)); then
    printf '\nУсі тести пройшли успішно (пропущено: %s).\n' "$SKIP_COUNT"
else
    printf '\nУсі тести пройшли успішно.\n'
fi
