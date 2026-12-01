# Deploying the UMSQuest web app

The web version runs on **Firebase Hosting** (free on the Spark plan) at
**https://umsquest.web.app**. The Android app is separate: it's distributed
as an APK, and Shorebird patches update it. Nothing here changes it.

| Address | What it is | Source |
|---|---|---|
| `/` | Landing page: "Play now in browser", plus the Android download (Android), the Add to Home Screen steps (iPhone) or a QR code (computer) | `hosting/public/index.html` |
| `/play/` | The Flutter web app (installable PWA) | built into `hosting/public/play/` by the build script (not in git) |
| `/download/umsquest.apk` | Redirect to the latest APK on GitHub Releases | `redirects` in `firebase.json` |

All commands below are for **PowerShell**, run from the `umsquest_app` folder:

```powershell
cd C:\Users\User\Downloads\UMSQuest\umsquest_app
```

---

## 1. One-time setup

### 1.1 Firebase CLI

```powershell
firebase login
firebase projects:list   # umsquest should be listed
```

`.firebaserc` already sets `umsquest` as this folder's project.

### 1.2 A separate Mapbox token for the web

Anyone can read the map token out of a web page. So the web build uses its
**own public token**, locked to your website. The Android token in
`lib/config/mapbox_config.dart` stays as it is, without restrictions.
(Restrictions only work for browser requests, so they wouldn't protect the
Android app anyway.)

1. Mapbox account: **Tokens → Create a token**. Name it `UMSQuest web`.
2. Leave the default **public** scopes and tick **no secret scopes**. The map
   needs `styles:tiles` and `styles:read`.
3. Under **URL restrictions**, add:
   - `https://umsquest.web.app`
   - `https://umsquest.firebaseapp.com`
4. Save it in a file the build reads. The file is git-ignored, so it never
   goes into the repository:

   ```powershell
   Copy-Item web.env.example .env.web
   notepad .env.web     # set MAPBOX_WEB_TOKEN=pk.... (your new web token)
   ```

The build script refuses a secret `sk.` token.

Because of the URL restrictions, the web token doesn't work on
`localhost`. For local testing:
- `flutter run -d chrome` automatically uses the Android token instead.
- To preview the Hosting build locally (section 3), build it with
  `-UseAndroidMapboxToken`. Rebuild without that flag before deploying.

### 1.3 The Android APK on GitHub Releases (done)

The APK is published as release **v1.0.0** of the public repository
**SyamilAf/UMSQuest**, as a file named `umsquest.apk`. It's the Shorebird
release build (version 1.0.0, built 12 Nov 2026). In `firebase.json`, the
website's download link redirects to:

```
https://github.com/SyamilAf/UMSQuest/releases/latest/download/umsquest.apk
```

`releases/latest/...` always means the **newest release in that
repository**.
- If you make a new Shorebird release, publish its APK as a new GitHub release
  with a file named exactly `umsquest.apk`. The website link then follows
  automatically.
- ⚠️ **Every** release you publish in that repository must include a
  `umsquest.apk` file. A release without it, such as a source-code-only
  release, becomes "latest" and breaks the download link until a release with
  the APK is published again.

To publish a new APK with the GitHub CLI:

```powershell
shorebird release android --artifact apk    # writes build\app\outputs\flutter-apk\app-release.apk
Copy-Item build\app\outputs\flutter-apk\app-release.apk "$env:TEMP\umsquest.apk"
& "C:\Program Files\GitHub CLI\gh.exe" release create v1.0.1 "$env:TEMP\umsquest.apk" --repo SyamilAf/UMSQuest --title "UMSQuest 1.0.1 (Android)" --notes "UMSQuest for Android" --latest
```

Use the new version number from `pubspec.yaml` as the tag. You can also do it
on GitHub: *Releases → Draft a new release*, then attach the APK renamed to
`umsquest.apk`.

### 1.4 Firebase Authentication domains

In **Firebase Console → Authentication → Settings → Authorized domains**,
make sure these are listed. Google sign-in on the website needs them.

- `localhost`
- `umsquest.firebaseapp.com`
- `umsquest.web.app`

Firebase normally adds all three itself. Add any custom domain you connect
later.

---

## 2. Build

```powershell
powershell -ExecutionPolicy Bypass -File tool\build_web_hosting.ps1
```

The script:
- checks the token in `.env.web`;
- builds Flutter web for the `/play/` path into its own empty folder
  (`build\web_hosting`);
