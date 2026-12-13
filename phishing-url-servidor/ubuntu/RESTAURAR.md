# Reconstruir el servidor de LinkShield

Las configuraciones de esta carpeta se aplican a Ubuntu Server 24.04 LTS ARM64. Los modelos de clasificación y las migraciones se encuentran en el repositorio. Genera las credenciales y el certificado para el nuevo entorno antes de iniciar los servicios.

## 1. Red y paquetes

Configura el adaptador de la VM en modo **Bridged** sobre la interfaz de red activa del Mac. Desde la consola de Ubuntu, adapta [la plantilla de Netplan](netplan.example.yaml) con la MAC de ese adaptador. Integra la definición con los archivos de Netplan de la VM y evita configurar DHCP dos veces en la misma interfaz. Comprueba el cambio con `sudo netplan try` y verifica que `linklan` obtenga una IPv4.

```bash
sudo apt update
sudo apt install git python3-venv postgresql-16 nginx apache2-utils openssl \
  avahi-daemon iputils-arping zstd
sudo install -d -m 0755 /opt/linkshield
sudo git clone https://github.com/AlejandroDart/phishing-url-classifier.git /opt/linkshield/codigo
cd /opt/linkshield/codigo
```

## 2. API, PostgreSQL y Ollama

Crea los usuarios de sistema `linkshield` y `ollama` si la instalación todavía no los tiene.

```bash
sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin linkshield
sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin ollama
sudo python3 -m venv /opt/linkshield/venv-verificado
sudo /opt/linkshield/venv-verificado/bin/pip install \
  -r phishing-url-api/requirements.txt 'gunicorn==27.0.1'
sudo systemctl enable --now postgresql
sudo -u postgres createuser --pwprompt --no-superuser --no-createdb --no-createrole linkshield
sudo -u postgres createdb linkshield

sudo -u postgres psql -X -v ON_ERROR_STOP=1 --single-transaction -d linkshield \
  -f phishing-url-api/database/migrations/000_predictions.sql \
  -f phishing-url-api/database/migrations/001_multiagent_memory.sql \
  -f phishing-url-api/database/migrations/002_prediction_model.sql \
  -f phishing-url-api/database/migrations/003_prediction_sensitivity.sql

sudo -u postgres psql -X -v ON_ERROR_STOP=1 -d linkshield <<'SQL'
GRANT CONNECT ON DATABASE linkshield TO linkshield;
GRANT USAGE ON SCHEMA public TO linkshield;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO linkshield;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO linkshield;
SQL
```

