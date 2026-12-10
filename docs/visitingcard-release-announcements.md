# VisitingCard release announcements

The dashboard shows a release announcement only when both conditions hold:

1. The signed-in session contains the backend-authorized `visitingcard` app key.
2. The Centralised App web build includes a non-empty `VISITINGCARD_RELEASE_ID`.

Set the release ID to a new unique value for every VisitingCard release. The
notification ID includes this value, so each release is independently unread
even when a user marked the previous release as read. Read state remains local
to the user's browser, following the existing notification behavior.

Build and deploy the Centralised App web bundle that accompanies the VisitingCard
deployment with these Dart defines (replace the example values):

```powershell
flutter build web --release `
  --dart-define=VISITINGCARD_RELEASE_ID=2026.12.10.1 `
  --dart-define=VISITINGCARD_RELEASE_VERSION=2.4.0 `
  --dart-define=VISITINGCARD_RELEASE_DATE=2026-12-10T09:00:00Z `
  --dart-define=VISITINGCARD_RELEASE_NOTES="Updated features and fixes are available."
```

The release ID, version, date, and notes are public dashboard content; do not
put secrets in these values. Leave the release ID unset when there is no new
VisitingCard release. The announcement asks users to update VisitingCard on
mobile; it does not install or update the mobile app itself.

The dashboard checks for notifications at sign-in and every minute. The existing
notification bell, dropdown, full Notifications page, unread count, and
Mark-as-read controls render the announcement. This is a Centralised App web
release configuration, not a backend notification record. If VisitingCard is
deployed independently and the dashboard is not rebuilt with the release
defines, users will not receive a new announcement.
