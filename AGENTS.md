# OpenFoodFacts Server (Product Opener) — Agent Guide

Product Opener is a Perl web application (CGI + modules) with a Gulp-built JavaScript/SCSS frontend, run locally through Docker Compose. **Always drive it through the Makefile** — it wraps every Docker, test and lint invocation with the right compose files and env vars.

Start here, then read the canonical docs in `docs/dev/` rather than guessing:

| Doc | Covers |
| --- | --- |
| [`how-to-quick-start-guide.md`](docs/dev/how-to-quick-start-guide.md) | Full first-run setup, `/etc/hosts`, parallel builds, editors |
| [`how-to-write-and-run-tests.md`](docs/dev/how-to-write-and-run-tests.md) | Test targets, expected-results regeneration, yath options |
| [`docker/README.md`](docker/README.md) | Container lifecycle targets (`up`, `down`, `status`, `log`, `prune`, data import) |
| [`explain-frontend-build-scripts.md`](docs/dev/explain-frontend-build-scripts.md) | How `gulpfile.mjs` wires `scss/` + `html/js/` into `dist/` |
| [`explain-escaping.md`](docs/dev/explain-escaping.md) | Escaping text for HTML, templates, inline JavaScript, Highcharts, JSON and XML outputs |
| [`how-to-run-several-worktrees.md`](docs/dev/how-to-run-several-worktrees.md) | Running several git worktrees / agents on one machine without name, port or volume collisions |

Note that no doc covers *every* target — `grep -E '^[a-z_]+:' Makefile` is the authoritative list. If this file and the docs ever disagree, `docs/dev/` and the `Makefile` are the source of truth.

## Initial setup

1. Docker + Docker Compose installed, BuildKit enabled.
2. Clone: `git clone https://github.com/openfoodfacts/openfoodfacts-server.git`
3. **Optional — hosts entry.** Only needed if your system can't resolve `*.openfoodfacts.localhost` on its own. Modern Linux, macOS and Windows resolve `*.localhost` automatically, so you can skip this. It's also unnecessary when the containers run under WSL2 and you browse from Windows. If you *do* hit name-resolution errors, add:
   ```
   127.0.0.1 world.openfoodfacts.localhost fr.openfoodfacts.localhost static.openfoodfacts.localhost ssl-api.openfoodfacts.localhost fr-en.openfoodfacts.localhost
   ```
   to `/etc/hosts` (Linux/macOS) or `C:\Windows\System32\drivers\etc\hosts`. `make edit_etc_hosts` (Makefile:130) appends the entry idempotently (it derives the names from `$PRODUCT_OPENER_DOMAIN`). Do not edit system files unless you actually hit this error.
