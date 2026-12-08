# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. El pipeline realiza el checkout del repositorio y construye las
imágenes Docker del backend y del frontend.
El aprovisionamiento y acceso seguro del controlador están en la guía del
[servidor cloud para Jenkins](jenkins-servidor-cloud.md).

## Etapas actuales

El pipeline usa sintaxis Declarative, solicita cualquier agente disponible con
`agent any` y ejecuta `checkout scm` dentro de `stage('Checkout')`. La opción
`skipDefaultCheckout()` evita que Jenkins haga también el checkout automático
antes de esa etapa. `checkout scm` toma el repositorio y la revisión asociados
al job, en lugar de incluir una URL o credenciales en el archivo. `Build`
construye las imágenes `vialtros-backend:<tag>` y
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

Después del checkout, la etapa **Test - Backend**:

1. Construye la imagen `backend`.
2. Instala `unittest-xml-reporting` dentro del contenedor de pruebas.
3. Ejecuta toda la suite con `python manage.py test`.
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
| Branch (job Pipeline) | `*/feat/automatización-docker` para probar esta tarea; en Multibranch, configura el descubrimiento de ramas y Pull Requests. |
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

Para que Jenkins encuentre esta tarea, la rama debe estar publicada en el
remoto antes de escanearla. El pipeline construye ambas imágenes, pero no las
publica en un registro.

La tarea se considera validada en Jenkins cuando el checkout y la etapa de
pruebas terminan con éxito, el reporte aparece en **Test Result** y el artefacto
queda disponible. La instancia debe tener acceso de red al repositorio y
permisos de lectura si es privado.

## Comprobar checkout y build

1. Guarda la configuración del job y ejecuta **Build Now** (o **Scan Multibranch Pipeline Now** y luego la rama).
2. Confirma que el stage view muestra `Checkout` y `Build`.
3. En la consola, confirma que ambos builds terminan y producen las imágenes con el tag del commit.
4. Si configuraste el registro, confirma que el login aparece enmascarado y que el logout se ejecuta al terminar.
5. Para revisar el manejo de errores, provoca un fallo de build en una rama de prueba y confirma que Jenkins marca el pipeline como fallido.

La tarea se considera validada en Jenkins cuando ambos builds terminan con
éxito. El agente también necesita acceso de red al repositorio y a los registros
de imágenes y dependencias usados por los Dockerfiles.

## Referencias oficiales

- [Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/): sintaxis Declarative y uso de `checkout scm`.
- [Pipeline as Code](https://www.jenkins.io/doc/book/pipeline/pipeline-as-code/): Multibranch Pipeline y checkout de la revisión origen.
- [Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/): opción `skipDefaultCheckout`.