Confirma que las cuatro migraciones se aplicaron antes de habilitar la API. Extrae el paquete ARM64 de Ollama en `/opt/linkshield/ollama`, conservando su estructura para que el ejecutable quede en `/opt/linkshield/ollama/bin/ollama`. La VM de referencia usa la versión 0.40.22. [Distribución ARM64 y versiones de Ollama](https://github.com/ollama/ollama/releases/tag/v0.40.22)

```bash
sudo install -m 644 phishing-url-servidor/ubuntu/ollama.service /etc/systemd/system/ollama.service
sudo systemctl daemon-reload
sudo systemctl enable --now ollama
/opt/linkshield/ollama/bin/ollama pull qwen3:4b-instruct
```

## 3. Certificado y configuración privada

Emite un certificado con `DNS:linkshield-ubuntu.local` en el campo SAN y conserva la clave privada de la CA fuera del repositorio. Si el laboratorio ya tiene una CA, solicita la firma a su administrador. En una instalación nueva puedes emitirlo desde un directorio privado con OpenSSL.

```bash
umask 077
pki=$(mktemp -d)
openssl req -x509 -newkey rsa:3072 -sha256 -days 730 \
  -subj '/CN=LinkShield laboratorio' \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' \
  -keyout "$pki/ca.key" -out "$pki/ca.crt"
openssl req -new -newkey rsa:2048 -nodes \
  -subj '/CN=linkshield-ubuntu.local' \
  -keyout "$pki/tls.key" -out "$pki/tls.csr"
cat > "$pki/servidor.ext" <<'CERT'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:linkshield-ubuntu.local
CERT
openssl x509 -req -in "$pki/tls.csr" -CA "$pki/ca.crt" -CAkey "$pki/ca.key" \
  -set_serial "0x$(openssl rand -hex 16)" -days 365 -sha256 \
  -extfile "$pki/servidor.ext" -out "$pki/tls.crt"
sudo install -d -m 0750 -o root -g www-data /etc/linkshield
sudo install -m 600 "$pki/tls.key" /etc/linkshield/tls.key
sudo install -m 644 "$pki/tls.crt" /etc/linkshield/tls.crt
```

Guarda el directorio de la CA en tu respaldo privado. Distribuye a los clientes solo `ca.crt`, el certificado público que verifica HTTPS.

```bash
sudo install -d -m 0750 -o root -g www-data /etc/linkshield
sudo install -m 600 phishing-url-servidor/ubuntu/api.env.example /etc/linkshield/api.env
sudo install -m 600 phishing-url-servidor/ubuntu/web-api-secret.conf.example /etc/linkshield/web-api-secret.conf
sudoedit /etc/linkshield/api.env
sudoedit /etc/linkshield/web-api-secret.conf
sudo htpasswd -c /etc/linkshield/web.htpasswd linkshield
sudo chown root:www-data /etc/linkshield/web.htpasswd
sudo chmod 640 /etc/linkshield/web.htpasswd
```

Usa una clave aleatoria para `API_KEY` y coloca el mismo valor en el encabezado de `web-api-secret.conf`. Usa en `DB_PASSWORD` la contraseña ingresada al crear el rol PostgreSQL. El usuario y la contraseña de `htpasswd` se usan en el navegador.

## 4. Web, descubrimiento y arranque

Desde `phishing-url-app`, en un equipo con Flutter, genera la interfaz web de la misma procedencia que la API.

```bash
flutter pub get
flutter build web --release --base-href /app/ --dart-define=API_BASE_URL=/app/api
```

Copia el contenido de `build/web/` a `/var/www/linkshield/app/` en la VM. Si vas a compartir el certificado para el navegador, convierte la CA pública al formato DER y guárdala en `/var/www/linkshield/certificado-local.cer`.

Desde la raíz del repositorio en Ubuntu, instala los servicios.

```bash
sudo install -m 644 phishing-url-servidor/ubuntu/avahi-daemon.conf /etc/avahi/avahi-daemon.conf
sudo install -m 644 phishing-url-servidor/ubuntu/linkshield.service /etc/avahi/services/linkshield.service
sudo install -m 755 phishing-url-servidor/ubuntu/linkshield-renovar-red /usr/local/sbin/linkshield-renovar-red
sudo install -m 644 phishing-url-servidor/ubuntu/linkshield-renovar-red.service \
  phishing-url-servidor/ubuntu/linkshield-renovar-red.timer phishing-url-servidor/ubuntu/linkshield-api.service \
  /etc/systemd/system/
sudo install -m 644 phishing-url-servidor/ubuntu/linkshield.nginx.conf /etc/nginx/sites-available/linkshield
sudo ln -s /etc/nginx/sites-available/linkshield /etc/nginx/sites-enabled/linkshield
sudo nginx -t
sudo systemctl daemon-reload
sudo systemctl enable --now linkshield-api nginx avahi-daemon linkshield-renovar-red.timer
sudo systemctl restart avahi-daemon
sudo systemctl reload nginx
```

## 5. Comprobación desde otro equipo

Comprueba `https://linkshield-ubuntu.local:8443/` con la CA del entorno. El catálogo autenticado debe devolver 14 modelos y la app web se abre en `/app/`. Prueba un análisis con guardado global desactivado y pregunta a Anita. En Android o iOS, verifica **Configuración → Conexión con el servidor** en ambos modos. La conexión manual acepta la IP de Ubuntu y verifica el nombre del certificado.

La [guía principal del servidor](../README.md) documenta la compilación móvil y los criterios de aceptación.
