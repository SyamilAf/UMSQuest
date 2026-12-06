# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

- **Players (umsquest_app):** Universiti Malaysia Sabah (UMS) students (mostly 18–25) and one-time visitors and tourists of all ages, who matter equally. They are on foot, outdoors, often in bright sunlight, on their phone: usually a mid-range Android phone, or an iPhone in Safari. They walk the real campus finding places, completing quests, and following directions. Visitors often arrive from a link or QR code and may play as a guest without an account.
- **Staff (umsquest_admin):** UMS staff with an admin account. They manage the game's content and players from a web portal on a desktop, without changing the app.

## Product Purpose

UMSQuest is a gamified campus exploration app for UMS. Players explore the real campus on a live map and complete location-based quests, which unlock within a set radius of a place: GPS check-in, photo challenge, exploration checkpoints and quiz. They earn XP, levels, titles, points, badges and digital rewards (including a certificate), and compete on leaderboards and in seasonal events. The app also gets them there: walking, bike and car directions, with alternative walking routes that use campus stairs and admin-drawn shortcuts. The admin portal lets staff run all of this (locations, quests, rewards, badges, campus shortcuts, leaderboards, notifications, insights) without an app update.

Success measures:
- A System Usability Scale (SUS) score of at least 68 in user acceptance testing.
- Quests completed per active player.
- The share of guest players who save their account.

## Positioning

Everything is tied to the real UMS campus: quests unlock only at the real place, routes follow the campus's own paths, stairs and staff-drawn shortcuts, and staff keep the content current from the portal.

## Operating Context

- **Two surfaces, two kinds of device.** The player app is a touch-first mobile app (Flutter, Android and a PWA on phones): no hover states, no mouse or keyboard assumptions, thumb-reachable controls. The admin portal is a desktop web app used with a mouse and keyboard. The single Platform value above (`android`) describes the player app; the admin portal is always treated as desktop web.
- The player app is used outdoors while walking, often one-handed, in bright sun or at night (light and dark map styles), on mid-range phones and varied connections.
- The player app ships two ways from one Flutter codebase, with the same design on both: an Android app (GitHub release, updated with Shorebird code-push patches) and a PWA at umsquest.web.app/play for iPhone users and tourists. Both platforms are equally important.
- The admin portal is a desktop web app used by staff at a desk.
- One Firebase backend serves both; the maps are Mapbox.

## Capabilities and Constraints

- Player app: accounts (student, visitor, guest), campus map with 3D navigation, quests (GPS check-in, photo challenge, exploration checkpoints, quiz), quest history, XP and levels, points, badges, titles, digital rewards (including App Themes), certificate, overall and seasonal event leaderboards, location photo galleries and a personal memory album, notifications, feedback, profile and visibility settings.
- Admin portal: users, locations, campus shortcuts, quests, rewards, badges, leaderboards and events, insights and reports with CSV export, notifications, feedback. Only `role: "admin"` accounts can sign in, and the Firestore rules enforce the same.
- The player app is Flutter/Dart, not HTML/CSS. The Flutter web build draws on a canvas, so all design work on the player app is done with Flutter widgets, implicit and explicit animations, `CustomPainter` and theme tokens, for both platforms.
- **Shorebird:** Android updates go out as Shorebird patches, so app changes must be Dart only.
  - No packages with native Android code (for example audio players, `rive_native`, haptics plugins). Haptics use Flutter's built-in `HapticFeedback`.
  - No new image, font, Lottie or sound asset files without asking the owner first: assets need a new app release, not a patch.
  - Pure-Dart packages (for example `flutter_animate`) are allowed only after asking the owner first.
  - Fredoka may be used in the app through the pure-Dart `google_fonts` package (no bundled font file), but `google_fonts` is added only after asking the owner first.
  - No edits to the Android project, the Shorebird config or the pubspec version.
- `mapbox_maps_flutter` must not be upgraded. Firestore collection and field names must not be renamed.
- **Performance:** smooth on mid-range phones and in the iPhone PWA. Animations are short (mostly 150–400 ms), and no heavy effects run while the map is navigating.
- Existing layouts stay responsive through `umsquest_app/lib/widgets/app_layout.dart`. Design changes must not break the auth, quest or navigation logic.
- Binding: the brand (UMSQuest name and UmsQuestLogo), the AppColors palette and the Theme Reward Rule, the signature game elements (campus scene, game pins, explorer token, glowing trail, discovery confetti), and the admin portal's existing styles. Open to improvement: the player app's components, screen layouts, feedback and motion, to make it feel more like a game, as long as every change follows this design system and is applied consistently through shared components.

## Brand Commitments

- Name: UMSQuest, for Universiti Malaysia Sabah.
- Personality: a friendly adventure game, a "campus treasure map". Warm, playful, rewarding and clear. Not a corporate app and not a casino.
- The logo is the code-drawn `UmsQuestLogo` widget (`umsquest_app/lib/widgets/campus_scene.dart`).
- Existing signature elements to keep: the illustrated campus scene on the auth and splash screens, game-style map pins, the explorer token on the map, the glowing navigation trail, confetti on discoveries, and the green brand colour.
- All player-app colours come from `umsquest_app/lib/theme/app_colors.dart` (light and dark mode; App Theme rewards change the brand colours). Colours are never hard-coded; new ones are added to `AppColors`.
- What is binding and what is open to improvement is set out under Capabilities and Constraints.

## Evidence on Hand

- Real campus locations, quests and shortcuts live in Firestore and are managed from the portal.
- No testimonials, user numbers, ratings or press exist; none may be invented.

## Product Principles

1. Real places first: every quest, check-in and route points at a real spot on the UMS campus.
2. Built for walking: the player is outdoors and moving, so the next step must be clear at a glance.
3. Students and visitors are equal: visitors, including guests, get the full experience.
4. Consistency first: one shared set of game components and motion rules is used everywhere, never one-off effects per screen.
5. Staff change content, not code: anything that changes often is managed from the portal.

## Accessibility & Inclusion

- Respect the system "reduce motion" setting (`MediaQuery.disableAnimations`).
- Keep text readable in bright sunlight: strong contrast.
- Touch targets are at least 48 px.
- Layouts work at text scale 1.3 (the app clamps larger system sizes to 1.3).
