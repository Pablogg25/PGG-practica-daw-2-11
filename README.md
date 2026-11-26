# Práctica 2.4 — Despliegue automatizado de WordPress en AWS EC2 y réplica en otra instancia

**Alumno:** Pablo González García  
**Módulo:** Despliegue de Aplicaciones Web (DAW2)  
**Curso:** 2026-2027  
**Repositorio:** `practica-daw-2-11`

---

## 1. Arquitectura y Estructura del Repositorio

*Breve descripción general de lo que se ha montado en esta práctica (Parte A: despliegue automatizado con LAMP + HTTPS autofirmado + WordPress; Parte B: empaquetado, transferencia y restauración en la instancia destino).*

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

*Explica brevemente las características de la instancia creada (AMI Ubuntu Server 24.04 LTS, tipo de instancia, puertos abiertos en el Security Group: 22, 80 y 443, e IP Elástica asociada).*

* **IP Elástica asignada:** `<TU_IP_ELASTICA>`

### Evidencia: Instancia, grupo de seguridad e IP elástica asociada
![Preparación AWS](img/preparacion_aws.png)

---

## 3. Parte A: Despliegue automatizado en tu instancia

### A1. Configuración de variables de entorno (`.env`)
*Explica el uso del archivo `.env`, cómo se protegen las credenciales mediante `.gitignore` y las precauciones con los caracteres especiales en las contraseñas para evitar errores con `sed`.*

### A2. Instalación de la pila LAMP (`install_lamp.sh`)
*Explica qué paquetes instala el script (Apache, PHP y extensiones, MySQL Server), la configuración de `AllowOverride All` en `000-default.conf` y por qué se elimina `/var/www/html/index.html`.*

### A3. Configuración de HTTPS con certificado autofirmado (`setup_https.sh`)
*Explica cómo se genera el certificado X.509 con OpenSSL, la importancia de la extensión SAN (`subjectAltName=IP:...`) y cómo se configura la redirección HTTP -> HTTPS.*

#### Evidencia A3.1: Salida de `openssl s_client` mostrando el SAN de la IP
```bash
# Pega aquí el comando ejecutado y su salida
```
![Certificado SAN Terminal](img/a3_openssl_san.png)

#### Evidencia A3.2: Detalles del certificado en el navegador
![Certificado Navegador](img/a3_certificado_navegador.png)

#### Evidencia A3.3: Redirección 301 de HTTP a HTTPS (`curl -I http://TU_IP`)
```bash
# Pega aquí el comando ejecutado y su salida
```
![Redirección 301](img/a3_redireccion_301.png)

---

### A4 / A5. Despliegue de WordPress (`deploy_wordpress_root_directory.sh` / `deploy_wordpress_own_directory.sh`)
*Indica qué modo de despliegue has utilizado (directorio raíz o subdirectorio propio) y explica cómo se garantiza la idempotencia del script (`IF NOT EXISTS`, `cp -a`) y la gestión de permisos (`www-data:www-data`, `755`, `644`, `640`).*

* **Explicación técnica (A4):** ¿Por qué hace falta ejecutar `tr '\n' ' '` además de sustituir `/` por `_` al inyectar las *security keys* con `sed`?
  > *[Escribe aquí tu explicación]*

#### Evidencia A4/A5.1: Permisos y propietario de `/var/www/html` y `wp-config.php` (`ls -l`)
```bash
# Pega aquí la salida de ls -la /var/www/html
```
![Permisos WordPress](img/a4_permisos.png)

#### Evidencia A4/A5.2: Segunda ejecución del script sin errores (Idempotencia)
![Segunda Ejecución](img/a4_idempotencia.png)

---

### A6. Seguridad mínima con `.htaccess`
*Explica las reglas aplicadas en `.htaccess` y `wp-admin/.htaccess` para bloquear `wp-config.php` y restringir `wp-login.php` y `wp-admin` únicamente a `IP_ADMIN` manteniendo operativo `admin-ajax.php`.*

