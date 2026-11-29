# SonarQube

Vialtros analiza el backend Django, el frontend React y los workflows de GitHub Actions con SonarCloud. La configuración del análisis está en `sonar-project.properties` y el workflow en `.github/workflows/sonarqube.yml`.

## Configuración inicial

1. En SonarCloud, importa el repositorio a la organización `Vialtros-ORG` y configura `Develop` como rama principal del análisis. Usa la clave de organización `vialtros-org` y la clave de proyecto `Vialtros-ORG_Vialtros`, como están declaradas en `sonar-project.properties`.
2. Genera un token de análisis para ese proyecto.
3. En GitHub, abre **Settings > Secrets and variables > Actions** y agrega el secret `SONAR_TOKEN` con el token generado en SonarCloud. El workflow ya apunta a `https://sonarcloud.io`; no requiere una variable `SONAR_HOST_URL`.
4. Integra las ramas de trabajo mediante Pull Request a `Develop`; después de promover los cambios, `master` ejecuta un análisis de rama. Para un análisis manual, selecciona la rama que quieras analizar en **Actions > SonarQube > Run workflow**.

El workflow analiza todas las Pull Requests, sin filtrar por rama destino ni por rutas modificadas. También analiza los cambios que lleguen a `master` y modifiquen `backend/**`, `frontend/src/**`, `.github/workflows/**` o `sonar-project.properties`, y puede ejecutarse manualmente desde Actions. En las ejecuciones que llegan al escáner, espera el resultado del Quality Gate. La integración de SonarCloud con GitHub debe estar configurada para el repositorio para que el bot publique el resumen del Quality Gate en la conversación de la PR.

El secret `SONAR_TOKEN` es necesario para publicar el análisis. GitHub no entrega secrets a los workflows que se disparan desde un fork; por eso, una PR externa sí activa el workflow y ejecuta las pruebas, pero el paso del escáner no podrá autenticarse y fallará. No uses `pull_request_target` para exponer el token al código de un fork.

## Ramas y Pull Requests

SonarCloud admite análisis de Pull Requests y ramas. `Develop` es la rama principal del análisis y `master` se analiza como una segunda rama. El análisis y la decoración de una PR requieren que SonarCloud reconozca su rama base y que el proyecto esté vinculado al repositorio correcto en la organización `vialtros-org`. Si se agregan otras ramas destino, deben analizarse en SonarCloud para que este pueda compararlas.

## Alcance

El job construye una imagen del backend, ejecuta sus pruebas Django con cobertura, instala las dependencias del frontend y ejecuta Jest con cobertura. Después normaliza los reportes y ejecuta el escáner SonarCloud, que analiza el código y espera el Quality Gate. Se excluyen migraciones de Django, dependencias instaladas, builds, cobertura generada, archivos estáticos recolectados, bytecode, bundles minificados y lockfiles. La cobertura depende de que los reportes se generen y sus rutas coincidan con `sonar-project.properties`.
