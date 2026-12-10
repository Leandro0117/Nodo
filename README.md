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

### Autenticación

- `POST /api/login` y `POST /api/user` (registro) devuelven un `token` (JWT). La app lo manda en cada petición como `Authorization: Bearer <token>`.
- Son públicas solo: login, registro, `user/availability`, `resetPassword`, y la lectura de categorías y ubicaciones. Todo lo demás exige sesión.
- Las rutas nunca confían en un id de usuario que venga en el body: el usuario es siempre el de la sesión (`req.user`, ver `backend/utils/auth.js`). Las que llevan el id en la URL (`/user/:id`, `postsByUserId/:id`…) solo responden al propio usuario.
- Cambiar la contraseña (por `resetPassword`, que exige el código SMS del celular de la cuenta) o desactivar la cuenta invalida todas las sesiones abiertas.
- Si la sesión ya no sirve, la API responde `401` con `code: "SESSION_INVALID"` (o `403` con `code: "ACCOUNT_INACTIVE"`) y la app vuelve al login.

### Flujo de un trabajo

1. El cliente publica; los trabajadores se postulan. Cada postulación tiene su chat con el dueño de la publicación (`GET /api/conversationByApplicationId/:applicationId`).
2. El cliente acepta una postulación: las demás pendientes quedan rechazadas y se crea el servicio.
3. El trabajo se cierra cuando **las dos partes** confirman con `PUT /api/finishJob`, en cualquier orden (el trabajador manda `applicationId`, el cliente `postId`).
4. Con el servicio completado, cada parte califica a la otra una vez (`POST /api/review`). El chat queda de solo lectura.

### Chat en tiempo real

- WebSocket en `ws(s)://<host>/chat?conversationId=<id>` con el mismo header `Authorization: Bearer <token>` de la API.
- Solo se conectan el trabajador y el dueño de la publicación. El remitente de cada mensaje es siempre el usuario de la sesión.
- Se puede escribir mientras la postulación esté pendiente o aceptada y la publicación no esté cerrada; después el historial es de solo lectura (`canWrite: false`).
- Si el servidor rechaza la conexión la cierra con un código `4400`, `4401` (sesión inválida), `4403` (sin permiso) o `4404`; la app no reintenta con esos códigos.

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
- Las fotos de las publicaciones se suben directo a Firebase Storage desde la app, sin sesión de Firebase: revisar que las reglas de Storage no permitan escribir a cualquiera.
- Cambiar el celular desde el perfil está deshabilitado hasta que exista la verificación del número nuevo por SMS.
- El chat vive en un solo proceso (las salas están en memoria): si el backend llega a correr con más de una instancia, hay que repartir los mensajes entre ellas (por ejemplo con Redis pub/sub).
- Un trabajo aceptado todavía no se puede cancelar.
