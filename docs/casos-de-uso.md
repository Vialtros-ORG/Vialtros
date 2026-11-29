# Casos de uso de Vialtros

Este diagrama resume las funciones que existen en la aplicación y quién puede
usarlas. Se contrastó con las rutas de `frontend/src/App.js`, los permisos y
acciones de `backend/users/views.py` y las conexiones WebSocket de
`backend/tracking/consumers.py`. No representa requisitos futuros.
El diagrama UML editable en PlantUML está en
[`diagramas/casos-de-uso.puml`](diagramas/casos-de-uso.puml); este documento
incluye una vista Mermaid para lectura directa en GitHub.

## Actores y diagrama

Los tres roles de la aplicación son **Usuario** (`user`), **Conductor**
(`driver`) y **Administrador** (`admin`). El perfil de pasajero corresponde al
rol Usuario. El inicio de sesión y la recuperación de contraseña son acciones
públicas disponibles sin autenticación; no se modela un actor visitante.

- **Administrador:** gestiona usuarios, conductores, pasajeros y rutas; también
  consulta el monitoreo global.
- **Conductor:** consulta sus rutas, reporta ubicación y actualiza estados de
  recogida. Puede completar una ruta que tiene asignada.
- **Usuario (pasajero):** consulta su ruta y conductor, sigue rutas asociadas y recibe
  notificaciones.
- **Dispositivo o servicio GPS:** envía posiciones al endpoint de ingesta
  configurado. No es una sesión de usuario de la aplicación.

```mermaid
flowchart LR
    Admin["Administrador"]
    Conductor["Conductor"]
    Usuario["Usuario (pasajero)"]
    GPS["Dispositivo o servicio GPS"]

    subgraph Sistema["Sistema Vialtros"]
        UC1((Consultar páginas públicas))
        UC2((Iniciar sesión))
        UC3((Recuperar contraseña))
        UC4((Administrar cuentas y perfiles))
        UC5((Crear y asignar rutas))
        UC6((Monitorear rutas y vehículos))
        UC7((Consultar rutas asignadas))
        UC8((Reportar ubicación GPS))
        UC9((Actualizar recogida de pasajero))
        UC10((Completar ruta asignada))
        UC11((Consultar ruta y conductor))
        UC12((Recibir y consultar notificaciones))
        UC13((Consultar actividad e historial))
        UC14((Enviar mensaje sobre una ruta))
        UC15((Registrar calificación de ruta))
    end

    Usuario --- UC1
    Usuario --- UC2
    Usuario --- UC3
    Admin --- UC2
    Admin --- UC4
    Admin --- UC5
    Admin --- UC6
    Admin --- UC12
    Admin --- UC13

    Conductor --- UC2
    Conductor --- UC7
    Conductor --- UC8
    Conductor --- UC9
    Conductor --- UC10
    Conductor --- UC12
    Conductor --- UC13

    Usuario --- UC2
    Usuario --- UC11
    Usuario --- UC12
    Usuario --- UC13
    Usuario --- UC14
    Conductor --- UC15

    GPS --- UC8
```

Las asociaciones indican participación, no que toda acción esté disponible
para cualquier cuenta. El backend aplica permisos por rol y, para varias
acciones, verifica que la ruta esté asignada al conductor o pasajero.

## Flujos principales

| Caso | Actor principal | Resultado y restricción observada |
| --- | --- | --- |
| Iniciar sesión | Usuario, Conductor o Administrador | El frontend obtiene un par de tokens JWT en `/api/token/`; el backend devuelve el rol de la cuenta. |
| Recuperar contraseña | Usuario (acción pública, sin sesión) | Solicita el restablecimiento y usa el token de un solo uso recibido por el flujo de correo configurado. |
| Administrar cuentas y perfiles | Administrador | Gestiona usuarios, conductores y pasajeros; los viewsets aplican permiso de administrador. |
| Crear y asignar rutas | Administrador | Crea rutas y asigna o retira conductor y pasajeros mediante acciones de rutas. |
| Monitorear rutas y vehículos | Administrador | Consulta resumen de rutas y eventos de monitoreo; el WebSocket global exige rol `admin`. |
| Consultar rutas asignadas | Conductor | Ve rutas donde está asignado como conductor. |
| Reportar ubicación GPS | Conductor o dispositivo autorizado | La ingesta REST valida al administrador, al conductor asignado o el token de ingesta configurado. Los navegadores autorizados reciben actualizaciones por WebSocket de la ruta. |
| Actualizar recogida | Conductor | Cambia el estado a `picked`, `not_picked` o `dropped_off` para una ruta asignada. |
| Completar ruta | Administrador o conductor asignado | Marca la ruta como completada. |
| Consultar ruta y conductor | Usuario (`user`) con perfil de pasajero | Consulta la información asociada a su perfil y rutas; el API restringe datos según su rol. |
| Recibir y consultar notificaciones | Usuario autenticado | Consulta sus notificaciones, las marca como leídas y recibe eventos personales por WebSocket con JWT. |
| Enviar mensaje sobre una ruta | Usuario autenticado con una notificación propia asociada a ruta | Envía un mensaje; el API lo dirige al conductor de la ruta. Requiere que la ruta tenga conductor asignado. |
| Registrar calificación de ruta | Conductor asignado | Crea o actualiza una calificación de 1 a 5 estrellas para una ruta que tiene asignada. El modelo actual asocia la calificación con el mismo usuario conductor. |

La descripción de endpoints y sus métodos está en [API](api.md). El modelo de
datos está en [Modelos de datos](modelos.md). Los roles representan el control
de acceso implementado, no una especificación de requisitos independiente.
La calificación merece confirmación funcional del equipo: el modelo se llama
`RouteRating`, pero su permiso actual deja crearla al conductor asignado y
guarda ese mismo conductor como calificador y como usuario evaluado. El diagrama
documenta el comportamiento vigente; no asume que sea la regla de negocio
deseada.
