# Security

Report a security problem by email to security@yund.io. Please do not open a public issue
for it. Include the app version and build (Settings, About Cardinal) and the steps that show
the problem.

Cardinal has no accounts and no server. Its data is one logbook file on the device and the
backups the user chooses to export. When the user turns on iCloud sync, Cardinal also keeps
records in its area of that user's private iCloud database. When the user sets a departure and an
altitude, it asks Open-Meteo for the forecast wind; that request holds an area, altitudes and hours,
and no pilot or stamp. The
reports that matter most are ones where logbook data could reach somewhere the user did not send
it, or where importing a backup file, a change from iCloud or a forecast could damage or replace a
logbook without the user's choice.
