# Store privacy answers

How to fill in Google Play's **Data safety** form and Apple's **App Privacy**
labels so they match the privacy policy (`server/caregiver_relay/web/privacy.html`,
served at `https://<server>/privacy`). Update this file and the policy
together whenever a feature changes what leaves the phone.

## Before submitting

- The policy names Corvex Software Development Company and
  corvextech5@gmail.com as the contact. Deploy the server with
  `PRIVACY_EFFECTIVE_DATE` set to the publication date and open `/privacy`
  to check it.
- Use that URL as the privacy policy URL in Play Console and App Store
  Connect. The app links to it from Settings, the team sign-in screen and
  the caregiver screen.
- Have the policy reviewed by someone who knows the data protection law
  where you operate (in Ethiopia, the Personal Data Protection
  Proclamation). The policy promises a reply to requests within 30 days;
  change that if you cannot keep it.
- A build without `TRACKIE_SERVER_URL` sends nothing off the phone. For
  such a build, the answer to both forms is "no data collected".

## Google Play: Data safety

General questions:

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | Yes |
| Is all of the user data collected by your app encrypted in transit? | Yes (HTTPS only) |
| Do you provide a way for users to request that their data is deleted? | Yes: Delete account on the Team screen, plus email to the policy contact |
| Account creation | Yes, email sign-in with a one-time code (team mode only) |
| Delete account URL | The `/privacy` URL (section 4 explains in-app deletion) |

Data types (all **optional**: only used by caregiver alerts or team mode):

| Data type | Collected | Shared | Purpose | Notes |
|---|---|---|---|---|
| Personal info → Email address | Yes | No | App functionality, Account management | Team sign-in |
| Personal info → Name | Yes | No | App functionality | Display name in a team or on caregiver alerts; caregiver names |
| App activity → Other user-generated content | Yes | No | App functionality | Assigned task titles, notes and completion notes; missed-task titles for caregiver alerts |
| App activity → Other actions | Yes | No | App functionality | Task status (done, declined) and completion time in team mode |
| Device or other IDs | Yes | No | App functionality, Fraud prevention, security, and compliance | Random device ID issued by the server |

Not collected: location, contacts, photos and videos, audio, files,
calendar, financial info, health info, messages, web browsing, app
diagnostics, crash logs.

"Shared" is **No** because:
- The email provider and the hosting provider process data on your
  behalf. Play does not count these service providers as sharing.
- Telegram messages go out only to people the user chose to connect, at
  the user's request. Play exempts user-initiated transfers.

If your reviewer disagrees, mark Name and Other user-generated content as
shared for App functionality.

## Apple: App Privacy

- **Data used to track you:** None.
- **Data linked to you** (all for *App Functionality*):
  - Contact Info → Email Address
  - Contact Info → Name
  - User Content → Other User Content (task titles, notes, completion notes)
  - Identifiers → User ID (the account ID and device ID)
- **Data not linked to you:** None.
- Account deletion is available in the app (Team → Delete account), as
  App Store Review Guideline 5.1.1(v) requires for apps with sign-in.

## Permissions to explain in review notes

| Permission | Why |
|---|---|
| Notifications | Task reminders and team updates |
| Exact alarms (Android 12+) | Reminders at the exact minute; the app falls back to inexact alarms if refused |
| Run at startup | Re-register reminders after a reboot |
| Internet | Team mode and caregiver alerts |

Trackie does not request location, contacts, camera, microphone or photo
library access.
