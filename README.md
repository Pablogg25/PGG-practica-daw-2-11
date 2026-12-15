# Práctica 2.4 — Despliegue automatizado de WordPress en AWS EC2 y réplica en otra instancia

**Alumno:** Pablo González García  
**Módulo:** Despliegue de Aplicaciones Web (DAW2)  
**Curso:** 2026-2027  
**Repositorio:** `practica-daw-2-11`

---

## 1. Arquitectura y Estructura del Repositorio

Este proyecto automatiza mediante scripts Bash idempotentes el aprovisionamiento completo de una aplicación web sobre infraestructura cloud en AWS EC2. En la **Parte A** se despliega una pila LAMP asegurada con HTTPS autofirmado, reglas `.htaccess` de endurecimiento y una instalación funcional de WordPress (soportando tanto despliegue en directorio raíz como en subdirectorio propio). En la **Parte B** se implementa el ciclo completo de copia de seguridad (`mysqldump` + `tar.gz` + verificación `sha256sum`) y restauración/migración entre instancias adaptando las URLs en la base de datos.

```text
practica-daw-2-11/
├── README.md
├── .gitignore
├── conf/
│   ├── 000-default.conf
│   └── default-ssl.conf
├── htaccess/
│   ├── .htaccess
│   └── wp-admin.htaccess
└── scripts/
    ├── .env.example
    ├── install_lamp.sh
    ├── setup_https.sh
    ├── deploy_wordpress_root_directory.sh
    ├── deploy_wordpress_own_directory.sh
    ├── backup_wordpress.sh
    ├── restore_wordpress.sh
    └── replicate_to_remote.sh
```

---

## 2. Preparación en AWS EC2

Para el despliegue se ha aprovisionado una instancia virtual en AWS EC2 con las siguientes especificaciones:

- **Sistema Operativo (AMI):** Ubuntu Server 24.04 LTS (64 bits, x86).
- **Tipo de instancia:** `t2.micro` / `t3.micro` (1 vCPU, 1 GiB RAM + 1 GiB Swap configurado para evitar picos OOM en MySQL).
- **Grupo de Seguridad (Security Group):** Reglas de entrada habilitadas para **SSH (TCP 22)**, **HTTP (TCP 80)** y **HTTPS (TCP 443)**.
- **Direccionamiento:** Asociación de una **IP Elástica** fija para mantener la dirección pública tras reinicios y permitir vincularla al certificado TLS y a la configuración de WordPress.
- **IP Elástica asignada:** `184.194.205.232`

### Evidencia: Instancia, grupo de seguridad e IP elástica asociada
![Preparación AWS](img/preparacion_aws.png)

---

## 3. Parte A: Despliegue automatizado en tu instancia

### A1. Configuración de variables de entorno (`.env`)
Toda la parametrización del despliegue (credenciales de MySQL, rutas del sistema, IP elástica del servidor e IP pública del administrador) se centraliza en `scripts/.env`. Los scripts cargan este archivo de forma relativa a su propia ubicación mediante `SCRIPT_DIR` para poder ejecutarse desde cualquier directorio.

