# Servidor local virtualizado

LinkShield AI se instaló y verificó el 12 de diciembre de 2026 en una máquina virtual Ubuntu Server en UTM. La VM ejecuta la API, PostgreSQL, Ollama, los modelos y el cliente Flutter Web para uso en la red de laboratorio.

## Versiones de referencia

| Componente | Versión o configuración |
| --- | --- |
| Aplicación Flutter | `1.0.0+1` en el manifiesto de la versión evaluada |
| Backend desplegado | [Revisión `9930385`](https://github.com/AlejandroDart/phishing-url-classifier/commit/99303854f4a6e2a679d34ba12560d3cf44c23705) |
| Sistema invitado | Ubuntu Server 24.04.5 LTS ARM64, UTM con virtualización de Apple, 8 vCPU, 16 GB de RAM y disco virtual de 64 GB |
| API | Flask con Python 3.12, Gunicorn como servidor WSGI y Nginx 1.24 como proxy HTTPS |
| Persistencia | PostgreSQL 16.16 y las cuatro migraciones del repositorio |
| Asistente | Ollama 0.40.22 con `qwen3:4b-instruct` |
| Detección de phishing | 14 modelos del catálogo y sus artefactos de inferencia, incluido LinkShield Hybrid Ensemble |

Se reutiliza el equipo del proyecto porque una demostración en red local no requiere una instancia de nube permanente. Así se evita contratar cómputo, almacenamiento, respaldos y transferencia para esta etapa. La disponibilidad dependerá del Mac, la máquina virtual y la red local. La máquina virtual usa un disco disperso y puede arrancar con los servicios habilitados en systemd.

## Arquitectura y red

```text
Flutter (Android, iOS, web)
    │ HTTPS en la red de laboratorio
    ▼
Proxy inverso en Ubuntu ──► Gunicorn / Flask (127.0.0.1:5058)
                                 ├── PostgreSQL (127.0.0.1:5432)
                                 ├── Ollama (127.0.0.1:11434)
                                 └── Artefactos de clasificación
```

El disco de Ubuntu se crea como archivo de UTM. El Mac mantiene su sistema y sus particiones. En la red de laboratorio se habilita únicamente el acceso al proxy desde los clientes autorizados. Se debe comprobar que un teléfono en esa red pueda resolver y alcanzar el nombre del servidor antes de configurar **Configuración → Configurar IP de la API** en la app. El certificado debe ser válido para ese nombre y reconocido por los clientes. Flutter Web requiere un origen autorizado en `CORS_ALLOWED_ORIGINS`, con esquema, nombre y puerto exactos. Mantener Ollama y PostgreSQL accesibles solo desde la VM.

## Acceso y comprobaciones

- **Configuración → Conexión con el servidor** ofrece **Automático** y **Manual**. El control **Iniciar demo LinkShield** anuncia `LinkShield Ubuntu` mediante Bonjour (`_linkshield._tcp`) una vez habilitado el acceso HTTPS. La app valida el certificado y el catálogo de modelos antes de guardar una dirección manual o activar un servidor detectado.
- Para conectarse manualmente desde un teléfono en la misma Wi-Fi, se usa la dirección vigente que muestra el control. La dirección tiene el formato `https://IP_DEL_MAC:8443`. Los emuladores pueden usar el reenvío HTTPS interno al Mac, incluso al cambiar de Wi-Fi.
- La compilación móvil de laboratorio recibe la CA pública en `LINKSHIELD_CA_BASE64`, codificada en Base64, y la credencial de laboratorio en `API_KEY` mediante un archivo privado pasado a `--dart-define-from-file`. La app limita la confianza de estas conexiones a esa CA. El archivo de compilación y la clave privada de la CA permanecen fuera de Git. Para usar el cliente web desde otro dispositivo, el navegador debe confiar en la CA de laboratorio.
- El cliente web está en `https://IP_DEL_MAC:8443/app/`. Nginx solicita las credenciales de laboratorio y reenvía sus solicitudes a la API con un encabezado de servicio. La compilación web usa la misma procedencia y no incorpora la clave de la API.
- Un reenvío SSH autenticado por clave publica el puerto HTTPS en la interfaz Wi-Fi del Mac. El TLS se termina en Nginx, dentro de la VM. PostgreSQL, Ollama y Gunicorn escuchan en la interfaz de bucle local de Ubuntu.
- Se comprobó desde el Mac el certificado, el acceso al cliente web, el catálogo de 14 modelos y una predicción con explicación. Se verificó la copia de las 15 mediciones de demostración y una consulta a Anita con Ollama operativo. La API raíz también respondió en Safari del simulador iOS.
- Los íconos **Iniciar demo LinkShield** y **Detener demo LinkShield** del Mac controlan la VM **LinkShield Ubuntu** y sus emuladores. En el entorno de laboratorio, los servicios `postgresql`, `ollama`, `nginx` y `linkshield-api` se inician con Ubuntu.

## Secuencia de instalación

1. Crear la VM de tipo **Virtualize** en UTM con la [imagen de instalación de Ubuntu Server 24.04 LTS ARM64](https://cdimage.ubuntu.com/ubuntu/releases/24.04/release/). Registrar la versión exacta instalada con `cat /etc/os-release` y la arquitectura con `uname -m`.
2. Clonar el repositorio en el invitado y seleccionar la revisión de código documentada. Verificar la presencia de los artefactos en `phishing-url-api/models/`. Instalar las dependencias con Python 3.12 según la [guía de instalación](../INSTALACION.md#preparación-de-la-api). Comprobar que las dependencias de inferencia se instalen y funcionen en Linux ARM64.
3. Preparar PostgreSQL en la VM. Aplicar las migraciones en orden con un rol de administración y configurar un rol de aplicación sin privilegios de administrador. Validar la persistencia con un caso sin guardado global y otro con guardado global habilitado.
4. Instalar Ollama para Linux ARM64, descargar el modelo previsto y confirmar el nombre disponible con `ollama list`. Configurar `OLLAMA_BASE_URL` y `OLLAMA_CHAT_MODEL` según la [guía de la API](../phishing-url-api/README.md). La API debe recuperar las respuestas de la base local cuando el servicio generativo no esté disponible para una consulta cubierta.
5. Crear la configuración privada de la API fuera de Git. Definir `API_KEY`, la conexión de PostgreSQL y los orígenes web de laboratorio. Usar una cuenta de servicio para ejecutar Gunicorn desde `phishing-url-api` con el punto de entrada `app:app`. Mantenerlo en loopback y usar el proxy inverso para HTTPS.
6. Configurar systemd para iniciar PostgreSQL, Ollama, Gunicorn y el proxy al arrancar Ubuntu. Verificar el arranque con un reinicio de la VM. Registrar las versiones instaladas y el resultado antes de dar por completada esta actividad.

## Criterios de aceptación

| Comprobación | Evidencia a registrar |
| --- | --- |
| Arranque automático | Estado de los servicios tras reiniciar la VM y respuesta HTTP correcta de `GET /`. |
| Inferencia | Catálogo de 14 modelos en `GET /models` y predicción de una URL controlada mediante `POST /predict`. |
| Asistente Anita | `GET /chat/health` informa el estado de Ollama. Una consulta contextual conserva la referencia al análisis. |
| Persistencia | El análisis con guardado global habilitado aparece en PostgreSQL. El caso con guardado desactivado no crea un registro global. |
| Clientes | Android, iOS y web acceden por HTTPS al entorno de laboratorio. Registrar la versión del cliente y los flujos probados en cada plataforma. |
| Rendimiento y recuperación | Registrar p50, p95 y respuestas válidas con la configuración efectiva. Probar la restauración del respaldo en una base de prueba. |

Los endpoints de catálogo, predicción y chat requieren `X-API-KEY`. Para una publicación pública se deberá validar autenticación de usuarios y protección de credenciales en el backend. El seguimiento se registra en [GitHub Projects](https://github.com/users/AlejandroDart/projects/1/views/3). La revisión de diciembre conserva sus resultados de laboratorio como línea de referencia.

## Documentación relacionada

- [Instalación del entorno de desarrollo](../INSTALACION.md)
- [API, configuración y endpoints](../phishing-url-api/README.md)
- [Modelos y métricas del clasificador](../phishing-url-ai/README.md)
- [Configuración de red en UTM](https://docs.getutm.app/settings-qemu/network/network/)
