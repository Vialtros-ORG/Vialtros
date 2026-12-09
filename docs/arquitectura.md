# Arquitectura de Vialtros

Vialtros es una aplicación web cliente-servidor. La interfaz React se sirve como
SPA y se comunica desde el navegador con un backend Django a través de HTTP
(API REST) y WebSocket. El backend usa PostgreSQL en Docker Compose y SQLite
cuando se ejecuta manualmente sin configuración de base de datos.

## Contexto de ejecución

```mermaid
flowchart LR
    User[Usuario]
    Browser[Navegador]
    SPA[Frontend<br/>React · :3000]
    API[Backend<br/>Django REST · Daphne · :8000]
    DB[(PostgreSQL 16<br/>Compose · :5432)]
    Volume[(postgres_data)]
    LocalDB[(SQLite<br/>solo si no hay DB_*)]
    Cache[(Redis externo<br/>opcional)]

    User --> Browser
    Browser -->|descarga SPA| SPA
    Browser -->|HTTP · /api · JWT| API
    Browser <-->|WebSocket · /ws| API
    API -->|SQL · red vialtros-network| DB
    DB --- Volume
    API -.-> LocalDB
    API -.->|si REDIS_URL está configurada| Cache
```

En Compose se construyen y ejecutan los servicios `frontend`, `backend` y
`db`. El navegador se conecta al backend mediante los puertos publicados del
host (`localhost:8000`); dentro de la red Compose, Django llega a PostgreSQL
por `db:5432`. Redis no se inicia en Compose. Sin `REDIS_URL`, Channels usa su
capa en memoria, apropiada para desarrollo de una sola instancia.

## Diagrama de despliegue local

El diagrama muestra nodos de ejecución, artefactos desplegados y conexiones del
Compose versionado. Es un despliegue local de desarrollo; no representa una
infraestructura de producción. La fuente UML editable en PlantUML está en
[`diagramas/despliegue-local.puml`](diagramas/despliegue-local.puml).

```mermaid
flowchart LR
    subgraph Host[Equipo local]
        Browser[Navegador web]
        subgraph Docker[Docker Engine · docker-compose.yml]
            subgraph Network[Red vialtros-network]
                Frontend[Contenedor frontend<br/>Node serve · React build<br/>TCP 3000]
                Backend[Contenedor backend<br/>Daphne · Django ASGI<br/>TCP 8000]
                DB[(Contenedor db<br/>PostgreSQL 16<br/>TCP 5432)]
                Volume[(Volumen postgres_data)]
                Backend -->|SQL · db:5432| DB
                DB --- Volume
            end
        end
    end
    Browser -->|HTTP · localhost:3000| Frontend
    Browser -->|REST y WebSocket<br/>localhost:8000| Backend
```

Los puertos `3000`, `8000` y `5432` se publican en el equipo local. El
contenedor backend aplica migraciones al iniciar. El volumen conserva los datos
de PostgreSQL cuando se detienen los contenedores; eliminarlo con
`docker compose down -v` borra esa base local. Redis, TLS y un proxy inverso no
forman parte de este despliegue. Consulta [Ejecución y despliegue](despliegue.md)
para distinguir este entorno de las opciones de publicación presentes.

## Componentes y responsabilidades

| Componente | Responsabilidad |
| --- | --- |
| `frontend/` | SPA React; páginas, componentes, estado cliente y llamadas HTTP/WebSocket. |
| `backend/core/` | Configuración Django, URLs, ASGI, CORS y selección de base de datos. |
| `backend/users/` | Usuarios y funcionalidades de administración de rutas y personas. |
| `backend/tracking/` | Consumers y enrutamiento WebSocket para seguimiento en tiempo real. |
| `db` en Compose | PostgreSQL 16, accesible desde el host por el puerto `5432` y desde backend por `db:5432`. |

## Estructura del repositorio

```text
.
├── .github/
│   ├── scripts/                 # Validaciones auxiliares de CI
│   └── workflows/               # CI y workflows de despliegue
├── backend/
│   ├── core/                    # Configuración, URLs y puntos de entrada Django
│   ├── tracking/                # WebSocket de seguimiento
│   ├── users/                   # Usuarios, rutas, permisos y API de dominio
│   ├── manage.py
│   └── requirements.txt
├── docs/                        # Documentación técnica mantenida
├── etc/                         # Configuración de Apache y systemd
├── frontend/
│   ├── public/                  # Recursos estáticos públicos
│   ├── src/
│   │   ├── components/
│   │   ├── context/
│   │   ├── pages/
│   │   └── services/
│   └── package.json
├── docker-compose.yml           # Stack local completo
├── CONTRIBUTING.md              # Flujo de contribución
└── README.md                    # Entrada e inicio rápido
```

