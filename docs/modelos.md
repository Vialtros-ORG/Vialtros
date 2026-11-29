# Modelo de datos de Vialtros

Esta página separa el **modelo entidad-relación (MER)**, que explica los
conceptos y sus cardinalidades, del **modelo relacional implementado**, que
incluye tablas, claves primarias y foráneas. El código fuente de referencia es
[`backend/users/models.py`](../backend/users/models.py); la configuración de
base de datos está en `backend/core/settings.py`.

Los únicos roles de autenticación son `user` (Usuario, con perfil de pasajero),
`driver` (Conductor) y `admin` (Administrador). `Passenger` y `Driver` son
perfiles de dominio vinculados al usuario; no son roles adicionales.

## MER conceptual

El MER describe qué información administra el dominio y cómo se relacionan las
entidades. No incluye tipos SQL, nombres físicos de tablas ni la tabla técnica
que Django crea para resolver una relación muchos a muchos.

```mermaid
erDiagram
    USUARIO ||--o| CONDUCTOR : tiene_perfil
    USUARIO ||--o| PASAJERO : tiene_perfil
    CONDUCTOR o|--o{ RUTA : conduce
    RUTA }o--o{ PASAJERO : atiende
    RUTA ||--o{ SEGUIMIENTO : registra
    PASAJERO o|--o{ SEGUIMIENTO : aparece_en
    USUARIO ||--o{ NOTIFICACION : recibe
    RUTA o|--o{ NOTIFICACION : contextualiza
    RUTA ||--o{ CALIFICACION : recibe
    USUARIO ||--o{ CALIFICACION : emite
    USUARIO ||--o{ TOKEN_RECUPERACION : solicita
```

Un usuario puede tener un perfil de conductor o de pasajero, sujeto a su rol y
a los datos creados por la aplicación. Una ruta puede quedar sin conductor; el
seguimiento puede ser de una ruta completa y tener pasajero nulo. Las
notificaciones pueden no referirse a una ruta.

## Modelo relacional implementado

El siguiente esquema aproxima las tablas de Django con sus claves. La tabla
`USERS_ROUTE_PASSENGERS` es la tabla intermedia automática de la relación
ManyToMany entre ruta y pasajero; no es un modelo declarado por separado en el
código. Los campos heredados de `AbstractUser` se resumen en `USUARIO`.

```mermaid
erDiagram
    USUARIO ||--o| CONDUCTOR : user_id
    USUARIO ||--o| PASAJERO : user_id
    CONDUCTOR o|--o{ RUTA : driver_id
    RUTA ||--o{ USERS_ROUTE_PASSENGERS : route_id
    PASAJERO ||--o{ USERS_ROUTE_PASSENGERS : passenger_id
    RUTA ||--o{ SEGUIMIENTO : route_id
    PASAJERO o|--o{ SEGUIMIENTO : passenger_id
    USUARIO ||--o{ NOTIFICACION : user_id
    RUTA o|--o{ NOTIFICACION : route_id
    RUTA ||--o{ CALIFICACION : route_id
    USUARIO ||--o{ CALIFICACION : driver_id
    USUARIO ||--o{ TOKEN_RECUPERACION : user_id

    USUARIO {
        int id PK
        string username UK
        string email
        string password
        string role
        string phone_number
        bool is_active
        bool is_staff
    }
    CONDUCTOR {
        int id PK
        int user_id FK,UK
        string license_number
    }
    PASAJERO {
        int id PK
        int user_id FK,UK
        string phone
        string pickup_address
        float pickup_lat
        float pickup_lng
    }
    RUTA {
        int id PK
        string name
        string origin
        string destination
        float origin_lat
        float origin_lng
        float destination_lat
        float destination_lng
        int driver_id FK
        string status
        datetime completed_at
    }
    USERS_ROUTE_PASSENGERS {
        int id PK
        int route_id FK
        int passenger_id FK
    }
    SEGUIMIENTO {
        int id PK
        int route_id FK
        int passenger_id FK "nullable"
        string status
        float latitude
        float longitude
        float speed_kmh "nullable"
        datetime timestamp
    }
    NOTIFICACION {
        int id PK
        int user_id FK
        int route_id FK "nullable"
        string type
        string title
        text message
        bool read
        datetime created_at
        json metadata
    }
    CALIFICACION {
        int id PK
        int route_id FK
        int driver_id FK "references USUARIO"
        int stars
        text comment
        datetime created_at
    }
    TOKEN_RECUPERACION {
        int id PK
        int user_id FK
        string token UK
        datetime created_at
        bool used
    }
```

`CALIFICACION.driver_id` referencia `USUARIO`, no `CONDUCTOR`: así está
declarado el `ForeignKey` del modelo `RouteRating`. La combinación ruta y
conductor tiene una restricción única; las estrellas admiten valores de 1 a 5.
El token de recuperación se considera válido por una hora si no se ha usado.

## Motor de base de datos

- Docker Compose usa PostgreSQL 16 y conserva los datos en `postgres_data`.
- La ejecución manual usa SQLite si no se definen `DB_ENGINE` ni `DB_HOST`;
  también puede configurarse PostgreSQL con variables `DB_*`.
- El entrypoint de Docker ejecuta migraciones pendientes antes de iniciar
  Daphne.

Para inspeccionar el esquema del entorno activo:

```bash
docker compose exec backend python manage.py showmigrations
docker compose exec backend python manage.py sqlmigrate users 0001
```

El MER es una vista conceptual del dominio; el segundo diagrama documenta el
diseño relacional vigente en Django. Ambos se deben actualizar cuando cambien
los modelos o las migraciones.
