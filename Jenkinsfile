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

        // Etapas previstas para tareas posteriores:
        // - Backend CI
        // - Frontend CI
        // - Docker Compose integration
        // - Quality checks
    }
}
