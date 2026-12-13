# Controles de demostración en macOS

Los controles arrancan o detienen UTM y los emuladores a solicitud del usuario. Para comprobar que Ubuntu está listo, consultan su nombre local por HTTPS y muestran la IP de la máquina virtual.

## Configuración e instalación

Desde la raíz del repositorio, prepara la carpeta del lanzador y completa [control.conf.example](control.conf.example).

```bash
state="$HOME/Library/Application Support/LinkShield Demo"
install -d -m 700 "$state"
install -m 700 servidor/macos/control.sh "$state/control.sh"
cp -n servidor/macos/control.conf.example "$state/control.conf"
```

- Obtén `UTM_VM_ID` con `utmctl list` desde la instalación de UTM.
- Obtén `IOS_DEVICE_ID` con `xcrun simctl list devices available`.
- Obtén `ANDROID_AVD` con `emulator -list-avds` desde el SDK de Android.
- Instala primero LinkShield en ambos emuladores y copia la CA pública de Ubuntu al archivo `ca.crt` de esta carpeta.

Con Xcode instalado, genera ambos controles en el escritorio.

```bash
servidor/macos/construir-controles.sh "$HOME/Desktop"
```

Para detener Ubuntu, el control solicita el apagado mediante UTM. Si configuraste el usuario, la clave y el archivo de huellas SSH, utiliza primero el apagado dentro del invitado con el comando de systemd. La clave privada se guarda en la máquina del operador.

Los logs de inicio y apagado se guardan en la carpeta de configuración del lanzador. La aplicación consulta directamente el puerto HTTPS de Ubuntu.
