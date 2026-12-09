# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. El agente Linux necesita Git, Docker CLI, Docker Compose v2.17 o
posterior y acceso al mismo Docker Engine donde corre la aplicación.
El aprovisionamiento y acceso seguro del controlador están en la guía del
[servidor cloud para Jenkins](jenkins-servidor-cloud.md).

## Etapas actuales

El pipeline usa sintaxis Declarative, solicita cualquier agente disponible con
`agent any` y ejecuta `checkout scm` dentro de `stage('Checkout')`. La opción
`skipDefaultCheckout()` evita que Jenkins haga también el checkout automático
antes de esa etapa. `checkout scm` toma el repositorio y la revisión asociados
al job, en lugar de incluir una URL o credenciales en el archivo. `Docker
Build` construye las imágenes `vialtros-backend:<tag>` y
`vialtros-frontend:<tag>` con sus Dockerfiles. El tag usa los primeros 12
caracteres de `GIT_COMMIT` y usa `BUILD_NUMBER` como respaldo cuando el job no
expone la revisión. Así, una revisión siempre produce el mismo tag.

El registro y el namespace se leen de `DOCKER_REGISTRY` y
`DOCKER_IMAGE_NAMESPACE`, variables configuradas en el job de Jenkins. Si
también se define `DOCKER_CREDENTIALS_ID`, el pipeline obtiene la credencial
Username/Password desde Jenkins, inicia sesión solo durante el build y cierra
la sesión en un bloque `finally`. Los valores sensibles nunca están escritos
en el Jenkinsfile. Si no se configuran esas variables, las imágenes se crean
con nombres locales (`vialtros-backend:<tag>` y `vialtros-frontend:<tag>`).

Si solo se configura una de las variables de autenticación, el pipeline falla
con un mensaje de configuración antes de construir. Si un `docker build`
falla, Jenkins conserva el código de salida y marca el pipeline como fallido.

Después de Build, la etapa **Test - Backend**:

1. Monta `backend/` en un contenedor `python:3.14-slim` con el mismo usuario
   que Jenkins.
2. Instala `requirements.lock` y `unittest-xml-reporting`.
3. Ejecuta toda la suite con `python manage.py test` (30 pruebas).
4. Genera `backend/test-reports/junit.xml`.
5. Publica el XML con el plugin JUnit y lo conserva como artefacto del build.

El comando de pruebas conserva el código de salida de Django. Si una prueba
falla, la etapa falla y Jenkins detiene el pipeline. La validación sigue el
mismo comando de backend que usa el [workflow de CI de GitHub Actions](ci-checks.md).
El agente necesita Git, Docker CLI y acceso a un daemon Docker. Python, Node y
las dependencias se instalan dentro de las imágenes durante el build.

## Configurar el job

Se recomienda **Multibranch Pipeline** para que Jenkins detecte ramas y use el
Jenkinsfile de cada una. Para probar solo una rama también se puede crear un
job **Pipeline** con definición **Pipeline script from SCM**.

Configura estos valores en Jenkins:

| Campo | Valor |
| --- | --- |
| SCM | Git |
| Repository URL | `https://github.com/Vialtros-ORG/Vialtros.git` |
| Credentials | Ninguna si el repositorio es público; para uno privado, selecciona una credencial creada en Jenkins. |
| Branch (job Pipeline) | `*/Develop`. En Multibranch, agrega el filtro por nombre `Develop`; Delivery depende de que Jenkins reconozca el nombre de la rama. |
| Script Path | `Jenkinsfile` |
| Agent | Un agente Linux/Unix conectado con un executor disponible, Git, Docker CLI y acceso al Docker Engine. |

Para que Jenkins encuentre una rama, debe estar publicada en el remoto antes de
escanearla. El job usa la revisión seleccionada por Jenkins y no requiere
editar `Develop`.
El pipeline construye ambas imágenes, pero no las publica en un registro.

Para autenticación contra un registro, define en la configuración del job:

| Variable | Valor |
| --- | --- |
| `DOCKER_REGISTRY` | Host del registro, por ejemplo `docker.io` |
| `DOCKER_IMAGE_NAMESPACE` | Namespace o usuario que prefija las imágenes; puede quedar vacío para builds locales |
| `DOCKER_CREDENTIALS_ID` | ID de una credencial Jenkins de tipo Username with password |

Las dos primeras variables son opcionales. `DOCKER_CREDENTIALS_ID` solo se usa
cuando también existe `DOCKER_REGISTRY`; nunca se incluye la contraseña en el
repositorio ni en los argumentos del comando `docker build`.

## Etapas

1. **Checkout** obtiene la revisión seleccionada por el job y toma su
   `GIT_COMMIT` para etiquetar las imágenes.
2. **Build** construye la aplicación: compila todo el código Python del
   backend (`python -m compileall`) y ejecuta `npm ci` y `npm run build` del
   frontend mediante la etapa `build` de su Dockerfile.
3. **Test - Backend** instala `requirements.lock` en un contenedor
   `python:3.14-slim`, ejecuta `python manage.py test` y publica
   `backend/test-reports/junit.xml` con el plugin JUnit.
4. **SonarQube** analiza el repositorio en SonarQube Cloud con la imagen
   `sonarsource/sonar-scanner-cli:11` y espera el Quality Gate. Usa la
   credencial Secret text `sonarcloud-token` (o la que indique
   `SONAR_CREDENTIALS_ID`). Es informativa: si falla, el build queda
   `UNSTABLE` y continúa.
5. **Docker Build** construye las imágenes `vialtros-backend:<tag>` y
   `vialtros-frontend:<tag>` con el tag de 12 caracteres del commit. El
   frontend reutiliza desde la caché las capas compiladas en Build. Si el job
   usa un registro, `DOCKER_REGISTRY`, `DOCKER_IMAGE_NAMESPACE` y
   `DOCKER_CREDENTIALS_ID` permiten iniciar sesión solo durante esta etapa.
6. **Delivery** se ejecuta automáticamente si las etapas anteriores pasan y
   la revisión pertenece a `Develop`. Ejecuta `docker compose up -d` con los
   dos tags de esa revisión, espera a que los servicios estén saludables y
   registra los IDs anteriores y actuales junto con `docker compose ps` en la
   consola del build.

Si Build, Test o Docker Build fallan, Jenkins no llega a Delivery. Las ramas
de tarea y los Pull Requests no despliegan la aplicación.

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

En Jenkins, el stage view debe mostrar `Checkout`, `Build`, `Test - Backend`,
`SonarQube`, `Docker Build` y `Delivery` para una ejecución de `Develop`. La consola de `Delivery` debe
mostrar los tags, IDs anterior y actual, `docker compose ps` con los tres
servicios saludables y el mensaje `Delivery completado`. Para una rama de
tarea, `Delivery` debe aparecer como omitido.

El job necesita acceso de red al repositorio y a los registros de dependencias
usados durante los builds. Para la sintaxis declarativa de Jenkins, consulta
[Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/) y
[Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/).
