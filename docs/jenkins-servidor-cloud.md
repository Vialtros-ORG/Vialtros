# Servidor cloud para Jenkins

> **Servidor actual (diciembre de 2026):** AWS EC2 en `us-east-2`, tipo
> `t3.medium` (2 vCPU, 4 GB RAM, 4 GB de swap), 30 GB de disco y Ubuntu 24.04,
> instalado con [`infra/jenkins/bootstrap-ubuntu.sh`](../infra/jenkins/bootstrap-ubuntu.sh).
> Reemplaza al VPS de Hostinger descrito abajo, al que el equipo dejó de tener
> acceso. La configuración completa del flujo está en el
> [manual técnico CI/CD](manual-tecnico-cicd.md). El resto de esta página se
> conserva como registro del primer aprovisionamiento.

Documentación de aprovisionamiento y operación para el ticket
[#58](https://github.com/Vialtros-ORG/Vialtros/issues/58). El servidor se
aprovisionó en Hostinger después de que OCI Always Free no ofreciera capacidad
para la forma Ampere A1 en la región de la cuenta. La VM A1 de OCI que se
configuró durante el intento no se creó.

## Proveedor y recursos aprovisionados

| Campo | Configuración reportada |
| --- | --- |
| Proveedor | Hostinger |
| Plan | VPS KVM 2, un mes |
| Costo reportado | COP 38.900 por el primer mes; confirmar renovación e impuestos en el panel de facturación |
| Región | Estados Unidos, Asheville |
| Recursos | 2 vCPU, 8 GB RAM, 100 GB NVMe |
| Sistema | Ubuntu 24.04.5 LTS |
| Acceso administrativo | SSH con clave pública; acceso inicial como `root` |

El precio y los recursos de la tabla provienen de los datos compartidos durante
el aprovisionamiento y deben respaldarse con captura del panel del VPS y del
recibo, ocultando IP, datos de pago e identificadores de cuenta. Desactivar la
renovación automática desde la cuenta si el equipo solo necesita el servidor
durante un mes; comprobar la fecha de vencimiento para evitar cargos posteriores.

Se comparó OCI Always Free como alternativa sin costo fijo, pero la creación de
`VM.Standard.A1.Flex` falló por falta de capacidad (`Out of host capacity`). No
se eligió Render porque el despliegue administrado de servicios no proporciona
el control de una VM con daemon Docker de host requerido por este Jenkins. AWS
Lightsail/EC2 no se aprovisionaron.

## Red y acceso SSH

La VM tiene una dirección IPv4 pública. Jenkins se enlaza únicamente a
`127.0.0.1:8080` en el servidor; la interfaz se consulta mediante un túnel SSH,
sin publicar el puerto 8080 en Internet. No se publica el puerto 50000 de agentes.

Desde PowerShell, con la clave privada guardada fuera del repositorio:

```powershell
$key = "$HOME\.ssh\hostinger"
ssh -i $key -L 8080:127.0.0.1:8080 root@<IP_PUBLICA>
```

Mantén abierta esa terminal y visita `http://localhost:8080`. Nunca pegues la
clave privada, su passphrase, contraseñas, tokens ni la IP pública en el repo o
en capturas compartidas. La conexión SSH se verificó según el registro de
configuración, pero las capturas de evidencia deben agregarse al ticket.

El acceso SSH inicial fue con `root` y autenticación por clave. Como siguiente
mejora de seguridad, crea un usuario administrador con `sudo`, verifica que
puede entrar con su propia clave y solo después deshabilita el inicio SSH de
`root`. En el firewall del proveedor y del sistema operativo limita TCP 22 a las
IP del equipo que administra el servidor. No abras 8080, 50000 ni el puerto 5432
de PostgreSQL al público.

## Docker, Compose y Jenkins

En Ubuntu se instalaron Docker Engine y Docker Compose plugin desde el
repositorio oficial de Docker. Se reportó como evidencia la salida de
`hello-world`, `docker compose version` (v5.8.1) y la creación de 4 GB de swap.
El servidor Jenkins se construyó desde `jenkins/jenkins:lts-jdk21`, añadiendo
Docker CLI y Compose plugin, y se inició como contenedor con reinicio automático
y volumen persistente `jenkins_home`.

El comando de ejecución debe conservar este patrón de publicación local y acceso
al socket Docker:

```bash
docker run -d --name jenkins --restart unless-stopped \
  -p 127.0.0.1:8080:8080 \
  -v jenkins_home:/var/jenkins_home \
  -v /var/run/docker.sock:/var/run/docker.sock \
  --group-add "$(stat -c %g /var/run/docker.sock)" \
  vialtros-jenkins
```

Jenkins quedó en ejecución y se confirmó que el contenedor está `Up`; se
completó la configuración inicial y se instaló/activó el plugin Docker Pipeline.
La contraseña inicial de Jenkins y la contraseña del administrador son
credenciales privadas: no deben incluirse en evidencias. El host requiere Docker
Compose; los jobs que construyen imágenes también requieren acceso al socket
Docker.

> **Riesgo de seguridad:** montar `/var/run/docker.sock` dentro del contenedor
> permite controlar Docker en el host y equivale prácticamente a privilegios de
> administrador. Limita el acceso a Jenkins y ejecuta solo pipelines de ramas y
> colaboradores de confianza.

Los archivos de [`infra/jenkins`](../infra/jenkins/) contienen una instalación
reproducible para Ubuntu 24.04 mediante Docker Compose. El VPS actual se instaló
siguiendo los comandos manuales de este runbook. Antes de sustituir esa
instalación por el Compose del repositorio, comprueba el volumen persistente y
respalda `/var/jenkins_home`; no levantes un segundo contenedor usando el mismo
puerto o el mismo volumen sin planificar la migración.

Para aprovisionar una VM Ubuntu 24.04 con estos archivos, clona el repositorio,
entra a su raíz y ejecuta:

```bash
sudo ./infra/jenkins/bootstrap-ubuntu.sh
```

El script instala Docker Engine y Compose en el host, construye la imagen de
Jenkins y levanta el servicio. Mantén el acceso a la interfaz por el túnel SSH
documentado arriba.

## Conexión con GitHub y pipeline

El repositorio `Vialtros-ORG/Vialtros` es público, de modo que clonar por HTTPS
no requiere un token de escritura. La conexión de red puede comprobarse desde el
host o el contenedor con:

```bash
git ls-remote https://github.com/Vialtros-ORG/Vialtros.git HEAD
```

El job de verificación `vialtros-checkou` completó correctamente el checkout de
`Develop` desde `Vialtros-ORG/Vialtros` usando la credencial Jenkins
`github-creds`. El commit probado fue `1c318e593699e81472be820756d38f2a99ec2933`.
En el mismo job, `docker version` respondió desde Jenkins con Docker Engine
29.10.1 (cliente y servidor, `linux/amd64`) y `docker compose version` informó
v5.8.1. El resultado terminó en `Finished: SUCCESS`. Este fue un pipeline de
verificación configurado en la interfaz; todavía no valida el `Jenkinsfile` del
repositorio ni un build de las imágenes de Vialtros.

Para ejecutar el `Jenkinsfile` del repositorio como job de CI, usa **Pipeline**
→ **Pipeline script from SCM**:

| Campo | Valor |
| --- | --- |
| SCM | Git |
| Repository URL | `https://github.com/Vialtros-ORG/Vialtros.git` |
| Credentials | `github-creds` en el job de verificación actual; el repositorio es público y permite checkout HTTPS sin credenciales |
| Branch specifier | `*/task/58-servidor-cloud-jenkins` para esta PR |
| Script Path | `Jenkinsfile` |
| Poll SCM | `H/5 * * * *` mientras no exista un webhook entrante seguro |

La rama `task/58-servidor-cloud-jenkins` ya está publicada en GitHub para esta
PR. Jenkins requiere que la rama exista en el remoto y que el especificador use
el patrón `*/<nombre-de-rama>`; después de integrar los cambios, cambia a
`*/Develop`. Si el repositorio se vuelve privado, usa una credencial de lectura
limitada, guardada en Jenkins Credentials. No almacenes tokens, contraseñas ni
claves en el repositorio.

## Evidencias y estado de aceptación

Según el registro y la salida de consola compartidos, se verificaron acceso SSH,
Docker, Docker Compose, Jenkins en ejecución, acceso a la UI por túnel SSH,
activación del plugin Docker Pipeline y un checkout exitoso de `Develop` desde
GitHub. En Jenkins también se configuraron las credenciales `github-creds` y
`dockerhub-creds`; no se incluyen sus valores. La salida `SUCCESS` corresponde
al job de verificación manual, que comprobó el checkout y que Jenkins puede
ejecutar Docker/Compose. No ejecutó el `Jenkinsfile` completo; ese pipeline se
valida en las tareas de CI/CD relacionadas. Adjunta al ticket las capturas
originales sin secretos.

| Criterio | Estado con la información disponible |
| --- | --- |
| Servidor cloud aprovisionado y accesible | Verificado por SSH; adjuntar captura de conexión y recursos |
| Docker y Docker Compose | Instalados y comprobados (`hello-world`, Docker Engine y Compose v5.8.1); adjuntar capturas |
| Jenkins operativo y UI segura | Operativo; UI accesible por túnel SSH, sin publicar el puerto 8080 |
| Conexión de Jenkins al repositorio y checkout | Verificado: `vialtros-checkou` descargó `Develop` con `github-creds` y terminó en `SUCCESS` |
| Credenciales necesarias | `github-creds` y `dockerhub-creds` están configuradas en Jenkins; nunca documentar sus valores |
| Entorno preparado para el pipeline CI/CD | Verificado: desde Jenkins responden Docker Engine y Compose; el `Jenkinsfile` del proyecto se prueba en la tarea de pipeline relacionada |
| Proveedor, recursos, instalación y configuración documentados | Documentados en este runbook; adjuntar capturas del proveedor y de la operación |

Capturas recomendadas para el issue: resumen de instancia y recursos del VPS,
`cat /etc/os-release`, `docker version`, `docker compose version`, salida de
`docker ps` con nombres/IP ocultos, dashboard de Jenkins sin mostrar datos de
usuario o contraseñas, plugins instalados y el Console Output del job
`vialtros-checkou` con checkout de GitHub, versiones de Docker/Compose y
`SUCCESS`. También adjunta la evidencia SSH/recursos y el panel del VPS. Guarda
las capturas fuera del repositorio y oculta direcciones IP y datos personales.

## Referencias

- [Documentación de Docker Engine para Ubuntu](https://docs.docker.com/engine/install/ubuntu/)
- [Instalación y requisitos de Jenkins en Linux](https://www.jenkins.io/doc/book/installing/linux/)
- [Docker Pipeline plugin](https://plugins.jenkins.io/docker-workflow/)
- [Jenkins: Pipeline desde SCM](https://www.jenkins.io/doc/book/pipeline/getting-started/)
