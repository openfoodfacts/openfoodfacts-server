# How to setup the Dev environment (quick start guide)

This guide will allow you to rapidly build a ready-to-use development environment for **Product Opener** running in Docker.
As an alternative to setting up your environment locally, follow the [Gitpod how-to guide](how-to-use-gitpod.md)
to instantly provision a ready-to-code development environment in the cloud.

First setup time estimate is `10-30min` with the following **recommended** specs:
* `8 GB` of RAM dedicated to Docker client
* `6` cores dedicated to Docker client
* `12 MB/s` internet speed

## 1. Prerequisites

**Docker** is the easiest way to install the Open Food Facts server, play with it, and even modify the code.

Docker provides an isolated environment, very close to a Virtual Machine. This environment contains everything required to launch the Open Food Facts server. There is **no need to install** Perl, Perl modules, Nginx, or Apache separately.

> **_NOTE:_**  New to Perl? Check [how to learn perl](how-to-learn-perl.md)!

**Installation steps:**
- GIT version >= 2.25.0
- [Install Docker CE](https://docs.docker.com/engine/install/) (Docker Engine)
- [Docker Compose v2 or later](https://docs.docker.com/compose/install/) (Docker Compose CLI plugin)
  - Ensure a supported version of Docker Compose V2 is installed and registered as a Docker CLI plugin. Note that Product Opener commands invoke Docker Compose through the Docker CLI plugin (`docker compose` with a space), rather than invoking a standalone `docker-compose` executable directly.
  - Verify your installation by running:
    ```bash
    docker compose version
    ```
> If you run e.g. Debian or Ubuntu, don't forget to add your user to the `docker` group and ensure the `docker-compose-plugin` package is installed alongside Docker Engine.

### MacOS Prerequisites: Installing GNU grep for Full Regex Support

On macOS, the default version of **grep** is BSD grep, which does not support certain GNU-specific options—most notably, the `-P` flag for Perl-compatible regular expressions. If you encounter errors like:

```bash
grep: invalid option -- P
usage: grep [-abcdDEFGHhIiJLlMmnOopqRSsUVvwXxZz] [-A num] [-B num] [-C[num]] …
```

You can resolve the issue by installing GNU grep and prioritizing it in your shell's PATH.

#### Steps to Install GNU grep

1. **Install GNU grep via Homebrew:**

   ```bash
   brew install grep
   ```

2. **Update Your PATH:**

   Add the following line to your `~/.zshrc` (or your shell’s configuration file):

   ```bash
   export PATH="$(brew --prefix grep)/libexec/gnubin:$PATH"
   ```

   This ensures that the GNU version (often available as `ggrep`) is used by default instead of BSD grep.

3. **Apply the Changes:**

   Restart your terminal or run:

   ```bash
   source ~/.zshrc
   ```

4. **Verify Installed Version:**

Run the following command to ensure that GNU grep is installed and properly configured:

```bash
grep --version
```

You should see an output similar to the example below, indicating that GNU grep (with Homebrew packaging) is active and supports the `-P` option via PCRE2:

```bash
grep (GNU grep) 3.11
Packaged by Homebrew
Copyright (C) 2023 Free Software Foundation, Inc.
License GPLv3+: GNU GPL version 3 or later <https://gnu.org/licenses/gpl.html>.
This is free software: you are free to change and redistribute it.
There is NO WARRANTY, to the extent permitted by law.

Written by Mike Haertel and others; see
<https://git.savannah.gnu.org/cgit/grep.git/tree/AUTHORS>.

grep -P uses PCRE2 10.44 2024-06-07
```

After completing these steps, running grep commands (for example, as part of `make log`) will use GNU grep with full support for options like `-P`.

### Windows Prerequisites

When running with Windows, install [Docker Desktop](https://www.docker.com/products/docker-desktop/) **which will cover all of the above**.

The Make tasks use a number of Linux commands, such as rm and nproc, so it is recommended to run Make commands from the Git Bash shell. In addition, the following need to be installed and included in the PATH:

- [Make for Windows](http://gnuwin32.sourceforge.net/packages/make.htm)
- [wget for windows](https://eternallybored.org/misc/wget/) (In order to download the full product database). If you want to download wget with the executable, copy the wget.exe file to C:/Windows/System32 and you are done.

The process of cloning the repository will create a number of symbolic links which require specific permissions under Windows. In order to do this you can use any one of these alternatives:

 - Use an Administrative command prompt for all Git commands
 - Completely disable UAC
 - Specifically grant the [Create symbolic links](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/create-symbolic-links) permission to your user

Make sure you also activated the [Developer mode](https://learn.microsoft.com/en-us/windows/apps/get-started/enable-your-device-for-development) on your device.


### Windows Subsystem for Linux (WSL) Prerequisites

Ensure that you have WSL installed on your Windows machine. For instructions on how to do so, you can follow [Microsoft's guide to install WSL](https://learn.microsoft.com/en-us/windows/wsl/install).

After successfully installing WSL, you need to set up your Linux distribution and install Docker on it:
- Go to the Microsoft Store and install [Ubuntu](https://www.microsoft.com/store/productId/9PDXGNCFSCZV?ocid=pdpshare) as your Linux distribution
- Open Ubuntu and execute the commands/instructions specified in [Installing Docker Engine on Ubuntu](https://docs.docker.com/engine/install/ubuntu/) (**NOTE: this is NOT the same thing as Docker for Desktop)
- Restart your computer to ensure all changes take effect and WSL can properly integrate with Docker

### Docker Desktop Prerequisite

If you use Docker Desktop:

- ensure you allow enough memory for your VMs (**minimum 4 GB, 8 GB recommended**)
- ensure you Enabled host networking (in Resources / Network)

#### macOS Users: Use VirtioFS to Avoid File Sync Issues

If you're on macOS and run into "missing taxonomy files" errors when running `make dev`, the culprit is usually Docker's file sharing being a bit slow. Switching to VirtioFS fixes this:

1. Open **Docker Desktop** and go to **Settings** (the gear icon)
2. Head to **Resources** → **File Sharing**
3. Select **VirtioFS** under "Virtual file shares"
4. Hit **Apply & Restart**

VirtioFS is way faster than the default and should sort out any timing issues. You'll need macOS 12.5 or later for this to work.

Still having trouble? Try bumping up Docker's resources—6-8 GB of memory and 4+ CPU cores usually does the trick.


## 2. Fork and clone the repository from GitHub

> _You must have a GitHub account and fork the project if you want to contribute to Open Food Facts development, but it’s not required if you just want to see how it works._

> _Cloning Open Food Facts server with the default options downloads 2.23 GiB (as of 2024-03). See [Shallow Clone](#shallow-clone) if this might be a problem for you._

### Fork the repository

If you want to collaborate you will need to fork the repository.
(See [*Creating a pull request from a fork* in Github documentation](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/proposing-changes-to-your-work-with-pull-requests/creating-a-pull-request-from-a-fork) for an explanation.)

Go to https://github.com/openfoodfacts/openfoodfacts-server and click the "Fork" button.

This will create a new repository in your GitHub account.
eg. (for an hypothetical my-user-id user): https://github.com/my-user-id/openfoodfacts-server.

This is the url you have to use in the following instructions.

Very important: always work in new branches, never in "main", otherwise it will be difficult
to sync your project with the upstream repository (the openfoodfacts original repository).

From time to time (before starting a new branch), it's a good idea to sync your fork,
either using the github interface and then pulling "main" locally, or from the command line.

### Clone

Choose your preferred way to clone, either:

#### On Windows:

If you are running Docker on Windows, please use the following git clone command:

```bash
# replace my-user-id with your user id if you forked the repository, otherwise use openfoodfacts
git clone -c core.symlinks=true https://github.com/my-user-id/openfoodfacts-server.git
```
or (if you want to use ssh)
```bash
# replace my-user-id with your user id if you forked the repository, otherwise use openfoodfacts
git clone -c core.symlinks=true git@github.com:my-user-id/openfoodfacts-server.git
```

#### On other systems:

```bash
# replace my-user-id with your user id if you forked the repository, otherwise use openfoodfacts
git clone git@github.com:my-user-id/openfoodfacts-server.git
```

or

```bash
# replace my-user-id with your user id if you forked the repository, otherwise use openfoodfacts
git clone https://github.com/my-user-id/openfoodfacts-server.git
```

Go to the cloned directory:

```bash
cd openfoodfacts-server/
```

### Shallow Clone

A full clone of the `openfoodfacts-server` repository can consume a significant amount of your PC's resources. It will download over 2 GiB of data and take up over 3 GiB of drive space.

```bash
git clone --single-branch --depth=1 https://github.com/openfoodfacts/openfoodfacts-server.git
```

To save your PC's resources, consider using a shallow clone by only cloning the `main` branch combined with a shallow fetch. This reduces the downloaded data to approximately 333 MiB and the repo will only use around 350 MiB of drive space.

You will still be able to contribute PRs based on the `main` branch. However, you will not be able to view the full Git version history of any files, and you need to use an additional branch from GitHub, e.g., `gh-pages`, you can do it like this:

```bash
git remote set-branches --add origin gh-pages
git fetch --depth=1 origin gh-pages:gh-pages
git checkout gh-pages
```

### Review Product Opener's environment

> _Note: you can skip this step for the first setup since the default `.env` in the repo contains all the default values required to get started._

Before running the `docker compose` deployment, you can review and configure
Product Opener's environment (`.env` file).

> **`.env` is tracked by git.** Editing it works, but it then shows up in
> `git status` and risks being committed by accident. Prefer putting your
> overrides in `.envrc`, which is git-ignored — see the note at the end of this
> section.

The `.env` file contains ProductOpener default settings:

| Field | Description |
| ----------------------------------------------------------------- | --- |
| `PRODUCT_OPENER_DOMAIN`                                           | Can be set to different values based on which **OFF flavor** is run.|
| `PRODUCT_OPENER_PORT`                                             | can be modified to run NGINX on a different port. Useful when running **multiple OFF flavors** on different ports on the same host.  Default port: `80`.|
| `PRODUCT_OPENER_FLAVOR`                                           | Can be modified to run different flavors of OpenFoodFacts, amongst `openfoodfacts` (default), `openbeautyfacts`, `openpetfoodfacts`, `openproductsfacts`.|
| `PRODUCT_OPENER_FLAVOR_SHORT`                                     | can be modified to run different flavors of OpenFoodFacts, amongst `off` (default), `obf`, `oppf`, `opf`.|
| `PRODUCERS_PLATFORM`                                              | can be set to `1` to build / run the **producer platform**.|
| `ROBOTOFF_URL`                                                    | can be set to **connect with a Robotoff instance**.|
| `QUERY_URL`                                                       | can be set to **connect with a Query instance**.|
| `REDIS_URL` | can be set to **connect with a Redis instance for populating the search index**.|
| `GOOGLE_CLOUD_VISION_API_KEY`                                     | can be set to **enable OCR using Google Cloud Vision**.|
| `CROWDIN_PROJECT_IDENTIFIER` and `CROWDIN_PROJECT_KEY`            | can be set to **run translations**.|
| `GEOLITE2_PATH`, `GEOLITE2_ACCOUNT_ID` and `GEOLITE2_LICENSE_KEY` | can be set to **enable Geolite2**.|
| `TAG`                                                             | Is set to `latest` by default, but you can specify any Docker Hub tag for the `frontend` / `backend`images.  Note that this is useful only if you use pre-built images from the Docker Hub (`docker/prod.yml` override); the default dev setup (`docker/dev.yml`) builds images locally|

The `.env` file also contains some useful Docker Compose variables:
* `COMPOSE_PROJECT_NAME` is the compose project name that sets the **prefix to every container name**. Do not update this unless you know what you're doing.
  If you work in several git worktrees on the same machine, `make agent` sets this (and the network, volume, image and port names) for you: see [How to run several worktrees on one machine](how-to-run-several-worktrees.md).
* `COMPOSE_FILE` is the `;`-separated list of Docker compose files that are included in the deployment:
  * For a **development**-like environment, set it to `docker-compose.yml;docker/dev.yml` (default)
  * For a **production**-like environment, set it to `docker-compose.yml;docker/prod.yml;docker/mongodb.yml`
  * For more features, you can add:
    * `docker/admin-uis.yml`: add the Admin UIS container
    * `docker/geolite2.yml`: add the Geolite2 container
    * `docker/perldb.yml`: add the Perl debugger container
* `COMPOSE_SEPARATOR` is the separator used for `COMPOSE_FILE`.

**Note:**
Instead of modifying `.env` (and risk committing it inadvertently),
you can also set needed variables in your shell; they will override `.env` values.
This applies to `docker compose` commands, but **not** to `make`: the `Makefile`
includes `.env` itself, and a makefile assignment always wins over an inherited
environment variable. Use `.envrc` for overrides that must apply to `make`.
Consider creating a `.envrc` file that you source each time you need to work on the project.
On linux and macOS, you can automatically do it if you [use direnv](how-to-use-direnv.md).

## 3. Build your dev environment

From the repository root, run:

```bash
make dev
```

> **Working in a git worktree, or sharing this machine with another agent?**
> Run `make agent` once, before `make dev`. It gives the worktree its own
> container, network, volume and image names, its own domain and its own host
> port, so several worktrees can run `make dev` side by side instead of fighting
> over port 80 and over Docker DNS names such as `backend`. It takes no arguments:
>
> ```bash
> make agent    # prints the URL it settled on, e.g. http://world.w11790.openfoodfacts.localhost:8081/
> ```
>
> Re-running it reuses the same id and port, so your URL stays stable. Use
> `make list-agents` to see the other worktrees on the machine, and
> `make release-agent` to undo. See
> [How to run several worktrees on one machine](how-to-run-several-worktrees.md).

### Parallel execution with make

By default, GNU make runs one recipe at a time, sequentially. You may choose to run `make dev` with multiple jobs in parallel to speed up the build process, particularly operations that involve many network calls (such as building dependencies and downloading assets). Use either:

```bash
make dev --jobs=32
```

or set the `MAKEFLAGS` environment variable before running `make dev`:

```bash
export MAKEFLAGS=--jobs=32
make dev
```

Choosing a higher job count than the number of CPU cores is safe for Product Opener because most of the time the tasks are network-bound rather than CPU-bound. A good starting point is 2-4 times your CPU core count, but monitor system performance and adjust accordingly to match your available bandwidth and system responsiveness.

> **Note:**
>
> If you are using Windows, you may encounter issues regarding this command. Take a look at the **Troubleshooting** section further in this tutorial.

> **Note:**
>
> If docker complains about
> ```
> ERROR: could not find an available, non-overlapping IPv4 address pool among the defaults to assign to the network
> ```
> It can be solved by adding `{"base": "172.80.0.0/16","size": 24}, {"base": "172.90.0.0/16","size": 24}` to `default-address-pools` in `/etc/docker/daemon.json` and then restarting the docker daemon.
> _Credits to https://theorangeone.net/posts/increase-docker-ip-space/ for this solution._

The command will run 2 subcommands:
* `make up`: **Build and run containers** from the local directory and bind local code files, so that you do not have to rebuild everytime.
* `make import_sample_data`: **Load sample data** into `mongodb` container (~100 products).

***Notes:***

* The first build can take between 10 and 30 minutes depending on your machine and internet connection (broadband connection heavily recommended, as this will download Docker base images, install Debian and Perl modules in preparation of the final container image).

  * Note: see the "Parallel execution with make" section above for guidance on running `make dev` with multiple jobs in parallel.

* You might not immediately see the test products: create an account, login, and they should appear.

* **After editing a Perl module, restart the backend container** or your change
  will not take effect:

  ```bash
  make restart_backend
  ```

  Your code is bind-mounted into the container, so files are saved immediately,
  but mod_perl keeps the previously loaded module in memory and only reloads it on
  a restart. Frontend changes under `scss/` and `html/js/` do not need this.

* For a full description of available make targets, see [Docker / Makefile commands](ref-docker-commands.md)

**Hosts file (usually not needed):**

The default `PRODUCT_OPENER_DOMAIN` in `.env` is `openfoodfacts.localhost`, and
current Linux, macOS and Windows resolve `*.localhost` to `127.0.0.1` on their own
(RFC 6761), so most browsers need **no** hosts file entry at all. It is also
unnecessary when the containers run under WSL2 and you browse from Windows.

Only if you actually hit name-resolution errors, add the following to your hosts
file (Linux/macOS: `/etc/hosts`; Windows:
`C:\Windows\System32\drivers\etc\hosts`):

```text
127.0.0.1 openfoodfacts.localhost world.openfoodfacts.localhost fr.openfoodfacts.localhost static.openfoodfacts.localhost ssl-api.openfoodfacts.localhost fr-en.openfoodfacts.localhost
```

Or let the Makefile append it for you, idempotently:

```bash
make edit_etc_hosts
```

Do not edit system files unless you actually hit this error. Tools that do not
special-case `*.localhost` (`curl`, `wget`, some resolvers) may still need the
entry.

**You're done! Check `http://openfoodfacts.localhost/`.**

### Going further

To learn more about developing with Docker, see the [Docker developer's guide](how-to-develop-using-docker.md).

If you work in several [git worktrees](https://git-scm.com/docs/git-worktree) on
the same machine (for example several agents on the same repository), each one
needs its own container names, domain and port: see
[How to run several worktrees on one machine](how-to-run-several-worktrees.md).

To have all site pages on your dev instance, see [Using pages from openfoodfacts-web](how-to-use-pages-from-openfoodfacts-web.md)

[Using Repl](how-to-use-repl.md) offers you a way to play with perl.

Specific notes are provided on [applying AGRIBALYSE updates to support the Ecoscore](how-to-update-agribalyse-ecoscore.md) calculation.

## 4. Creating a User Account

To test the application, you'll need to create a user account. All user authentication is handled through Keycloak.

### Register a New User

1. Go to `http://world.openfoodfacts.localhost/`
2. Click **"Sign in"** - you'll be redirected to the Keycloak login page
3. Click **"Register"** to create a new account
4. Fill in the registration form and submit

### Email Verification

After registering, Keycloak will ask you to verify your email address. In the local development environment, **emails are not sent to real email addresses**. Instead, they're captured by a local email server.

**To verify your email:**

1. Open `http://localhost:5605/` in your browser (SMTP4Dev interface)
2. You'll see your verification email with subject "Verify email"
3. Click on the email to open it
4. Click the verification link inside the email
5. Your account will be activated!

This step is **required locally and is not a bug**: until you click the link the
account stays inactive and cannot log in.

## Visual Studio Code

**WARNING**: Devcontainer support is currently experimental. It's recommended to run the normal docker commands before, and stop the containers: `make dev down`. Note that `make dev`, `make test`, and so on may currently conflict with the devcontainer.

This repository comes with a configuration for Visual Studio Code (VS Code) [development containers (devcontainer)](https://code.visualstudio.com/docs/remote/containers). This enables some Perl support in VS Code without the need to install the correct Perl version and modules on your local machine.

To use the devcontainer, install [prerequisites](#1-prerequisites), [clone the repository from GitHub](#2-fork-and-clone-the-repository-from-github), and [(optionally) review Product Opener's environment](#review-product-openers-environment). Additionally, install [Visual Studio Code](https://code.visualstudio.com/). VS Code will automatically recommend some extensions, but if you don't want to install all of them, please do install [Remote - Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) manually. You can then use the extension command **Remote-Containers: Reopen Folder in Container**, which will automatically build the container and start the services. No need to use `make`!

## Troubleshooting

### make dev error: make: command not found

When running `make dev`:

```bash
bash: make: command not found
```

**Solution (if using Windows):**
Click the Windows button, then type “environment properties” into the search bar and hit Enter. Click Environment Variables, then under System variables choose Path and click Edit. Click New and insert C:\Program Files (x86)\GnuWin32\bin, then save the changes. Open a new terminal and test that the command works.
(See [Make Windows](https://pakstech.com/blog/make-windows/) for more.)

**Solution (if using a Linux distro):**
Check that your bash PATH setting is correct. If it is, your Linux distro doesn't include `make` by default. For Debian (which I had that problem with --Pau Amma), use

```shell
sudo apt-get install make
```

For other distros, consult your distro's documentation or support resources for the command to use.

### make dev error: [build_lang] Error 2 - Could not load taxonomy: /mnt/podata/taxonomies/traces.result.json

When running `make dev`:

```bash
<h1>Software error:</h1>
<pre>Could not load taxonomy: /mnt/podata/taxonomies/traces.result.json at /opt/product-opener/lib/ProductOpener/Tags.pm line 1976.
Compilation failed in require at /opt/product-opener/scripts/build_lang.pl line 31, &lt;DATA&gt; line 2104.
BEGIN failed--compilation aborted at /opt/product-opener/scripts/build_lang.pl line 31, &lt;DATA&gt; line 2104.
</pre>
<p>
For help, please send mail to this site's webmaster, giving this error message
and the time and date of the error.
</p>
[Tue Apr  5 19:36:40 2022] build_lang.pl: Could not load taxonomy: /mnt/podata/taxonomies/traces.result.json at /opt/product-opener/lib/ProductOpener/Tags.pm line 1976.
[Tue Apr  5 19:36:40 2022] build_lang.pl: Compilation failed in require at /opt/product-opener/scripts/build_lang.pl line 31, <DATA> line 2104.
[Tue Apr  5 19:36:40 2022] build_lang.pl: BEGIN failed--compilation aborted at /opt/product-opener/scripts/build_lang.pl line 31, <DATA> line 2104.
make: *** [build_lang] Error 2
```

**Solution:**
Project needs Symlinks to be enabled.
traces.result.json is a symlink to allergens.result.json

You have to enable the 'Developer Mode' in order to use the symlinks.
To enable Developer Mode:

* on windows 10: Settings > Update & Security > 'For developers' …
* on windows 11: Settings > Privacy & Security > 'For developers' …

and turn on the toggle for *Developer Mode*.

On Windows systems, the git repository needs to be cloned with symlinks enabled.

You need to remove the directory where you cloned the project, and clone the project again, using the right options:

```bash
# replace my-user-id with your user id if you forked the repository, otherwise use openfoodfacts
git clone -c core.symlinks=true git@github.com:my-user-id/openfoodfacts-server.git
```

### make dev error: Unable to locate package libzxing-dev (Apple Silicon)

When running `make dev` on Apple Silicon (`arm64`), you may see:

```bash
E: Unable to locate package libzxing-dev
```

**Cause:**
Some dependencies used during image build are available for `amd64` but not for `arm64`.

**Solution:**
Run Docker builds targeting `amd64`:

```bash
DOCKER_DEFAULT_PLATFORM=linux/amd64 make dev
```

To make it persistent for your shell session:

```bash
export DOCKER_DEFAULT_PLATFORM=linux/amd64
make dev
```

> **Note:**
> Running `amd64` images on Apple Silicon uses emulation and can be slower.

### CSS looks broken (missing main stylesheet / app-.css)

If the page loads but styles are missing, inspect the HTML and check whether the stylesheet URL is `app-.css` instead of `app-ltr.css` or `app-rtl.css`.

**Cause:**
Language assets are missing or outdated, so `text_direction` is empty when building the stylesheet filename.

**Solution:**
Rebuild language assets, then restart web containers:

```bash
make build_lang
docker compose restart backend frontend dynamicfront
```

Then force-reload the page (or clear browser cache).

### make dev error: open /.docker/buildx/current: permission denied
On macOS
When running `make dev`:
```bash
docker compose --env-file=.env  build   2>&1
open /.docker/buildx/current: permission denied
make: *** [build] Error 1
openfoodfacts-server %
```

**Solution:**
Check for permissions by
```bash
ls -la /.docker/buildx
```
If there is a file that is not owned by user with root instead of USER:
```bash
-rw-------   1 root    staff   48 Apr 28 17:04 current
```
Then Run
```bash
sudo chown -R USER:USER /Users/USER/.docker/buildx
```
Replacing USER with current user

### 'rm' is not recognized as an internal or external command

When running `make import_prod_data` or some other commands.

**Solution:**

Use the Git Bash shell to run the make commands in windows so that programs like nproc and rm are found.

### System cannot find wget

When running `make import_prod_data`.

```bash
process_begin: CreateProcess(NULL, wget --no-verbose https://static.openfoodfacts.org/data/openfoodfacts-mongodbdump.gz, ...) failed.
make (e=2): The system cannot find the file specified.
```

You need to install [wget for windows](https://eternallybored.org/misc/wget/). The referenced version is able to use the Windows Certificate Store, whereas the standard [gnuwin32 version](https://gnuwin32.sourceforge.net/packages/wget.htm) will give errors about not being able to verify the server certificate.

### make: *** [Makefile:154: import_sample_data] Error 22

When running `make import_sample_data`

```bash
<h1>Software error:</h1>
<pre>MongoDB: :SelectionError: No writable server available. MongoDB server status:
Topology type: Single; Member status:
mongodb:27017 (type: Unknown, error: MongoDB::NetworkError: Could not connect to 'mongodb:27017': Temporary failure in name resolution )
</pre>
<p>
For help, please send mail to this site's webmaster, giving this error message
and the time and date of the error.
<p>
[Sat Dec 17 19:52:21 2022] update_all_products from_dir_in_mongodb.pl: MongoDB::SelectionError: No writable server available. MongoDB server status:

[Sat Dec 17 19:52:21 2022] update_all_products from_dir_in_mongodb.pl: Topology type: Single; Member status:

[Sat Dec 17 19:52:21 2022] update_all_products from_dir_in_mongodb.pl: mongodb:27017 (type: Unknown, error: MongoDB::NetworkError: Could not connect to 'mongodb:27017': Temporary failure in name resolution )

make: *** [Makefile:154: import_sample_data] Error 22
```

**Solution:**
The cause of this issue is that you already have the mongodb database server running on your local machine at port 27017.

*For Linux users:*

First stop the MongoDB server from your OS
```bash
sudo systemctl stop mongod
```

Then check that mongod is stopped with:
```bash
systemctl status mongod | grep Active
```
> **Note:**
> The output of this command should be:
  `Active: inactive (dead)`

Then, execute this:
```bash
docker compose up
```
> **Note:**
> To know more about docker compose commands do read [this guide](how-to-develop-using-docker.md)

### make dev error: [build_lang] Error 13 - can't write into /mnt/podata/data/Lang.openfoodfacts.localhost.sto

When running `make dev`:

```bash
<h1>Software error:</h1>
<pre>can't write into /mnt/podata/data/Lang.openfoodfacts.localhost.sto: Permission denied at /opt/product-opener/lib/ProductOpener/Store.pm line 234.
</pre>
<p>
For help, please send mail to this site's webmaster, giving this error message
and the time and date of the error.

</p>
make: *** [Makefile:126: build_lang] Error 13
```

**Solution:**

Use the powershell/cmd to run the make dev commands in windows.


### make dev error: [build] Error 1 - failed to solve: process "/bin/sh -c usermod --uid $USER_UID www-data && groupmod --gid $USER_GID www-data" did not complete successfully: exit code: 4

**On WSL(for root user)**
When using `make dev`:

```bash
<p>
------
 > [backend modperl 5/5] RUN usermod --uid 0 www-data &&     groupmod --gid 1000 www-data:
0.492 usermod: UID '0' already exists
------
failed to solve: process "/bin/sh -c usermod --uid $USER_UID www-data &&     groupmod --gid $USER_GID www-data" did not complete successfully: exit code: 4
</p>
make: *** [Makefile:147: build] Error 1
```

**Solution:**

Reason for the error:
"usermod: UID '0' already exists" means that the user is being assigned UID 0, which is already used by the root user.


To solve it create an environment variable(USER_UID=1000) inside .envrc using direnv. Steps to do that:

Install direnv
```bash
sudo apt install direnv
```

Enable direnv for Your Shell
```bash
echo 'eval "$(direnv hook bash)"' >> ~/.bashrc
source ~/.bashrc
```

Create a .envrc File in Your Project
```bash
echo 'USER_UID=1000' > .envrc
```

Finally, run this to allow .envrc:
```bash
direnv allow
```


### make dev error: permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock: Head "http://%2Fvar%2Frun%2Fdocker.sock/_ping": dial unix /var/run/docker.sock: connect: permission denied make: *** [Makefile:147 : build] Erreur 1



**Solution:**

Add the user to docker group :
```bash
sudo usermod -aG docker $USER
```

### make dev error: unknown flag: --env-file

When running `make dev`:

```bash
COMPOSE_FILE="docker-compose.yml;docker/dev.yml" docker compose --env-file=.env build
unknown flag: --env-file

Usage:  docker [OPTIONS] COMMAND [ARG...]

Run 'docker --help' for more information
```

**Reason:**

The banner `Usage: docker [OPTIONS] COMMAND [ARG...]` indicates that the root Docker CLI handled the flag rather than Docker Compose. This occurs when Docker CLI cannot dispatch `compose` to the Compose CLI plugin, such as when:
1. The **Docker Compose CLI plugin** (`docker-compose-plugin`) is not installed.
2. The Docker Compose CLI plugin is installed, but is not discoverable in standard Docker CLI plugin directories.
3. A standalone `docker-compose` executable is present in PATH, but the Docker Compose CLI plugin (accessible through `docker compose`) is not installed or registered with the Docker CLI.

> **Note for Linux distributions (e.g. Arch Linux, Debian, Ubuntu):** Docker Engine and Docker Compose are often packaged separately (such as `docker` and `docker-compose` on Arch Linux, or `docker-ce` and `docker-compose-plugin` on Debian/Ubuntu). Installing Docker Engine alone does not automatically install Docker Compose.

> **Compatibility Note:** Once the Docker Compose CLI plugin is installed and discoverable, ensure your installed Compose version supports the global `--env-file` option by verifying `docker compose --help`.

**Diagnostic steps & Solution:**

1. Check your installed Docker Compose plugin:
   ```bash
   docker compose version
   ```
   If this command produces either of the following errors:
   ```bash
   docker: unknown command: docker compose
   docker: 'compose' is not a docker command.
   ```
   the Docker Compose CLI plugin may either be missing or not registered in your Docker plugins directory.

2. Verify that `--env-file` is supported by your Docker Compose installation:
   ```bash
   docker compose --help
   ```
   Look for `--env-file` under the listed options.

3. On Arch Linux, verify that both packages are installed:
   ```bash
   pacman -Q docker docker-compose
   ```
   If `docker-compose` is missing, install it with:
   ```bash
   sudo pacman -S docker-compose
   ```

4. For other Linux distributions, macOS, or Windows, install or upgrade Docker Compose following the official documentation:
   - [Official Docker Compose Installation Guide](https://docs.docker.com/compose/install/)
   - [Docker Compose Linux Installation Guide](https://docs.docker.com/compose/install/linux/)
   - For macOS and Windows, update [Docker Desktop](https://www.docker.com/products/docker-desktop/), which includes the Compose CLI plugin.

5. Re-verify by running `docker compose version` to ensure the Docker Compose CLI plugin is recognized, then re-run `make dev`.

