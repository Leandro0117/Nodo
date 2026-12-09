# nodo

App de servicios: los clientes publican una necesidad (`Post`) y los trabajadores se postulan (`Application`) para realizarla. Al aceptar a un trabajador se crea un servicio (`Service`) que termina en una reseña mutua.

Si algo en este README no coincide con el código, confía en el código y actualiza este archivo.

## Estructura del repo

```
frontend/   App Flutter (clientes y trabajadores)
backend/    API Node.js/Express + Prisma (PostgreSQL)
docs/       Documentación del proyecto
images/     Capturas y diseños de pantallas
```

El esquema de la base de datos vive en [`backend/prisma/schema.prisma`](backend/prisma/schema.prisma) y sus cambios en [`backend/prisma/migrations/`](backend/prisma/migrations/). Las reglas de negocio detrás de las tablas están en [docs/database-schema.md](docs/database-schema.md).

## Ramas

- `main` — versión estable.
- `develop` — integración. Los PR de features y fixes apuntan aquí.
- `feat/…`, `fix/…`, `chore/…` — una rama por cambio, con commits convencionales (`feat(auth): …`, `fix(backend): …`).

## Backend

Stack: Node.js (ESM) + Express + Prisma 7 sobre PostgreSQL + Redis (notificaciones) + Firebase Admin (push, Storage y verificación del SMS del registro).

### Configuración

```bash
cd backend
npm install
cp .env.example .env               # y completa los valores
```

Las variables están explicadas en [`backend/.env.example`](backend/.env.example). Las credenciales de Firebase Admin pueden ir en `backend/serviceAccount.json` (plantilla en [`serviceAccount.example.json`](backend/serviceAccount.example.json)) o en la variable `FIREBASE_SERVICE_ACCOUNT`. Sin ellas el servidor arranca igual, pero sin push ni subida de imágenes.

`.env` y `serviceAccount.json` **nunca** se versionan. Si ves credenciales reales en un diff de git, detente y avisa al equipo antes de hacer commit.

### Base de datos

```bash
npx prisma migrate deploy   # aplica las migraciones
npm run seed                # categorías y ubicaciones de prueba
```

Para cambiar el esquema: edita `schema.prisma` y corre `npx prisma migrate dev --name <descripcion>`.

### Correr

```bash
npm run dev    # con autoreload (nodemon)
npm start      # modo normal
```

El servidor expone los endpoints bajo `/api` (ver `backend/routes/`).

## Frontend

Stack: Flutter + Provider + Firebase (Auth para el SMS, Storage, Messaging).

```bash
cd frontend
cp .env.template .env      # ajusta API_BASE_URL
flutter pub get
flutter run
```

`API_BASE_URL` depende de dónde corra la API: `http://localhost:3001/api` en web o escritorio, `http://10.0.2.2:3001/api` en el emulador de Android, o la IP de tu máquina en un celular físico.

## Pendientes conocidos

- Rotar las credenciales de Firebase, PostgreSQL y Redis que estuvieron hardcodeadas: ya se leen de variables de entorno, pero las claves viejas siguen en el historial de git.
- La API todavía no tiene autenticación por token ni autorización por dueño del recurso.
- El chat real y las reseñas están en la rama `localChangesK`, pendientes de integrar en `develop`.
