# Report receiver

`receiver.py` takes the reports that `install-wowup.sh` and its start helpers send home, and
shows them in a browser. Standard-library Python, one file. It runs on the Forever Friends hub's
server as one more container beside the hub, behind the hub's Caddy:

```
Steam Deck --https POST--> <hub site>/deck-report --Caddy--> deck-reports:8080 --> /var/lib/deck-reports/<device>/<report>.txt
you        --browser-----> <hub site>/deck-report/   (password: DECK_READ_PASSWORD in the hub's .env)
```

The hub itself is not touched: no code change, no restart, no update needed.

## Set it up

On the server, as root, with this folder copied there:

```bash
sudo bash deploy.sh --token <REPORT_TOKEN from install-wowup.sh>
```

It finds the hub's checkout from the running hub container, adds the `deck-reports` service in
`docker-compose.override.yml` (compose reads that file by itself, so the hub's
`scripts/update.sh` keeps it running), puts the token and a generated reading password into
`.env`, adds one `handle /deck-report*` block to the Caddyfile, starts the receiver, checks the
new Caddyfile before reloading Caddy (and puts the old one back if Caddy refuses it), and
finally checks the route from outside. Running it again changes nothing that is in place;
with a new `receiver.py` it refreshes the copy and restarts only the receiver.

The hub's `install.sh` rewrites only the site address line of the Caddyfile, so the block
survives a re-run of it. `git pull` in the hub's checkout already refuses to overwrite a
Caddyfile with local changes (the site address is one), so that is no new risk.

## Read the reports

`https://<hub site>/deck-report/`: any user name, the password is `DECK_READ_PASSWORD` in the
hub's `.env`. Newest first; each report opens as text. On the server they are plain files in
`/var/lib/deck-reports`. Optional push notices: set `DECK_NOTIFY_URL=https://ntfy.sh/<topic>`
in `.env` and run `deploy.sh` again; each new report's name is then posted there.

## What it accepts

See the top of `receiver.py`. In short: the right token or 401; up to 60 reports an hour per
address; a report over 2 MB is cut short but kept (a report is about 30 KB), over 5 MB is
refused; the store stops taking reports at 500 MB; each device keeps its newest 1000.
Everything that arrives with the right token is stored, because the Deck resends its oldest
report first and a report refused for good would hold up all later ones.

## Tests

`tests/test-receiver.sh` (receiver alone, part of `tests/run-tests.sh`) and
`tests/test-deploy.sh` (deploy.sh against a stand-in hub in Docker, run on its own).

## Undo

Delete the `handle /deck-report*` block from the Caddyfile (`Caddyfile.before-deck-reports` is
the file from before; write it back in place, e.g. `cat Caddyfile.before-deck-reports > Caddyfile`,
since Caddy's container follows the file itself) and reload Caddy
(`docker compose --profile standalone exec caddy caddy reload --config /etc/caddy/Caddyfile`),
then `docker compose rm -sf deck-reports` and `rm docker-compose.override.yml`. The reports stay
in `/var/lib/deck-reports`.
