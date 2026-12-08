# Pipeline de Jenkins

El [Jenkinsfile](../Jenkinsfile) construye, valida y despliega Vialtros en la
VPS mediante Docker Compose. El controlador Jenkins y las aplicaciones usan el
mismo Docker Engine del servidor. Jenkins construye las imágenes localmente y
Compose las inicia en el host; Nginx publica las aplicaciones. La guía del
[servidor cloud para Jenkins](jenkins-servidor-cloud.md) describe el
aprovisionamiento y el acceso seguro del controlador.

## Flujo por rama

| Rama | Entorno | URL | Proyecto Compose | Puertos del host |
| --- | --- | --- | --- | --- |
| Develop | Staging | <https://dev.vialtros.tech> | vialtros-staging | Frontend 3101, backend 8101, PostgreSQL 5433 |
| master | Producción | <https://vialtros.tech> | vialtros-production | Frontend 3100, backend 8100, PostgreSQL 5432 |

Los puertos se enlazan a 127.0.0.1; Nginx es la entrada pública. Cada proyecto
Compose crea su propia red y volumen PostgreSQL. Staging no usa los
contenedores ni el volumen de producción.

## Etapas

1. **Checkout** obtiene el commit de la rama que Jenkins está construyendo.
2. **Configure target** acepta Develop y master y selecciona el entorno, las
   URL, los puertos, las imágenes, la credencial y el nombre de proyecto.
3. **Build** valida el archivo de entorno del destino y construye ambas imágenes
   con etiquetas staging o production. La revisión queda en la etiqueta OCI
   org.opencontainers.image.revision.
4. **Test - Backend** ejecuta python manage.py test sobre la imagen construida
   y publica backend/test-reports/junit.xml.
5. **Delivery** se ejecuta solo en Develop o master, después de Build y Test.
   Compose aplica las migraciones, inicia los servicios y espera sus
   healthchecks hasta 180 segundos.

Si la configuración, el build o las pruebas fallan, Jenkins no despliega. Los
Pull Requests y las ramas de tarea no se despliegan; GitHub Actions valida los
Pull Requests.

## Requisitos del agente

- Un agente Linux con Git, Docker CLI y Docker Compose v2.17 o posterior.
- Acceso al mismo Docker Engine donde se ejecutan Jenkins y las aplicaciones.
  El acceso al socket Docker equivale en la práctica a privilegios de
  administrador en la VPS.
- Los plugins de Jenkins para Pipeline, Credentials Binding y JUnit.
- Un job Multibranch que descubra solo Develop y master para el despliegue.

## Configuración de Jenkins

### Credenciales de entorno

Crea dos credenciales de tipo **Secret file** con estos IDs exactos:

| ID de credencial | Plantilla para preparar el archivo |
| --- | --- |
| vialtros-staging-env | [Staging](../infra/deploy/vialtros-staging.env.example) |
| vialtros-production-env | [Producción](../infra/deploy/vialtros-production.env.example) |

Reemplaza los marcadores por valores únicos antes de cargarlos en Jenkins. Usa
contraseñas PostgreSQL y claves Django distintas para staging y producción.
Jenkins valida hosts, puertos, URL y valores de seguridad antes de construir.
No subas a Git los archivos reales ni imprimas su contenido en logs o capturas.

Las variables REACT_APP_* se compilan dentro del frontend y quedan visibles
para el navegador. Restringe las claves de Google Maps y Mapbox por dominio y
API en el proveedor correspondiente.

### Multibranch Pipeline

Configura un job **Multibranch Pipeline** con estos valores:

- Repository URL: https://github.com/Vialtros-ORG/Vialtros.git.
- Script Path: Jenkinsfile.
- Filtro de ramas: ^(Develop|master)$.
- Sin descubrimiento de Pull Requests ni ramas de tarea para este job.
- Usa un webhook de GitHub o programa una exploración periódica de ramas cada
  cinco minutos.

Los cambios deben pasar GitHub Actions y la protección de ramas antes de
integrarse. El job de despliegue solo debe ejecutar código de ramas protegidas
y colaboradores confiables.

## Operación y límites

- PostgreSQL no necesita un puerto público. Backend y base se comunican por la
  red privada de Compose.
- No ejecutes docker compose down -v: elimina el volumen de la base de datos
  del proyecto indicado.
- Compose recrea una instancia por servicio y puede causar una interrupción
  breve. No ofrece cero downtime ni rollback automático.
- Si falla una versión, revierte el cambio en la rama destino y deja que Jenkins
  construya y despliegue de nuevo. Antes de usar producción con datos reales,
  configura y verifica respaldos externos de PostgreSQL.
- La VPS documentada tiene 2 vCPU, 8 GB de RAM y 100 GB NVMe. Comprueba el
  consumo con docker stats --no-stream; Jenkins y los dos entornos comparten
  esos recursos.

La guía de [despliegue de Vialtros en la VPS](despliegue-vps.md) cubre DNS,
certificados, Nginx, credenciales y la primera ejecución.