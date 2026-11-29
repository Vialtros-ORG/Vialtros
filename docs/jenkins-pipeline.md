# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. La tarea [#62](https://github.com/Vialtros-ORG/Vialtros/issues/62)
establece la etapa inicial **Checkout**; las etapas de build, pruebas e
integración quedan para tareas posteriores.

## Etapa actual

El pipeline usa sintaxis Declarative, solicita cualquier agente disponible con
`agent any` y ejecuta `checkout scm` dentro de `stage('Checkout')`. La opción
`skipDefaultCheckout()` evita que Jenkins haga también el checkout automático
antes de esa etapa. `checkout scm` toma el repositorio y la revisión asociados
al job, en lugar de incluir una URL o credenciales en el archivo.

Las futuras etapas están enumeradas como comentarios en el Jenkinsfile y aún no
ejecutan comandos:

1. Backend CI.
2. Frontend CI.
3. Integración con Docker Compose.
4. Checks de calidad.

La lista sigue las áreas que ya valida el [workflow de CI de GitHub Actions](ci-checks.md),
pero esta tarea no las migra ni las duplica en Jenkins.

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
| Branch (job Pipeline) | `*/task/62-jenkinsfile-base-checkout` para probar esta tarea; en Multibranch, configura el descubrimiento de ramas y Pull Requests. |
| Script Path | `Jenkinsfile` |
| Agent | Un agente conectado con un executor disponible. |

Para que Jenkins encuentre esta tarea, la rama `task/62-jenkinsfile-base-checkout`
debe estar publicada en el remoto antes de escanearla. El trabajo local de esta
tarea permanece en esa rama; el pipeline no requiere ejecutar ni editar
`Develop`.

El controlador o agente necesita Git y un plugin de SCM compatible. La
definición Declarative requiere soporte de Pipeline Declarative. Para un job
Multibranch que descubra ramas y Pull Requests de GitHub, configura también el
origen GitHub correspondiente. Jenkins debe leer primero el Jenkinsfile desde
SCM y luego ejecutar su etapa Checkout para poblar el workspace.

## Comprobar el checkout

1. Guarda la configuración del job y ejecuta **Build Now** (o **Scan Multibranch Pipeline Now** y luego la rama).
2. Confirma que el stage view muestra `Checkout`.
3. En la consola, confirma que el checkout termina sin errores y muestra la revisión descargada.
4. Comprueba en el workspace que aparecen archivos como `README.md`, `docker-compose.yml` y `backend/`.

La tarea se considera validada en Jenkins cuando el pipeline termina ese stage
con éxito y el workspace contiene el código del repositorio. La instancia debe
tener acceso de red al repositorio y permisos de lectura si es privado.

## Referencias oficiales

- [Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/): sintaxis Declarative y uso de `checkout scm`.
- [Pipeline as Code](https://www.jenkins.io/doc/book/pipeline/pipeline-as-code/): Multibranch Pipeline y checkout de la revisión origen.
- [Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/): opción `skipDefaultCheckout`.
