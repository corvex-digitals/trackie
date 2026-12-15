# Trackie server (caregiver relay and teams)

A small self-hosted server with two jobs:

- **Caregiver relay:** pairs caregivers' Telegram chats with Trackie phones
  and forwards missed-task alerts. Only device ids with hashed secrets,
  caregiver names and chat ids are stored; no personal task data.
- **Accounts** (`lib/src/accounts.dart`): email sign-in with a 6-digit
  code (10 minutes, 5 tries, 5 emails per address per hour). A signed-in
  phone's device token acts for the account; one account can be on several
  phones.
- **Organizations** (`lib/src/orgs.dart`, Trackie Pro): a company's
  profile (name, industry, size, location, website, logo), its people and
  the tasks its admins give them. Roles: one owner (deletes the
  organization, chooses admins, hands ownership over), admins (everything
  else) and members. A member works on a task (checklist steps, up to 4
  proof photos), then submits it with a short report; an admin approves it
  or sends it back with a reason. Only approved tasks count as complete.
  Admins keep a **task pool** (`lib/src/tasks.dart`): they list the work
  first (a task may need several people and have no date yet), then assign
  people; each person gets their own copy, and the task is done when
  everyone's work is approved.
  Members can have a department, and admins can add people by email before
  they install the app (they join on first sign-in). Admin actions go to
  an audit log. Phones pull changes and push theirs; people who link
  Telegram get instant messages. Finished tasks and audit entries are kept
  for 400 days, for yearly reviews.
- **Web console sign-in**: the same email code, but the browser gets an
  `HttpOnly`, `SameSite=Strict` session cookie (7 days) instead of a
  device token. Requests that change something must also carry the
  `X-Trackie-Console: 1` header, which other sites cannot add. Serve the
  console from the same origin as the API (it is built in a later step).

The phone never holds the bot token. Everything is kept in one JSON file
(`DATA_FILE`), written atomically, which is fine for one company of a few
hundred people. Proof photos are files in `PHOTO_DIR` (default `photos`,
`/data/photos` in Docker), so back up both. Move to a database before
serving many companies. A data file from before Trackie Pro is converted on
load: teams become organizations (the first manager to join becomes the
owner, other managers admins) and tasks marked `done` become `approved`.

1. Create a bot with @BotFather and note its token and username.
2. Run it, behind HTTPS:
   ```bash
   TELEGRAM_BOT_TOKEN=… TELEGRAM_BOT_USERNAME=TrackieBot dart run bin/server.dart
   # or: docker build -t trackie-relay . && docker run -p 8080:8080 -v relay:/data -e … trackie-relay
   ```
   Team mode also needs email for sign-in codes. Set an SMTP account
   (company mail, Gmail with an app password, Amazon SES, Brevo, ...):
   ```bash
   SMTP_HOST=smtp.example.com SMTP_PORT=587 SMTP_USERNAME=… SMTP_PASSWORD=… \
   MAIL_FROM=no-reply@example.com dart run bin/server.dart
   ```
   Use `SMTP_SSL=1` for port 465. Without SMTP, teams are unavailable.
   `MAIL_LOG_CODES=1` prints the codes to the log instead; use it only for
   local development.
   The privacy policy is served at `/privacy`; set `PRIVACY_EFFECTIVE_DATE`
   (e.g. "1 January 2027") when you publish it. The server deletes data past its
   retention period once a day.
3. Build the app with `--dart-define=TRACKIE_SERVER_URL=https://your-server`.

Tests: `dart test`.