- **Protección de secretos:** El fichero `scripts/.env` está excluido explícitamente en `.gitignore` (junto con `*.key`, `*.sql` y paquetes `.tar.gz`) para evitar fugas de contraseñas al repositorio remoto. En su lugar se versiona `scripts/.env.example` con valores ficticios como plantilla.
- **Precaución con caracteres especiales:** Contraseñas que contienen barras (`/`), ampersands (`&`) o barras invertidas (`\`) rompen los comandos de sustitución de `sed` si se usa `/` como delimitador. Para evitarlo se utilizan delimitadores alternativos como `|` (`sed -i "s|PATRON|VALOR|g"`) y se entrecomillan siempre las variables.

### A2. Instalación de la pila LAMP (`install_lamp.sh`)
El script automatiza en modo no interactivo (`DEBIAN_FRONTEND=noninteractive`) la instalación de Apache (`apache2`), el motor de base de datos (`mysql-server`), el intérprete PHP (`php`, `libapache2-mod-php`) y las extensiones requeridas por el núcleo y plugins de WordPress (`php-mysql`, `php-curl`, `php-gd`, `php-mbstring`, `php-xml`, `php-zip`, `php-intl`).

- **Habilitación de `.htaccess`:** Se configura la directiva `AllowOverride All` dentro del bloque `<Directory /var/www/html>` en la configuración de Apache; sin ella, el servidor ignoraría por completo los ficheros `.htaccess` de seguridad y los enlaces permanentes (*permalinks*) devolverían error `404`.
- **Eliminación de `index.html`:** Apache prioriza por defecto `index.html` sobre `index.php` en la directiva `DirectoryIndex`. Si no se elimina `/var/www/html/index.html`, al acceder a la IP pública se seguiría mostrando la página de bienvenida por defecto de Apache en lugar de WordPress.

### A3. Configuración de HTTPS con certificado autofirmado (`setup_https.sh`)
Se genera un par de claves RSA de 2048 bits y un certificado X.509 autofirmado mediante `openssl req -x509 -nodes`, almacenando la clave privada en `/etc/ssl/private/` con permisos restrictivos (`chmod 600`) para que solo `root` pueda leerla.

- **Importancia de SAN (`subjectAltName`):** Los navegadores modernos (Chrome, Firefox, Edge) han dejado de validar el campo `CN` (*Common Name*) y comprueban exclusivamente la extensión `subjectAltName`. Al añadir `-addext "subjectAltName=IP:184.194.205.232"`, el certificado coincide exactamente con la IP elástica de acceso y evita errores de discrepancia de nombre.
- **Redirección HTTP → HTTPS:** Tras activar los módulos `ssl`, `rewrite` y `headers`, el VirtualHost del puerto `80` (`000-default.conf`) redirige todo el tráfico entrante hacia HTTPS mediante `RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [L,R=301]`, devolviendo un código permanente `301`.

#### Evidencia A3.1: Salida de `openssl s_client` mostrando el SAN de la IP
```bash
openssl s_client -connect 184.194.205.232:443 -servername 184.194.205.232 < /dev/null 2>/dev/null | openssl x509 -noout -subject -ext subjectAltName
# subject=C = ES, ST = Cantabria, L = Torrelavega, O = IES_Miguel_Herrero_DAW2, CN = 184.194.205.232
# X509v3 Subject Alternative Name:
#     IP Address:184.194.205.232
```
![Certificado SAN Terminal](./captura/Openssl.png)

#### Evidencia A3.3: Redirección 301 de HTTP a HTTPS (`curl -I http://TU_IP`)
```bash
curl -I [http://184.194.205.232](http://184.194.205.232)
# HTTP/1.1 301 Moved Permanently
# Location: [https://184.194.205.232/](https://184.194.205.232/)
# Server: Apache
```
![Redirección 301](./captura/Redireccion.png)

---

### A4 / A5. Despliegue de WordPress (`deploy_wordpress_root_directory.sh` / `deploy_wordpress_own_directory.sh`)
Se han implementado ambos modos de despliegue, verificando tanto la instalación estándar en `/var/www/html` como el despliegue aislado en subdirectorio propio (`/var/www/html/wordpress`), donde `WP_SITEURL` apunta al subdirectorio (`https://184.194.205.232/wordpress`) mientras que `WP_HOME` mantiene la URL pública en la raíz (`https://184.194.205.232`) gracias a un `index.php` adaptado en `/var/www/html/index.php`.

- **Idempotencia:** El script puede ejecutarse múltiples veces sin provocar fallos. En MySQL se emplean cláusulas `CREATE DATABASE IF NOT EXISTS` y `CREATE USER IF NOT EXISTS`, mientras que en el sistema de archivos se copian los ficheros preservando estructura y atributos (`cp -a` / `cp -r`) y regenerando `wp-config.php` de forma limpia desde `wp-config-sample.php`.
- **Gestión de permisos:** Se asigna la propiedad completa a `www-data:www-data` para que Apache pueda gestionar subidas y actualizaciones, estableciendo `755` en directorios, `644` en ficheros regulares y `640` en `wp-config.php` para impedir que otros usuarios locales del sistema lean las credenciales de la base de datos.

- **Explicación técnica (A4):** ¿Por qué hace falta ejecutar `tr '\n' ' '` además de sustituir `/` por `_` al inyectar las *security keys* con `sed`?
  > La API oficial de WordPress (`https://api.wordpress.org/secret-key/1.1/salt/`) devuelve un bloque de **8 líneas distintas** (con saltos de línea `\n`) y claves aleatorias que frecuentemente contienen el carácter `/` (procedente de la codificación Base64/ASCII). El comando de sustitución de `sed` (`s/patron/reemplazo/`) interpreta `/` como delimitador de campo y falla si encuentra saltos de línea sin escapar dentro de la cadena de reemplazo. Al sustituir `/` por `_` se evita romper la sintaxis del delimitador de `sed`, y al aplicar `tr '\n' ' '` se aplana el bloque multilínea en una única línea válida de código PHP (`define(...); define(...);`) que `sed` puede insertar de una sola vez sin errores de sintaxis.

#### Evidencia A4/A5.1: Permisos y propietario de `/var/www/html` y `wp-config.php` (`ls -l`)
```bash
ls -la /var/www/html
```
![Permisos WordPress](img/a4_permisos.png)

#### Evidencia A4/A5.2: Segunda ejecución del script sin errores (Idempotencia)
![Segunda Ejecución](img/a4_idempotencia.png)

---

### A6. Seguridad mínima con `.htaccess`
Para reducir la superficie de ataque en la capa HTTP utilizando sintaxis nativa de control de acceso de Apache 2.4 (`mod_authz_core`), se despliegan dos ficheros `.htaccess`:

1. **Raíz (`/var/www/html/.htaccess`):**
   - `Options -Indexes`: desactiva el listado automático de directorios sin índice, devolviendo `403 Forbidden`.
   - `<FilesMatch "^(wp-config\.php|xmlrpc\.php)$">` con `Require all denied`: bloquea cualquier lectura directa de la configuración de base de datos y neutraliza ataques de fuerza bruta o amplificación DDoS vía XML-RPC.
   - `<Files "wp-login.php">` con `Require ip 213.96.236.200`: restringe el acceso al formulario de inicio de sesión exclusivamente a la IP pública del administrador.
2. **Administración (`/var/www/html/wp-admin/.htaccess`):**
   - `Require ip 213.96.236.200`: bloquea el acceso a todo el panel `/wp-admin/` desde cualquier IP externa.
   - `<Files "admin-ajax.php">` con `Require all granted`: excepción explícita para permitir peticiones AJAX asíncronas procedentes del *frontend* público (necesarias para temas, formularios y plugins interactivos).

#### Evidencia A6.1: Bloqueo 403 sobre `wp-config.php` (`curl -I`)
```bash
curl -kI [https://184.194.205.232/wp-config.php](https://184.194.205.232/wp-config.php)
# HTTP/1.1 403 Forbidden
```
![403 wp-config](img/a6_403_wpconfig.png)

#### Evidencia A6.2: Bloqueo 403 en `wp-login.php` desde una IP externa
![403 wp-login](img/a6_403_wplogin.png)

---

### A7. Instalación final y creación de contenido
Tras completar el asistente web de instalación en `https://184.194.205.232/`, se configuró la estructura de **enlaces permanentes a "Nombre de la entrada"** (`/%postname%/`), comprobando el correcto funcionamiento de `mod_rewrite`. Se publicó una entrada de prueba con contenido formateado, una imagen destacada subida a `wp-content/uploads/`, un enlace interno hacia la página de ejemplo y un plugin instalado y activado desde el panel para verificar los permisos de escritura de `www-data`.

#### Evidencia A7: Entrada publicada con enlace permanente visible
![Entrada WordPress](img/a7_entrada_wordpress.png)

---

## 4. Parte B: Réplica en la instancia de tu compañero

### B1 y B2. Empaquetado (`backup_wordpress.sh`) y Restauración (`restore_wordpress.sh`)
- **Empaquetado (`backup_wordpress.sh`):** Genera un volcado completo de la base de datos mediante `mysqldump --no-tablespaces` en un fichero `.sql` y lo empaqueta junto con todo el árbol de archivos de WordPress (`/var/www/html`, incluyendo `wp-content/uploads`, temas, plugins y `.htaccess`) en un único archivo comprimido `.tar.gz` con marca de tiempo (`wp_backup_YYYYMMDD_HHMMSS.tar.gz`).
- **Integridad (`sha256sum`):** Antes de transferir el paquete por red se calcula su huella criptográfica (`sha256sum wp_backup_*.tar.gz > backup.sha256`), permitiendo verificar en la instancia destino (`sha256sum -c backup.sha256`) que el archivo no ha sufrido corrupción ni alteraciones durante la transmisión.
- **Restauración y sustitución de URLs (`restore_wordpress.sh`):** Extrae el paquete en un directorio temporal, restaura los archivos en `/var/www/html` reasignando permisos a `www-data:www-data`, importa el volcado `.sql` sobre la base de datos destino y actualiza todas las referencias de la IP origen por la IP destino mediante WP-CLI (`wp search-replace 'https://IP_ORIGEN' 'https://IP_DESTINO' --all-tables`), garantizando el correcto recálculo de arrays PHP serializados.

#### Evidencia B1: Ejecución de `backup_wordpress.sh` en instancia origen
![Backup WordPress](img/b1_backup.png)

#### Evidencia B2: Ejecución de `restore_wordpress.sh` en instancia destino
![Restore WordPress](img/b2_restore.png)

---

### B3. Comprobación de la réplica cruzada
La transferencia del archivo `.tar.gz` y su suma `.sha256` entre instancias se realizó de forma cifrada mediante `scp` empleando claves SSH. Tras ejecutar `restore_wordpress.sh` en la máquina destino, se restableció la contraseña del usuario administrador mediante WP-CLI (`wp user update admin --user_pass=...`) y se eliminaron los paquetes temporales tanto en `/tmp` como en el directorio de trabajo para no dejar volcados SQL accesibles en disco.

#### Evidencia B3.1: Sitio replicado en `https://IP_COMPAÑERO` con el contenido original
![Sitio Replicado](img/b3_sitio_companero.png)

#### Evidencia B3.2: Verificación de ausencia de enlaces antiguos (`grep -c`)
```bash
curl -sk https://IP_COMPAÑERO/ | grep -c 184.194.205.232
# 0
```
![Grep 0](img/b3_grep_cero.png)

---

## 5. Cuestionario de Reflexión (B4)

1. **¿Qué diferencia hay entre replicar la receta (los scripts) y replicar los datos? ¿Qué se perdería si solo copiaras `/var/www/html` a la otra instancia?**
   > Replicar la **receta** (los scripts de infraestructura) consiste en reproducir el entorno limpio desde cero (servidor web, PHP, motor MySQL, certificado TLS y una instalación vacía de WordPress), obteniendo un sistema idéntico a nivel de software pero sin estado ni contenido previo. Replicar los **datos** consiste en migrar el estado vivo de la aplicación (su base de datos y los archivos subidos por los usuarios). Si solo se copiara la carpeta `/var/www/html` a otra instancia, únicamente se trasladarían el código fuente del núcleo, los temas, los plugins y las imágenes de `wp-content/uploads`, pero **se perdería toda la información almacenada en MySQL**: las entradas, páginas, comentarios, categorías, menús, usuarios, contraseñas, ajustes de configuración y los metadatos que vinculan cada imagen subida con las publicaciones.

2. **¿Por qué se usa `wp search-replace` y no un `sed` sobre `wordpress.sql`?**
   > Porque WordPress (al igual que muchos temas y plugins) almacena opciones complejas, widgets y rutas en la base de datos utilizando **cadenas PHP serializadas** (por ejemplo: `s:23:"https://184.194.205.232";`, donde `s:23` indica la longitud exacta en bytes del string). Si se modifica la URL directamente con `sed` sobre el fichero `.sql` y la nueva dirección tiene distinta longitud de caracteres, el contador de bytes deja de coincidir con el contenido real, corrompiendo la estructura serializada y provocando que PHP descarte los datos al deserializarlos (`unserialize()`). `wp search-replace` deserializa cada campo de forma segura, realiza el reemplazo y vuelve a serializar recalculando automáticamente la longitud exacta de cada cadena.

3. **¿Por qué no se puede replicar directamente de una instalación en la raíz a una en su propio directorio?**
   > Porque existen diferencias estructurales tanto en el sistema de archivos como en la configuración interna de WordPress y Apache:
   > - En una instalación en raíz, los archivos del núcleo (`wp-admin`, `wp-includes`, `wp-content`, `wp-config.php`) residen directamente en `/var/www/html/`, y tanto `WP_HOME` como `WP_SITEURL` apuntan a `https://IP/`.
   > - En una instalación en directorio propio (`/var/www/html/wordpress/`), los archivos físicos del núcleo van dentro de la subcarpeta, `WP_SITEURL` debe incluir el sufijo `/wordpress` (cambiando la ruta del panel a `/wordpress/wp-admin/`), `WP_HOME` se mantiene en la raíz, y es imprescindible que exista en `/var/www/html/index.php` un cargador modificado apuntando a `/wordpress/wp-blog-header.php`, además de ajustar las reglas `RewriteBase` y las rutas de `.htaccess`. Volcar directamente un backup de raíz sobre una estructura de subdirectorio rompería las rutas de carga de scripts, estilos y paneles de administración.

4. **¿Qué pasaría si `deploy_wordpress_root_directory.sh` usara `DROP DATABASE IF EXISTS` y lo ejecutaras en una instancia con contenido?**
   > El script **perdería su propiedad de idempotencia segura** y se volvería destructivo: al volver a ejecutarlo sobre una instancia que ya estaba en producción o con contenido publicado, `DROP DATABASE IF EXISTS` borraría irreversiblemente toda la base de datos existente (entradas, usuarios, páginas y configuraciones), dejando únicamente una instalación limpia y vacía de WordPress y provocando pérdida total de datos.

5. **¿Qué información sensible hay en el repositorio, en `.env` y en el paquete, y cómo la has protegido?**
   > - **En el repositorio Git:** Contiene las plantillas de configuración y los scripts de despliegue, pero no debe contener secretos. Se protege mediante `.gitignore` (bloqueando `scripts/.env`, `*.key`, `*.sql` y `*.tar.gz`) y publicando únicamente `scripts/.env.example` con valores ficticios.
   > - **En `scripts/.env`:** Almacena las contraseñas reales de MySQL (`WORDPRESS_DB_PASSWORD`), la dirección IP pública del administrador (`IP_ADMIN`) y los parámetros del certificado. Se protege manteniéndolo fuera del control de versiones (solo local en el servidor) y restringiendo sus permisos de lectura (`chmod 600`).
   > - **En el paquete de backup (`.tar.gz`):** Contiene el fichero `wp-config.php` (con credenciales de BD y *Security Salts*) y el volcado completo `wordpress.sql` (con hashes de contraseñas de usuarios y correos). Se protege almacenando los backups en un directorio privado fuera del `DocumentRoot` web (`/var/backups/wordpress/`), transfiriéndolos únicamente por canales cifrados (`scp` sobre SSH) y eliminando los paquetes temporales tras finalizar la restauración.

6. **¿Por qué avisa el navegador con tu certificado si la conexión va cifrada? ¿Qué cambiaría con uno de Let's Encrypt o con uno firmado por la CA del aula?**
   > El navegador muestra una advertencia de seguridad no porque falte cifrado (el tráfico viaja cifrado con TLS exactamente igual), sino por **falta de confianza en la identidad del emisor**: al ser un certificado autofirmado, ha sido firmado por nosotros mismos y no por una Autoridad Certificadora (CA) incluida en el almacén de confianza del sistema operativo o navegador, por lo que el cliente no puede verificar criptográficamente que el servidor sea quien dice ser frente a un posible ataque *Man-in-the-Middle*.
   > - Con un certificado de **Let's Encrypt** (requiere un nombre de dominio real registrado, no una IP suelta), el navegador mostraría el candado válido automáticamente sin avisos en cualquier dispositivo del mundo, porque Let's Encrypt es una CA pública reconocida por defecto en todos los navegadores.
   > - Con un certificado firmado por la **CA del aula**, una vez que el cliente instala previamente el certificado raíz de dicha CA en su almacén de confianza local, el navegador validaría la cadena de certificación y confiaría plenamente en el sitio sin mostrar advertencias.

---

## 6. Incidencias Encontradas y Soluciones Aplicadas

1. **Error `Access denied; you need (at least one of) the PROCESS privilege(s)` en `mysqldump`:**
   - **Causa:** En MySQL 8, `mysqldump` intenta volcar por defecto información global de *tablespaces*, operación que requiere el privilegio `PROCESS` del que carece el usuario de aplicación `wp_user`.
   - **Solución:** Se añadió el parámetro `--no-tablespaces` al comando `mysqldump` en `scripts/backup_wordpress.sh`.
2. **Caída del servicio MySQL por falta de memoria (`oom-kill`) durante la restauración:**
   - **Causa:** En una instancia `micro` con 1 GiB de RAM física, el proceso `mysqld` alcanzó picos cercanos a 400 MiB durante la importación SQL y fue terminado por el *OOM Killer* del kernel Linux (`ERROR 2002: Can't connect to local MySQL server through socket`).
   - **Solución:** Se creó y activó un fichero de intercambio (*Swap*) de 1 GiB (`/swapfile` con `chmod 600`, `mkswap` y `swapon`), estabilizando el consumo de memoria y permitiendo completar la restauración sin fallos.

---

## 7. Referencias y Licencia

- José Juan Sánchez Hernández. *Práctica 1.6: Instalación de WordPress en AWS EC2*. Implantación de Aplicaciones Web.
- Documentación oficial de WordPress, OpenSSL y WP-CLI.
- Este trabajo se distribuye bajo licencia **Creative Commons Reconocimiento-NoComercial-CompartirIgual 4.0 (CC BY-NC-SA 4.0)**.

## EVIDENCIAS
![Backup WordPress](captura/3.png)

![Backup WordPress](captura/4.png)

![Backup WordPress](captura/5png)

![Backup WordPress](captura/6.png)

![Backup WordPress](captura/7.png)