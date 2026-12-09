# Manual técnico del flujo CI/CD

Este manual explica cómo Vialtros pasa de un `push` en GitHub a una aplicación
desplegada con Docker Compose, sin intervención manual. Cubre la arquitectura,
las cinco etapas del pipeline, la configuración del servidor Jenkins y los pasos
para reproducir todo desde cero.

Documentos de detalle:

- [Pipeline de Jenkins](jenkins-pipeline.md): referencia del `Jenkinsfile`.
- [Servidor cloud para Jenkins](jenkins-servidor-cloud.md): aprovisionamiento y red.
- [Docker Compose](docker-compose.md) y [Variables de entorno](variables-entorno.md).

## Arquitectura

```mermaid
flowchart LR
    Dev[Integrante del equipo] -->|git push / merge de PR| GH[GitHub<br/>Vialtros-ORG/Vialtros]
    GH -->|Webhook HTTP POST<br/>evento push| NGINX

    subgraph VM[Servidor cloud · AWS EC2 · Ubuntu 24.04]
        NGINX[Nginx :80<br/>solo /multibranch-webhook-trigger/]
        NGINX --> JENKINS[Jenkins en contenedor<br/>127.0.0.1:8080]
        JENKINS -->|docker.sock| ENGINE[Docker Engine del host]
        ENGINE --> COMPOSE

        subgraph COMPOSE[Docker Compose · proyecto vialtros]
            FE[frontend :3000]
            BE[backend :8000]
            DB[(PostgreSQL<br/>volumen postgres_data)]
            FE --> BE --> DB
        end
    end

    JENKINS -->|git clone| GH
    User[Usuario / profesor] -->|HTTP :3000 y :8000| COMPOSE
    Admin[Administrador] -->|túnel SSH :22| JENKINS
```

| Componente | Función en el flujo |
| --- | --- |
| GitHub | Guarda el código y el `Jenkinsfile`; envía el webhook en cada `push`. |
| Webhook | Avisa a Jenkins que hubo un cambio (`/multibranch-webhook-trigger/invoke?token=…`). |
| Nginx | Publica en el puerto 80 únicamente la ruta del webhook; el resto responde 404. |
| Jenkins | Ejecuta el pipeline definido en el `Jenkinsfile` de la rama. |
| Docker | Compila, prueba y construye las imágenes; Jenkins usa el daemon del host. |
| Docker Compose | Reemplaza los contenedores `backend` y `frontend` y conserva la base de datos. |

La interfaz de Jenkins no está publicada en Internet: solo escucha en
`127.0.0.1:8080` y se abre con un túnel SSH.

## Etapas del pipeline

```mermaid
flowchart LR
    A[1. Checkout] --> B[2. Build] --> C[3. Test - Backend] --> S[SonarQube<br/>informativa] --> D[4. Docker Build] --> E[5. Delivery]
```

| Etapa | Qué hace | Resultado |
| --- | --- | --- |
| Checkout | `checkout scm` de la rama que disparó el build; guarda `GIT_COMMIT`. | Código fuente en el workspace. |
| Build | `python -m compileall` del backend y `npm ci && npm run build` del frontend. | Aplicación compilada; falla si hay errores de sintaxis o de build. |
| Test - Backend | Instala `requirements.lock` en `python:3.14-slim` y corre `python manage.py test`. | 30 pruebas y reporte `backend/test-reports/junit.xml`. |
| SonarQube (extra) | `sonar-scanner` en contenedor contra SonarQube Cloud; espera el Quality Gate. | Análisis de calidad; si falla, el build queda `UNSTABLE` pero continúa. |
| Docker Build | `docker build` de backend y frontend con tag del commit (12 caracteres). | Imágenes `vialtros-backend:<commit>` y `vialtros-frontend:<commit>`. |
| Delivery | Solo en `Develop`: `docker compose up --detach --no-build --wait`. | Aplicación actualizada y servicios saludables. |

Si cualquier etapa falla, las siguientes se omiten y la aplicación desplegada
no cambia. Las ramas de tarea y los Pull Requests no ejecutan Delivery.

## Qué está versionado y qué se configura a mano

| Versionado en el repositorio | Configurado en el servidor (no está en Git) |
| --- | --- |
| `Jenkinsfile` (las 5 etapas) | Usuarios de Jenkins y sus permisos |
| `docker-compose.yml`, Dockerfiles | Credencial *Secret file* `vialtros-env` con el `.env` de despliegue |
| `sonar-project.properties` | Credencial *Secret text* `sonarcloud-token` |
| `infra/jenkins/` (Dockerfile, compose y script de instalación) | Variables globales de Jenkins |
| Esta documentación | Job Multibranch `vialtros` y su token de webhook |
| | Webhook en GitHub y sitio de Nginx |
| | Reglas de firewall (security group) |

Los secretos nunca se guardan en el repositorio ni en el `Jenkinsfile`.

## Reproducir el entorno desde cero

### 1. Servidor

Ubuntu 24.04 (amd64 o arm64) con al menos 4 GB de RAM y 30 GB de disco.
Reglas de entrada:

