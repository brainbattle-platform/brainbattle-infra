# brainbattle-infra

Infrastructure setup for BrainBattle services using Docker Compose.

## Services

### Databases

- **auth-db** (PostgreSQL): Port `5433:5432`, Database: `brainbattle_auth`
  - Used by: `brainbattle-auth` service
  - **DATABASE_URL**: `postgresql://postgres:postgres@auth-db:5432/brainbattle_auth` (inside Docker)
  - **DATABASE_URL**: `postgresql://postgres:postgres@localhost:5433/brainbattle_auth` (local dev)

- **core-db** (PostgreSQL): Port `5434:5432`, Database: `brainbattle_core`
  - Used by: `brainbattle-core` service

- **msg-db** (PostgreSQL): Port `5435:5432`, Database: `brainbattle_messaging`
  - Used by: `brainbattle-messaging` service

### Other Services

- **redis**: Port `6379:6379`
- **bb-minio**: Ports `9000:9000` (API), `9001:9001` (Console)

## Network

All services run on the `brainbattle-net` bridge network.

## Usage

```bash
# Start all services
docker-compose up -d

# Stop all services
docker-compose down

# View logs
docker-compose logs -f [service-name]
```