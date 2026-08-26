# CogniDB

A native macOS SQL client (a Swift/SwiftUI port of the Linux app
[Sequeler](https://github.com/ellie-commons/sequeler)). Connects to
**PostgreSQL**, **MySQL/MariaDB**, and **SQLite** with a friendly UI.

> Status: functional MVP. SQLite, PostgreSQL and MySQL work end-to-end.
> SSH tunneling and some polish are on the roadmap (see below).

## Requirements

- macOS 14 or later
- Xcode 16+ / Swift 6 (only needed to build)

## Build & run the app

Produce a double-clickable `CogniDB.app`:

```bash
./Packaging/build-app.sh
open dist/CogniDB.app
```

To move it to Applications:

```bash
cp -R dist/CogniDB.app /Applications/
```

### Run from source (for development)

```bash
swift run CogniDB       # launches the app
swift test              # runs the test suite
```

## Using it

1. Launch the app — you land on the Welcome screen.
2. Click **Add a New Database**.
3. Pick the engine:
   - **SQLite**: choose a `.db` / `.sqlite` file.
   - **PostgreSQL / MySQL / MariaDB**: fill host, port, database, username,
     password. Passwords are stored in the macOS **Keychain**, never on disk.
4. **Test Connection** to validate, then **Connect**.
5. Browse tables in the sidebar; use the **Structure / Content / Relations /
   Query** tabs. Write SQL in the Query tab and press **⌘⏎** to run.
6. Export query results as **CSV** or **Text** from the results toolbar.

## Architecture

Swift Package with four targets:

| Target | Responsibility |
|--------|----------------|
| `SequelerCore` | Models, the `DatabaseConnection` / `SQLDatabase` protocols, services (Keychain, settings, connection store, app state), result export |
| `SequelerDrivers` | One `actor` per engine: SQLite (GRDB), PostgreSQL (PostgresNIO), MySQL (MySQLNIO) |
| `SequelerUI` | SwiftUI views |
| `SequelerApp` | App entry point, wiring |

Security note: unlike the original, all identifiers are quoted and values are
bound as parameters, closing the SQL-injection hole present upstream.

## Roadmap

- SSH tunneling (NIOSSH/Citadel)
- Inline table rename, query-parameter dialog
- Editor theme picker, multi-window
- Connection import/export
- Code signing + notarization for distribution

## Tests

```bash
swift test
# Live PostgreSQL integration (optional, needs a server):
#   docker run -d --rm --name pg -e POSTGRES_PASSWORD=testpass \
#     -e POSTGRES_DB=testdb -p 55432:5432 postgres:16-alpine
#   SEQUELER_PG_TEST=1 swift test --filter PostgreSQLIntegration
```
