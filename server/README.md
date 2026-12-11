# PhotoSolve local API + MySQL

The iPhone Simulator talks to the Node server on this Mac at `http://127.0.0.1:8787`. The server stores uploaded problem images under `server/uploads/` and saves category, image path, and solution rows in the local MySQL database `photosolve`. The OpenAI key remains on this server.

## MySQL and app account

The local MySQL database is `photosolve`, with `categories`, `questions`, and `solutions` tables. New installations use `db/schema.sql`; the server adds the keyword and category-order columns to an existing database on first use when needed.

The saved MySQL Workbench connection still authenticates as the local database administrator, so the forgotten typed password does not need to be reset. In Workbench, with **Local instance 3306** connected, create a limited app account in a new SQL tab. Choose a password yourself; do not send it in chat or put it in the project source:

```sql
CREATE USER 'photosolve_app'@'127.0.0.1' IDENTIFIED BY 'choose-a-local-password';
GRANT SELECT, INSERT, UPDATE, DELETE ON photosolve.* TO 'photosolve_app'@'127.0.0.1';
```

Add these lines to the existing `server/.env` (do not replace the file, since it may contain the OpenAI settings). Use the same password you chose in Workbench:

```env
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=photosolve_app
DB_PASSWORD=your-local-db-password
DB_NAME=photosolve
```

Then run `npm start --prefix server` from the project root. Check `http://127.0.0.1:8787/health`; `dbConnected` and `apiConfigured` should both be `true`.

## API routes

- `POST /solve`: send a photo to the configured vision model and get an explanation.
- `GET /categories`, `POST /categories`, `PATCH /categories/:id`, `DELETE /categories/:id`: manage categories.
- `PUT /categories/order`: save the category order using an `ids` array.
- `GET /questions?categoryId=...`, `GET /questions/:id`, `POST /questions`, `PATCH /questions/:id`, `DELETE /questions/:id`: manage saved problems and explanations.
- `GET /uploads/:file`: view a locally saved problem image.

The server binds only to loopback. It is intended for this Mac and its iOS Simulator, not as a public server.
