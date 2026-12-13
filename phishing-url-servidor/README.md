<div align="center">
  <h1><img src="../docs/readme/servidor.png" alt="LinkShield AI · Servidor Ubuntu"></h1>
  <p><strong>Despliegue reproducible en UTM y acceso directo por HTTPS en la red local.</strong></p>
  <p><a href="#arquitectura-y-red">Arquitectura</a> · <a href="#acceso-y-comprobaciones">Conexión</a> · <a href="ubuntu/RESTAURAR.md">Restauración de Ubuntu</a> · <a href="macos/README.md">Controles de escritorio</a> · <a href="../README.md">Inicio del proyecto</a></p>
</div>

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

La VM usa una interfaz de UTM en modo **Bridged** conectada a la interfaz Wi-Fi del Mac. Netplan asigna el nombre `linklan` al adaptador usando su dirección MAC y obtiene una IPv4 mediante DHCP. Nginx escucha en el puerto 8443 de Ubuntu para clientes de la red privada. Gunicorn, PostgreSQL y Ollama se mantienen en las interfaces de bucle local del invitado.

## Acceso y comprobaciones

- **Configuración → Conexión con el servidor** ofrece **Automático** y **Manual**. Avahi anuncia **LinkShield Ubuntu** mediante `_linkshield._tcp` desde la interfaz `linklan`. La aplicación valida el certificado y consulta el catálogo antes de aceptar la dirección detectada o ingresada.
- Para conectarse manualmente desde Android o iOS, ingresa la IPv4 vigente de Ubuntu que muestra **Iniciar demo LinkShield**. La app abre HTTPS contra esa IP y valida el nombre `linkshield-ubuntu.local` en el certificado, aunque la IP cambie.
- El cliente web se abre en `https://linkshield-ubuntu.local:8443/app/`. El navegador debe confiar en la CA local y la red debe permitir resolver el nombre publicado. Nginx solicita las credenciales de laboratorio y deriva las llamadas web a la API en la misma procedencia.
- La compilación móvil de laboratorio recibe `LINKSHIELD_SERVER_NAME=linkshield-ubuntu.local`, la CA pública en Base64 en `LINKSHIELD_CA_BASE64` y la credencial de laboratorio en `API_KEY`, mediante un archivo externo pasado a `--dart-define-from-file`. La clave privada de la CA y el archivo con los valores de compilación se almacenan fuera de Git.
- **Iniciar demo LinkShield** y **Detener demo LinkShield** controlan UTM y los emuladores a solicitud del usuario. Las aplicaciones acceden al puerto HTTPS publicado directamente por Ubuntu.

### Descubrimiento y DHCP

Instalar `avahi-daemon` e `iputils-arping` en Ubuntu. Configurar Avahi con `host-name=linkshield-ubuntu`, `allow-interfaces=linklan` y `use-ipv6=no`. Instalar [el anuncio DNS-SD](ubuntu/linkshield.service) en `/etc/avahi/services/linkshield.service`. El certificado HTTPS de Nginx debe incluir `linkshield-ubuntu.local` como nombre alternativo.

Instalar [el script de renovación](ubuntu/linkshield-renovar-red) en `/usr/local/sbin/linkshield-renovar-red` y las unidades [de servicio](ubuntu/linkshield-renovar-red.service) y [de temporizador](ubuntu/linkshield-renovar-red.timer) en `/etc/systemd/system/`. Habilitar Avahi y el temporizador con systemd. El temporizador comprueba el enlace de la interfaz y la disponibilidad de la puerta de enlace para solicitar de nuevo una IPv4 si detecta un cambio de red con el adaptador virtual activo.

Los clientes deben compartir la red local con Ubuntu. La detección automática depende del tráfico multicast de DNS-SD y la conexión manual requiere acceso TCP al puerto 8443. Las redes que aíslan a sus clientes impiden ambos accesos.

## Copia reproducible

La [guía de restauración](ubuntu/RESTAURAR.md) reúne las plantillas de Ubuntu, Nginx, PostgreSQL, Ollama y systemd para reconstruir el entorno. El catálogo de modelos y las migraciones están en el repositorio. El [código fuente de los controles de macOS](macos/README.md) permite reconstruir los accesos del escritorio.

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
- [Configuración de red en UTM](https://docs.getutm.app/settings-apple/devices/network/)
