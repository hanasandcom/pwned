# Pwned Password Index

Pwned is a private, read-only service for checking whether a SHA-1 password hash appears in a set of leaked-password records. A caller sends a five-character hexadecimal hash prefix and receives the matching compressed range. The caller checks the remaining 35 characters locally.

The service never receives a password or complete hash. It is designed for use by trusted applications on a private network, not as a public endpoint.

## Interface

### Health

```http
GET /health
```

Returns `200` with `{"ok":true}` when the process is ready.

### Prefix range

```http
GET /range/5BAA6
```

The path must contain exactly five hexadecimal characters. A successful response uses content type `application/vnd.hanasand.pwned-prefix` and contains a binary `PWNPRF01` or `PWNPRF02` envelope. It includes the source catalog and one or more pre-compressed index blocks. Clients decompress the block and compare the full hash suffix locally. The service does not count or remove duplicate records from a response.

Invalid requests return `400`. An unreadable, malformed, or over-budget index range returns `503`. Responses include `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.

The envelope layout and validation rules are implemented in [`scripts/serve-compact-index.py`](scripts/serve-compact-index.py) and [`scripts/compact_index.py`](scripts/compact_index.py). The API is intentionally small; it does not accept passwords, full hashes, arbitrary file paths, or general search expressions.

## Privacy and limits

The five-character prefix is visible to the service and to systems that can observe its private-network traffic. It narrows the candidate set but does not make password recovery impossible in every threat model. The complete hash remains with the caller, which checks the returned range locally.

This protocol provides prefix-based disclosure, not private set intersection. Keep the service on a trusted network, avoid logging request paths, and describe the prefix disclosure accurately to users. The HTTP listener has no authentication of its own; network access controls are part of the deployment boundary.

## Run locally

The index files are generated and maintained separately; they are not included in this source checkout. With the index files available at the configured paths, start the service from this directory:

```sh
docker network create --driver bridge --internal --subnet "${PWNED_NETWORK_SUBNET:-10.250.2.0/24}" pwned-private
PWNED_DATA_DIR=./compact-inventory docker compose -f compose.prefix.yml up -d
docker exec pwned python3 -c 'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8099/health").read().decode())'
docker exec pwned python3 -c 'import urllib.request; response=urllib.request.urlopen("http://127.0.0.1:8099/range/5BAA6"); print(response.status, response.headers.get_content_type())'
```

Compose keeps port `8099` private inside its own Docker network, `pwned-private`. The deploy script creates that network if needed, defaulting to `10.250.2.0/24`; set `PWNED_NETWORK_SUBNET` if that range is already in use. Consumers join it independently and call the stable service name `pwned`; the service does not depend on the website or API Docker networks. The container runs read-only with dropped Linux capabilities, no privilege escalation, bounded memory and CPU, and read-only index mounts. The host does not publish the endpoint; local checks run inside the container.

Compose reads the master index and source overlay from `PWNED_DATA_DIR` (default `./compact-inventory`). These large data files must exist before the service starts. The production deploy defaults this setting to the existing `hashes/` data directory, so index files stay outside the code release. See [`scripts/compact-inventory.md`](scripts/compact-inventory.md) for the file format, verification, and maintenance procedures.

Deploy this service independently from the Hanasand website and API by running `./deploy.sh` from the production checkout on Inspur. The script updates this repository's `main` branch, recreates only the Pwned Compose service, and checks `/health` and the prefix-range response contract. It does not read website/API release markers or restart consumer services. Consumers depend on the stable private HTTP contract above, not a particular consumer release. Website, API, and Identity containers can attach to `pwned-private` through their own Compose configurations; changes to the Pwned implementation do not require rebuilding them.

## Data and operations

The compact index stores SHA-1 hashes in prefix-addressable blocks. The primary index and source overlay preserve source-file catalogs so responses can report the record's source. Input data is converted and verified before it is served; the runtime opens indexes read-only and does not modify them.

Check `/health`, container health, and service logs when diagnosing an outage. A successful range request depends on the requested block being valid and within the configured response and expansion limits. Large ranges require more transfer time than small ranges: the service returns the full compressed prefix bucket so callers can perform the suffix check without sending the complete hash.

## Repository map

- [`scripts/serve-compact-index.py`](scripts/serve-compact-index.py): private HTTP service.
- [`scripts/compact_index.py`](scripts/compact_index.py): compact index reader and format checks.
- [`scripts/compact-inventory.md`](scripts/compact-inventory.md): data format, verification, and maintenance.
- [`compose.prefix.yml`](compose.prefix.yml): container and network configuration.

The repository contains service code and inventory tooling. The production index data is stored and managed separately from Git.
