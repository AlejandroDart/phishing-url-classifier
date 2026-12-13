<div align="center">
  <img src="assets/images/app_icon.png" alt="Logo de LinkShield AI" width="96">
  <h1>LinkShield AI · Aplicación Flutter</h1>
  <p><strong>Cliente multiplataforma para analizar URLs, interpretar resultados y administrar preferencias de detección.</strong></p>
  <p>
    <img src="https://img.shields.io/badge/Flutter-Android%20%7C%20iOS%20%7C%20Web-02569B?logo=flutter&logoColor=white" alt="Flutter">
    <img src="https://img.shields.io/badge/Dart-%5E3.10.0-0175C2?logo=dart&logoColor=white" alt="Dart">
    <img src="https://img.shields.io/badge/Estado-Funcional-159957" alt="Estado funcional">
  </p>
</div>

---

## Descripción

La aplicación Flutter de LinkShield AI permite revisar URLs, mensajes y códigos QR en Android, iOS y web. El escáner presenta la clasificación de la API y los factores que influyen en cada resultado.

El historial local utiliza SQLite en Android e iOS e IndexedDB en el navegador.

## Escáner

| Pestaña | Uso |
|---|---|
| **URL** | Escribe, pega o captura un enlace mediante OCR. En Android también puedes enviarlo a LinkShield desde el menú Compartir. |
| **Mensaje** | Pega un SMS, correo o WhatsApp. La aplicación extrae los enlaces únicos, envía cada URL a la API y muestra el dominio, el resultado y el resumen de Anita. |
| **QR** | La ilustración muestra cómo encuadrar un código. Abre la cámara, revisa el dominio leído y usa **Analizar destino** para consultarlo en la API. |

Las tres pestañas comparten el desplazamiento y el pie de página. En **Mensaje** y **QR**, el botón **Limpiar** restablece el formulario y sus resultados.

## Funciones de apoyo

| Pantalla | Función |
|---|---|
| **Dashboard** | Consulta la actividad, la proporción de riesgo y los análisis recientes almacenados en el servidor. |
| **Historial** | Filtra los análisis guardados y abre su detalle. El botón **Copiar resumen** copia el dominio, la clasificación, la probabilidad y la fecha. |
| **Configuración** | Elige entre 14 modelos y ajusta sensibilidad, tema, almacenamiento y alertas de riesgo. |
| **Información del modelo** | Revisa métricas, matriz de confusión, datos utilizados y las variables del modelo. |
| **Anita** | Consulta cómo interpretar un resultado o qué hacer ante un incidente. Desde un resultado de Mensaje o QR puedes abrir a Anita con el contexto del enlace. |
| **Videojuegos** | Practica con un quiz de ciberseguridad y una sopa de letras. |

## Compatibilidad

| Función | Android | iOS | Web |
|---|---|---|---|
| QR por cámara | Con permiso de cámara | Con permiso de cámara en iPhone | En navegadores compatibles con acceso a cámara |
| OCR | Captura visual | Captura visual | Selección de imagen y captura en navegadores compatibles |
| Recepción desde el menú Compartir | Disponible | Pegar en el escáner | Pegar en el escáner |
| Alertas de riesgo | Optativas | Optativas | Resultado en pantalla |
| Historial local | SQLite | SQLite | IndexedDB |

## Estructura

```text
lib/
├── database/    # Repositorios SQLite e IndexedDB
├── models/      # Entidades y contratos de datos
├── screens/     # Pantallas y navegación
├── services/    # API, preferencias, OCR y enlaces compartidos
├── theme/       # Estilos visuales
├── utils/       # Utilidades reutilizables
└── widgets/     # Componentes de interfaz
```

La [guía de instalación](../INSTALACION.md) reúne la configuración del servidor, la base de datos y el cliente.

## Requisitos

- Flutter 3.38 o superior y Dart `^3.10.0`.
- Chrome o Edge para desarrollo web.
- Android SDK, JDK 17 y un dispositivo o emulador para Android.
- Xcode completo y CocoaPods para iOS. El objetivo mínimo del proyecto es iOS 15.0.
- API de LinkShield AI en ejecución.

## Configuración

La URL del backend y la clave se inyectan durante la compilación mediante `dart-define`:

| Variable | Ejemplo local | Descripción |
|---|---|---|
| `API_BASE_URL` | `http://127.0.0.1:5058` | Dirección de la API Flask |
| `API_KEY` | `CLAVE_LOCAL` | Credencial compartida con el backend |

