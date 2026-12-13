#!/bin/bash
set -euo pipefail
umask 077

state="$HOME/Library/Application Support/LinkShield Demo"
if [[ ! -r "$state/control.conf" ]]; then
    printf '%s\n' 'Configura LinkShield. Copia control.conf.example al directorio de LinkShield y completa los dispositivos.'
    exit 1
fi
source "$state/control.conf"
vm=${UTM_VM_ID:?Configura UTM_VM_ID en control.conf}
ios=${IOS_DEVICE_ID:?Configura IOS_DEVICE_ID en control.conf}
android=${ANDROID_AVD:?Configura ANDROID_AVD en control.conf}
ios_app=${IOS_APP_ID:-com.example.detectorUrl}
android_app=${ANDROID_APP_ID:-com.example.detector_url}
sdk=${ANDROID_HOME:-"$HOME/Library/Android/sdk"}
adb="$sdk/platform-tools/adb"
utm_app=${UTM_APP_PATH:-/Applications/UTM.app}
if [[ ! -d "$utm_app" && -d "$HOME/Applications/UTM.app" ]]; then
    utm_app="$HOME/Applications/UTM.app"
fi
utm="$utm_app/Contents/MacOS/utmctl"
host=${LINKSHIELD_HOST:-linkshield-ubuntu.local}
cert=${LINKSHIELD_CA:-"$state/ca.crt"}
url="https://$host:8443"

status() { printf '%s\n' "$*"; }
fail() { status "$*"; exit 1; }

if [[ ${LINKSHIELD_CONTROL_LOCKED:-} != yes ]]; then
    exec /usr/bin/python3 - "$state/control.lock" "$0" "${1:-}" <<'PY'
import fcntl
import os
import sys

lock_path, script, action = sys.argv[1:]
lock = os.open(lock_path, os.O_CREAT | os.O_WRONLY, 0o600)
try:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
except BlockingIOError:
    sys.exit("Ya hay un control de LinkShield en ejecución.")
if lock == 9:
    os.set_inheritable(lock, True)
else:
    os.dup2(lock, 9, inheritable=True)
    os.close(lock)
os.environ['LINKSHIELD_CONTROL_LOCKED'] = 'yes'
os.execv('/bin/bash', ['/bin/bash', script, action])
PY
fi

vm_status() { "$utm" status "$vm"; }

android_serial() {
    local serial
    while read -r serial; do
        if [[ $("$adb" -s "$serial" emu avd name 2>/dev/null | head -1 | tr -d '\r') == "$android" ]]; then
            printf '%s\n' "$serial"
            return
        fi
    done < <("$adb" devices | awk '$1 ~ /^emulator-/ && $2 == "device" {print $1}')
}

open_ios() {
    local developer
    /usr/bin/xcrun simctl launch "$ios" "$ios_app" || return 1
    developer=$(/usr/bin/xcode-select -p)
    if [[ -d "$developer/../Applications/DeviceHub.app" ]]; then
        /usr/bin/open -a "$developer/../Applications/DeviceHub.app" "devices://manage/select?id=$ios"
    else
        /usr/bin/open -a "$developer/Applications/Simulator.app"
    fi
}

start_demo() {
    status 'Iniciando Ubuntu en UTM…'
    case $(vm_status) in
        started|starting|resuming) ;;
        *) "$utm" start "$vm" >/dev/null ;;
    esac
    status 'Preparando el iPhone y el Galaxy S25 Ultra…'
    local ios_boot serial address attempt ios_ok=1 android_ok=1
    /usr/bin/xcrun simctl bootstatus "$ios" -b > "$state/ios.log" 2>&1 9>&- &
    ios_boot=$!
    serial=$(android_serial)
    if [[ -z "$serial" ]]; then
        nohup "$sdk/emulator/emulator" -avd "$android" -no-boot-anim > "$state/android.log" 2>&1 </dev/null 9>&- &
    fi
    status 'Esperando la IP de Ubuntu y comprobando HTTPS directo…'
    for ((attempt=0; attempt<40; attempt++)); do
        address=$(/usr/bin/curl -4fsS --max-time 2 --cacert "$cert"             -o /dev/null -w '%{remote_ip}' "$url/" 2>/dev/null || true)
        [[ -n "$address" ]] && break
        sleep 2
    done
    [[ -n "$address" ]] || fail 'Ubuntu se inició. La conexión HTTPS directa todavía no responde en esta red.'
    status 'Abriendo LinkShield en los dos emuladores…'
    if ! wait "$ios_boot" || ! open_ios; then ios_ok=0; fi
    for ((attempt=0; attempt<70; attempt++)); do
        serial=$(android_serial)
        if [[ -n "$serial" && $("$adb" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r') == 1 ]]; then break; fi
        sleep 2
    done
    if (( attempt == 70 )); then
        android_ok=0
    else
        "$adb" -s "$serial" reverse --remove tcp:8443 2>/dev/null || true
        "$adb" -s "$serial" reverse --remove tcp:8787 2>/dev/null || true
        "$adb" -s "$serial" shell am start -n "$android_app/$android_app.MainActivity" || android_ok=0
    fi
    status "Dirección de Ubuntu: https://$address:8443"
    (( ios_ok )) || fail 'La API de Ubuntu funciona. No se pudo abrir LinkShield en iPhone.'
    (( android_ok )) || fail 'La API de Ubuntu funciona. No se pudo abrir LinkShield en Android.'
    status 'Ubuntu y ambos emuladores están listos.'
}

request_shutdown() {
    [[ -n ${LINKSHIELD_SSH_USER:-} &&
       -n ${LINKSHIELD_SSH_KEY:-} &&
       -n ${LINKSHIELD_SSH_KNOWN_HOSTS:-} ]] || return 1
    /usr/bin/ssh -o BatchMode=yes -o ConnectTimeout=4 -o IdentitiesOnly=yes \
        -o StrictHostKeyChecking=yes \
        -o "UserKnownHostsFile=\"$LINKSHIELD_SSH_KNOWN_HOSTS\"" \
        -i "$LINKSHIELD_SSH_KEY" "$LINKSHIELD_SSH_USER@$host" \
        'sudo -n systemd-run --quiet --on-active=1s /usr/bin/systemctl poweroff'
}

stop_demo() {
    status 'Cerrando los emuladores de LinkShield…'
    local serial attempt emulator_error=0
    if /usr/bin/xcrun simctl list devices booted | /usr/bin/grep -Fq "$ios"; then
        /usr/bin/xcrun simctl shutdown "$ios" || emulator_error=1
    fi
    serial=$(android_serial)
    if [[ -n "$serial" ]]; then
        "$adb" -s "$serial" emu kill >/dev/null || emulator_error=1
    fi
    status 'Apagando Ubuntu de forma segura…'
    if [[ $(vm_status) != stopped ]]; then
        if ! request_shutdown; then
            "$utm" stop --request "$vm" || fail 'UTM no aceptó la solicitud de apagado.'
        fi
        for ((attempt=0; attempt<60; attempt++)); do
            [[ $(vm_status) == stopped ]] && break
            sleep 2
        done
        (( attempt < 60 )) || fail 'Ubuntu sigue respondiendo a la solicitud de apagado.'
    fi
    (( ! emulator_error )) || fail 'Ubuntu quedó apagado. Uno de los emuladores no respondió al cierre.'
    status 'Ubuntu y los dos emuladores quedaron apagados.'
}

case ${1:-} in
    start) start_demo ;;
    stop) stop_demo ;;
    *) fail 'Selecciona iniciar o detener la demo.' ;;
esac