| Puerto | Origen | Uso |
| --- | --- | --- |
| 22 | IP de los administradores (o 0.0.0.0/0 temporalmente) | SSH y túnel a Jenkins |
| 80 | 0.0.0.0/0 | Webhook de GitHub vía Nginx |
| 3000 | 0.0.0.0/0 | Frontend |
| 8000 | 0.0.0.0/0 | API y WebSocket |

No publiques 8080 (Jenkins) ni 5432 (PostgreSQL).

### 2. Docker, Compose y Jenkins

En el servidor:

```bash
# Swap recomendada con 4 GB de RAM
sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile
sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

git clone -b Develop https://github.com/Vialtros-ORG/Vialtros.git
cd Vialtros
sudo ./infra/jenkins/bootstrap-ubuntu.sh
sudo cat /var/jenkins_home/secrets/initialAdminPassword
```

Desde el equipo del administrador, abre el túnel y entra a
`http://localhost:8080`:

```bash
ssh -i <llave>.pem -L 8080:127.0.0.1:8080 ubuntu@<IP_PUBLICA>
```

Completa el asistente con **Install suggested plugins** y crea el usuario
administrador.

### 3. Plugins

Además de los sugeridos: **Docker Pipeline**, **Pipeline: Stage View** y
**Multibranch Scan Webhook Trigger**.

### 4. Usuarios

En **Administrar Jenkins → Users** crea un usuario por integrante. No compartan
la cuenta del administrador inicial.

### 5. Credencial del entorno de despliegue

Crea el archivo en el servidor (no en Windows, para evitar saltos de línea
CRLF) y descárgalo con `scp`:

```dotenv
POSTGRES_DB=vialtros
POSTGRES_USER=vialtros
POSTGRES_PASSWORD=<aleatoria: openssl rand -base64 36 | tr -d '/+='>
DJANGO_SECRET_KEY=<aleatoria>
DJANGO_DEBUG=True
DJANGO_ALLOWED_HOSTS=<IP_PUBLICA>,localhost,127.0.0.1,backend
CORS_ALLOWED_ORIGINS=http://<IP_PUBLICA>:3000
FRONTEND_URL=http://<IP_PUBLICA>:3000
REACT_APP_API_URL=http://<IP_PUBLICA>:8000/api
REACT_APP_WS_URL=ws://<IP_PUBLICA>:8000/ws
```

`DJANGO_DEBUG=True` se usa porque el despliegue no tiene HTTPS; con `False`
Django exige cookies seguras. Súbelo en **Credentials → System → Global
credentials → Add Credentials** como *Secret file* con ID `vialtros-env` y
borra la copia del servidor.

Para la etapa SonarQube, genera un token en SonarQube Cloud (**My Account →
Security**) y guárdalo en **Credentials** como *Secret text* con ID
`sonarcloud-token`. La organización (`vialtros-org`) y el proyecto
(`Vialtros-ORG_Vialtros`) se leen de `sonar-project.properties`; en SonarQube
Cloud debe estar desactivado **Automatic Analysis**.

### 6. Variables globales

**Administrar Jenkins → System → Global properties → Environment variables**:

| Variable | Valor |
| --- | --- |
| `DEPLOY_ENV_CREDENTIALS_ID` | `vialtros-env` |
| `REACT_APP_API_URL` | `http://<IP_PUBLICA>:8000/api` |
| `REACT_APP_WS_URL` | `ws://<IP_PUBLICA>:8000/ws` |

### 7. Job del pipeline

1. **Nueva Tarea** → `vialtros` → **Multibranch Pipeline**.
2. **Branch Sources → Git**: `https://github.com/Vialtros-ORG/Vialtros.git`,
   sin credenciales (repositorio público).
3. **Behaviours → Filter by name (with wildcards)**: incluir `Develop`.
4. **Build Configuration**: *by Jenkinsfile*, ruta `Jenkinsfile`.
5. **Scan Multibranch Pipeline Triggers → Scan by webhook**, con un token
   generado con `openssl rand -hex 16`.

Se usa Multibranch porque Delivery depende de que Jenkins exponga el nombre de
la rama (`BRANCH_NAME`).

### 8. Nginx y webhook

```bash
sudo apt-get install -y nginx
sudo tee /etc/nginx/sites-available/jenkins-webhook >/dev/null <<'EOF'
server {
    listen 80 default_server;
    server_name _;
    location /multibranch-webhook-trigger/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
    location / { return 404; }
}
EOF
sudo rm -f /etc/nginx/sites-enabled/default
sudo ln -sf /etc/nginx/sites-available/jenkins-webhook /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```

En GitHub: **Settings → Webhooks → Add webhook**, Payload URL
`http://<IP_PUBLICA>/multibranch-webhook-trigger/invoke?token=<TOKEN>`,
`application/json`, evento *push*. La entrega `ping` debe responder 200.

### 9. Usuario administrador de la aplicación

Después del primer Delivery, la base de datos está vacía:

