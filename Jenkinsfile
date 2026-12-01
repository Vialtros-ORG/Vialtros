pipeline {
    agent any

    options {
        // El checkout se declara como una etapa explícita más abajo.
        skipDefaultCheckout()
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
                    def imageTag = "${env.BUILD_NUMBER}"

                    sh(label: 'Build backend', script: """
                        if ! docker build --tag vialtros-backend:${imageTag} ./backend; then
                            echo 'ERROR: falló el build de la imagen Docker del backend.'
                            exit 1
                        fi
                    """)

                    sh(label: 'Build frontend', script: """
                        if ! docker build --tag vialtros-frontend:${imageTag} ./frontend; then
                            echo 'ERROR: falló el build de la imagen Docker del frontend.'
                            exit 1
                        fi
                    """)
                }
            }
        }
    }
}
