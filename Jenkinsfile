pipeline {
    agent any

    options {
        // El checkout se declara como una etapa explícita más abajo.
        skipDefaultCheckout()
    }

    environment {
        BACKEND_IMAGE = "vialtros-backend-jenkins:${BUILD_NUMBER}"
    }

    stages {
        stage('Checkout') {
            steps {
                // Usa el repositorio y la revisión configurados en el job.
                checkout scm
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
                                script: 'docker build --tag "$FRONTEND_IMAGE" ./frontend'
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

                    docker build -t "$BACKEND_IMAGE" ./backend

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
    }

    post {
        always {
            sh 'docker image rm "$BACKEND_IMAGE" >/dev/null 2>&1 || true'
        }
    }
}