Sin configuración se usa `http://127.0.0.1:5000` y no se incluye ninguna clave. No guardes claves reales en el repositorio ni uses una credencial de producción en una compilación distribuida.

En **Configuración → Conexión con el servidor** puedes detectar el servidor Ubuntu en la red o ingresar su IP manualmente. La [guía del servidor](../servidor/README.md) explica los valores de compilación y la validación HTTPS para ambos modos.

## Ejecución

### Preparar dependencias

```bash
cd phishing-url-app
flutter pub get
```

### iOS

Con Xcode y CocoaPods configurados, abre un simulador o conecta un iPhone. Ejecuta desde este módulo:

```bash
flutter devices
flutter run -d ID_IOS --dart-define-from-file=.vscode/api.local.json
```

Usa la dirección local del Mac en el simulador. En un iPhone físico, utiliza la IP del servidor en la red de pruebas y concede los permisos de red local y cámara que correspondan.

### Navegador

```bash
flutter run -d chrome --dart-define-from-file=.vscode/api.local.json
```

El escaneo visual permite seleccionar una imagen y ofrece captura en los navegadores móviles que la admiten. La lectura se ejecuta dentro del navegador. El primer uso carga el motor y el idioma OCR desde jsDelivr. El cliente usa la compilación JavaScript de Flutter Web.

### Servidor web en la red local

```bash
flutter run -d web-server --release --web-hostname=0.0.0.0 --web-port=8005 --dart-define-from-file=.vscode/api.local.json
```

Configura en la API el origen web exacto y una dirección accesible desde el navegador. Para usar la cámara desde otro equipo, sirve el cliente web mediante HTTPS.

### Android

```bash
flutter devices
flutter run -d ID_DEL_DISPOSITIVO --dart-define-from-file=.vscode/api.local.json
```

Usa `http://10.0.2.2:5058` si ejecutas Flask en el equipo anfitrión y pruebas en el emulador de Android. En un teléfono físico, utiliza la IP del servidor en la red de pruebas.

Para generar un APK instalable de pruebas con la API local, utiliza el modo depuración:

```bash
flutter build apk --debug --dart-define-from-file=.vscode/api.local.json
```

HTTP se permite en Android solo en los modos `debug` y `profile`. Úsalos únicamente en una red de pruebas. El modo `release` requiere una URL HTTPS.

## Flujo de análisis

```mermaid
flowchart LR
    I["URL, Mensaje o QR"] --> N["Extracción y validación"]
    N --> P["Preferencias<br/>modelo y sensibilidad"]
    P --> API["POST /predict"]
    API --> R["Resultado explicable"]
    R --> U["Resultado individual o por enlace"]
    R -->|"Escáner URL"| L["Historial local"]
    R -->|"Solicitud con almacenamiento activo"| G["Historial global"]
```

La sensibilidad modifica el umbral usado para asignar la etiqueta, pero conserva intacta la probabilidad calculada por el modelo.

## Persistencia y privacidad

- **Android e iOS:** SQLite mediante `sqflite`.
- **Web:** IndexedDB mediante `idb_shim`.
- **Servidor:** registra análisis en PostgreSQL cuando el usuario habilita el almacenamiento global y el flujo lo admite.
- **Mensaje y QR:** el cliente envía las URLs a la API para analizarlas sin guardar esos resultados en el historial global. Las notificaciones de riesgo omiten la URL y aparecen cuando el usuario las habilita.
- Las preferencias de tema, modelo y sensibilidad se conservan con `shared_preferences`.

## Calidad

```bash
flutter analyze
flutter test
```

La versión registra **30 pruebas Flutter** aprobadas. La suite verifica los enlaces extraídos de mensajes, la secuencia de lectura y análisis de QR con un lector simulado, las preferencias de alertas y el contenido de la información del modelo. El flujo de mensajes y Anita se probó en el simulador de iPhone. La cámara y las notificaciones del sistema se comprueban en teléfonos físicos.

## Compilación

```bash
flutter build web --release --dart-define-from-file=.vscode/api.local.json
flutter build apk --release --dart-define-from-file=.vscode/api.local.json
```

Configura una firma de producción para distribuir la APK.

> `dart-define` mantiene las claves fuera del código fuente, pero no las oculta dentro de un APK ni de una compilación web. Para un despliegue público se requiere autenticación de usuarios y mantener las credenciales de servicio en el backend.

## Autor

**Alejandro Mayró Lena**

Consulta la [documentación general](../README.md) y la [documentación de la API](../phishing-url-api/README.md).

