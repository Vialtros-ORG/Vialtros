# Pipeline de Jenkins

El archivo [`Jenkinsfile`](../Jenkinsfile) define el pipeline de Vialtros como
código. El pipeline realiza el checkout del repositorio y ejecuta las pruebas
del backend dentro de la imagen Docker del proyecto.
código. La tarea [#62](https://github.com/Vialtros-ORG/Vialtros/issues/62)
establece **Checkout** y la tarea
[#63](https://github.com/Vialtros-ORG/Vialtros/issues/63) agrega **Build**.

## Etapas actuales

El pipeline usa sintaxis Declarative, solicita cualquier agente disponible con
`agent any` y ejecuta `checkout scm` dentro de `stage('Checkout')`. La opción
`skipDefaultCheckout()` evita que Jenkins haga también el checkout automático
antes de esa etapa. `checkout scm` toma el repositorio y la revisión asociados
al job, en lugar de incluir una URL o credenciales en el archivo. `Build`
construye las imágenes `vialtros-backend:<BUILD_NUMBER>` y
`vialtros-frontend:<BUILD_NUMBER>` con sus Dockerfiles. Si un `docker build`
falla, Jenkins imprime el nombre de la imagen y marca el pipeline como fallido.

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
| Branch (job Pipeline) | `*/Develop` para probar la rama de integración; en Multibranch, configura el descubrimiento de ramas y Pull Requests. |
| Script Path | `Jenkinsfile` |
| Agent | Un agente Linux/Unix conectado con un executor disponible, Git, Docker CLI y acceso al Docker Engine. |

Para que Jenkins encuentre una rama, debe estar publicada en el remoto antes de
escanearla. El job usa la revisión seleccionada por Jenkins y no requiere
editar `Develop`.
| Branch (job Pipeline) | `*/task/63-build-jenkins-pipeline` para probar esta tarea; en Multibranch, configura el descubrimiento de ramas y Pull Requests. |
| Script Path | `Jenkinsfile` |
| Agent | Un agente Linux conectado con un executor disponible, Docker CLI y acceso al daemon. |

Para que Jenkins encuentre esta tarea, la rama `task/63-build-jenkins-pipeline`
debe estar publicada en el remoto antes de escanearla. El pipeline construye
ambas imágenes, pero no las publica en un registro.

El agente que ejecuta esta etapa debe ser Linux/Unix porque el Jenkinsfile usa
`sh`, rutas `/tmp` y un bind mount. También necesita Git, Docker CLI, acceso
al Docker Engine y un plugin de SCM compatible. La definición Declarative requiere
soporte de Pipeline Declarative y el plugin JUnit debe estar disponible para
publicar `backend/test-reports/junit.xml`. Para un job Multibranch que descubra
ramas y Pull Requests de GitHub, configura también el origen GitHub
correspondiente. Jenkins debe leer primero el Jenkinsfile desde SCM y luego
ejecutar su etapa Checkout para poblar el workspace.

## Comprobar el pipeline

1. Guarda la configuración del job y ejecuta **Build Now** (o **Scan Multibranch Pipeline Now** y luego la rama).
2. Confirma que el stage view muestra `Checkout` y `Test - Backend`.
3. En la consola, confirma que la suite termina sin errores.
4. Comprueba en el workspace que aparecen archivos como `README.md`, `docker-compose.yml` y `backend/`.
5. Revisa en **Test Result** que Jenkins muestre las pruebas del backend y que el artefacto `backend/test-reports/junit.xml` esté disponible.

La tarea se considera validada en Jenkins cuando el checkout y la etapa de
pruebas terminan con éxito, el reporte aparece en **Test Result** y el artefacto
queda disponible. La instancia debe tener acceso de red al repositorio y
permisos de lectura si es privado.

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