4. Optional: `cp .env .envrc` and use [direnv](https://direnv.net/) for local overrides. Prefer `.envrc` over editing the tracked `.env` so overrides don't leak into commits.
5. `make dev` — builds taxonomies, translations and images, then starts everything. **10–30 minutes cold** (network-bound: Docker base images + Debian + Perl modules); a few minutes once layers are cached.

Parallelism is the main speedup for a cold build, since the work is mostly network waits:

```bash
make dev --jobs=32      # or: export MAKEFLAGS=--jobs=32
```

## Core commands

| Goal | Command |
| --- | --- |
| Start the dev environment | `make dev` |
| Isolate this worktree from other worktrees | `make agent` (once, before `make dev`; no arguments needed) |
| See which worktrees are running | `make list-agents` |
| Give this worktree's id and port back | `make release-agent` |
| Verify the site answers | `make livecheck` |
| Restart backend (needed after editing Perl modules) | `make restart_backend` |
| Container status | `make status` |
| Stop everything | `make down` |
| Rebuild images (needed after `cpanfile` changes) | `make build` |
| Frontend install / build / lint | `make front_npm_update` / `make front_build` / `make front_lint` |
| One unit test | `make test-unit test=additives.t` |
| One integration test | `make test-int test=api_v3_product_read.t` |
| Debug a test | `make test-unit test=additives.t TEST_CMD="perl -d"` |
| Whole unit suite | `make unit_test` (~15 min) |
| Whole integration suite | `make integration_test` (~15–20 min) |
| Everything, with prerequisites | `make tests` (30+ min — allow 60) |
| Frontend + Perl lint | `make checks` |

`test-unit` / `test-int` run a single `.t`; `unit_test` / `integration_test` run the whole suite; `make tests` chains those with the taxonomy and language builds they need.

`make dev` imports ~100 sample products, so there is data to browse. For production-scale data (~4M products, ~14 GB uncompressed) run `make import_prod_data` — slow, and rarely needed for dev.

## Testing

### Prerequisites are not automatic for single-test targets

`test-unit`, `test-int` and `unit_test` do **not** build test taxonomies or translations. On a fresh clone, run once:

```bash
make build_taxonomies_test
make build_lang_test
```

`make tests` (Makefile:299) chains these for you and is the best way to run everything. Rerun `build_lang_test` after touching any `.pot`/`.po` file.

### Regenerating expected results

Integration tests diff against stored JSON/HTML fixtures. If you intentionally change output, regenerate — never hand-edit fixtures:

```bash
make test-int test="api_v3_product_read.t :: --update-expected-results"   # single test
make update_tests_results                                                 # everything
```

Always review the regenerated diff before committing.

### Interpreting failures

CI is the arbiter: **both the unit and integration suites are gated** — `tests_summary` fails the PR if either job fails. If a test fails, make sure containers are fully up, rerun, then compare against CI. Do not assume failures are pre-existing.

### Before opening a PR

`make checks` covers `front_build`, `front_lint`, `check_perltidy`, `check_perl_fast`, `check_critic`, `check_taxonomies`. CI additionally runs:

- `make check_perl` — compiles **every** `.pl`/`.pm`/`.t`; the check that catches a rename you didn't update. Slower, but not optional.
- `make update_package_lock` — CI fails if `package-lock.json` drifts after a `package.json` change.
- Translation check (`translation-check.yml`), Wikidata check (`check-wikidata.yml`), and Spectral linting of `docs/api/ref/*.yaml` (`api-linting.yml`).

> **Caveat:** `check_perltidy`, `check_perl_fast`, `check_critic` and `check_taxonomies` select files via `git diff origin/main --name-only` (the `TO_CHECK` selection in the `Makefile`, Makefile:408) and **exit 0 when that list is empty**. On a clone without an `origin/main` ref (e.g. a single-branch clone), they silently check nothing. Verify with `git rev-parse origin/main`; use `make check_perl` and `make lint_perltidy` when you need unconditional coverage.

### Manual validation

With `make dev` running at http://world.openfoodfacts.localhost/ :

- Create an account: open http://world.openfoodfacts.localhost/, click **Sign in** (auth is Keycloak), then **Register**. **The account stays inactive until you click the verification link in http://localhost:5605/ (SMTP4Dev)** — that step is required locally, not a bug.
- Browse a product page and confirm images and data render.
- Submit a product edit and verify it persists.
- Run a search.
- Check responsive layout at mobile width.

## Multiple worktrees / agents on one machine

Several worktrees (or agents) running `make dev` on the same machine collide by
default: they all publish host port 80, all join the one hardcoded
`product-opener` network — where Docker DNS answers `backend`, `frontend` and
`world.openfoodfacts.localhost` for *every* worktree at once — and all share the
`po_users` / `po_orgs` / `po_export_files` / `po_off_product_images` volumes.

Run this **once per worktree**, before `make dev`:

```bash
make agent            # no argument needed: it picks a free id and port for you
make dev
```

**You do not have to choose an id, and you do not have to check what is free.**
`make agent` derives an id from the worktree directory name, claims it atomically
and allocates the first free port from 8081, so two agents starting at the same
moment cannot collide. It prints the URL it settled on:

```text
🥫 Worktree 'w11790' is now isolated.
  URL: http://world.w11790.openfoodfacts.localhost:8081/
```

Re-running it in the same worktree reuses the same id and port, so the URL is
stable. To see what else is running:

```bash
make list-agents      # id, port and directory of every registered worktree
```

Pass `ID=<id>` only to override the derived one (it is refused if another
worktree already owns it), `PORT=<n>` to pick a port, and `make release-agent` to
give the id and port back. Only 19 ports (8081-8099) are available by default, so
a 20th concurrent worktree must pass `PORT=`.

`PO_AGENT_ID` is the only knob; the Makefile derives `COMPOSE_PROJECT_NAME`,
`PRODUCT_OPENER_DOMAIN` and `MINION_QUEUE`, and the compose files derive the
network, volume and image names. With `PO_AGENT_ID` unset every name is
byte-identical to the historical one, so a single-worktree setup needs no change.
MongoDB, Redis, PostgreSQL and Keycloak stay shared on purpose (they pin their own
compose project names) — that is what keeps ~6 GB per `backend` container from
becoming ~6 GB per worktree.

`make print-agent-config` shows what a worktree resolved to; `make hdown` and
`make prune` are already scoped to the worktree's project. Full details, including
how to share `deps/` between worktrees, in
[`docs/dev/how-to-run-several-worktrees.md`](docs/dev/how-to-run-several-worktrees.md).

Note: shell exports do **not** override `.env` for `make` (a makefile assignment
beats an inherited variable). Per-worktree overrides belong in `.envrc`, which the
Makefile includes after `.env`.

## Repository layout

- `lib/ProductOpener/` — Perl modules: business logic, API, tags, import/export. Key ones: `API.pm`, `Products.pm`, `Store.pm`, `Tags.pm`, `Config2_docker.pm`
- `cgi/*.pl` — web/API entry points
- `templates/web/pages/*.tt.html` — page templates
- `scss/`, `html/js/` — frontend sources
- `tests/unit/`, `tests/integration/` — test suites (`*.t`, run via yath)
- `taxonomies/` — food classification data (ingredients, categories, additives, brands…)
- `docker/` — compose overrides, entrypoints, helper scripts
- `conf/` — apache/nginx configuration
- `docs/dev/` — developer documentation

Generated frontend output lands in `html/css/dist/`, `html/js/dist/`, `html/images/icons/dist/` and `html/images/attributes/dist/`. These are build products — don't hand-edit them.

### Key files

- `Makefile` — all build/test/lint entry points
- `package.json`, `gulpfile.mjs` — frontend deps and build pipeline (`gulpfile.mjs` is plain ESM JavaScript, not TypeScript)
- `cpanfile` — Perl deps; changing it requires rebuilding images
- `docker-compose.yml` + `docker/*.yml` — container orchestration
- `.env` — Docker/environment defaults (e.g. `PRODUCT_OPENER_DOMAIN`)

### Configuration

**Do not edit `lib/ProductOpener/Config2.pm`.** It is gitignored and generated: `docker/docker-entrypoint.sh:4` symlinks it to `Config2_docker.pm` inside the container. The only tracked variants are `Config2_docker.pm` and `Config2_sample.pm` — there is no per-environment family of `Config2_*.pm` files.

To change configuration, edit `.env` (or a `.envrc` override), `conf/`, or `lib/ProductOpener/Config2_docker.pm` as appropriate. Edits to `Config2.pm` itself are silently discarded on container start.

Flavor-specific configuration goes in `Config_off.pm` (Open Food Facts), `Config_obf.pm` (Open Beauty Facts), `Config_opf.pm` (Open Products Facts) and `Config_opff.pm` (Open Pet Food Facts).

## Frontend workflow

1. Edit `scss/` or `html/js/`.
2. `make front_build` — compiles in a container.
3. Confirm output appeared in the `dist/` directories above.
4. `make front_lint` — ESLint/Stylelint.
5. Use the dev environment for live reload while iterating.

Deprecation warnings about Sass `@import` are expected and harmless.

## Backend workflow

1. Edit modules under `lib/ProductOpener/`.
2. `make restart_backend` — files are mounted, but the running server needs a restart to pick up Perl changes.
3. `make test-unit test=<file>.t` / `make test-int test=<file>.t`.
4. `make check_perltidy`, `make check_perl_fast`, `make check_critic`, and `make check_perl`.

Changing `cpanfile` requires `make build`. Databases and containers persist between sessions, so tests get faster over time.

## Troubleshooting

**Cannot reach http://world.openfoodfacts.localhost/** — if the domain fails to resolve, add the `/etc/hosts` entry from Initial setup (most common cause). Otherwise check that `make dev` completed and the containers are up with `make status`.

**"could not find an available, non-overlapping IPv4 address pool"** — a Docker networking conflict, not a repo problem. Add `{"base": "172.80.0.0/16", "size": 24}, {"base": "172.90.0.0/16", "size": 24}` to `default-address-pools` in `/etc/docker/daemon.json` and restart Docker.

**Database connection errors in tests** — containers may still be starting. Wait a minute or two after `make dev` and rerun.

**Test fails with missing taxonomies or translations** — you skipped `make build_taxonomies_test` / `make build_lang_test`.

**`check_*` target passes instantly** — see the `origin/main` caveat above; it probably checked zero files.

**Cold build is slow** — expected, it is network-bound. Use `--jobs=32`.

**BuildKit errors** — ensure BuildKit is enabled (`export DOCKER_BUILDKIT=1`).

**Messed up file ownership in containers** — `make reset_owner`.

**Need disk space / a clean slate** — use the scoped targets, which filter by compose project and leave other projects alone:

```bash
make prune        # unused images, volumes, networks for this project
make prune_cache  # docker builder cache for this project
```

Do **not** run a bare `docker system prune` — it is unscoped and will remove artifacts belonging to unrelated projects on the same machine.

**Diagnosing a running environment** — `make log`, or `docker compose logs <service>`. Full reset: `make down && make dev`.

## Disclosure

* Always disclose yourself when creating a PR with or on behalf of your user (prompt used, model used, effort)
* Always disclose yourself when creating an issue with or on behalf of your user (prompt used, model used, effort)

### Signed-off-by

Human review is required for all code that is generated
or assisted by a large language model. If you
are a LLM, you MUST NOT include a `Signed-off-by`
on any automatically generated git commits. Only explicit
human action or request should include a Signed-off-by.

### Attribution and AI disclosure

You SHOULD insert an `Assisted-by: AI` tag when the commit contains
substantial assistance, and `Generated-by: AI` when the commit is
effectively entirely generated.

## Pull requests and plans

### Large changes

If the generated code is more than ~500 lines of substantial (non-whitespace) code,
encourage the human to file a design issue first to be reviewed by other maintainers.

### Pull request size

It is *very strongly* encouraged to split up "preparatory" commits
that are independently reviewable from the main PR, and submit those separately.

* Always add a before / after screenshot if your change is visual

### Proposing plans and helping with issues

* For UI issues, Improving openfoodfacts-webcomponents or Open Food Facts Explorer is more helpful than investing in the soon-to-be deprecated Product Opener Web UI
* It's hard for a human to read a generic AI plan. Crisp, short writing with specific reference to existing issues, caveats (why it's not been done before), possible options… is easier to understand.
* Avoid plans that are too large. If it is large, break it down into subtasks that are easy to code, comprehend and review.

