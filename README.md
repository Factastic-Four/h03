# H03: Isolation Levels

This project gives you a small MySQL 8.0 database that runs in Docker.
You will use it to see how transaction isolation levels behave.

It is made for 5 students on Windows, Mac (including Apple Silicon) and Fedora.
No experience needed. Just follow the steps in order.

## Step 0: Before you start

### Open a terminal

A terminal is a window where you type commands.

| OS | How to open it |
|----|----------------|
| Windows | Press the Windows key, type `PowerShell`, press Enter. |
| Mac | Press Cmd + Space, type `Terminal`, press Enter. |
| Fedora | Press the Super key, type `Terminal`, press Enter. |

### Install git

Git downloads the project and tracks changes.

| OS | Command or link |
|----|-----------------|
| Windows | Download from https://git-scm.com/download/win and run the installer. |
| Mac | Run `xcode-select --install` in Terminal. |
| Fedora | Run `sudo dnf install git` |

### Install Docker

Docker runs the database for you, so you don't install MySQL yourself.

| OS | What to install | Notes |
|----|-----------------|-------|
| Windows | Docker Desktop with WSL2 | Turn on virtualization in the BIOS if Docker asks for it. Then run `git config --global core.autocrlf input` (this keeps line endings the same for everyone). |
| Mac | Docker Desktop or OrbStack | On Apple Silicon, if you get an arm64 error, see Troubleshooting. |
| Fedora | `podman` and `podman-compose` | Run `sudo dnf install podman podman-compose`. Use `podman compose up -d` where this guide says `docker compose up -d`. Add `:Z` to the volume line (see Troubleshooting). |

> **Important:** on Windows and Mac, OPEN Docker Desktop (or OrbStack) and wait
> until it says **Running** BEFORE you run any `docker` command.
> If you skip this, you will get errors.

### Get access to the repo

You must be added as a collaborator on the GitHub repo.
If you are not, `git clone` will say "not found".
Ask the repo owner to add your GitHub username.

## Start

Run these one at a time:

```bash
git clone <repo-url> h03
cd h03
docker compose up -d
docker ps
```

`docker compose up -d` starts the database in the background.
`docker ps` lists running containers. You should see `h03-mysql`.

The files in `sql/init/` run only on the first start (when the data is empty).

## What are T1 and T2?

T1 and T2 are two separate connections to the same database.
They pretend to be two users working at the same time.
Isolation levels are about what these two users see of each other's work.

The easiest way to get them is two terminal windows.
Open two terminals. In **each** one, run:

```bash
docker exec -it h03-mysql mysql -uroot -proot h03
```

- The first window is **T1**.
- The second window is **T2**.

Other tools work too:
- MySQL Workbench: use two query tabs.
- DBeaver: turn on "Open separate connection for each editor". Otherwise both tabs share one connection.
- Connection details: host `127.0.0.1`, port `3307`, user `root`, password `root`, database `h03`.

## You're done when

- [ ] `docker ps` shows `h03-mysql` as **Up**.
- [ ] `SELECT VERSION();` returns `8.0.x`.
- [ ] `SELECT CONNECTION_ID();` returns **different** numbers in T1 and T2.
- [ ] You posted a screenshot of this in the group chat.

Run the two `SELECT` lines inside the MySQL prompt (the `mysql>` line).

## Reset between runs

This puts the data back to the agreed starting state.

Mac, Fedora or Git Bash:

```bash
docker exec -i h03-mysql mysql -uroot -proot < sql/reset.sql
```

Windows PowerShell (the `<` symbol does not work there):

```powershell
Get-Content sql/reset.sql | docker exec -i h03-mysql mysql -uroot -proot
```

Full wipe (deletes everything and re-runs `sql/init/`):

```bash
docker compose down -v && docker compose up -d
```

## Running a case

1. Reset the database.
2. Copy `cases/TEMPLATE.md` to `cases/<name>.md`.
3. Write your prediction first, before you run anything.
4. In both T1 and T2, set the isolation level **before** `START TRANSACTION`:
   `SET SESSION TRANSACTION ISOLATION LEVEL ...;`
5. Run the steps in the order from your table. Write down what each session sees.
6. Take screenshots into `screenshots/` and link them from your case file.

## Troubleshooting

| Problem | Fix |
|---------|-----|
| "Cannot connect to the Docker daemon" | Open Docker Desktop and wait until it says **Running**. |
| "port is already allocated" (3307) | In `docker-compose.yml`, change `"3307:3306"` to `"3308:3306"`. Then connect on port 3308 instead. |
| Tables are missing after start | Init scripts only run on a fresh volume. Run `docker compose down -v && docker compose up -d`. |
| `git clone` says "not found" | Ask the repo owner to add your GitHub username. |
| T1 and T2 show the same `CONNECTION_ID()` | You are in one connection. Open a second terminal or tab. |
| Fedora: init scripts not loading | Add `:Z` to the volume line (it fixes SELinux): `./sql/init:/docker-entrypoint-initdb.d:Z` |
| Apple Silicon platform error | Add `platform: linux/amd64` under the `mysql` service in `docker-compose.yml`. |

## Who owns what

| Part | Owner |
|------|-------|
| Dirty read | |
| Non-repeatable read | |
| Phantom read | |
| 4 lock experiments | |
| Report assembly | |

## Repo rules

- Pull before you start working.
- Make small commits.
- Only edit your own files.
- Once the schema and seed are agreed, freeze them.
- The group writes the schema and the transaction scripts. Nobody hands them out.
- Declare any AI use in the report.
