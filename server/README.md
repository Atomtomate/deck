# Report receiver

`receiver.py` takes the reports that `install-wowup.sh` and its start helpers send home, and
shows them in a browser. One file, Python 3.7+ standard library only. It runs on the Forever
Friends hub's server as a small systemd service, behind the nginx that already serves the hub:

```
Steam Deck --https POST--> <hub site>/deck-report --nginx--> 127.0.0.1:8090 (deck-reports.service)
                                                              --> /var/lib/deck-reports/<device>/<report>.txt
you        --browser-----> <hub site>/deck-report/   (any user name; password in /etc/deck-reports.env)
```

The hub, its container and its `.env` are not touched, so it does not matter which hub version
runs there.

## Set it up, or update it

On the server, as a user who may use sudo:

```bash
rm -rf /tmp/deck && git clone https://github.com/Atomtomate/deck /tmp/deck && sudo bash /tmp/deck/server/deploy.sh
```

It takes the token from the checkout's `install-wowup.sh`, copies the receiver to
`/opt/deck-reports`, writes `/etc/deck-reports.env` (the token and a reading password made once;
root only) and `deck-reports.service` (a throwaway system user, read-only system, reports in
`/var/lib/deck-reports`), starts it, then adds one `location ^~ /deck-report` block to the hub's
nginx site file (`/etc/nginx/conf.d/wow-forever-hub.conf`, between `# deck-reports: begin/end`
lines). nginx is reloaded only after `nginx -t` accepts the change; otherwise the old file is put
back. Finally it checks the route from outside and that the hub still answers. Running it again
changes nothing that is in place; with a new `receiver.py` it restarts only the receiver.

`sudo bash server/deploy.sh --remove` takes it all out again; the reports stay.

## Addon copies

The setup takes Baganator, Syndicator and MinimapButtonButton from here (they have no public
download), and any other addon whose own source fails. Put the zips (named as in the setup's
`ADDONS_JSON`) and a `devices.txt` with the allowed device IDs, one per line, into a folder on
the server, then:

```bash
sudo bash /tmp/deck/server/deploy.sh --files ~/deck-files
```

That replaces the copies served so far and turns the route on (`FILES=` in
`/etc/deck-reports.env`). `GET /deck-report/files/<name>.zip` then answers only with the report
token and an `X-WowUp-Device` listed in `devices.txt` (else 401 or 403). A Deck's ID is the
folder name its reports are filed under. A new line in `devices.txt` works at once; later runs
without `--files` keep the copies.

## Read the reports

`https://<hub site>/deck-report/`: any user name; the password is `READ_PASSWORD` in
`/etc/deck-reports.env` (`sudo grep READ_PASSWORD /etc/deck-reports.env`). Newest first; each
report opens as text. On the server: `sudo ls /var/lib/private/deck-reports` (systemd keeps a
throwaway user's files there), log: `journalctl -u deck-reports`.

Optional push notices: set `NOTIFY_URL=https://ntfy.sh/<topic>` in `/etc/deck-reports.env` and
`sudo systemctl restart deck-reports`; each new report's name is then posted there.

## What it accepts

See the top of `receiver.py`. In short: the right token or 401; up to 60 reports an hour per
address; a report over 2 MB is cut short but kept (a report is about 30 KB), over 5 MB is
refused; the store stops taking reports at 500 MB; each device keeps its newest 1000.
Everything that arrives with the right token is stored, because the Deck resends its oldest
report first and a report refused for good would hold up all later ones.

## Tests

- `tests/test-receiver.sh`: the receiver alone (part of `tests/run-tests.sh`).
- `tests/test-deploy.sh`: `deploy.sh` without root against a copy of the server's nginx site
  file, checked by the real `nginx -t` in Docker, with a stand-in `systemctl`; also runs the
  receiver's tests under Python 3.8 (the server's version).
