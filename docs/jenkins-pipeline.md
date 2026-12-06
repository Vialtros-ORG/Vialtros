# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. El agente Linux necesita Git, Docker CLI, Docker Compose v2.17 o
posterior y acceso al mismo Docker Engine donde corre la aplicación.

## Etapas

1. **Checkout** obtiene la revisión seleccionada por el job.
2. **Build** construye backend y frontend con el tag de 12 caracteres del
   commit. Si el job usa un registro, `DOCKER_REGISTRY`,
   `DOCKER_IMAGE_NAMESPACE` y `DOCKER_CREDENTIALS_ID` permiten iniciar sesión
   solo durante la construcción.
3. **Test - Backend** ejecuta `python manage.py test` sobre la imagen backend
   construida en el mismo pipeline y publica `backend/test-reports/junit.xml`.
4. **Delivery** se ejecuta automáticamente si las etapas anteriores pasan y
   la revisión pertenece a `Develop`. Ejecuta `docker compose up -d` con los
   dos tags de esa revisión, espera a que los servicios estén saludables y
   registra los IDs anteriores y actuales junto con `docker compose ps` en la
   consola del build.

Si Build o Test falla, Jenkins no llega a Delivery. Las ramas de tarea y los
Pull Requests no despliegan la aplicación.

## Configuración necesaria en Jenkins

Configura una sola vez, antes de habilitar Delivery:

| Configuración | Valor |
| --- | --- |
| `DEPLOY_ENV_CREDENTIALS_ID` | ID de una credencial Jenkins **Secret file** que contenga el `.env` del entorno destino. Compose la usa para interpolar variables; Jenkins no imprime su contenido. |
| `REACT_APP_API_URL` | URL pública de la API, compilada en el frontend (por ejemplo, `https://api.vialtros.tech/api`). |
| `REACT_APP_WS_URL` | URL pública `ws://` o `wss://` del WebSocket, compilada en el frontend. |
| `REACT_APP_GOOGLE_MAPS_API_KEY`, `REACT_APP_GOOGLE_MAPS_MAP_ID`, `REACT_APP_GOOGLE_ROUTES_API_KEY`, `REACT_APP_MAPBOX_TOKEN` | Opcionales; se compilan en el frontend y deben tener restricciones de dominio/API en el proveedor. |
| Docker Engine | Debe ser el daemon del host donde corre Vialtros, con permiso para reemplazar sus contenedores. |
| Docker Compose | Plugin v2.17.0 o posterior, incluido en el agente que ejecuta el pipeline. |
| Rama del job | `Develop`, o un Multibranch Pipeline que descubra `Develop`. |

El nombre de proyecto Compose está fijado en `vialtros` para reutilizar los
contenedores y el volumen de PostgreSQL del despliegue existente. Antes de la
primera ejecución, confirma que coincide con el proyecto actual, por ejemplo
con:

```sh
docker inspect vialtros-postgres --format '{{ index .Config.Labels "com.docker.compose.project" }}'
```

No cambies el nombre del proyecto ni uses `docker compose down -v`: el volumen
contiene la base de datos.

La credencial Secret file debe tener las variables de despliegue reales, como
las credenciales de PostgreSQL, `DJANGO_SECRET_KEY`, hosts y orígenes. No
guardes el `.env` en Git ni imprimas `docker compose config` sin `--quiet` en el
log de Jenkins. Mantén `REACT_APP_API_URL` y `REACT_APP_WS_URL` coherentes con
`REACT_APP_API_URL` y `REACT_APP_WS_URL` del `.env`: esos valores se compilan
en el bundle del frontend durante Build y no se pueden cambiar al ejecutar
Compose.

## Reemplazo y disponibilidad

`docker-compose.yml` asigna los tags creados en Build a los servicios, evita
descargas con `pull_policy: never` y define healthchecks para PostgreSQL,
backend y frontend. Compose conserva el volumen nombrado de PostgreSQL y
recrea los servicios cuya imagen cambió. `--wait --wait-timeout 180` limita la
espera y hace fallar el build si backend o frontend no quedan saludables; la
consola muestra el estado final y los IDs de contenedor.

Con una sola instancia por servicio y puertos publicados, Compose puede causar
una interrupción breve mientras sustituye cada contenedor. Esta estrategia no
garantiza cero downtime; eso requeriría instancias paralelas y un proxy o
balanceador que cambie el tráfico tras validar la versión nueva.

El pipeline conserva las imágenes con tags de commit para que la versión
anterior siga disponible para una recuperación manual. Define una política de
retención antes de que el almacenamiento del VPS se agote; no se ejecuta un
`docker image prune` global sobre el daemon compartido.

## Validar la ejecución

En Jenkins, el stage view debe mostrar `Checkout`, `Build`, `Test - Backend` y
`Delivery` para una ejecución de `Develop`. La consola de `Delivery` debe
mostrar los tags, IDs anterior y actual, `docker compose ps` con los tres
servicios saludables y el mensaje `Delivery completado`. Para una rama de
tarea, `Delivery` debe aparecer como omitido.

El job necesita acceso de red al repositorio y a los registros de dependencias
usados durante los builds. Para la sintaxis declarativa de Jenkins, consulta
[Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/) y
[Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/).
