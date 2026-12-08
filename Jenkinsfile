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
                    def backendImage = "${imagePrefix ? imagePrefix + '/' : ''}vialtros-backend:${imageTag}"
                    def frontendImage = "${imagePrefix ? imagePrefix + '/' : ''}vialtros-frontend:${imageTag}"

                    // Build, test and delivery deben compartir exactamente los mismos artefactos.
                    env.BACKEND_IMAGE = backendImage
                    env.FRONTEND_IMAGE = frontendImage

                    def buildImages = {
                        withEnv([
                            "BACKEND_IMAGE=${backendImage}",
                            "FRONTEND_IMAGE=${frontendImage}"
                        ]) {
                            sh(
                                label: 'Build backend',
                                script: 'docker build --tag "$BACKEND_IMAGE" ./backend'
                            )
                            sh(
                                label: 'Build frontend',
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
                        }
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

        stage('Test - Backend') {
            steps {
                sh '''
                    set -eu

                    rm -rf backend/test-reports
                    mkdir -p backend/test-reports
                    # El contenedor ejecuta como app y el bind mount conserva
                    # el propietario del workspace de Jenkins.
                    chmod 0777 backend/test-reports

                    docker run --rm \
                        -e DJANGO_SECRET_KEY="jenkins-${BUILD_TAG:-build-${BUILD_NUMBER}}" \
                        -e HOME=/tmp \
                        -v "$PWD/backend/test-reports:/tmp/test-reports" \
                        --entrypoint sh "$BACKEND_IMAGE" \
                        -c '
                            set -eu
                            umask 022
                            test -w /tmp/test-reports
                            python -m pip install --no-cache-dir --user unittest-xml-reporting==4.0.0

                            cat > /tmp/ci_settings.py <<"PY"
from core.settings import *

TEST_RUNNER = "xmlrunner.extra.djangotestrunner.XMLTestRunner"
TEST_OUTPUT_DIR = "/tmp/test-reports"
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
                    sh 'chmod 0755 backend/test-reports >/dev/null 2>&1 || true'
                    junit testResults: 'backend/test-reports/junit.xml', allowEmptyResults: false
                    archiveArtifacts artifacts: 'backend/test-reports/junit.xml', fingerprint: true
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
