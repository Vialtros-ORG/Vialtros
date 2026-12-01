# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. La tarea [#62](https://github.com/Vialtros-ORG/Vialtros/issues/62)
establece **Checkout** y la tarea
[#63](https://github.com/Vialtros-ORG/Vialtros/issues/63) agrega **Build**.

## Etapa actual

El pipeline usa sintaxis Declarative, solicita cualquier agente disponible con
`agent any` y ejecuta `checkout scm` dentro de `stage('Checkout')`. La opción
`skipDefaultCheckout()` evita que Jenkins haga también el checkout automático
antes de esa etapa. `checkout scm` toma el repositorio y la revisión asociados
al job, en lugar de incluir una URL o credenciales en el archivo. `Build`
construye las imágenes `vialtros-backend:<BUILD_NUMBER>` y
`vialtros-frontend:<BUILD_NUMBER>` con sus Dockerfiles. Si un `docker build`
falla, Jenkins imprime el nombre de la imagen y marca el pipeline como fallido.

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
| Branch (job Pipeline) | `*/task/63-build-jenkins-pipeline` para probar esta tarea; en Multibranch, configura el descubrimiento de ramas y Pull Requests. |
| Script Path | `Jenkinsfile` |
| Agent | Un agente Linux conectado con un executor disponible, Docker CLI y acceso al daemon. |

Para que Jenkins encuentre esta tarea, la rama `task/63-build-jenkins-pipeline`
debe estar publicada en el remoto antes de escanearla. El pipeline construye
ambas imágenes, pero no las publica en un registro.

El controlador o agente necesita Git y un plugin de SCM compatible. La
definición Declarative requiere soporte de Pipeline Declarative. Para un job
Multibranch que descubra ramas y Pull Requests de GitHub, configura también el
origen GitHub correspondiente. Jenkins debe leer primero el Jenkinsfile desde
SCM y luego ejecutar su etapa Checkout para poblar el workspace.

## Comprobar checkout y build

1. Guarda la configuración del job y ejecuta **Build Now** (o **Scan Multibranch Pipeline Now** y luego la rama).
2. Confirma que el stage view muestra `Checkout` y `Build`.
3. En la consola, confirma que ambos builds terminan y producen las imágenes con la etiqueta de la ejecución.
4. Para revisar el manejo de errores, provoca un fallo de build en una rama de prueba y confirma que Jenkins identifica la imagen y marca el pipeline como fallido.

La tarea se considera validada en Jenkins cuando ambos builds terminan con
éxito. El agente también necesita acceso de red al repositorio y a los registros
de imágenes y dependencias usados por los Dockerfiles.

## Referencias oficiales

- [Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/): sintaxis Declarative y uso de `checkout scm`.
- [Pipeline as Code](https://www.jenkins.io/doc/book/pipeline/pipeline-as-code/): Multibranch Pipeline y checkout de la revisión origen.
- [Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/): opción `skipDefaultCheckout`.