#### Evidencia A6.1: Bloqueo 403 sobre `wp-config.php` (`curl -I`)
```bash
# Pega aquí la salida de curl -kI https://TU_IP/wp-config.php
```
![403 wp-config](img/a6_403_wpconfig.png)

#### Evidencia A6.2: Bloqueo 403 en `wp-login.php` desde una IP externa
![403 wp-login](img/a6_403_wplogin.png)

---

### A7. Instalación final y creación de contenido
*Describe brevemente la configuración de enlaces permanentes y el contenido creado (entrada con imagen destacada, enlace interno y plugin activo).*

#### Evidencia A7: Entrada publicada con enlace permanente visible
![Entrada WordPress](img/a7_entrada_wordpress.png)

---

## 4. Parte B: Réplica en la instancia de tu compañero

### B1 y B2. Empaquetado (`backup_wordpress.sh`) y Restauración (`restore_wordpress.sh`)
*Explica qué incluye el paquete `.tar.gz`, cómo se verifica su integridad con `sha256sum` y cómo funciona la sustitución de URLs en la base de datos mediante WP-CLI.*

#### Evidencia B1: Ejecución de `backup_wordpress.sh` en instancia origen
![Backup WordPress](img/b1_backup.png)

#### Evidencia B2: Ejecución de `restore_wordpress.sh` en instancia destino
![Restore WordPress](img/b2_restore.png)

---

### B3. Comprobación de la réplica cruzada
*Describe el intercambio de claves SSH (`scp`), la restauración en el destino, el cambio de contraseña de administrador con `wp user update` y el borrado final de los paquetes.*

#### Evidencia B3.1: Sitio replicado en `https://IP_COMPAÑERO` con el contenido original
![Sitio Replicado](img/b3_sitio_companero.png)

#### Evidencia B3.2: Verificación de ausencia de enlaces antiguos (`grep -c`)
```bash
# Pega aquí el comando curl -sk https://IP_COMPAÑERO/ | grep -c TU_IP y su resultado (0)
```
![Grep 0](img/b3_grep_cero.png)

---

### Ampliación (Opcional): `replicate_to_remote.sh`
*(Opcional: documenta aquí si has implementado el script de réplica remota automática).*

---

## 5. Cuestionario de Reflexión (B4)

1. **¿Qué diferencia hay entre replicar la receta (los scripts) y replicar los datos? ¿Qué se perdería si solo copiaras `/var/www/html` a la otra instancia?**
   > *[Escribe aquí tu respuesta]*

2. **¿Por qué se usa `wp search-replace` y no un `sed` sobre `wordpress.sql`?**
   > *[Escribe aquí tu respuesta]*

3. **¿Por qué no se puede replicar directamente de una instalación en la raíz a una en su propio directorio?**
   > *[Escribe aquí tu respuesta]*

4. **¿Qué pasaría si `deploy_wordpress_root_directory.sh` usara `DROP DATABASE IF EXISTS` y lo ejecutaras en una instancia con contenido?**
   > *[Escribe aquí tu respuesta]*

5. **¿Qué información sensible hay en el repositorio, en `.env` y en el paquete, y cómo la has protegido?**
   > *[Escribe aquí tu respuesta]*

6. **¿Por qué avisa el navegador con tu certificado si la conexión va cifrada? ¿Qué cambiaría con uno de Let's Encrypt o con uno firmado por la CA del aula?**
   > *[Escribe aquí tu respuesta]*

---

## 6. Incidencias Encontradas y Soluciones Aplicadas

*(Añade aquí cualquier error o problema técnico surgido durante el desarrollo y cómo lo resolviste).*

---

## 7. Referencias y Licencia

* José Juan Sánchez Hernández. *Práctica 1.6: Instalación de WordPress en AWS EC2*. Implantación de Aplicaciones Web.
* Documentación oficial de WordPress, OpenSSL y WP-CLI.
* Este trabajo se distribuye bajo licencia **Creative Commons Reconocimiento-NoComercial-CompartirIgual 4.0 (CC BY-NC-SA 4.0)**.