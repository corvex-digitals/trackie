# Deploying the Trackie server

One machine with Docker (a small VPS is enough for a company of a few
hundred people), and a domain name pointing at it.

```bash
cp deploy/.env.example deploy/.env    # fill it in
cd deploy && docker compose up -d --build
```

Caddy gets the HTTPS certificate on the first request; then check:

- `https://<domain>/healthz` answers `{"ok":true}`
- `https://<domain>/privacy` shows the policy with its date
- `https://<domain>/console` lets you sign in with an emailed code

Build the app against it:

```bash
flutter build appbundle --release --dart-define=TRACKIE_SERVER_URL=https://<domain>
```

## Updating

```bash
git pull && cd deploy && docker compose up -d --build
```

Data lives in the `trackie-data` volume (the JSON data file and proof
photos), so it survives rebuilds.

## Backups

Back up the volume daily, and keep copies off the machine:

```bash
docker run --rm -v deploy_trackie-data:/data -v "$PWD":/backup alpine \
  tar czf /backup/trackie-$(date +%F).tgz -C /data .
```

To restore, stop the stack, extract the archive into the volume the same
way, and start it again.

## Logs

```bash
docker compose logs -f trackie
```
