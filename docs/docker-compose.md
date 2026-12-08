# Entorno local con Docker Compose

Docker Compose ejecuta frontend React, backend Django/Daphne y PostgreSQL en
una red local común. Ejecuta los comandos de esta guía desde la raíz del
repositorio. Esta guía usa los valores locales de `.env.example`; Jenkins
reutiliza el mismo Compose con archivos de entorno y proyectos separados en la
VPS. Consulta [Despliegue de Vialtros en la VPS](despliegue-vps.md).

## Requisitos

- Docker Desktop o Docker Engine en ejecución.
- Docker Compose v2 (`docker compose`).
- Puertos locales `3000`, `5432` y `8000` disponibles.
- Acceso a Internet para descargar imágenes y dependencias durante el primer
  build.

No es necesario instalar Python, Node.js ni PostgreSQL en el host para esta
modalidad.

## Servicios y puertos

| Servicio | Imagen / build | Puerto publicado | Función |
| --- | --- | --- | --- |
| `frontend` | `frontend/Dockerfile` · Node 20 Alpine · `vialtros-frontend:local` por defecto | `127.0.0.1:3000:3000` | Sirve la SPA en `http://localhost:3000`. |
| `backend` | `backend/Dockerfile` · Python 3.14 slim · `vialtros-backend:local` por defecto | `127.0.0.1:8000:8000` | API REST, Admin Django y WebSocket con Daphne. |
| `db` | `postgres:16-alpine` | `127.0.0.1:5432:5432` | PostgreSQL, accesible desde el host local y la red Compose. |

El backend se conecta a PostgreSQL por el nombre de servicio `db`, en el puerto
interno `5432`. El navegador se conecta al backend por `localhost:8000`, que es
el puerto publicado en el host. La API comienza en
`http://localhost:8000/api/`, la administración en
`http://localhost:8000/admin/` y las conexiones WebSocket usan
`ws://localhost:8000/ws/`.

Los tres servicios tienen healthcheck. PostgreSQL comprueba `pg_isready`, el
backend comprueba que Daphne escuche en el puerto 8000 y el frontend comprueba
que el servidor responda en el puerto 3000. El backend espera a que la base esté
saludable y el frontend espera a que el backend esté saludable. El entrypoint
del backend aplica migraciones pendientes antes de iniciar Daphne.

Compose etiqueta las imágenes locales como `vialtros-backend:local` y
`vialtros-frontend:local`. Jenkins usa etiquetas independientes `staging` y
`production`, y guarda el commit en `org.opencontainers.image.revision`.
`pull_policy: never` hace que Compose use las imágenes ya construidas por ese
pipeline. El nombre de proyecto Compose también separa los volúmenes y redes.

## Configuración

Compose lee `.env` desde la raíz del repositorio o variables del entorno del
proceso. No carga `backend/.env` ni `frontend/.env` como configuración de los
servicios.

Crea tu archivo a partir de la plantilla:

```powershell
Copy-Item .env.example .env
```

En Linux/macOS:

```bash
cp .env.example .env
```

Completa los valores de desarrollo; no publiques `.env` ni uses los valores de
ejemplo en un entorno accesible desde redes no confiables.