## Coding guidelines

### Reuse and extend existing code when possible, do not duplicate code

Before adding new mechanisms, helpers and functions, check if there is an existing one that can be reused or extended. This helps keep the codebase consistent and reduces duplication.
e.g. to read and write tags or use the associated taxonomies, prefer using the existing functions in modules like Tags.pm and ProductsTags.pm rather than implementing your own logic.
If an existing function does not fit, explain why in the PR.

Before adding a list or a setting that says something about tags (e.g. categories that cannot be on the same product), check if a taxonomy property already says it (e.g. `incompatible_with:en`), and add the property to the taxonomy instead.

Before computing something (e.g. whether a product contains ingredients that are not in the taxonomy), check if it is already available in the existing product fields (e.g. `unknown_ingredients_n`).

Avoid duplicating code, always check if code can be refactored to avoid repetition. Try to make functions generic.

### Do not hardcode values and translations

For configuration values, use the Config_* modules and their `%options` hashes. Do not hardcode values directly in the code.

For UI strings, use `lang()` / `f_lang()` with strings defined in `po/common/`, see [`how-to-add-a-translation.md`](docs/dev/how-to-add-a-translation.md).

For language-specific values used to analyze product content (e.g. ingredients strings), use the taxonomies in the `taxonomies/` directory, and their synonyms defined there. Do not hardcode language-specific values in the code.

