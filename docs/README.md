# Documentación técnica

Guías de referencia para desarrollar, ejecutar y mantener Vialtros. El
[README principal](../README.md) es el punto de entrada para una primera
instalación; esta página organiza el detalle técnico sin repetir esos pasos.

## Arquitectura y aplicación

| Documento | Contenido |
| --- | --- |
| [Arquitectura](arquitectura.md) | Componentes, responsabilidades, comunicación y diagramas Mermaid |
| [Frontend](frontend.md) | Estructura, páginas, componentes y servicios React |
| [API](api.md) | Endpoints REST, autenticación y WebSocket |
| [Casos de uso](casos-de-uso.md) | Actores, límites funcionales y flujos principales |
| [Modelos de datos](modelos.md) | Entidades, relaciones y persistencia |
| [Mapas y rutas](mapas.md) | Google Maps, Google Routes, Mapbox y variables de configuración |

## Ejecución y operación

| Documento | Contenido |
| --- | --- |
| [Docker Compose](docker-compose.md) | Servicios, puertos, variables y comandos de operación |
| [Variables de entorno](variables-entorno.md) | Configuración de Compose y desarrollo sin Docker |
| [Despliegue](despliegue.md) | Modos soportados y workflows disponibles |
| [Docker del backend](docker-backend.md) | Imagen, entrypoint, migraciones y comprobaciones |
| [Checks de CI](ci-checks.md) | Workflows y validaciones automáticas |
| [Manual técnico CI/CD](manual-tecnico-cicd.md) | Flujo completo GitHub → webhook → Jenkins → Docker → Compose y cómo reproducirlo |
| [Pipeline de Jenkins](jenkins-pipeline.md) | Jenkinsfile: Checkout, Build, Test, Docker Build y Delivery |
| [Servidor cloud para Jenkins](jenkins-servidor-cloud.md) | Selección de proveedor, red segura, instalación y conexión con GitHub |
| [SonarQube](sonarqube.md) | Configuración e integración de análisis estático |

## Contribuir

Consulta la [guía de contribución](../CONTRIBUTING.md) para ramas, commits,
Pull Requests y validación local. Las guías deben mantenerse alineadas con los
archivos de configuración y workflows del repositorio.

## Archivo histórico

Los documentos antiguos conservados como referencia están en
[archivo](archivo/README.md); no sustituyen las guías técnicas actuales.