- checks the build is complete;
- copies it to `hosting\public\play\`.

It never deploys.

> **Why a script?** Two problems with Flutter in this version:
> - With `--dart-define-from-file`, and when an output folder is reused after
>   the build settings change, Flutter can leave `manifest.json`,
>   `favicon.png` and `flutter_service_worker.js` out of the build.
>   Without them the app can't be installed.
> - The script avoids both problems and stops if anything is missing.
> - If you ever build by hand, delete the output folder first, e.g.
>   `Remove-Item build\web -Recurse -Force`.

---

## 3. Preview locally (optional)

```powershell
powershell -ExecutionPolicy Bypass -File tool\build_web_hosting.ps1 -UseAndroidMapboxToken
firebase emulators:start --only hosting
```

Then open http://127.0.0.1:5000.

On Windows, the Hosting emulator ignores the `headers` and `redirects` in
`firebase.json`, because of a path bug in its Windows version. Locally, the
APK link shows "Not Found" and no `Cache-Control` header is sent. The live
site applies both; check them after deploying (section 5).

**Rebuild without `-UseAndroidMapboxToken` before you deploy.**

---

## 4. Deploy

```powershell
firebase deploy --only hosting
```

Always use `--only hosting`. That way a deploy from this folder can't touch
Firestore rules or anything else in the project. If the CLI reports that no
Hosting site exists, open **Firebase Console → Hosting → Get started** once,
then run the command again.

> ⚠️ A deploy uploads `hosting\public` **exactly as it is**. If
> `hosting\public\play\` is missing, for example after a fresh clone, the
> deploy **removes the web app from the live site**. Always run the build
> script first.

---

## 5. Check the live site

```powershell
curl.exe -sI https://umsquest.web.app/play/main.dart.js      # expect: cache-control: no-cache
curl.exe -sI https://umsquest.web.app/download/umsquest.apk  # expect: 302 and a location: on github.com
```

Then, on real devices:

- [ ] `umsquest.web.app` on an **Android** phone shows "Play now in browser"
      and "Download the Android app". The download starts the APK.
- [ ] On an **iPhone** it shows "Play now in browser" and the Home Screen steps.
- [ ] On a **computer** it shows the QR code, and scanning it opens the site.
- [ ] `/play/`: sign in with email/password and with Google.
- [ ] The map loads, which confirms the web Mapbox token works on the domain.
- [ ] On iPhone: Safari → Share → Add to Home Screen. It opens full screen,
      and the headers and bottom bar stay clear of the notch and home bar.

---

## 6. Updating later

| Change | What to do |
|---|---|
| App code (Dart) | Commit, run the build script (section 2), then deploy (section 4). Visitors get the new version the next time they open the site. |
| Landing page only (`hosting\public\index.html`) | Deploy. If `hosting\public\play\` isn't there, run the build script first. |
| Android, Shorebird **patch** | Nothing to do here: installed apps update themselves. |
| Android, new Shorebird **release** | Upload the new APK as a new GitHub release named `umsquest.apk`. The website link follows automatically. |
| Web icons | `flutter test tool/generate_web_icons.dart` (draws them from `UmsQuestLogo`), then build and deploy. |
| Site address changes (e.g. a custom domain) | Regenerate the QR codes (below), and update the Mapbox token's URL restrictions and the authorized domains (1.4). |
| Something broke after a deploy | **Firebase Console → Hosting → Release history → ⋮ → Rollback**. |

Regenerate the QR codes (SVG for the page, 1024 px PNG for posters):

```powershell
npx --yes qrcode@1.5.4 -t svg -e Q -q 4 -d 0A4F38 -l FFFFFF -o hosting\public\qr-umsquest.svg "https://umsquest.web.app/"
npx --yes qrcode@1.5.4 -t png -w 1024 -e Q -q 4 -d 0A4F38 -l FFFFFF -o hosting\public\qr-umsquest.png "https://umsquest.web.app/"
```

If you run `flutterfire configure` again, check afterwards that
`firebase.json` still has its `"hosting"` section (`git diff firebase.json`).

---

## 7. Free-plan limits to keep in mind

- **Firebase Hosting (Spark):** 10 GB stored, **360 MB downloaded per day**.
  - A first visit to `/play/` downloads about **1.2 MB** from Hosting
    (compressed), so roughly **300 new visitors a day**.
  - The rendering engine (CanvasKit) and fonts come from Google's servers
    and don't count.
  - Returning visitors mostly get small "not modified" replies, because every
    file is served with `Cache-Control: no-cache`, so browsers check for a new
    version each visit instead of keeping an old one.
  - The APK is on GitHub, so it doesn't count either.
- **Cloud Firestore (Spark):** 50,000 reads and 20,000 writes per day,
  **shared** by the website, the Android app and the admin portal.
- **Mapbox:** the web map loads raster tiles (each tile is one request to
  Mapbox's Static Tiles API). Check that API's free allowance and your usage
  in your Mapbox account.