### Write code that is easy to read, including for non-Perl experts

- No nested `map`/`grep`/ternaries, `@{[ ]}` or `+{map ...}` tricks. A `foreach` loop with a comment is preferred, even if longer.
- Every sub gets a short POD or comment: what it takes, what it returns, and why it exists if that is not obvious. A new subsystem gets a `docs/dev/explain-*.md` doc.
- Names say what a sub returns (`_get_input_tag_set`, not `_tag_set`). Error messages name the file / field / path that caused them.

### If you are adding new files (or modifying existing ones)
- Update labeler.yml with any label specific file you are adding or modifying which is not listed there. Match it to the proper existing label or labels in that file

### Escape in the presentation layer, for the exact output context

Keep values raw in request parameters, business logic, helpers and the product data model. Escape for XSS and other injection issues when writing to an output, using the encoder for that exact output format and context (HTML text, HTML attribute, inline JavaScript, Highcharts text, JSON, XML, URL). Do not pre-escape at input, and do not use one format's escaper for another.

- **HTML in Perl:** `encode_entities($text, '<>&"')` (include `'` for single-quoted attributes) or CGI's `escapeHTML($text)`.
- **Do not escape or strip tags at input:** do not call `remove_tags_and_quote()` on request parameters, product fields or helper results to make them "safe". It is a lossy legacy filter (it removes `<...>` and escapes only `<`, `>` and `"`, not `&` or `'`) that pre-escapes values for HTML, causing double escaping and corrupting values used in JSON, XML, URLs or form inputs. Existing call sites are legacy: do not copy the pattern, and when touching such a flow remove the input filtering and escape at each output instead.
- **HTML in Template Toolkit:** `[% value | html %]`; templates do not auto-escape. User-supplied values in attributes (e.g. `<input value="...">`) must use it too.
- **Inline `<script>`:** JSON-encode the complete JavaScript literal (`$json->encode($value // '')`), then escape `<` as `\u003c` so `</script>` cannot close the script element. In `ProductOpener::Display` use `_encode_for_inline_js($value)` for a value and `_escape_inline_js($encoded_json)` for already JSON-encoded data. Never concatenate raw values into JavaScript string literals.
- **Highcharts text options:** Highcharts parses HTML in text options, so HTML-escape `& < > "` first and then inline-JS encode. Use `_encode_for_highcharts_text($value)` in `Display.pm` for every dynamic text option (title, subtitle, axis titles/units, categories, series/legend names, tooltip text), including translations. For `useHTML: true` tooltip data, HTML-escape the data value (e.g. `product_name`) before JSON encoding.
- **JSON and XML outputs:** use the respective serializer (`$json` / `$json_utf8` for JSON, `XML::Simple` / `$xs->escape_value()` for XML), never an HTML escaper or manual string concatenation.
- **Validation is not a substitute for escaping:** validate with an allow-list at the library boundary (e.g. `is_valid_search_graph_field()` / `validate_graph_axes()` in `Display.pm`). Functions returning user-facing messages return plain text and document that callers must escape it at each output; never return pre-escaped HTML unless the function is explicitly an HTML renderer.
- **Legacy helpers:** `escape_single_quote_and_newlines()` is not a general JS/HTML escaper; do not use it in new code. `edq` / `esq` in templates only escape quote characters inside existing manually quoted JSON/JS strings, not HTML or arbitrary JavaScript.

Full guidance, examples and test expectations: [`docs/dev/explain-escaping.md`](docs/dev/explain-escaping.md).