```bash
sudo docker exec -it vialtros-backend python manage.py createsuperuser
sudo docker exec -it vialtros-backend python manage.py shell -c \
  "from django.contrib.auth import get_user_model as G; u=G().objects.get(username__iexact='<usuario>'); u.role='admin'; u.save(); print(u.username, u.role)"
```

El usuario queda en el volumen `postgres_data` y sobrevive a los siguientes
despliegues. No uses el comando `create_admin` en un servidor público: crea
credenciales fijas conocidas.

## Verificación de extremo a extremo

1. Fusiona un PR en `Develop` (o haz `push`).
2. En GitHub, **Recent Deliveries** muestra el `push` con respuesta 200.
3. En Jenkins aparece un build nuevo de `vialtros » Develop` sin pulsar nada.
4. El Stage View muestra las 6 etapas en verde (5 obligatorias más SonarQube) y la tendencia de pruebas, 30 aprobadas.
5. La consola de Delivery termina con `Delivery completado (SUCCESS)`.
6. `http://<IP_PUBLICA>:3000` muestra la versión nueva.

## Evidencias

Las capturas están en `docs/assets/evidencias/` y no muestran IP, tokens ni
contraseñas.

| Evidencia | Entregable | Captura |
| --- | --- | --- |
| Dashboard de Jenkins y usuarios creados | E8 | Pendiente |
| Stage View con las 5 etapas en verde | E9, E12 | [Build #3](assets/evidencias/e09-stage-view-build3.png) |
| `Jenkinsfile` en el repositorio | E10 | [`Jenkinsfile`](../Jenkinsfile) |
| Webhook de GitHub configurado y respondiendo | E11 | [Recent Deliveries](assets/evidencias/e11-webhook-github.png) |
| Resultados de pruebas JUnit (30 pruebas) | E13 | Gráfica de tendencia en las capturas E9 y E14 |
| Pipeline completo con SonarQube, disparado por el webhook | E14 | [Build #7](assets/evidencias/e14-stage-view-build7-sonarqube.png) |
| Consola de Delivery y contenedores saludables | E15 | [Consola build #3](assets/evidencias/e15-consola-delivery-build3.png) |
| Este manual | E16 | Este documento |

### E9 y E12: Stage View del build #3

El build #3 lo lanzó el webhook al fusionar el PR #83. Las 5 etapas
(Checkout, Build, Test - Backend, Docker Build y Delivery) terminaron en verde,
y la gráfica muestra las 30 pruebas aprobadas.

![Stage View del build #3 con las 5 etapas en verde](assets/evidencias/e09-stage-view-build3.png)

### E11: Webhook de GitHub

Webhook del repositorio apuntando a
`http://<IP_PUBLICA>/multibranch-webhook-trigger/invoke?token=...`, con la
entrega de prueba (`ping`) respondida con éxito. Los builds #3 y #7 se
dispararon solos al fusionar en `Develop`.

![Recent Deliveries del webhook en GitHub](assets/evidencias/e11-webhook-github.png)

### E14: Pipeline completo con SonarQube (build #7)

El build #7 se disparó con el webhook al fusionar el PR #88 y pasó las 6 etapas.
En el historial se ven los builds #5 y #6 en amarillo (`UNSTABLE`) por el error
de Java 17 en SonarQube, que se corrigió en el PR #88 (ver *Problemas conocidos*).

![Stage View del build #7 con las 6 etapas en verde](assets/evidencias/e14-stage-view-build7-sonarqube.png)

### E15: Consola de Delivery

Final de la consola del build #3: `docker compose up --wait` recrea backend y
frontend con las imágenes del commit, los tres contenedores quedan `healthy` y
el pipeline termina con `Delivery completado (SUCCESS)` y `Finished: SUCCESS`.

![Consola de la etapa Delivery del build #3](assets/evidencias/e15-consola-delivery-build3.png)

## Problemas conocidos y solución

| Síntoma | Causa | Solución |
| --- | --- | --- |
| `BACKEND_IMAGE: parameter not set` en Test | Variables declaradas vacías en `environment {}` | Corregido en el PR #82: se asignan solo con `env.X` en Build. |
| Delivery aparece omitido (*skipped*) | Job tipo Pipeline sin `BRANCH_NAME` | Usar Multibranch filtrado a `Develop`. |
| Delivery falla por URL con `localhost` | Faltan `REACT_APP_API_URL`/`REACT_APP_WS_URL` globales | Definirlas en el paso 6. |
| La app carga pero el login falla | Puerto 8000 cerrado o base de datos vacía | Abrir 8000 y crear el usuario (paso 9). |
| El webhook no dispara Jenkins | Token distinto o Nginx sin recargar | Comparar el token del job y de GitHub; `sudo nginx -t`. |
| Sin acceso a Jenkins desde la red de la universidad | Puerto 22 bloqueado por la red | Usar otra red (por ejemplo, datos móviles) para el túnel. |
| Etapa SonarQube `UNSTABLE` con `Java 17 is not supported` | La imagen `sonar-scanner-cli:11` trae Java 17 y SonarQube Cloud exige Java 21 | Corregido en el PR #88: el scanner descarga el JRE soportado (la etapa tarda unos minutos más). |
