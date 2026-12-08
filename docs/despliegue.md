# Ejecución y despliegue

## Entorno local recomendado

La forma recomendada de levantar la aplicación completa para desarrollo es
Docker Compose. El procedimiento, variables y comandos locales están en
[Entorno local con Docker Compose](docker-compose.md); la configuración usa
puertos de loopback y el archivo `.env.example` contiene valores de desarrollo.

El mismo `docker-compose.yml` se reutiliza en la VPS mediante Jenkins con un
archivo de entorno independiente y un nombre de proyecto distinto por entorno.
No uses `.env.example` como configuración de staging o producción. La guía de
[despliegue de Vialtros en la VPS](despliegue-vps.md) cubre DNS, certificados,
Nginx, credenciales y primera ejecución.

El [diagrama de despliegue local](arquitectura.md#diagrama-de-despliegue-local)
muestra los nodos, artefactos, puertos y conexiones definidos en
`docker-compose.yml`. Publicar el frontend en Pages no despliega la API ni
PostgreSQL.

## Desarrollo manual

También se pueden ejecutar Django y React por separado:

- Backend: instala `backend/requirements.txt`, configura
  `backend/.env`, ejecuta migraciones y arranca Daphne o Django.
- Frontend: instala dependencias con `npm ci`, configura `frontend/.env` y
  ejecuta `npm start`.

Las variables y valores predeterminados están descritos en
[Variables de entorno](variables-entorno.md). SQLite se usa en el backend
manual cuando no se configura PostgreSQL.

## Workflows disponibles

| Workflow | Disparador | Alcance |
| --- | --- | --- |
| `.github/workflows/ci.yml` | Pull Request y pushes configurados | Checks de frontend/backend; no despliega. |
| `.github/workflows/deploy.yml` | Push a `master` | Publica el frontend en GitHub Pages; es independiente de la VPS. |
| `.github/workflows/deploy-apache.yml` | Ejecución manual (`workflow_dispatch`) | Flujo heredado con Apache/systemd y secretos SSH; no forma parte del despliegue Jenkins/Nginx de Vialtros. |
| `.github/workflows/backend.yml` | Workflow reutilizable (`workflow_call`) | Validación de build, checks, pruebas y arranque del contenedor backend; no publica. |

El [pipeline de Jenkins](jenkins-pipeline.md) despliega tras validar los cambios
integrados en `Develop` y `master`. El despliegue a `Develop` actualiza staging;
el de `master` actualiza producción. Los Pull Requests no se despliegan.

Los archivos `etc/apache2/` y `etc/systemd/` pertenecen al flujo heredado
`deploy-apache.yml`; no configuran la VPS actual, que usa Nginx y Docker Compose.
No los copies sobre el servidor de Jenkins.

## Antes de usar producción con datos reales

- Usa `DJANGO_DEBUG=False`, claves y contraseñas privadas independientes por
  entorno y `DJANGO_ALLOWED_HOSTS` con el dominio correspondiente.
- Confirma que los registros DNS, certificados HTTPS y WebSocket funcionan.
- Mantén `CORS_ALLOWED_ORIGINS` restringido a cada frontend.
- Define respaldos PostgreSQL fuera de la VPS y prueba restaurarlos.
- Revisa logs, uso de RAM y disco, rotación de secretos y recuperación de una
  versión anterior.

Para las validaciones automáticas del repositorio, consulta
[Checks de CI](ci-checks.md).
