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

# Status без назви пакета перевіряє всі пакети.
run status >/dev/null
pass 'status all packages'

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
pass 'українська локалізація статусу та doctor'

# Кольори можна примусово ввімкнути або вимкнути; NO_COLOR має пріоритет.
colored=$(run --color status editor || true)
[[ "$colored" == *$'\033[1;32m[ПІДКЛЮЧЕНО]'* || "$colored" == *$'\033[1;33m[КОНФЛІКТ]'* || "$colored" == *$'\033[1;31m[ВІДСУТНЄ]'* ]] || fail 'forced colors missing'
plain=$(run --no-color status editor || true)
[[ "$plain" != *$'\033['* ]] || fail '--no-color did not disable colors'
plain=$(NO_COLOR=1 DOTFILES_DIR="$R" DOTM_TARGET="$H" DOTM_BACKUP="$T/backup" "$DOTM" --color status editor || true)
[[ "$plain" != *$'\033['* ]] || fail 'NO_COLOR did not disable colors'
pass 'керування кольорами та NO_COLOR'

# Список пакетів має сортуватися за алфавітом без урахування регістру.
SR="$T/sort-repo"
SH="$T/sort-home"
mkdir -p "$SR"/{zsh,starship,kitty,bat,eza,fzf,helix,Kvantum,mc,wezterm} "$SH"
sort_run() { DOTFILES_DIR="$SR" DOTM_TARGET="$SH" DOTM_BACKUP="$T/sort-backup" "$DOTM" "$@"; }
expected_sorted=$(printf '%s\n' bat eza fzf helix kitty Kvantum mc starship wezterm zsh)
actual_sorted=$(sort_run list)
[[ "$actual_sorted" == "$expected_sorted" ]] || fail "package list is not alphabetically sorted: $actual_sorted"
pass 'алфавітне сортування списку пакетів без урахування регістру'

printf '\nУсі тести пройшли успішно.\n'