`frontend/build/`, `frontend/node_modules/`, los entornos virtuales y las bases
SQLite locales son artefactos o datos de desarrollo; no forman parte del árbol
versionado. La documentación se mantiene en `docs/`; los README de `backend/`
y `frontend/` sirven como accesos breves a las guías centrales.

### Capas del frontend

```mermaid
flowchart TB
    Pages[Páginas React] --> Components[Componentes reutilizables]
    Pages --> Services[Servicios de aplicación]
    Components --> Context[Contextos compartidos]
    Services -->|HTTP · JWT| REST[API Django]
    Services -->|WebSocket| WS[Channels / Daphne]
    Context --> Google[Google Maps JavaScript API]
    Components --> Maps[Google Maps · Mapbox / CartoDB]
```

- `frontend/src/pages/` contiene vistas asociadas a rutas de la SPA.
- `frontend/src/components/` contiene componentes de interfaz, incluidos los
  mapas.
- `frontend/src/services/` centraliza acceso al API REST, autenticación,
  operaciones de dominio y WebSocket.
- `frontend/src/context/` integra estado compartido para proveedores, incluido
  Google Maps.

El mapa basado en Google Maps requiere una clave de navegador configurada. El
componente de tracking con Mapbox puede utilizar CartoDB como estilo alternativo
cuando no se configura un token de Mapbox. El cálculo de rutas usa Google Routes
si se suministra una clave compatible; consulta [Mapas y rutas](mapas.md).

## Flujo de datos

```mermaid
sequenceDiagram
    actor Usuario
    participant SPA as React SPA
    participant API as Django REST
    participant WS as Django Channels
    participant DB as PostgreSQL / SQLite

    Usuario->>SPA: Inicia sesión
    SPA->>API: POST /api/token/
    API->>DB: Valida credenciales
    DB-->>API: Usuario y permisos
    API-->>SPA: Tokens JWT
    SPA->>API: Solicitudes REST con access token
    API->>DB: Lee o modifica datos autorizados
    DB-->>API: Resultado
    API-->>SPA: Respuesta JSON
    SPA->>WS: Conecta a /ws/ para tracking
    WS-->>SPA: Actualizaciones de seguimiento
```

Los endpoints de autenticación, las rutas WebSocket y los contratos de
respuesta están documentados en [API](api.md). Los datos persistidos y sus
relaciones se describen en [Modelos de datos](modelos.md).

## Stack y versiones conocidas

| Área | Configuración observada |
| --- | --- |
| Backend | Django, Django REST Framework, Channels y Daphne; imagen `python:3.14-slim`. |
| Frontend | React 19, `react-scripts` 5, Tailwind CSS 3 y React Router 7; imagen Node 20 Alpine. |
| Base de datos Compose | Imagen `postgres:16-alpine`. |
| CI del frontend | GitHub Actions usa Node 22. |
| Base de datos manual | SQLite si no se definen `DB_ENGINE` ni `DB_HOST`; PostgreSQL configurable. |

Las versiones de dependencias Python no están fijadas en
`backend/requirements.txt`; no se presenta una versión exacta de Django como
garantía del entorno. Las versiones declaradas para el frontend están en
`frontend/package.json` y las imágenes base en sus respectivos Dockerfiles.

## Infraestructura y límites

- `docker-compose.yml` publica frontend en `3000`, backend en `8000` y
  PostgreSQL en `5432`; es una configuración de desarrollo local.
- El volumen nombrado `postgres_data` conserva la base cuando se ejecuta
  `docker compose down`; `docker compose down -v` también elimina el volumen.
- Las variables `REACT_APP_*` se compilan en los recursos cliente y son
  visibles en el navegador; nunca deben contener secretos privados.
- Compose aplica migraciones de Django al iniciar el contenedor backend mediante
  `backend/entrypoint.sh`.
- Redis, TLS y proxy inverso no están incluidos en el Compose predeterminado.

Para ejecutar el sistema, consulta [Docker Compose](docker-compose.md). Para la
configuración por ambiente, consulta [Variables de entorno](variables-entorno.md).
