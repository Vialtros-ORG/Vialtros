# Despliegue de Vialtros en la VPS

Esta guía prepara staging desde `Develop` y producción desde `master` en la VPS
Hostinger documentada para Vialtros. Jenkins ya usa Nginx en
`jenkins.vialtros.tech`; los sitios de la aplicación se agregan como bloques
separados y no cambian el virtual host de Jenkins.

## Topología

| Entorno | Rama | URL | Frontend en loopback | Backend en loopback | PostgreSQL en loopback |
| --- | --- | --- | ---: | ---: | ---: |
| Staging | `Develop` | <https://dev.vialtros.tech> | `3101` | `8101` | `5433` |
| Producción | `master` | <https://vialtros.tech> | `3100` | `8100` | `5432` |

Nginx recibe tráfico público por HTTP/HTTPS y envía frontend, API, Admin,
archivos estáticos y WebSocket al puerto del entorno correspondiente. Los
contenedores, redes y volúmenes quedan separados por los proyectos Compose
`vialtros-staging` y `vialtros-production`.

La configuración reportada para la VPS es Ubuntu 24.04, 2 vCPU, 8 GB de RAM,
100 GB NVMe, Jenkins con Compose y Nginx con TLS para
`jenkins.vialtros.tech`. El uso combinado de Jenkins y dos entornos debe
comprobarse con `docker stats`; esta guía no establece límites de memoria
empíricos.

## 1. DNS y firewall

En el proveedor DNS crea registros `A` para `dev.vialtros.tech` y
`vialtros.tech` que apunten a la IPv4 pública de esta VPS. Si hay registros
`AAAA`, deben apuntar a una IPv6 configurada en la misma máquina; elimina los
registros IPv6 que no correspondan. La resolución y propagación DNS no se
verifican desde el repositorio.

Permite en los firewalls del proveedor y de Ubuntu:

- TCP 80 y 443 para web y ACME/Let's Encrypt.
- TCP 22 solo desde las IP administrativas.

No publiques los puertos 3000, 8000, 5432, 5433, 8100, 8101, 3100, 3101, 8080,
50000 ni el socket Docker. Jenkins debe seguir detrás de Nginx y no abrir su
puerto de administración directamente a Internet.

## 2. Emitir certificados TLS

Ejecuta desde una copia confiable del repositorio en una sesión administrativa
de la VPS. El archivo temporal solo sirve el challenge HTTP de Let's Encrypt.
No lo uses como configuración final:

```bash
command -v certbot
sudo certbot --version
sudo install -d -m 0755 /var/www/certbot
sudo install -D -m 0644 infra/nginx/acme-bootstrap.conf \
  /etc/nginx/sites-available/vialtros-acme-bootstrap.conf
sudo ln -sfn /etc/nginx/sites-available/vialtros-acme-bootstrap.conf \
  /etc/nginx/sites-enabled/vialtros-acme-bootstrap.conf
sudo nginx -t
sudo systemctl reload nginx

EMAIL='correo-del-administrador@dominio-real'
sudo certbot certonly --webroot -w /var/www/certbot \
  --email "$EMAIL" --agree-tos --no-eff-email --non-interactive \
  -d dev.vialtros.tech
sudo certbot certonly --webroot -w /var/www/certbot \
  --email "$EMAIL" --agree-tos --no-eff-email --non-interactive \
  -d vialtros.tech
```

Cuando Certbot confirme ambos certificados, habilita las configuraciones HTTPS:

```bash
sudo install -D -m 0644 infra/nginx/vialtros-staging.conf \
  /etc/nginx/sites-available/vialtros-staging.conf
sudo install -D -m 0644 infra/nginx/vialtros-production.conf \
  /etc/nginx/sites-available/vialtros-production.conf
sudo ln -sfn /etc/nginx/sites-available/vialtros-staging.conf \
  /etc/nginx/sites-enabled/vialtros-staging.conf
sudo ln -sfn /etc/nginx/sites-available/vialtros-production.conf \
  /etc/nginx/sites-enabled/vialtros-production.conf
sudo rm /etc/nginx/sites-enabled/vialtros-acme-bootstrap.conf
sudo nginx -t
sudo systemctl reload nginx

sudo install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
sudo tee /etc/letsencrypt/renewal-hooks/deploy/reload-nginx >/dev/null <<'HOOK'
#!/bin/sh
systemctl reload nginx
HOOK
sudo chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx
systemctl list-timers --all | grep -i certbot || true
sudo /etc/letsencrypt/renewal-hooks/deploy/reload-nginx
sudo certbot renew --dry-run
```

