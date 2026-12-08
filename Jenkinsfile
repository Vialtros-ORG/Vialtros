pipeline {
    agent any

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
    }

    environment {
        BACKEND_IMAGE = ''
        FRONTEND_IMAGE = ''
        COMPOSE_PROJECT_NAME = ''
        DEPLOY_ENV = ''
        DEPLOY_CREDENTIALS_ID = ''
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Configure target') {
            steps {
                script {
                    def sourceBranch = env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''
                    sourceBranch = sourceBranch.replaceFirst(/^refs\/heads\//, '')
                    sourceBranch = sourceBranch.replaceFirst(/^origin\//, '')

                    def targets = [
                        'Develop': [
                            environment: 'staging',
                            project: 'vialtros-staging',
                            credentialsId: 'vialtros-staging-env',
                            imageTag: 'staging',
                            host: 'dev.vialtros.tech',
                            dbName: 'vialtros_staging',
                            dbUser: 'vialtros_staging',
                            dbPort: '5433',
                            backendPort: '8101',
                            frontendPort: '3101'
                        ],
                        'master': [
                            environment: 'production',
                            project: 'vialtros-production',
                            credentialsId: 'vialtros-production-env',
                            imageTag: 'production',
                            host: 'vialtros.tech',
                            dbName: 'vialtros_production',
                            dbUser: 'vialtros_production',
                            dbPort: '5432',
                            backendPort: '8100',
                            frontendPort: '3100'
                        ]
                    ]

                    def target = targets[sourceBranch]
                    if (!target) {
                        error(
                            "La rama '${sourceBranch}' no despliega. " +
                            'Configura el multibranch para incluir solo Develop y master.'
                        )
                    }

                    env.DEPLOY_ENV = target.environment
                    env.COMPOSE_PROJECT_NAME = target.project
                    env.DEPLOY_CREDENTIALS_ID = target.credentialsId
                    env.BACKEND_IMAGE = "vialtros-backend:${target.imageTag}"
                    env.FRONTEND_IMAGE = "vialtros-frontend:${target.imageTag}"
                    env.EXPECTED_HOST = target.host
                    env.EXPECTED_DB_NAME = target.dbName
                    env.EXPECTED_DB_USER = target.dbUser
                    env.EXPECTED_DB_PORT = target.dbPort
                    env.EXPECTED_BACKEND_PORT = target.backendPort
                    env.EXPECTED_FRONTEND_PORT = target.frontendPort
                    env.EXPECTED_FRONTEND_URL = "https://${target.host}"
                    env.EXPECTED_API_URL = "https://${target.host}/api"
                    env.EXPECTED_WS_URL = "wss://${target.host}/ws"

                    echo "Destino configurado: ${target.environment} desde ${sourceBranch}"
                }
            }
        }

        stage('Build') {
            steps {
                withCredentials([
                    file(credentialsId: env.DEPLOY_CREDENTIALS_ID, variable: 'COMPOSE_ENV_FILE')
                ]) {
                    sh(
                        label: 'Validate environment and build images',
                        script: '''
                            set -eu
                            test -s "$COMPOSE_ENV_FILE"

                            check_env() {
                                if ! grep -Fxq "$1=$2" "$COMPOSE_ENV_FILE"; then
                                    echo "La credencial de despliegue no coincide en $1" >&2
                                    exit 1
                                fi
                            }

                            check_env DJANGO_DEBUG False
                            check_env DJANGO_ALLOWED_HOSTS "$EXPECTED_HOST"
                            check_env POSTGRES_DB "$EXPECTED_DB_NAME"
                            check_env POSTGRES_USER "$EXPECTED_DB_USER"
                            check_env VIALTROS_DB_PORT "$EXPECTED_DB_PORT"
                            check_env VIALTROS_BACKEND_PORT "$EXPECTED_BACKEND_PORT"
                            check_env VIALTROS_FRONTEND_PORT "$EXPECTED_FRONTEND_PORT"
                            check_env FRONTEND_URL "$EXPECTED_FRONTEND_URL"
                            check_env CORS_ALLOWED_ORIGINS "$EXPECTED_FRONTEND_URL"
                            check_env REACT_APP_API_URL "$EXPECTED_API_URL"
                            check_env REACT_APP_WS_URL "$EXPECTED_WS_URL"

                            if ! grep -Eq '^POSTGRES_PASSWORD=[a-fA-F0-9]{64}$' "$COMPOSE_ENV_FILE" || \
                               ! grep -Eq '^DJANGO_SECRET_KEY=.{40,}$' "$COMPOSE_ENV_FILE" || \
                               grep -Eq '^(POSTGRES_PASSWORD|DJANGO_SECRET_KEY)=(change_me|replace_with)' "$COMPOSE_ENV_FILE"; then
                                echo 'La credencial requiere una contraseña de base y una clave Django únicas y no vacías.' >&2
                                exit 1
                            fi

                            compose() {
                                docker compose \
                                    --env-file "$COMPOSE_ENV_FILE" \
                                    --project-name "$COMPOSE_PROJECT_NAME" \
                                    "$@"
                            }

                            compose config --quiet
                            compose build backend frontend
                            docker image inspect --format 'backend revision={{ index .Config.Labels "org.opencontainers.image.revision" }}' "$BACKEND_IMAGE"
                            docker image inspect --format 'frontend revision={{ index .Config.Labels "org.opencontainers.image.revision" }}' "$FRONTEND_IMAGE"
                        '''.stripIndent()
                    )
                }
            }
        }

        stage('Test - Backend') {
            steps {
                sh '''
                    set -eu

                    rm -rf backend/test-reports
                    mkdir -p backend/test-reports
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
                anyOf {
                    branch 'Develop'
                    branch 'master'
                }
            }

            steps {
                withCredentials([
                    file(credentialsId: env.DEPLOY_CREDENTIALS_ID, variable: 'COMPOSE_ENV_FILE')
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

                            printf 'Despliegue iniciado: %s (%s)\n' "$DEPLOY_ENV" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
                            printf 'Imágenes: backend=%s frontend=%s\n' "$BACKEND_IMAGE" "$FRONTEND_IMAGE"
                            if compose up --detach --no-build --remove-orphans --wait --wait-timeout 180; then
                                deployment_status=SUCCESS
                            else
                                deployment_exit=$?
                                compose ps --all || true
                                compose logs --tail=100 backend frontend db || true
                                printf 'Despliegue fallido (%s)\n' "$deployment_exit"
                                exit "$deployment_exit"
                            fi

                            current_backend="$(compose ps --all --quiet backend)"
                            current_frontend="$(compose ps --all --quiet frontend)"
                            printf 'Backend: %s -> %s\n' "${previous_backend:-sin contenedor previo}" "$current_backend"
                            printf 'Frontend: %s -> %s\n' "${previous_frontend:-sin contenedor previo}" "$current_frontend"
                            compose ps --all
                            printf 'Despliegue completado (%s): %s\n' "$deployment_status" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
                        '''.stripIndent()
                    )
                }
            }
        }
    }
}
