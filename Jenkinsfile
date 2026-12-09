pipeline {
    agent any

    options {
        // El checkout se declara como una etapa explícita más abajo.
        skipDefaultCheckout()
    }

    environment {
        // BACKEND_IMAGE y FRONTEND_IMAGE se asignan en Build con env.X.
        // No se declaran aquí: la directiva environment tiene prioridad y
        // dejaría las variables vacías en Test y Delivery.
        COMPOSE_PROJECT_NAME = 'vialtros'
    }

    stages {
        stage('Checkout') {
            steps {
                // Usa el repositorio y la revisión configurados en el job.
                script {
                    def scmVars = checkout scm
                    // Con skipDefaultCheckout Jenkins no publica GIT_COMMIT;
                    // se toma del resultado del checkout para etiquetar las imágenes.
                    if (scmVars?.GIT_COMMIT) {
                        env.GIT_COMMIT = scmVars.GIT_COMMIT
                    }
                }
            }
        }

        stage('Build') {
            steps {
                script {
                    def sourceRevision = env.GIT_COMMIT ?: env.BUILD_NUMBER ?: 'local'
                    def imageTag = sourceRevision
                        .replaceAll('[^A-Za-z0-9_.-]', '-')
                        .take(12)
                    def registry = (env.DOCKER_REGISTRY ?: '').trim().replaceAll('/+$', '')
                    def namespace = (env.DOCKER_IMAGE_NAMESPACE ?: '').trim().replaceAll('/+$', '')
                    def imagePrefix = [registry, namespace].findAll { it }.join('/')

                    // Test, Docker Build y Delivery comparten exactamente los mismos nombres de imagen.
                    env.BACKEND_IMAGE = "${imagePrefix ? imagePrefix + '/' : ''}vialtros-backend:${imageTag}"
                    env.FRONTEND_IMAGE = "${imagePrefix ? imagePrefix + '/' : ''}vialtros-frontend:${imageTag}"
                }

                // Backend: verifica que todo el código Python compile.
                sh(
                    label: 'Build backend (compilar Python)',
                    script: '''
                        set -eu
                        docker run --rm \
                            -v "$PWD/backend:/src:ro" \
                            -e PYTHONPYCACHEPREFIX=/tmp/pycache \
                            python:3.14-slim \
                            python -m compileall -q /src
                    '''.stripIndent()
                )

                // Frontend: npm ci + npm run build (etapa "build" del Dockerfile).
                // Docker Build reutiliza estas capas desde la caché.
                sh(
                    label: 'Build frontend (npm run build)',
                    script: '''
                        set -eu
                        docker build --target build \
                            --build-arg "REACT_APP_API_URL=${REACT_APP_API_URL:-http://localhost:8000/api}" \
                            --build-arg "REACT_APP_WS_URL=${REACT_APP_WS_URL:-ws://localhost:8000/ws}" \
                            --build-arg "REACT_APP_GOOGLE_MAPS_API_KEY=${REACT_APP_GOOGLE_MAPS_API_KEY:-}" \
                            --build-arg "REACT_APP_GOOGLE_MAPS_MAP_ID=${REACT_APP_GOOGLE_MAPS_MAP_ID:-}" \
                            --build-arg "REACT_APP_GOOGLE_ROUTES_API_KEY=${REACT_APP_GOOGLE_ROUTES_API_KEY:-}" \
                            --build-arg "REACT_APP_MAPBOX_TOKEN=${REACT_APP_MAPBOX_TOKEN:-}" \
                            ./frontend
                    '''.stripIndent()
                )
            }
        }

        stage('Test - Backend') {
            steps {
                sh '''
                    set -eu

                    rm -rf backend/test-reports
                    mkdir -p backend/test-reports

                    # Corre con el mismo usuario que Jenkins para que los archivos
                    # generados en el workspace se puedan limpiar en el siguiente build.
                    docker run --rm \
                        --user "$(id -u):$(id -g)" \
                        -e HOME=/tmp \
                        -e PYTHONDONTWRITEBYTECODE=1 \
                        -e DJANGO_SECRET_KEY="jenkins-${BUILD_TAG:-build-${BUILD_NUMBER}}" \
                        -v "$PWD/backend:/app" \
                        -w /app \
                        python:3.14-slim \
                        sh -c '
                            set -eu
                            python -m pip install --quiet --no-cache-dir --user \
                                --require-hashes --only-binary=:all: -r requirements.lock
                            python -m pip install --quiet --no-cache-dir --user \
                                unittest-xml-reporting==4.0.0

                            cat > /tmp/ci_settings.py <<"PY"
from core.settings import *

TEST_RUNNER = "xmlrunner.extra.djangotestrunner.XMLTestRunner"
TEST_OUTPUT_DIR = "/app/test-reports"
TEST_OUTPUT_FILE_NAME = "junit.xml"
PY

                            PYTHONPATH="/tmp:${PYTHONPATH:-}" \
                                python manage.py test \
                                --settings=ci_settings \
                                --noinput \
                                --verbosity=2
                        '
                '''
            }

            post {
                always {
                    junit testResults: 'backend/test-reports/junit.xml', allowEmptyResults: false
                    archiveArtifacts artifacts: 'backend/test-reports/junit.xml', fingerprint: true
                }
            }
        }

        stage('SonarQube') {
            steps {
                // Análisis de calidad en SonarQube Cloud. Es informativo: si falla
                // o el Quality Gate no pasa, el build queda UNSTABLE pero continúa
                // con Docker Build y Delivery.
                catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE') {
                    withCredentials([
                        string(
                            credentialsId: (env.SONAR_CREDENTIALS_ID ?: 'sonarcloud-token').trim(),
                            variable: 'SONAR_TOKEN'
                        )
                    ]) {
                        sh(
                            label: 'SonarQube Cloud scan',
                            script: '''
                                set -eu
                                docker run --rm \
                                    --user "$(id -u):$(id -g)" \
                                    -e SONAR_TOKEN \
                                    -e SONAR_HOST_URL=https://sonarcloud.io \
                                    -e SONAR_USER_HOME=/tmp/.sonar \
                                    -v "$PWD:/usr/src" \
                                    -w /usr/src \
                                    sonarsource/sonar-scanner-cli:11 \
                                    -Dsonar.branch.name="${BRANCH_NAME:-Develop}" \
                                    -Dsonar.scanner.skipJreProvisioning=true \
                                    -Dsonar.qualitygate.wait=true \
                                    -Dsonar.qualitygate.timeout=300
                            '''.stripIndent()
                        )
                    }
                }
            }
        }

        stage('Docker Build') {
            steps {
                script {
                    def registry = (env.DOCKER_REGISTRY ?: '').trim().replaceAll('/+$', '')

                    def buildImages = {
                        sh(
                            label: 'Docker build backend',
                            script: 'docker build --tag "$BACKEND_IMAGE" ./backend'
                        )
                        sh(
                            label: 'Docker build frontend',
                            script: '''
                                docker build \
                                    --build-arg "REACT_APP_API_URL=${REACT_APP_API_URL:-http://localhost:8000/api}" \
                                    --build-arg "REACT_APP_WS_URL=${REACT_APP_WS_URL:-ws://localhost:8000/ws}" \
                                    --build-arg "REACT_APP_GOOGLE_MAPS_API_KEY=${REACT_APP_GOOGLE_MAPS_API_KEY:-}" \
                                    --build-arg "REACT_APP_GOOGLE_MAPS_MAP_ID=${REACT_APP_GOOGLE_MAPS_MAP_ID:-}" \
                                    --build-arg "REACT_APP_GOOGLE_ROUTES_API_KEY=${REACT_APP_GOOGLE_ROUTES_API_KEY:-}" \
                                    --build-arg "REACT_APP_MAPBOX_TOKEN=${REACT_APP_MAPBOX_TOKEN:-}" \
                                    --tag "$FRONTEND_IMAGE" ./frontend
                            '''.stripIndent()
                        )
                        sh(
                            label: 'Imágenes generadas',
                            script: 'docker image ls --format "{{.Repository}}:{{.Tag}}  {{.Size}}" | grep -F -e "$BACKEND_IMAGE" -e "$FRONTEND_IMAGE" || true'
                        )
                    }

                    def credentialsId = (env.DOCKER_CREDENTIALS_ID ?: '').trim()
                    if (credentialsId && registry) {
                        withCredentials([
                            usernamePassword(
                                credentialsId: credentialsId,
                                usernameVariable: 'DOCKER_USERNAME',
                                passwordVariable: 'DOCKER_PASSWORD'
                            )
                        ]) {
                            try {
                                sh(
                                    label: 'Authenticate Docker registry',
                                    script: '''
                                        set +x
                                        printf '%s' "$DOCKER_PASSWORD" | \
                                            docker login "$DOCKER_REGISTRY" \
                                            --username "$DOCKER_USERNAME" \
                                            --password-stdin
                                    '''.stripIndent()
                                )
                                buildImages()
                            } finally {
                                sh(
                                    label: 'Logout from Docker registry',
                                    script: 'docker logout "$DOCKER_REGISTRY" >/dev/null 2>&1 || true'
                                )
                            }
                        }
                    } else if (credentialsId || registry) {
                        error(
                            'Configura DOCKER_CREDENTIALS_ID y DOCKER_REGISTRY juntos ' +
                            'para autenticar el registro Docker.'
                        )
                    } else {
                        buildImages()
                    }
                }
            }
        }

        stage('Delivery') {
            when {
                expression {
                    def sourceBranch = env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''
                    sourceBranch = sourceBranch
                        .replaceFirst(/^refs\/heads\//, '')
                        .replaceFirst(/^origin\//, '')
                    sourceBranch == 'Develop'
                }
            }

            steps {
                script {
                    def envCredentialsId = (env.DEPLOY_ENV_CREDENTIALS_ID ?: '').trim()
                    if (!envCredentialsId) {
                        error(
                            'Configura DEPLOY_ENV_CREDENTIALS_ID con el ID de una credencial Jenkins ' +
                            'de tipo Secret file que contenga el .env del entorno de despliegue.'
                        )
                    }
                    if (!env.BACKEND_IMAGE?.trim() || !env.FRONTEND_IMAGE?.trim()) {
                        error('Build no dejó disponibles las imágenes backend y frontend para Delivery.')
                    }
                    def apiUrl = (env.REACT_APP_API_URL ?: '').trim().toLowerCase()
                    def wsUrl = (env.REACT_APP_WS_URL ?: '').trim().toLowerCase()
                    if (!apiUrl || !wsUrl ||
                        apiUrl.contains('localhost') || apiUrl.contains('127.0.0.1') ||
                        wsUrl.contains('localhost') || wsUrl.contains('127.0.0.1')) {
                        error(
                            'Configura REACT_APP_API_URL y REACT_APP_WS_URL en Jenkins con URL ' +
                            'accesibles para los navegadores; no pueden apuntar a localhost.'
                        )
                    }

                    withCredentials([
                        file(credentialsId: envCredentialsId, variable: 'COMPOSE_ENV_FILE')
                    ]) {
                        sh(
                            label: 'Deploy with Docker Compose',
                            script: '''
                                set -eu
                                test -s "$COMPOSE_ENV_FILE"

                                compose() {
                                    docker compose \
                                        --env-file "$COMPOSE_ENV_FILE" \
                                        --project-name "$COMPOSE_PROJECT_NAME" \
                                        "$@"
                                }

                                compose config --quiet
                                previous_backend="$(compose ps --all --quiet backend)"
                                previous_frontend="$(compose ps --all --quiet frontend)"

                                printf 'Delivery iniciado: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
                                printf 'Imágenes: backend=%s frontend=%s\n' "$BACKEND_IMAGE" "$FRONTEND_IMAGE"
                                if compose up --detach --no-build --wait --wait-timeout 180; then
                                    deployment_status=SUCCESS
                                else
                                    deployment_exit=$?
                                    deployment_status=FAILURE
                                    compose ps --all || true
                                    printf 'Delivery fallido (%s): %s\n' "$deployment_exit" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
                                    exit "$deployment_exit"
                                fi

                                current_backend="$(compose ps --all --quiet backend)"
                                current_frontend="$(compose ps --all --quiet frontend)"
                                printf 'Contenedor backend: %s -> %s\n' "${previous_backend:-sin contenedor previo}" "$current_backend"
                                printf 'Contenedor frontend: %s -> %s\n' "${previous_frontend:-sin contenedor previo}" "$current_frontend"
                                compose ps --all
                                printf 'Delivery completado (%s): %s\n' "$deployment_status" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
                            '''.stripIndent()
                        )
                    }
                }
            }
        }
    }

}
