# How to use GitHub Codespaces for remote development

Use [GitHub Codespaces][codespaces] when you want to develop Product Opener on a
remote machine instead of installing Docker and the project dependencies locally.
The repository already includes a [Dev Container configuration][devcontainer]
used by Codespaces.

GitHub includes a monthly Codespaces quota with personal Free and Pro plans. The
amount depends on your plan and current GitHub billing settings. Check the
[Codespaces billing documentation][codespaces-billing] before starting a large
build.

## Create a codespace

1. Sign in to GitHub and open the [openfoodfacts-server repository][repository].
2. Select **Code**, open the **Codespaces** tab, and select **Create codespace
   on main**. To work on an existing branch, choose that branch first.
3. Wait for the browser-based VS Code window to finish creating the environment.
   Codespaces uses `.devcontainer/devcontainer.json`, including the Docker
   Compose services and extensions configured for this repository.

The first creation can take several minutes. The configuration runs
`make run_deps` while the container is initialized. When the terminal is ready,
start the Product Opener development stack:

```sh
make dev
```

This builds the images, imports sample data, and starts the services. Use the
same commands as a local checkout from the [Docker quick-start guide](how-to-quick-start-guide.md),
including `make status`, `make log`, `make livecheck`, and `make checks`.

## Open the development site

The web service listens on port 80 inside the codespace.

1. Open the **Ports** panel in VS Code.
2. Add port `80` if it was not forwarded automatically.
3. Use the globe button for port 80 to open its forwarded URL.

GitHub documents the forwarded URL as
`https://CODESPACENAME-80.app.github.dev`. Keep the port private unless you
need to share the site with someone else. A public port can be viewed by anyone
who has its URL. See [Forwarding ports in your codespace][forwarding-ports] for
the visibility and protocol options.

Product Opener normally uses `*.openfoodfacts.localhost` for local hostnames.
The forwarded Codespaces URL is suitable for browsing the development site. If
you need the local hostname for a browser or an external client, use the VS Code
desktop client or GitHub CLI to forward port 80 to an available local port, then
open the corresponding `world.openfoodfacts.localhost` address. Do not commit
local port or hostname overrides to `.env`.

## Work on a branch and open a pull request

Create or switch to a branch before editing. Commit and push from the integrated
terminal or the Source Control view. Then open a pull request on GitHub and run
the checks from the [contribution guide](../../CONTRIBUTING.md).

Stop the codespace when you finish. Stopped codespaces retain their files and
can be restarted later, while deleting one removes its uncommitted workspace
state.

[codespaces]: https://github.com/features/codespaces
[codespaces-billing]: https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-codespaces/about-billing-for-github-codespaces
[devcontainer]: https://github.com/openfoodfacts/openfoodfacts-server/blob/main/.devcontainer/devcontainer.json
[forwarding-ports]: https://docs.github.com/en/codespaces/developing-in-a-codespace/forwarding-ports-in-your-codespace
[repository]: https://github.com/openfoodfacts/openfoodfacts-server
