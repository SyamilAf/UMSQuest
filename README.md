# UMSQuest

UMSQuest is a campus exploration game for Universiti Malaysia Sabah (UMS). Students and
visitors walk around campus, check in at real locations on a live map, finish quests and
quizzes, and earn points, badges, rewards and certificates. An admin web portal lets staff
manage all of this content without changing the app.

This repository holds two projects that share one Firebase backend:

| Folder | What it is | Built with |
| --- | --- | --- |
| [`umsquest_app/`](umsquest_app/) | Mobile app for players | Flutter, Firebase, Mapbox |
| [`umsquest_admin/`](umsquest_admin/) | Admin web portal for staff | React, Vite, Firebase, Mapbox GL |

## Mobile app features

- **Accounts:** student and visitor sign-up, email/password and Google sign-in, password
  reset, profile editing and profile visibility settings.
- **Campus map:** a custom Mapbox campus map with light and dark styles, quest markers,
  the player's live location and walking directions to a location.
- **Quests:** location-based quests that unlock when the player is within a set radius of a
  real place, with quizzes and quest history.
- **Progress and rewards:** points, badges, titles, rewards, and a certificate the player
  can save.
- **Leaderboards:** an overall leaderboard plus time-limited leaderboard events.
- **Memories:** a photo gallery for each location and a personal memory album.
- **Communication:** in-app notifications from admins and a feedback form.

## Admin portal features

Only accounts with `role: "admin"` on their Firestore user document can sign in. The
Firestore security rules enforce the same check, so a modified copy of the portal cannot
write data either.

- **Users:** view, inspect and remove players.
- **Locations, Quests, Rewards, Badges:** create and edit game content, including picking
  quest locations on a map and building quizzes.
- **Leaderboard:** view rankings and run leaderboard events.
- **Insights & Reports:** usage overview and analytics charts, with CSV export.
- **Notifications:** send announcements to players.
- **Settings:** general app settings and maintenance mode.

## Architecture

```
 Flutter app (players)          React portal (admins)
          \                          /
           \                        /
        Firebase project "umsquest"
        - Authentication (players and admins)
        - Cloud Firestore (users, quests, locations, progress, ...)
        - Cloud Storage (photos)
                     |
                  Mapbox (maps and directions)
```

Both clients read and write the same Firestore collections. Access control lives in
[`umsquest_admin/firestore.rules`](umsquest_admin/firestore.rules).

## Running the projects

### Mobile app (`umsquest_app/`)

Requirements: Flutter SDK (Dart 3.13 or newer) and Android Studio or an Android device.

1. Add your Mapbox **secret** download token to your user Gradle file at
   `~/.gradle/gradle.properties` (on Windows, `C:\Users\<you>\.gradle\gradle.properties`):
   ```
   MAPBOX_DOWNLOADS_TOKEN=sk.your-secret-token
   ```
   The build reads it from there to download the Mapbox SDK. Never commit this token.
2. Install packages and run:
   ```
   cd umsquest_app
   flutter pub get
   flutter run
   ```

Release builds of the Android app are published with [Shorebird](https://shorebird.dev),
which allows code push updates.

### Admin portal (`umsquest_admin/`)

Requirements: Node.js 20 or newer.

1. Copy `.env.example` to `.env` and fill in the Firebase web app config and a Mapbox
   public token.
2. Install and run:
   ```
   cd umsquest_admin
   npm install
   npm run dev      # http://localhost:5173
   ```

See [`umsquest_admin/README.md`](umsquest_admin/README.md) for how to create the first
admin account and publish the Firestore rules.

## Secrets

These files are kept out of Git on purpose. Create them locally when you need them:

- `umsquest_admin/.env`: Firebase web config and Mapbox token for the portal
- `~/.gradle/gradle.properties`: the Mapbox secret download token
- `umsquest_app/android/key.properties` and the `.jks` keystore: Android release signing

## Author

Syamil Afeef Khairy ([@SyamilAf](https://github.com/SyamilAf))