| Variable en `.env` | Requerida para Compose | Destino / comportamiento |
| --- | --- | --- |
| `POSTGRES_DB` | Sí | Nombre de la base; el backend la usa como `DB_NAME`. |
| `POSTGRES_USER` | Sí | Usuario de la base; el backend lo usa como `DB_USER`. |
| `POSTGRES_PASSWORD` | Sí | Contraseña de PostgreSQL y del backend. |
| `DJANGO_SECRET_KEY` | Sí | Clave secreta de Django. |
| `DJANGO_DEBUG` | Sí | Django interpreta el texto `True` como modo debug activo. |
| `DJANGO_ALLOWED_HOSTS` | Sí | Hosts de Django separados por comas. |
| `VIALTROS_DB_PORT` | No | Puerto de loopback del host para PostgreSQL; predeterminado `5432`. |
| `VIALTROS_BACKEND_PORT` | No | Puerto de loopback del host para Daphne; predeterminado `8000`. |
| `VIALTROS_FRONTEND_PORT` | No | Puerto de loopback del host para la SPA; predeterminado `3000`. |
| `FRONTEND_URL` | No | Origen de frontend para enlaces de restablecimiento; predeterminado `http://localhost:3000`. |
| `CORS_ALLOWED_ORIGINS` | No | Orígenes CORS separados por comas; predeterminado `http://localhost:3000`. |
| `DJANGO_SECURE_SSL_REDIRECT` | No | Redirección HTTPS de Django; en la VPS Nginx hace la redirección. |
| `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD` | No | Configuración SMTP para recuperación de contraseñas. |
| `TRACKING_INGEST_TOKEN` | No | Token opcional del endpoint de ingesta GPS. |
| `REDIS_URL` | No | Redis para Channels si se despliegan varias instancias; vacío usa memoria local. |
| `REACT_APP_API_URL` | No | URL de API de navegador en build; predeterminado `http://localhost:8000/api`. |
| `REACT_APP_WS_URL` | No | URL WebSocket de navegador en build; predeterminado `ws://localhost:8000/ws`. |
| `REACT_APP_GOOGLE_MAPS_API_KEY` | No | Clave de navegador de Google Maps, compilada en el frontend. |
| `REACT_APP_GOOGLE_MAPS_MAP_ID` | No | Map ID de Google Maps, compilado en el frontend. |
| `REACT_APP_GOOGLE_ROUTES_API_KEY` | No | Clave de Google Routes; el código también puede reutilizar la clave de Maps. |
| `REACT_APP_MAPBOX_TOKEN` | No | Token de navegador de Mapbox; el mapa de tracking dispone de estilo CartoDB alternativo. |

Las variables `DB_ENGINE`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`,
`DB_PORT` y `DB_SSLMODE` las configura Compose en el contenedor backend. El
backend usa PostgreSQL (`db:5432`) y `DB_SSLMODE=disable` para este entorno
local.

Los puertos publicados se enlazan a `127.0.0.1`, por lo que solo son
alcanzables desde la VPS. Nginx los usa como upstream en el despliegue; el
firewall no debe abrirlos a Internet. PostgreSQL también se comunica por la red
privada de Compose.

Las variables `REACT_APP_*` se pasan como build args y quedan integradas en los
archivos públicos del frontend. Si cambias una de estas variables, reconstruye
el frontend:

```bash
docker compose up --build -d frontend
```

No incluyas secretos privados en variables `REACT_APP_*`. Las claves de mapas
son visibles para el cliente; protégelas con restricciones de dominio y API en
Google Cloud o Mapbox.

## Levantar y operar el stack

Valida la configuración antes de iniciar los contenedores:

```bash
docker compose config --quiet
```

Construye las imágenes e inicia los servicios en segundo plano:

```bash
docker compose up --build -d
docker compose ps
```

Cuando el stack esté disponible, crea un superusuario de Django (no hay
credenciales preconfiguradas):

```bash
docker compose exec backend python manage.py createsuperuser
```

Este comando conserva `role=user`, aunque activa `is_staff` e `is_superuser`.
Para administrar Vialtros, entra en [Admin Django](http://localhost:8000/admin/),
abre la cuenta en **Users** y cambia **Información adicional → Role** a
**Admin**. Guarda los cambios e inicia sesión en el frontend; si ya tenías una
sesión abierta, sal y vuelve a entrar para actualizar el rol.

La API administrativa exige `role=admin`; ser superusuario de Django no basta.

Comandos útiles:

```bash
docker compose logs --tail=100
docker compose logs -f backend
docker compose exec backend python manage.py check
docker compose exec backend python manage.py test
docker compose exec backend python manage.py showmigrations --plan
docker compose exec db sh -lc 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose down
```

`docker compose down` detiene y elimina los contenedores, pero conserva el
volumen `postgres_data`. **`docker compose down -v` elimina también el volumen
y los datos de PostgreSQL.**

En la VPS, Compose antepone el nombre del proyecto al volumen. Por eso staging
y producción conservan bases separadas. No cambies el nombre de proyecto de un
entorno existente ni elimines su volumen durante una actualización.

## Arquitectura local

```mermaid
flowchart LR
    Browser[Navegador]
    Frontend[frontend · React · :3000]
    Backend[backend · Django / Daphne · :8000]
    DB[(db · PostgreSQL 16 · :5432)]
    Volume[(postgres_data)]

    Browser -->|HTTP| Frontend
    Browser -->|REST /api| Backend
    Browser <-->|WebSocket /ws| Backend
    Backend -->|red vialtros-network · db:5432| DB
    DB --- Volume
```

Para una vista del sistema y la opción de desarrollo sin Compose, consulta
[Arquitectura](arquitectura.md).
