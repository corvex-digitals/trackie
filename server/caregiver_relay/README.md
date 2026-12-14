# Trackie server (caregiver relay and teams)

A small self-hosted server with two jobs:

- **Caregiver relay:** pairs caregivers' Telegram chats with Trackie phones
  and forwards missed-task alerts. Only device ids with hashed secrets,
  caregiver names and chat ids are stored; no personal task data.
- **Accounts** (`lib/src/accounts.dart`): email sign-in with a 6-digit
  code (10 minutes, 5 tries, 5 emails per address per hour). A signed-in
  phone's device token acts for the account; one account can be on several
  phones.
- **Teams** (`lib/src/teams.dart`): teams, members (accounts) and the tasks managers
  assign, with their status. Members' phones pull new assignments and push
  completions; managers and members who link Telegram get instant
  messages. Closed assignments are kept for 400 days, for yearly reviews.

The phone never holds the bot token. Everything is kept in one JSON file
(`DATA_FILE`), written atomically, which is fine for small teams. Move it
to a database before serving many companies.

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
   For the privacy policy at `/privacy`, also set `PRIVACY_OPERATOR` (your
   name or company), `PRIVACY_CONTACT` (an email for privacy requests) and
   optionally `PRIVACY_EFFECTIVE_DATE`. The server deletes data past its
   retention period once a day.
3. Build the app with `--dart-define=TRACKIE_SERVER_URL=https://your-server`.

Tests: `dart test`.
