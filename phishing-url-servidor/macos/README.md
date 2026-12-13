<div align="center">
  <h1><img src="../../docs/readme/macos.png" alt="LinkShield AI · Controles para macOS"></h1>
  <p><strong>Controles de escritorio para iniciar y detener el entorno de demostración.</strong></p>
  <p><a href="#configuración-e-instalación">Configuración e instalación</a> · <a href="#apagado-y-registros">Apagado y registros</a> · <a href="../README.md">Guía del servidor</a></p>
</div>

Los controles arrancan o detienen UTM y los emuladores a solicitud del usuario. Para comprobar que Ubuntu está listo, consultan su nombre local por HTTPS y muestran la IP de la máquina virtual.

| Control | Acción |
| --- | --- |
| **Iniciar demo LinkShield** | Inicia la VM y los emuladores, comprueba HTTPS y muestra la IP de Ubuntu. |
| **Detener demo LinkShield** | Detiene los emuladores y solicita el apagado de Ubuntu. |

## Configuración e instalación

Desde la raíz del repositorio, prepara la carpeta del lanzador y completa [control.conf.example](control.conf.example).

```bash
state="$HOME/Library/Application Support/LinkShield Demo"
install -d -m 700 "$state"
install -m 700 phishing-url-servidor/macos/control.sh "$state/control.sh"
cp -n phishing-url-servidor/macos/control.conf.example "$state/control.conf"
```

- Obtén `UTM_VM_ID` con `utmctl list` desde la instalación de UTM.
- Obtén `IOS_DEVICE_ID` con `xcrun simctl list devices available`.
- Obtén `ANDROID_AVD` con `emulator -list-avds` desde el SDK de Android.
- Instala primero LinkShield en ambos emuladores y copia la CA pública de Ubuntu al archivo `ca.crt` de esta carpeta.

Con Xcode instalado, genera ambos controles en el escritorio.

```bash
phishing-url-servidor/macos/construir-controles.sh "$HOME/Desktop"
```

## Apagado y registros

Para detener Ubuntu, el control solicita el apagado mediante UTM. Si configuraste el usuario, la clave y el archivo de huellas SSH, utiliza primero el apagado dentro del invitado con el comando de systemd. La clave privada se guarda en la máquina del operador.

Los logs de inicio y apagado se guardan en la carpeta de configuración del lanzador. La aplicación consulta directamente el puerto HTTPS de Ubuntu.
