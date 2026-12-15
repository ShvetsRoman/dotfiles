# ==========================================
# VirtualBox — керування віртуальними машинами
# ==========================================

# Запустити віртуальну машину у фоновому режимі
# Використання: vb-start mikrotik-chr
vb-start() {
    VBoxManage startvm "$1" --type headless
}

# Коректно вимкнути віртуальну машину через ACPI
# Використання: vb-stop mikrotik-chr
vb-stop() {
    VBoxManage controlvm "$1" acpipowerbutton
}

# Примусово вимкнути віртуальну машину
# Використання: vb-kill mikrotik-chr
vb-kill() {
    VBoxManage controlvm "$1" poweroff
}

# Перезавантажити віртуальну машину (апаратний скидання)
# Використання: vb-restart mikrotik-chr
vb-restart() {
    VBoxManage controlvm "$1" reset
}

# Призупинити роботу віртуальної машини
# Використання: vb-pause mikrotik-chr
vb-pause() {
    VBoxManage controlvm "$1" pause
}

# Відновити роботу призупиненої віртуальної машини
# Використання: vb-resume mikrotik-chr
vb-resume() {
    VBoxManage controlvm "$1" resume
}

# Перевірити стан віртуальної машини
# Використання: vb-status mikrotik-chr
vb-status() {
    VBoxManage showvminfo "$1" --machinereadable | grep VMState
}

# Показати список усіх зареєстрованих віртуальних машин
# Використання: vb-list
vb-list() {
    VBoxManage list vms
}

# Показати список запущених віртуальних машин
# Використання: vb-running
vb-running() {
    VBoxManage list runningvms
}

# Показати довідку з командами VirtualBox
# Використання: vb-help
vb-help() {
    cat <<'EOF'
VirtualBox — керування віртуальними машинами

Використання: команда <назва-VM>

  vb-start <VM>     Запустити VM у фоновому режимі
  vb-stop <VM>      Коректно вимкнути VM
  vb-kill <VM>      Примусово вимкнути VM
  vb-restart <VM>   Перезавантажити VM (апаратний reset)
  vb-pause <VM>     Призупинити VM
  vb-resume <VM>    Відновити VM
  vb-status <VM>    Перевірити стан VM

  vb-list           Список усіх віртуальних машин
  vb-running        Список запущених віртуальних машин
  vb-help           Показати цю довідку

Приклади:
  vb-start mikrotik-chr
  vb-start fedora45
  vb-status mikrotik-chr
  vb-stop fedora45
EOF
}
