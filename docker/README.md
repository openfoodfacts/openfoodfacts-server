# Reference Docker / Makefile commands

<!--
NOTE: this file is copied to ref-docker-commands.md at documentation build time
-->

See also [Docker best practice at Open Food Facts](https://openfoodfacts.github.io/openfoodfacts-infrastructure/explanation/docker/#best-practice-for-docker-containers)

The docker/ directory contains `docker compose` overrides for running Product Opener on [Docker](https://docker.com).
The main docker compose file [`docker-compose.yml`](../docker-compose.yml) is located in the root of the repository.

The step-by-step guide to setup the Product Opener using Docker is available on [dev environment quick start guide](../docs/dev/how-to-quick-start-guide.md).

## Reproducible Builds

Product Opener uses [`cpm`](https://github.com/skaji/cpm) to install Perl dependencies and [`Carton`](https://metacpan.org/pod/Carton) (`cpanfile.snapshot`) as a lockfile for reproducible builds. `cpm` auto-loads `cpanfile.snapshot` when present (no ARGV, via `Carton::Snapshot` / `--snapshot`), using it as the primary resolver with a `MetaCPAN` fallback; `Carton::Snapshot` is kept only to *write* the snapshot because `cpm` cannot create snapshots; the script writes it from cpm's installed metadata without running the slow `carton install`.

For details on generating and updating the lockfile, see [how to generate cpanfile.snapshot](../docs/dev/how-to-generate-cpanfile-snapshot.md). To regenerate it, run `make generate_cpanfile_snapshot`.

## Makefile targets

Makefile targets are handy for beginners to start the project and for some usual tasks.

It's better though, as you progress, if you understand how things work and be able to use targeted docker compose commands.

See also [targets to run tests](../docs/dev/how-to-write-and-run-tests.md#running-tests)

| Command                   | Description                                                                            | Notes                                                         |
| ------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| `make dev`                | Setup a fresh dev environment.                                                         | Run only once, then use the `up`, `down`, `restart` commands. |
| `make agent`               | Isolate this git worktree from other worktrees on the same machine.                    | Run once per worktree, before `make dev`. No arguments needed: a free id and port are allocated automatically. |
| `make list-agents`         | List the worktrees registered on this machine, with their ids and ports.                | Use it to find a free `ID=` when you want to choose one.      |
| `make release-agent`       | Undo `make agent`: drop the generated block and free the id and port.                   | Add `ID=<id>` to also free an entry left by a deleted worktree. |
| `make print-agent-config` | Print the resolved per-worktree configuration (project name, domain, ports).           | Debugging aid for the command above.                          |
| `make build`              | build containers. Add `container=name` to build a specific container                   | args="--progress log" keeps all log in console (to debug failing build) |
| `make up`                 | Start containers.                                                                      |                                                               |
| `make down`               | Stop containers and keep the volumes.                                                  | Products and users data will be kept.                         |
| `make hdown`              | Stop containers and delete the volumes (hard down).                                    | Products and users data will be lost !                        |
| `make restart`            | Restart `frontend` and `backend` containers.                                           |                                                               |
| `make reset`              | Run `hdown` and `up`.                                                                  |                                                               |
| `make status`             | Get containers status (up, down, fail).                                                |                                                               |
| `make log`                | Get logs.                                                                              | Include only logs written to container's `stdout`.            |
| `make tail`               | Get other logs (`Apache`, `mod_perl`, ...) bound to the local `logs/` directory.       |                                                               |
| `make prune`              | Save space by removing unused Docker artifacts.                                        | Next build will take time (no cache) !                        |
| `make prune_cache`        | Remove Docker build cache.                                                             | Next build will take time (no build cache) !                  |
| `make clean`              | Clean up your dev environment: removes locally bound folders, run `hdown` and `prune`. | Run `make dev` to recreate a fresh dev env afterwards.        |
| `make import_sample_data` | Load sample data (~100 products) into the MongoDB database.                            |                                                               |
| `make import_prod_data`   | Load latest prod data (~4M products, ~14GB uncompressed) into the MongoDB database.    | Takes a long time. Not recommended for dev setups !             |
| `make lint`      | Indent and reformat your code[^lint]                       |

[^lint]: If you are having permission issues with `make lint` try writing the following commands :
`export MSYS_NO_PATHCONV=1
docker compose run --rm --no-deps -u root backend chown www-data:www-data -R /opt/product-opener/`
then run again `make lint` and you should be good to go