Los archivos finales redirigen HTTP a HTTPS y encaminan `/api/`, `/admin/` y
`/static/` al backend. `/ws/` conserva el upgrade WebSocket y va a Daphne.
Nginx envía `X-Forwarded-Proto`; Django lo usa para reconocer HTTPS detrás del
proxy. Confirma que el método de instalación existente mantiene una tarea de
renovación (cron o systemd) y que `certbot renew --dry-run` termina sin error.
Certbot explica cómo comprobar y configurar esa tarea en su
[guía oficial](https://eff-certbot.readthedocs.io/en/stable/using.html). El
hook recarga Nginx después de cada renovación.

## 3. Revisar volúmenes existentes

Antes de lanzar Jenkins por primera vez, comprueba si ya hay contenedores o
datos de un despliegue anterior:

```bash
docker ps -a --filter label=com.docker.compose.project=vialtros
docker volume ls --filter name=vialtros
docker system df
sudo ss -ltnp | grep -E ':(3100|3101|5432|5433|8100|8101)\b' || true
```

Los nuevos nombres de proyecto crearán volúmenes independientes. Si el comando
encuentra una base de datos que deba conservarse, no ejecutes el primer
despliegue hasta decidir cómo migrarla. No uses `docker compose down -v` ni
borres volúmenes para resolver conflictos de nombres. Si los puertos de
aplicación ya están ocupados, ajusta en conjunto las plantillas de Jenkins y los
upstreams Nginx antes de desplegar.

## 4. Cargar las credenciales de entorno en Jenkins

Prepara copias privadas de estas plantillas en una máquina administrativa:

- [Staging](../infra/deploy/vialtros-staging.env.example)
- [Producción](../infra/deploy/vialtros-production.env.example)

Genera valores independientes para `POSTGRES_PASSWORD` y `DJANGO_SECRET_KEY` en
cada entorno. Por ejemplo, `openssl rand -hex 32` genera una contraseña
hexadecimal y `python -c 'import secrets; print(secrets.token_urlsafe(64))'`
genera una clave Django. No pegues esos valores en el repositorio, logs o chat.

En Jenkins, agrega cada archivo en **Manage Jenkins → Credentials → System →
Global credentials → Add Credentials**, seleccionando **Secret file**:

| Archivo | ID requerido |
| --- | --- |
| Entorno staging | `vialtros-staging-env` |
| Entorno producción | `vialtros-production-env` |

Completa también las claves de mapas si la interfaz las necesita. Como se
compilan en el frontend, restríngelas a `dev.vialtros.tech` y
`vialtros.tech` en el proveedor de mapas. Las plantillas no contienen secretos
reales.

## 5. Configurar Jenkins Multibranch

El job debe apuntar al repositorio `Vialtros-ORG/Vialtros`, usar `Jenkinsfile` y
descubrir solo `Develop` y `master` con el filtro `^(Develop|master)$`. Desactiva
el descubrimiento de Pull Requests para este job de despliegue. Usa webhook de
GitHub o una exploración periódica de ramas cada cinco minutos.

Los Pull Requests se validan mediante GitHub Actions y las reglas de protección
de `Develop` y `master`. Cuando un PR se integra en `Develop`, Jenkins despliega
staging; cuando la versión aprobada llega a `master`, Jenkins despliega
producción. El Jenkinsfile rechaza cualquier otra rama.

## 6. Comprobar el primer despliegue

Después de integrar cambios en cada rama, confirma que el job correspondiente
terminó en `SUCCESS` y que **Delivery** muestra los tres servicios saludables.
En la VPS, revisa los contenedores por proyecto:

```bash
docker ps --filter label=com.docker.compose.project=vialtros-staging
docker ps --filter label=com.docker.compose.project=vialtros-production
docker stats --no-stream
docker system df
```

Desde una máquina fuera de la VPS, verifica frontend y Admin por HTTPS:

```bash
curl -I https://dev.vialtros.tech/
curl -I https://vialtros.tech/
curl -I https://dev.vialtros.tech/admin/login/
curl -I https://vialtros.tech/admin/login/
```

Abre ambas aplicaciones en el navegador y comprueba inicio de sesión, API,
mapas y WebSocket de tracking. Los puertos del host están ligados a loopback;
que funcionen localmente no basta para validar DNS, TLS ni el proxy público.

## Alcance pendiente antes de datos reales

Esta configuración permite el despliegue automático en los dos dominios. No
automatiza respaldos de PostgreSQL ni cero downtime. Antes de guardar datos
reales, define respaldos fuera de la VPS, prueba una restauración y confirma el
consumo con ambos entornos y Jenkins activos.
