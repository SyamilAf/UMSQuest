---
name: UMSQuest
description: A campus exploration game for Universiti Malaysia Sabah, with a staff portal that runs it.
colors:
  brand-green: "#127C58"
  button-face-top: "#24AC7A"
  button-edge: "#0B5A3E"
  header-forest: "#1F6B52"
  header-deep-sea: "#12384A"
  bright-green: "#22C55E"
  reward-gold: "#CA8A04"
  app-bg: "#F1FAF5"
  app-bg-dark: "#10201A"
  app-card: "#FFFFFF"
  app-card-dark: "#1B2C25"
  app-card-subtle: "#ECFBF3"
  app-border: "#E5EFE9"
  app-border-dark: "#2E453C"
  app-text: "#10231D"
  app-text-dark: "#EFF7F2"
  app-text-secondary: "#6B7280"
  app-text-muted: "#94A49E"
  error-red: "#DC2626"
  success-text: "#15803D"
  warning-text: "#B45309"
  xp-text: "#B45309"
  xp-bg: "#FEF3C7"
  points-text: "#1D4ED8"
  points-bg: "#DBEAFE"
  time-text: "#6D28D9"
  time-bg: "#EDE9FE"
  student-fill: "#6D28D9"
  success-border: "#BEEBD1"
  warning-border: "#F5D98B"
  info-text: "#2952CC"
  info-bg: "#E8F0FF"
  rank-gold: "#F2A93B"
  rank-silver: "#9CA3AF"
  rank-bronze: "#C2793D"
  treasure-gold: "#FFD45C"
  treasure-gold-light: "#FFE08A"
  treasure-gold-deep: "#E2A400"
  treasure-ink: "#4A3000"
  visitor-blue: "#245BE8"
  alert-red: "#DC2626"
  action-explore: "#EA580C"
  action-rewards: "#D97706"
  action-ranks: "#2563EB"
  admin-mint: "#16B97A"
  admin-mint-soft: "#E7F8F0"
  admin-mint-text: "#0F8A5B"
  admin-navy: "#070B18"
  admin-navy-raised: "#151C33"
  admin-navy-line: "#1F2842"
  admin-nav-text: "#AEB7CB"
  admin-surface: "#EEF2F6"
  admin-card: "#FFFFFF"
  admin-ink: "#1D2A24"
  admin-slate: "#344054"
  admin-muted: "#64746C"
  admin-line: "#DFE7E2"
  admin-danger: "#B42318"
  admin-login-forest: "#0F3D2E"
  admin-login-gold: "#FFC83D"
typography:
  app-headline:
    fontFamily: "Roboto, system-ui, sans-serif"
    fontSize: "22px"
    fontWeight: 800
  app-title:
    fontFamily: "Roboto, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 800
  app-body:
    fontFamily: "Roboto, system-ui, sans-serif"
    fontSize: "13px"
  app-button:
    fontFamily: "Roboto, system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 900
    letterSpacing: "0.3px"
  app-label:
    fontFamily: "Roboto, system-ui, sans-serif"
    fontSize: "10.5px"
    fontWeight: 700
  admin-display:
    fontFamily: "Fredoka, Inter, sans-serif"
    fontSize: "32px"
    fontWeight: 700
  admin-headline:
    fontFamily: "Fredoka, Inter, sans-serif"
    fontSize: "26px"
    fontWeight: 700
  admin-title:
    fontFamily: "Fredoka, Inter, sans-serif"
    fontSize: "18px"
    fontWeight: 600
  admin-body:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.45
  admin-stat:
    fontFamily: "Inter, sans-serif"
    fontSize: "32px"
    fontWeight: 700
  admin-label:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 700
    letterSpacing: "0.06em"
rounded:
  sm: "12px"
  md: "14px"
  lg: "16px"
  xl: "18px"
  card: "22px"
  panel: "24px"
  header: "26px"
  pill: "999px"
spacing:
  xs: "6px"
  sm: "12px"
  card: "14px"
  md: "16px"
  lg: "24px"
  xl: "32px"
components:
  app-button-primary:
    backgroundColor: "{colors.brand-green}"
    textColor: "{colors.app-card}"
    typography: "{typography.app-button}"
    rounded: "{rounded.lg}"
    padding: "15px 0"
    width: "100%"
  app-button-outline:
    backgroundColor: "{colors.app-card}"
    textColor: "{colors.brand-green}"
    rounded: "{rounded.lg}"
    padding: "15px 0"
    width: "100%"
  app-button-compact:
    backgroundColor: "{colors.brand-green}"
    textColor: "{colors.app-card}"
    rounded: "{rounded.pill}"
    padding: "8px 16px"
    height: "48px"
  app-button-gold:
    backgroundColor: "{colors.treasure-gold}"
    textColor: "{colors.treasure-ink}"
    rounded: "{rounded.pill}"
    padding: "10px 18px"
    height: "48px"
  app-card:
    backgroundColor: "{colors.app-card}"
    textColor: "{colors.app-text}"
    rounded: "{rounded.card}"
    padding: "{spacing.md}"
  app-card-dark:
    backgroundColor: "{colors.app-card-dark}"
    textColor: "{colors.app-text-dark}"
    rounded: "{rounded.card}"
    padding: "{spacing.md}"
  app-hero-card:
    backgroundColor: "{colors.header-forest}"
    textColor: "{colors.app-card}"
    rounded: "{rounded.header}"
    padding: "20px 18px"
  app-photo-card:
    backgroundColor: "{colors.header-deep-sea}"
    textColor: "{colors.app-card}"
    rounded: "{rounded.card}"
  app-action-tile:
    backgroundColor: "{colors.app-card}"
    textColor: "{colors.app-text}"
    rounded: "{rounded.xl}"
    height: "64px"
    width: "64px"
  app-header:
    backgroundColor: "{colors.header-forest}"
    textColor: "{colors.app-card}"
    rounded: "{rounded.header}"
  app-tabs:
    backgroundColor: "{colors.header-forest}"
    textColor: "{colors.brand-green}"
    rounded: "{rounded.pill}"
    height: "48px"
  app-pill:
    rounded: "{rounded.pill}"
    padding: "5px 10px"
  app-stat:
    backgroundColor: "{colors.app-card}"
    textColor: "{colors.app-text}"
    rounded: "{rounded.lg}"
    padding: "12px 8px"
  app-progress:
    backgroundColor: "{colors.bright-green}"
    rounded: "{rounded.pill}"
    height: "8px"
  app-bottom-nav:
    backgroundColor: "{colors.app-card}"
    textColor: "{colors.app-text-secondary}"
    typography: "{typography.app-label}"
  app-bottom-nav-active:
    textColor: "{colors.brand-green}"
  admin-button-primary:
    backgroundColor: "{colors.admin-mint}"
    textColor: "{colors.admin-card}"
    rounded: "{rounded.sm}"
    padding: "0 18px"
    height: "42px"
  admin-button-ghost:
    backgroundColor: "{colors.admin-card}"
    textColor: "{colors.admin-slate}"
    rounded: "{rounded.sm}"
    padding: "0 18px"
    height: "42px"
  admin-button-danger:
    backgroundColor: "{colors.error-red}"
    textColor: "{colors.admin-card}"
    rounded: "{rounded.sm}"
    padding: "0 18px"
    height: "42px"
  admin-input:
    backgroundColor: "{colors.admin-card}"
    textColor: "{colors.admin-ink}"
    rounded: "{rounded.sm}"
    padding: "11px 13px"
  admin-nav-item:
    backgroundColor: "{colors.admin-navy}"
    textColor: "{colors.admin-nav-text}"
    rounded: "{rounded.md}"
    padding: "12px 16px"
  admin-nav-item-active:
    backgroundColor: "{colors.admin-mint}"
    textColor: "{colors.admin-card}"
  admin-panel:
    backgroundColor: "{colors.admin-card}"
    rounded: "{rounded.panel}"
    padding: "{spacing.lg}"
  admin-chip:
    backgroundColor: "{colors.admin-mint-soft}"
    textColor: "{colors.admin-mint-text}"
    rounded: "{rounded.pill}"
    padding: "3px 10px"
---

# Design System: UMSQuest

## Overview

**Creative North Star: "The Campus Treasure Map"**

UMSQuest is a friendly adventure game laid over the real UMS campus. The **player app** (Flutter, Android and PWA, identical on both) is the treasure map itself: warm, playful, rewarding and clear, built for a phone held in one hand under the Sabah sun or after dark. Its signature pieces are already in place: the illustrated campus scene on the auth and splash screens, game-style map pins, the explorer token that walks the map, the glowing trail of chevrons and coins that leads to a place, and the confetti burst when a place is discovered. Tall green headers that fade from forest into deep sea frame the screens. Text is heavy and blunt (800 weight is the house voice), corners are soft but not bubbly, and the main action is a game button with a physical edge that presses down. Cards and controls look and feel like game pieces: glossy surfaces with a soft inner highlight, layered borders and a glow in their own colour; the hero cards carry the header gradient; quest and place cards show the real campus in the organisers' cover photos; and everything that can be tapped squashes a little and answers with a haptic. Dark mode keeps the outdoors feel: a green-tinted charcoal, never a neutral black.

Play is earned and honest. Rewards (XP, levels, titles, badges, points, App Themes) are celebrated with a short, bright moment and then get out of the way. Nothing flashes, spins or teases like a slot machine, and the screens never fill up with drawn cartoons: the pictures are the real campus, and shine and sparkle are kept for the moments that matter. Every effect comes from one shared set of game components and motion rules, so a badge unlocking on the profile screen moves the same way as a discovery on the map.

The **admin portal** (React, desktop) is the organisers' tent. A dark navy sidebar holds the navigation, and the work sits on a pale cool-grey surface in large white panels. Mint is the one signal colour: active nav, primary action, focus and "live". Fredoka gives headings a friendly, rounded game voice that echoes the player app, while Inter carries the dense content: tables, forms, numbers.

Binding: the brand (UMSQuest name and UmsQuestLogo), the AppColors palette and the Theme Reward Rule, the signature game elements (campus scene, game pins, explorer token, glowing trail, discovery confetti), and the admin portal's existing styles. Open to improvement: the player app's components, screen layouts, feedback and motion, to make it feel more like a game, as long as every change follows this design system and is applied consistently through shared components. This file records the current system and sets the rules for improving it.

**Owner decision, 2026-12-06: the glossy game style.** The player app moves to a richer, glossier, more interactive game look. The owner's two-screen mockup (dashboard and quest list) is the reference for style only: gradient hero cards, glossy cards with depth, colourful glowing quick-action tiles, a gold Play button, photo cards with a dark scrim, an avatar with a level badge, sparkle and shine on key moments. Screen layouts stay as they are, and the mockup's illustrations are not copied: card artwork is the cover photo an organiser uploaded, or the quest or campus theme gradient with a code-drawn pattern. It arrives through the shared components, so every screen gets it at once.

**Owner decision, 2026-12-06 (second brief): intensity levels, gold and avatars.** Three more mockups (dashboard and quest cards, the leaderboard, the player profile popup) are references for style only: layouts stay as they are, data is always real, and the mockups' cartoon characters are never used. So that every tab feels equally special and none outshines the others, each surface has one of three intensity levels (The Intensity Levels Rule); Reward Gold means achievement (The Gold Means Achievement Rule); and avatars stay the players' own (The Real Avatar Rule). It replaces the older rules that kept cards flat, allowed one illustrated moment per screen and kept gradients to the header and buttons.

**Key Characteristics:**
- Green is the brand in both apps; the player app's green can be swapped by an App Theme reward, the admin's mint is fixed.
- A campus-treasure-map game: illustrated scene, game pins, explorer token, glowing trail, confetti on discovery.
- Heavy type in the app (800–900 weight titles and labels); Fredoka headings over Inter in the portal.
- Soft corners on a tight scale: 12–16px for controls, 22–26px for big panels and headers, full pills for chips.
- Glossy game cards in the player app: an inner top highlight, layered borders and a soft glow in the card's own colour; hero cards in the header gradient; photo cards with a dark scrim. Hard-edged depth stays on buttons. The portal keeps light, diffuse shadows.
- Two accents: the theme green for the game, and Reward Gold for achievement (rank #1, crowns, rewards, the selected tab and the one main "Play" action).
- Three intensity levels: one hero per screen, glossy game cards, and calm flat lists for settings, forms, history and notifications.
- Everything tappable reacts: a 0.97 squash, a tighter glow and a haptic. Numbers count up, bars fill, lists arrive with a short stagger.
- Short, shared motion (150–400 ms) that respects reduce motion and stays out of the way while navigating.
- Content colours (badges, quest and campus themes, rarity, categories) are fixed artwork and never follow light/dark mode.

## Colors

A green-first palette: one deep campus green as the brand, mint as the portal's signal, and green-tinted neutrals so even the greys feel like they belong outdoors.

### Primary
- **Campus Green** (brand-green): the player app's buttons, highlights, selected tab and active nav icon. It comes from `AppColors.brandGreen`, which an App Theme reward can replace. The primary button paints it as a gradient from **Lagoon Green** (button-face-top) down to Campus Green, sitting on a **Deep Fern** edge (button-edge).
- **Signal Mint** (admin-mint): the portal's single accent. Active sidebar item, primary button, focus border, live dot. Its soft tint **Mint Wash** (admin-mint-soft) backs chips, pills and selected rows, with **Mint Ink** (admin-mint-text) as the readable text on that tint.

### Secondary
- **Forest Canopy → Deep Sea** (header-forest to header-deep-sea): the diagonal gradient on the app's headers (top-left to bottom-right). Like Campus Green, an App Theme reward can swap both ends. It is dark enough to carry white text in both light and dark mode.
- **Midnight Navy** (admin-navy): the portal's sidebar, toast background and modal/drawer scrims (as `rgba(7, 11, 24, 0.4–0.5)`). **Raised Navy** (admin-navy-raised) is the sidebar hover and logout button; **Navy Seam** (admin-navy-line) divides sidebar sections.

### Tertiary
- **Reward Gold** (reward-gold): the app's achievement gold: filled rating stars, title and reward icons. The portal's login brand mark uses the warmer **Sunrise Gold** (admin-login-gold).
- **Reward Gold accent, the gold button** (`GameButton.gold`): the app's second accent, for the single main "Play" or next-quest action on a screen. A Treasure Gold face (treasure-gold-light down to treasure-gold), a Treasure Gold Deep edge, a Treasure Ink label (8.6:1) and a soft gold glow. Same in both modes and not part of the App Theme. At most one gold button on screen at a time; every other action stays green.
- **Leaf Green** (bright-green): lively accents on top of the brand green: switch tracks when on, the selected-photo outline, loading spinners and the completed-quest tick.

### Neutral
- **Morning Mist** (app-bg): the app's light scaffold, faintly green. Its dark twin is **Night Canopy** (app-bg-dark).
- **Paper White / Moss Card** (app-card, app-card-dark): app cards, sheets, bottom nav and inputs in light and dark. **Leaf Tint** (app-card-subtle) is the quieter card.
- **Dew Line / Moss Line** (app-border, app-border-dark): card borders, dividers and progress tracks.
- **Field Ink** (app-text) and **Pale Leaf** (app-text-dark): primary text in light and dark. **Slate** (app-text-secondary) and **Lichen** (app-text-muted) step down from there; Slate is the inactive nav colour.
- **Cool Concrete** (admin-surface): the portal's page background behind panels. **Admin Ink** (admin-ink), **Slate Ink** (admin-slate) and **Sage Grey** (admin-muted) are its text steps; **Hairline** (admin-line) borders inputs, cards and the top bar.
- Status: **Alarm Red** (error-red) for errors and destructive buttons, **Admin Danger** (admin-danger) for the portal's error text, **Success Green** (success-text) and **Amber** (warning-text) for status text on their pale backgrounds.

### Game Tokens
The game's own vocabulary, so XP, points, time and student content look the same on every screen. In code they are `AppColors` getters with a light and a dark value (dark values in parentheses); every text value reads at 4.5:1 or better on the card and on its own background.
- **XP Amber** (xp-text on xp-bg; dark #FBBF24 on #3A2E14): XP figures and the XP stat.
- **Points Blue** (points-text on points-bg; dark #7DB3FF on #172A46): points figures and the points stat.
- **Achievement Gold** (`achievementText` on `achievementBackground`; light #7A4F00 on #FFF4D1, 6.5:1; dark Treasure Gold #FFD45C on #352B12, 9.8:1): counts of things won: the badges tiles on Profile, the Badges tab and the player popup.
- **Time Violet** (time-text on time-bg; dark #C4B5FD on #2A2346): estimated time and durations.
- **Student Violet** (`studentText`, same as time-text; dark #C4B5FD) for student content on a card, and **Student Fill** (student-fill, with white text) for the "Student" pill.
- **Info Blue** (info-text on info-bg; dark #7DB3FF on #172A46): neutral status, such as an upcoming event or feedback that was reviewed.
- **Highlight borders:** **Success Border** (success-border; dark #2E5A44) around an unread notification, a finished quest step or a right answer; **Warning Border** (warning-border; dark #5A4720) around the "New badges!" banner and event icon tiles.
- **Leaderboard avatars** (`AppColors.avatarPalette`): eight fills behind other players' initials, chosen by position, each keeping white initials at 4.5:1. One list for every leaderboard.
- **Category colours** (notifications) are content colours: each icon, label and link passes through `AppColors.readableOn` against its card so it reads at 4.5:1 in both modes.
- **Medal Gold, Silver, Bronze** (rank-gold, rank-silver, rank-bronze): leaderboard places 1–3. Same in both modes.
- **Treasure Gold** (treasure-gold, with treasure-gold-light and treasure-gold-deep): discoveries and rewards, the map's "nearby" glow, the discovery medallion, the level medallion, the reward moments' eyebrow, rank #1 and crowns, and the selected `GameTabs` pill. Artwork colours, same in both modes. **Treasure Ink** (treasure-ink) is the text and icon colour on treasure gold (8.6:1).
- **Visitor Blue** (visitor-blue): the avatar circle behind a campus visitor's initial; a UMS student's is the theme colour. Always through `AppColors.avatarFill(isStudent:)`.
- **Action tile colours** (the quick actions' coins, the same in both modes so the coins stay rich on a dark tile): **Compass Orange** (action-explore, the streak gem #EA580C) for Explore, the theme colour (`brandGreen`) for Quests (so an App Theme reward reaches it), **Trophy Amber** (action-rewards #D97706) for Rewards and **Ladder Blue** (action-ranks, the points gem #2563EB) for Ranks. A white icon sits on each at 3:1 or better; each tile is a wash of its colour; tile labels stay Field Ink / Pale Leaf.
- **Gem colours** (`pointsGem` #2563EB, dark #3B82F6; `streakGem` #EA580C; `studentGem` #6D28D9; `successGem` #16A34A; `rankGem` slate #64748B, 4.8:1; `xpGem` #D97706): the solid fill of a raised coin under a white icon (3:1 or better), the same in both modes, for Points, Streak (and the guest's save cards), Student Features and a met Daily Challenge.
- **Gloss, glow and scrim** (`AppColors` getters with alpha): `cardHighlight`, the inner top highlight (white at 90% in light, 7% in dark); `glowOf(color)`, a coloured soft shadow (the colour at 28% in light, 40% in dark, blur 18, 6px down); `photoScrim`, black from 0% to 72% (same in both modes); `patternInk`, white at 12% for the fallback pattern; `shine`, white 0 → 35% → 0 for the sweep.
- **Alert Red** (alert-red): unread-count badges such as the dashboard bell, with white text (4.8:1). The same in both modes so the count always reads (`AppColors.alertRed`).
- **Leaf** (`leafDeep`, `leafLight`; light #3E8E4C / #7CC277, dark #3B7A47 / #5C9A5E): the leaf sprigs on parchment cards. Artwork: they don't follow the App Theme.
- **Parchment** (`panelWarm`, `panelWarmBorder`, `panelWarmInset`; light #FFFBF0 / #EADBB0 / #FBF5E6, dark #1E2E28 / #46452E / #273A33): the warm panels of a game board, so far the quest details' sections on the theme gradient. Card text colours keep 4.5:1 on the panel; on the inset rows only Field Ink and the game tokens do (textSecondary is 4.4:1 there).
- **Accent Text** (`accentText`): brand-coloured text and links. It follows the App Theme reward and is nudged lighter or darker by `AppColors.readableOn` until it reaches 4.5:1, whatever colour the theme picks.

### Named Rules
**The Theme Reward Rule.** In the player app, only three colours belong to the App Theme: primary, header start and header end. Read them through `AppColors.brandGreen` and `AppColors.headerGradientStart/End` so a reward re-colours the whole app. Everything else stays fixed.

**The Green-Tinted Dark Rule.** App dark mode is a green-tinted charcoal (Night Canopy, Moss Card), never neutral grey and never near-black. Dark mode changes the chrome only: badge art, quest and campus theme gradients, avatars and the brand green look the same in both modes.

**The AppColors Only Rule.** The AppColors palette is binding. Every player-app colour comes from `umsquest_app/lib/theme/app_colors.dart`. Screens call `AppColors.of(context)` and use its getters; a new colour is added there, named by purpose, with a light and a dark value. Never write a `Color(0x…)` in a screen or widget. Today about 380 hex literals still live outside `AppColors`. Most are illustration artwork (`campus_scene.dart`, `map_marker_art.dart`), which may keep its own palette inside the art file. The rest are chrome (for example `kBrandGreen` in `auth_widgets.dart`, the map overlays in `navigation_overlays.dart`) and move into `AppColors` when that code is next touched. XP, points, time, student and medal colours already have tokens (see Game Tokens).

**The Intensity Levels Rule.** Every player-app surface is one of three levels, so all tabs feel equally special and none outshines the others.
- **Level 1 · Hero:** at most one per screen, and exactly one on each main tab and the player popup: the dashboard's level card with its Recommended quest panel, the Quests tab's featured (next) quest, the leaderboard's podium, the Rewards tab's level and next-reward progress, Profile's player header (`PlayerIdentity`), and the player popup's avatar header. The header gradient with its contour pattern, the hero glow, gold accents, up to five sparkles, and the only entrance animation on the screen.
- **Level 2 · Game card:** a glossy `GameCard` (gloss, layered border, soft glow, press squash) with a photo or theme gradient where it has a picture. No sparkles. Quest cards, featured locations, leaderboard rows and the Your Rank card, badge and reward cards, stat tiles, quick-action tiles, the quest detail cards, and the guest's "Save your progress" card (a key call to action, with a clear primary button).
- **Level 3 · Calm:** flat cards (the card colour and a Dew Line hairline, no glow, no gloss, no sparkle or shine) and plain lists. Settings, forms, quest and badge history, notifications, legal and help pages. Taps give the plain highlight and a selection haptic, not the squash (`GameCard.calm`).
- **Celebration (outside the levels):** reward moments: the quest-complete card, level-up, badge unlocked, reward unlocked, and the map discovery. When one appears it may play a short sparkle or confetti burst once, then stays still. Celebrations are not part of a screen's hero or sparkle budget.

**The Gold Means Achievement Rule.** Reward Gold (the treasure-gold tokens) marks achievement only: rank #1 and crowns, rewards and things won, the level coin, the selected tab, the one main "Play" call to action, and the quest card's action (owner decision 2026-12-07: every quest card carries the same gold button, "Play" on the Quests tab and "Go" on the dashboard; only the featured quest's keeps the sparkle and the one shine). Never a decorative border or a heading colour; no other second gold button on a screen. Places 2 and 3 use Medal Silver and Bronze. The player's own leaderboard row is picked out in gold (owner decision 2026-12-06: their own standing is their achievement), with no crown: the crown is #1's alone.

**The Real Avatar Rule.** A player is always shown by their own avatar through the shared widgets: `UserAvatar` (the uploaded profile photo, or their initial on their colour) inside `FramedAvatar` (the equipped Profile Frame reward, if any). Never a cartoon character, a stock face or a placeholder picture. Rank decoration (a crown for #1, a laurel or a medal ring in the medal colour for the top three) sits around or beside the avatar and never covers the photo, the initial or the frame.

**The Sparkle and Motion Budget.** Sparkles only on the Level 1 hero, at most five on a screen. Celebrations bring their own few sparkles and are outside this budget. Only the hero gets an entrance animation; lists use the shared short stagger (`GameEntrance`); nothing loops. A shine plays its sweep and then rests.

**The Real Pictures Rule.** Pictures on cards are real: the cover photo an organiser uploaded to Firestore, decoded once at the size it is shown and cached. A card without one shows its quest or campus theme gradient and icon over a code-drawn pattern (soft contour lines or a map grid, seeded by the quest or place id so neighbouring cards differ, painted once and never animated), so it never looks empty. No illustrations and no new image assets.

**The Real Data Rule.** Every number, rank, count and timer on screen is the player's real data. No placeholder counts, made-up ranks, fake "players online" or invented urgency.

**The Sunlight Contrast Rule.** Text and icons that carry meaning must stay readable outdoors in bright sun: body text at least 4.5:1 against its background, large text and icons at least 3:1, in both light and dark mode. Lichen (app-text-muted) is for decoration and disabled states only, never for information the player needs.

**The One Signal Rule.** In the portal, mint means "this is active, primary or live". Don't spend it on decoration.

## Typography

**App Font:** the platform's default Material font (Roboto on Android and in the Flutter web build) for body text, numbers and inputs. No font file is bundled.
**App Heading Font (allowed, not yet in use):** Fredoka, matching the admin portal's heading font, for app headings, titles and the primary button label only. It is loaded through the pure-Dart `google_fonts` package, never as a bundled font file, and `google_fonts` is added only after asking the owner. Until then, these roles stay on the default font.
**Admin Heading Font:** Fredoka (500–700, Google Fonts), with Inter as fallback.
**Admin Body Font:** Inter (400–700, Google Fonts), with system-ui as fallback.

**Character:** The app speaks in a single heavy sans: most titles, labels and figures are set at 800, and the main button goes to 900 with a little tracking. The portal pairs a rounded, playful Fredoka for headings and the brand name with a plain Inter for everything you read or type.

### Hierarchy
- **App headline** (800, 22px): screen and header titles.
- **App title** (800, 16px): card titles, section heads.
- **App body** (13–14.5px; 12.5–13px is the most common size): descriptions, list text, card meta.
- **App button** (900, 15px, 0.3px tracking): the primary game button's label.
- **App label** (700, 10.5–12px): bottom-nav labels, pills, XP and points figures.
- **Admin display** (Fredoka 700, 32px): the dashboard hero greeting.
- **Admin headline** (Fredoka 700, 26px): the top bar page title and form page titles.
- **Admin title** (Fredoka 600, 18px): panel and form-card headings; drawer section heads at 15px.
- **Admin body** (Inter 400, 14–14.5px, 1.45–1.55 line height): lists, drawers, dialogs, form inputs.
- **Admin stat** (Inter 700, 32px): numbers on the dashboard stat cards. Numbers stay in Inter.
- **Admin label** (Inter 700, 12px, 0.06em tracking, uppercase): stat labels, the top bar eyebrow, the "signed in" caption.

### Named Rules
**The Heavy Voice Rule.** In the app, titles and labels sit at 800. Reserve 900 for the primary button and big moments; drop to regular weight only for running text. Fredoka's heaviest weight is 700, so headings, titles and the primary button set in Fredoka use 600–700, and the default-font labels keep 800.

**The Fredoka Is For Headings Rule.** In the portal, Fredoka appears only in headings and the brand name; body text, numbers, inputs and tables stay in Inter. In the app, Fredoka (once `google_fonts` is approved) appears only in headings, titles and the primary button; body text, numbers and inputs stay on the default font.

## Layout

**Player app.** One column on a phone. Page padding is 16px (20px on some screens) from `AppLayout.pagePadding`, and content stops at 480px wide. Below 360px wide counts as compact; above 430px counts as wide. Phones shorter than 640px count as short and tighten vertical spacing. In a desktop browser wider than 480px, the web build sits inside a 430px phone frame. System text size is followed up to 1.3×, then clamped. Cards are padded 14px, and gaps step 6 / 12 / 16 / 24 / 32px. The bottom nav has five equal slots; a label shrinks to fit rather than wrap or overflow.

**Admin portal.** A 256px sticky navy sidebar beside the main column. A white sticky top bar (18px × 32px padding) carries the page title. Content is padded 28px 32px 40px and stacks panels with 24px gaps. The dashboard puts four stat cards across (two below 1280px), with a main column and side column at 1.55 : 1 (one column below 1100px). Form pages use two columns (1.1 : 1). Below 960px the sidebar becomes a 272px slide-in drawer behind a menu button.

## Elevation & Depth

The portal is mostly flat with soft lift: cards sit on their background through a light border and a faint, wide shadow, and overlays (drawers, modals, toasts) carry the only deep shadows.

The player app has game depth. A game card is lit from above (a thin inner highlight along its top edge), held by a layered border (the Dew Line outside, the highlight inside) and floats on a soft glow in its own colour instead of a grey drop. Hero cards glow in the header colour. Buttons keep a solid, unblurred edge so they read as physical game buttons. Depth is drawn with plain shadows and gradients, never with blur filters.

### Shadow Vocabulary
- **App card lift** (`AppColors.shadow`: black at 8% in light, 40% in dark, blur 10–20): floating map controls and cards with no colour of their own.
- **Game card gloss**: a 1px inner top highlight (`cardHighlight`) inside a 1px Dew Line border, plus a coloured glow (`glowOf(accent)`). Pressed, the glow tightens (blur 8, 2px down) as the card squashes.
- **Hero glow** (the header end colour at 35%, blur 24, 10px down): the dashboard level card. The gold button adds a gold glow (treasure-gold-deep at 35%, blur 14, 6px down).
- **Game button edge** (`0 4px 0` in a darker shade of the theme colour, #0B5A3E-like on the standard green, plus a soft `0 10px 14px` glow of it at 22%; the edge drops to 1px while pressed): `GameButton` only (3px on the compact pill, no glow).
- **Admin panel** (`0 1px 2px rgba(16,24,40,0.04), 0 6px 18px rgba(16,24,40,0.06)`): panels and stat cards.
- **Mint glow** (`0 6px 16px rgba(22,185,122,0.3)`, or `0 4px 12px … 0.25` on buttons): the active nav item and the primary button.
- **Drawer** (`-12px 0 40px rgba(7,11,24,0.18)`), **modal** (`0 24px 60px rgba(7,11,24,0.3)`), **toast** (`0 8px 24px rgba(7,11,24,0.25)`).

### Named Rules
**The Pressed Edge Rule.** Only `GameButton` (primary, gold and compact) and the sign-in `PrimaryButton` get a hard edge. Cards and tiles never do: they get gloss, a soft glow and the press squash.

## Shapes

Soft, rounded rectangles throughout, on a short scale. Controls use 12–16px (inputs and admin buttons 12px, small app list rows 14px, the app primary button and outline buttons 16px). App game cards and photo cards use 22px, quick-action tiles 18px. Big containers go larger: admin stat cards 22px, admin panels 24px, the app's dashboard header 26px, and bottom sheets 20–28px on their top corners (24px is the most common). Chips, pills, rank badges and counters are full pills (999px). Avatars, rank numbers and status dots are circles. Admin inputs and app outline buttons use a 1.5px border, slightly heavier than a hairline.

## Components

### Buttons
Tactile in the app, crisp in the portal.
Every in-game button is `GameButton` (`umsquest_app/lib/widgets/game_button.dart`). Don't style an `ElevatedButton` or `OutlinedButton` by hand on a game screen.
- **App primary (`GameButton`):** full width, 16px corners, 15px vertical padding. The face is a vertical gradient from the theme colour (`AppColors.brandGreen`) lightened a little down to the theme colour, with a 4px edge in a darker shade of it that drops to 1px on press (`GameMotion.press`, 120 ms; instant with reduce motion) and a light haptic (`GameHaptics.press`). Label is white, 900 weight, 15px, up to two lines; it switches to Field Ink when an App Theme colour is too light for white at 4.5:1.
- **App secondary (`GameButton.secondary`):** the other choice beside a primary ("Back", "Try Again", "Navigate"). Card fill, a 1.5px border and label in `accentText`, the same height as the primary so the two line up in a row. No haptic.
- **App compact (`GameButton.compact`):** a pill for cards and list rows ("Go", "Equip", "Play"): 8px × 16px padding, 12.5px label on one line, a 3px edge. It looks small but its tap area is at least 48 × 48 px. `subdued` makes it a quiet grey pill for the lesser action ("Unequip", "Remove").
- **App hero (`GameButton.hero`):** the one Start action of a screen, so far the quest details' "Start Challenge" / "Start Quiz" / "Try Again" / "Unlock in Rewards". Full width, a pill, 15px × 20px padding: a compass (or quiz, or unlock) icon, the 17px 900-weight Treasure Ink label centred, a chevron at the end. The face is Treasure Gold Light → Treasure Gold → a deeper gold, under a white gloss on its top half and a 55% white rim, on a 5px dark-gold edge that drops to 1px on press; a soft gold glow under it tightens while pressed. It shines once and carries two still sparkles (the screen's hero). Loading, disabled and completed fall back to the flat states below, without glow or sparkles.
- **App header pill (`GameButton.onHeader`):** an action that sits on the header gradient ("Edit Profile" under the player). The gold button's size and shape, but the App Theme colour (deepened until white reads at 4.5:1) with a lighter top, a 60% white rim, a light gloss and a 3px dark edge that drops on press. Not gold: gold means achievement.
- **App danger (`GameButton.danger`):** full width, the primary's size and press, for what can't be undone ("Sign Out of UMSQuest"): the error tint with an error-red label, a 45% red rim and a 40% red edge.
- **States, all kinds:** disabled (no `onPressed`) is flat `progressTrack` with a `textSecondary` label and no edge; `loading` shows a spinner and ignores taps; `completed` is flat success colours with a tick ("Completed").
- **Sign-in screens (`PrimaryButton`):** the same pressed-edge button with the same timing and haptic, kept on the standard green and a light surface because those screens are always light and come before any App Theme reward.
- **Kept special:** the discovery celebration's gold and white-outline buttons on the dark green overlay.
- **Admin primary:** 42px tall, 12px corners, 18px side padding, Signal Mint with white 600-weight text and a mint glow. Hover brightens it by 5%.
- **Admin ghost:** white with a Hairline border and Slate Ink text. Hover fills it with Cool Concrete.
- **Admin danger / danger outline / ghost danger:** solid Alarm Red, white with a pale red border, or text-only red for low-emphasis destructive actions.

### Chips
- **Admin:** 12px, 700 weight, 3px × 10px padding, full pill, tinted background with darker text of the same hue. The account-type chips are fixed: student is blue, external is violet, guest is orange. Status chips: ok is mint, danger is red, warn is amber, muted is grey.
- **App:** full pills with 5px × 10px padding for tags such as "Student"; points and XP are shown as an icon plus a 700-weight figure in their own colour (amber XP, blue points).

### Map cards
Everything floating over the campus map is a `MapCard` (`umsquest_app/lib/widgets/map_card.dart`): the mode's card colour (so at night the map isn't lit by white panels), a `cardBorder` hairline that keeps it apart from dark map tiles, 22px corners (`MapCard.pill` for the "You · Near ..." chip) and the map's stronger shadow. Nearby place, park and walk, the distance card, the "You" chip, map notices and the exploration card use it. Tapping a pin opens a `MapSheet`: the card colour, 24px top corners, a grab handle, at most 85% of the screen, scrolling when taller. The quest sheet shows the shared XP and points chips and `GameButton`s ("Navigate" secondary, "View Challenge" primary). Pictures sit in a `MapThumb` (14px corners, the category icon on a success tint when there's no photo). Text on map cards uses `textPrimary` / `textSecondary` / `accentText`; a pin's state colour is passed through `AppColors.readableOn` before it's used as text.
- **Navigation banner:** the header gradient (so an App Theme reward reaches it) with white text; treasure-gold ring and flag when the player is close.
- **Discovery celebration** keeps its own deep green and gold, but now honours reduce motion (no confetti or pop) and gives the reward haptic.

### Player identity
Who a player is looks the same everywhere: `PlayerIdentity` (`umsquest_app/lib/widgets/player_identity.dart`), on the header gradient. The avatar (`UserAvatar` in `FramedAvatar`: their photo or initial on `AppColors.avatarFill`, with any equipped frame and a soft glow ring; The Real Avatar Rule) wears a level badge, a treasure-gold coin with their level number; beside or under it are their **title** (the highest title they've earned, `CampusTitle.nameFor`, or "Explorer" before the first) with a gold crown icon, then translucent chips for UMS Student / Campus Visitor and "Rank #N" (the rank icon in the medal colour for the top three; on the dashboard it opens Ranks with a 48px tap area). The level is never spelled out twice: it's the coin, and with XP the "Level N · x / 200 XP to Level N+1" line over the bar.
- `PlayerIdentity.row`: the dashboard's level card (avatar left, the `chunky` XP bar underneath; the greeting row above no longer repeats the avatar).
- `PlayerIdentity.centered`: Profile's header (with the bio; Profile's hero).
- Titles are read once per session (`BadgesService.fetchTitlesCached`).

### Stats
Every "number with a name" is a `GameStatTile` (`umsquest_app/lib/widgets/game_stat_tile.dart`; see "Stat tile" below): a raised tile with a 3D coin, the figure in its ink and the label. Its colour comes from what it counts: points blue (`pointsGem` on `pointsText`/`pointsBackground`), quests and claimed rewards in the theme colour, badges treasure gold (achievement tokens), streak orange, claimable rewards Trophy Amber. Numbers are written with thousands commas ("12,450"). Quests use a flag icon (the bolt means XP). In rows of three or four the coin sits above the figure (Profile, the dashboard hero); two to a row it sits beside it (`horizontal`: Rewards' Claimable and Claimed, the Badges tab's Badges and Quests, the player popup's Total points and Badges), and there the label wraps to a second line rather than shrinking. A tile opens where its number grows when there's somewhere to go (Profile, the dashboard hero); otherwise it is still (raised, no press). The figure counts up from its last value (from 0 the first time it shows) in one beat (`GameMotion.reward`); with reduce motion it shows the final number at once.

### Progress
Every bar is a `GameProgressBar` (`umsquest_app/lib/widgets/game_progress_bar.dart`): a rounded `progressTrack` (translucent white `onDark`) with a fill that grows to its value in one beat (`GameMotion.reward`, `arrive`) when it appears and whenever it changes; at once with reduce motion. Regular is 8px (a card's main progress: XP to the next level, badges collected, a reward's cost); `slim` is 5px (list rows, the quiz, the album); `glossy` gives any size the raised look (the leaderboard rows, 8px); `chunky` is 14px, for the bar that is a screen's hero number (Profile's level, the dashboard hero's XP): a sunken track (darker along its top) and a raised fill lit from the top with a gloss along it. The fill is Leaf Green (`brandGreenBright`) unless the bar is about something with its own colour: a badge's rarity, the top three's `rankGold` on the leaderboards, white on a coloured card, `warningText` for a full album. Loading spinners and indeterminate bars are not progress bars.

### Cards / Containers
- **Game card (`GameCard`, `umsquest_app/lib/widgets/game_card.dart`):** every Level 2 card. The card colour, 22px corners, 16px padding, the layered border (Dew Line outside, `cardHighlight` along the top inside) and a soft glow in its accent colour (the neutral lift when it has none). A tappable card is a `GamePressable` (see motion). Never a BackdropFilter. With `edge` it stands on an edge (the nav tiles' 3D look): a 1.2px rim and a 4px edge in that colour mixed into the Dew Line, dropping to 1px as the card sinks 3px when pressed (owner request, 2026-12-07): the Rewards and Badges tabs' cards (a ready reward on its own colour, the rest on the theme colour, badge progress on its rarity, "Badges are automatic" and "New badges!" on gold) and the dashboard's Daily Challenge (streak orange, success green once met) and Student Features (violet).
- **Calm card (`GameCard.calm`):** every Level 3 row: the card colour (or a tint passed in, such as an unread notification's green) on a Dew Line hairline (or the matching border), 18px corners, 14px padding, no gloss or glow. Tapping gives the plain ink highlight and a selection haptic.
- **Hero card (`GameCard.hero`):** the header gradient (follows the App Theme), 26px corners, the hero glow, an inner highlight, the contour pattern and up to five small sparkles. One per screen (The Intensity Levels Rule): the dashboard level card with its next-quest panel and the Rewards tab's level and next-reward progress. The Quests tab's featured quest is its quest card in the featured form (gold eyebrow, gold glow, gold Play). The leaderboard podium, Profile's player header and the player popup's avatar header are heroes of the same kind on the header gradient. The hero arrives once per visit (fade and a 12px rise, `GameMotion.state`); its sparkles appear with it.
- **Photo card (a `GameCard` with `CampusArtwork`, `umsquest_app/lib/widgets/campus_artwork.dart`):** the next-quest thumbnail and Featured Locations (quest cards have their own layout, below). The cover photo fills the picture area, decoded at the size shown; a `photoScrim` from about the middle down keeps the white 800-weight title at 4.5:1 or better, and pills at the top sit on a 35% black wash. Without a photo: the quest or campus theme gradient and icon with the code-drawn pattern (The Real Pictures Rule). Any info panel laid over the picture is the solid card colour (at 96%), never a blur. The action on it is a compact `GameButton` ("Go").
- **Rewards & Badges:** each tab has one hero. Rewards: "YOUR POINTS", the points to spend counting up, how many rewards are ready to claim, and the next reward to save up for (the cheapest one still out of reach) with a chunky gold bar and "x / y pts"; a 40px points-blue star coin beside the figure and a gift coin before "ready to claim". Badges: "YOUR TITLE", the title beside a 40px gold coin, and a chunky gold bar of points to the next title ("The highest title" when there is none). The Available and Title chips and the current and next title cards live in these heroes now. Every other card is a `GameCard` on an edge. A reward card: its icon raised (lit from the top, on a darker 3px edge), the name, type, and the cost as a coin pill under them (so the name keeps the width); a chunky bar while out of reach; "Claimed" and "Need N more points" as full-width raised status bars with a small coin. Every card progress bar here is chunky. A reward the player can claim glows in its own colour and the first one's "Claim Reward" button shines (`GameShine`); rewards out of reach sit without a glow. A claimed reward that's in use ("In use", "Wearing now") glows in the theme colour. Badge progress cards glow in the badge's rarity colour. The "New badges!" banner is a gold-glowing card with the shine (no sparkle: sparkles belong to the hero). Badge tiles squash when pressed, and earned badges glow in their rarity colour. Cards and badges arrive with the list entrance, once per visit.
- **Profile:** the player header (`PlayerIdentity`) is the hero, with the "Edit Profile" header pill under it. The stats card is a `ParchmentCard` with its leaf sprigs. Four raised stat tiles of equal height sit in a row: points (Points Blue, `pointsGem`), quests (the App Theme's colour, wash and ink made from `brandGreen`), badges (Achievement Gold, a treasure-gold coin with a treasure-ink icon) and streak (`streakGem` orange on streak amber). Each is a wash of its colour lit from the top with a rim and an edge in its ink; a 38px 3D coin (the gem lit from the top left, a white ring, a darker edge, a gloss on top, a white icon); the figure in its ink at 20 w900, counting up once; the label in `textPrimary`. Each tile sinks and squashes when pressed and opens where that number grows: Rewards, Quest History, My Badges, Quests. Then the level on a 46px raised gold medallion (a brass ring around a gold face), "Level N" at 16 w900, the XP still to go in `textPrimary`, and the `chunky` bar. Quest History and My Badges are nav tiles (below; My Badges in badge gold with "View All" and the badge strip inside). A guest's "Save your progress" is a Level 2 `GameCard` glowing in streak amber with a primary "Save my progress" button. Settings rows are Level 3 (calm).
- **Nav tile (`GameNavTile`, `umsquest_app/lib/widgets/game_nav_tile.dart`):** a Level 2 card that opens another screen and looks it: the card colour, 20px corners, a 1.2px border and a 4px edge in its tone mixed into the card border (it drops to 1px and the tile sinks 3px when pressed, with the press squash and a selection haptic), a soft shadow; a 42px 3D coin (`GameCoin` in the tone; `gold` for My Badges' treasure-gold coin), a 15.5px 900-weight title and a line under it, and a `GameOpenMark` (or its own trailing). **Open mark (`GameOpenMark`):** the chevron on a card that opens something, a 30px raised button: the tone at 12% (22% dark) over the card, lit from the top, a rim and a 2px edge in the chevron's ink (3:1 or better); on the nav tiles and the Quest History and My Badges rows. The raised square `GameIconTile` (the tone deepened until the white icon keeps 3:1, lit from the top, on a darker 3px edge) stays for the quest details' section icons (36px), Edit Profile's heading, Profile Visibility's options and the empty states.
- **Quest details (owner's mockup, 2026-12-07):** a game board. The screen is the header gradient (follows the App Theme; 30% deeper in dark mode) with the contour pattern in 5% white, and everything sits on it. **Header:** the cover photo uploaded in the admin portal (or the theme artwork) under the scrim, fading out at the bottom into the board; at the top a "Quest Details" ribbon (`GameRibbon`, `umsquest_app/lib/widgets/game_ribbon.dart`, the darker on-photo band) and a 40px round close button (48px to tap) on the right; at the bottom the location on a dark see-through pill, the name (28px, 900 weight, up to three lines, a soft drop shadow), then raised pills: difficulty, how often it repeats (dark see-through) and Student. **Reward band:** XP (amber), points (blue) and time (violet) in three columns, each with its icon on a tinted circle, the figure at 18px 900 and its label, split by thin gold dividers, on parchment inside a 2.5px treasure-gold rim, with two still sparkles. **Sections:** parchment panels (`panelWarm`, 22px corners, a light top, a soft drop) each headed by a raised 36px icon tile in the theme colour (deepened until the white icon keeps 3:1) and a 17px 900-weight title: About this Quest (book), How to Complete (checklist), Your Photo Should Show (camera), Quest Rules (shield; each rule a pill on `panelWarmInset` with its icon on a theme-tinted circle), Quest Badge(s) (medal; rows open the badge sheet), Quest Mode (gamepad; this quest's mode lit in the theme colour, deepened so white reads at 4.5:1, raised on its edge with a soft green glow; the others quiet outlines) and the checkpoints (flag, with an "x/y" success pill). Tappable rows (badges, checkpoints) are raised parchment tiles that squash; done checkpoints turn success green. "Report a problem" is quiet white text on the board. **Action:** the `GameButton.hero` on the board while the quest can be started; done, blocked and scheduled states use the flat button. The panels fade out above it. The screen's one hero is the reward band and Start button together (four sparkles); no blur anywhere.
- **Notifications (Level 3):** flat rows, the card colour on a hairline; unread rows keep their green tint and Success Border, without a glow. Category colours stay on the icon tile and label. Rows arrive with the list entrance, once per visit.
- **Parchment card (`ParchmentCard`, `umsquest_app/lib/widgets/parchment_card.dart`; owner request 2026-12-07, after the mockup):** the quest details' parchment, framed for the Profile screens. A 2px brass rim (the parchment border warmed with treasure gold), `panelWarm` with light on its top, 20px corners, a soft 4px edge it sinks onto when pressed (with the squash and a selection haptic) and a soft shadow; an optional coloured halo (`glow`); and two code-drawn leaf sprigs (`LeafSprig`, four leaves on a curved stem in `leafDeep` / `leafLight`, artwork colours) over its top-right and bottom-left corners. Used by Quest History, My Badges and Edit Profile, whose pages also carry the board's contour lines in the theme colour at 6% behind the list.
- **Quest history:** each completion is a parchment card: the quest's photo or theme artwork (62px) in a brass frame with a 24px success-green tick coin at its corner, the name (two lines, 900), the time, and the rewards as raised coin pills (`GameCoinPill`: a bolt coin in `xpGem` on XP Amber, a star coin in `pointsGem` on Points Blue). A quest that can still be played (published, not ended, a supported mode) shows the open mark and opens its quest details. Rows arrive with the list entrance, once per visit.
- **Badge history:** each earned badge is a parchment card glowing in its rarity colour that opens the badge's details: the art (54px) on a soft disc of the rarity colour, the name, a raised rarity pill (the rarity colour at 4–14% over the parchment, lit from the top, on a 2px edge, its label nudged to 4.5:1), the description (two lines) and "Earned …" as a raised coin pill (a clock coin in `successGem` on success green; it wraps to two lines on a narrow phone with large text), then the open mark.
- **Profile banner (`ProfileBanner`, `umsquest_app/lib/widgets/profile_banner.dart`; owner request 2026-12-07):** a picture the player uploads behind their avatar. It fills the Profile header and the Edit Profile header (`GameHeader.background`, in place of the contour lines and gloss) and the player popup's header (also on a private profile, like the photo), cover-fitted under a scrim of the theme's deep colour darkened 60%, at 62% and 82% at the bottom, so white text keeps about 4.5:1 even on a white picture; it fades in when it arrives. Without one, the gradient and contours stay. Chosen with the "Banner" header button on Edit Profile (Take Photo / Choose from Gallery / Remove banner), previewed at once and saved with "Save Changes"; guests are asked to save their progress first. Data: `profileBanners/{userId}` `{bannerBase64, updatedAt}` (JPEG up to 1000px at 65%, under the rules' 400,000-character cap), read only when shown and kept in memory per version; `bannerVersion` on the user's profile and leaderboard entry says whether there is one. Profile frames stay a reward and are untouched.
- **Empty states (`GameEmptyState`, `umsquest_app/lib/widgets/game_empty_state.dart`):** a raised 60px `GameIconTile`, a 17px 900-weight heading, one line on how to fill the list, and a compact button that does it ("Find a quest").
- **Profile forms (Edit Profile, Profile Visibility):** on Edit Profile the fields sit in an "Explorer Details" parchment card headed by a theme `GameIconTile`; there the fields are a lighter sheet (white-warm in light mode, `panelWarmInset` in dark) on a 1.5px brass border. 900-weight labels; elsewhere fields in the input colour on a 1.5px Dew Line border that turns `accentText` (2px) while typing, 16px corners, `textSecondary` hints and the bio's "0/150" counter. The camera button on the avatar is a raised round button in the theme colour with a white rim (44px drawn, 48px to tap). Choices (Public / Private) are cards standing on an edge that squash when pressed; the chosen one is success-tinted with a 2px `accentText` border and edge, a theme `GameIconTile` and a filled check. Save is the primary `GameButton`.
- **Settings (Level 3):** grouped calm cards; each row has its icon on a 36px tile tinted with the theme colour, a 56px minimum height, a selection haptic and a chevron in a subtle circle; toggles get icons too and a theme-coloured track. The chosen language is lit like the quest mode pill (theme colour, white label, raised on its edge). The account card at the top is a `GameCard` with the avatar in an `accentText` ring. Sign out is `GameButton.danger`.
- **Quests tab:** the featured quest (the first quest in the chosen tab that the player can still play) is the hero, drawn as the same quest card as the list (owner decisions 2026-12-06 and 2026-12-07: it must look like the others, without a "next quest" label): only a treasure-gold edge and glow set it apart, and its Play button keeps the sparkle and shines once. It arrives first with the list stagger and isn't repeated in the list.
- **Leaderboard header:** a treasure-gold trophy medallion before "Leaderboard" and the subtitle "Complete quests. Climb the ranks.". When a seasonal event the player can enter is live, a season pill sits under the title (the crown, the event's real title, "· Ends in 3 days", a chevron; it opens the event): days only, hours on the last day, worked out when the screen is built and never ticking. It sits under the title rather than beside it so a long event name fits a 320px phone. Then `GameTabs` (General / Student for students / Events) and, for General, `GameChips` (Weekly / Monthly / All Time).with the week or month caption. On a short phone, or a compact one with large text, the subtitle and caption drop so the podium keeps its room.
- **Leaderboard podium (`LeaderboardPodium`, `umsquest_app/lib/widgets/leaderboard_podium.dart`):** the hero, a `GameCard.hero` without its own entrance. Code-drawn pedestals (`Pedestal` in `umsquest_app/lib/widgets/rank_art.dart`): gold in the centre and tallest (92px), silver left (70px), bronze right (56px), each lit from the top with a laurel and the big place number engraved in Treasure Ink. On each stands the player's avatar (The Real Avatar Rule) in a 3px ring of its medal colour, then their first name and score on a dark plate. #1 wears the code-drawn `CrownMark` with two small sparkles over a soft gold glow. A place nobody holds is an open pedestal (35% opacity, an empty avatar circle, "Open spot"), so one or two players still read as a podium; with nobody ranked, all three are open under the message ("No points earned this week yet. Be the first on the podium!"). Motion: on the first load of the visit the pedestals rise once, bronze, silver, gold, 100ms apart (560ms in all), the avatars fading and rising with them; then the crown shines once. Scores count up on the first load of each tab. With reduce motion everything is simply there. Tapping a player opens the player popup.
- **Your Rank (`YourRankCard`, `umsquest_app/lib/widgets/your_rank_card.dart`):** a Level 2 card under the podium: "Your rank", the place in large type (a crown above it at #1), the avatar in its medal ring for the top three, "You · first name", the score in Points Blue, and "Top x% of N explorers" (from 5 ranked players; below that "Out of N explorers"). The movement pill ("Up 2 since your last visit", success green, or down in error red) only when this device saw a different rank last time; nothing on the first visit or when unchanged. It glows in the medal colour for the top three (treasure gold at #1), the theme colour otherwise, and opens the player's own popup. A guest sees "Save your account to join the leaderboard" with the primary "Save my progress" button; a player not ranked yet sees "Complete a quest this week to get ranked." (month, all time, student) with a compact "Find a quest" button.
- **Leaderboard:** the podium (the top three) is the hero, on the header gradient. The Your Rank card and the rows are Level 2. Only what the data backs: "Top x%" from the count of ranked players the leaderboard loaded for the current tab and period; rank movement only as "since your last visit", compared with the rank this device saw last time on the same tab and period (kept on the device with `shared_preferences`), hidden on the first visit and labelled so ("▲ 2 since your last visit"); a countdown pill only for a period with a real end (an event's `endAt`, or the next weekly or monthly reset; none for All Time), and a "Rewards for the top N" card only for an event with prizes turned on (`prizeEnabled`, `prizeTopN`).
- **Leaderboard rows (`LeaderboardRow`, `umsquest_app/lib/widgets/leaderboard_row.dart`):** every player from #4 down, built as the list scrolls (`ListView.builder`), Level 2 cards with 18px corners, raised like the nav tiles (owner request 2026-12-07): the card colour lit from the top, a 1.2px rim and a 4px edge in the theme colour mixed into the Dew Line, dropping to 1px as the row sinks 3px when pressed. The place is on a 34px slate 3D coin (`GameCoin` with `rankGem`; the number never scales with text so three digits fit), the avatar (The Real Avatar Rule), the name, "Lv.N · title" (the title from lifetime points and the admin's titles), then a glossy 8px bar (`GameProgressBar.glossy`) towards the next title (full at the highest; no bar when the admin has made no titles) with the score in Points Blue beside it, so the name and title get the full width. Entries carry the level but not XP, so the bar shows title progress, never a made-up level progress. Scores and bars are simply there (no count-up or fill as rows scroll in); a row squashes with a selection haptic and opens the player popup. The player's own row: a 1.5px Treasure Gold Deep rim and a gold edge under it, a gold wash at the top, a gold glow, a gold place coin, a gold bar and "You · first name"; no crown. While both the own row (from #4) and the Your Rank card are off-screen, a copy of the row is pinned 12px above the bottom of the list and fades out (200ms) once the real row scrolls up past it.
- **Prize banner (`PrizeBanner`, same file):** after the last row, only while an event the player can enter is live with prizes turned on (the seasonal one first, otherwise the one ending soonest): a Level 2 card with a gold glow, a gold gift medallion, "Rewards for Top N" ("A reward for the winner" for one), "<event>: the top N get a special badge/reward when it ends." and the gold "View Rewards" button opening the event.
- **Leaderboard events (the Events tab):** Live now, Coming up and Past results, each event a Level 2 game card: the event's icon tile, its title (two lines), the Live / Upcoming / Ended chip with "Ends in 3 days" (success green while live), the dates after a calendar icon, the prize as a treasure-gold pill ("Top 3 win a badge") only when prizes are on, the player's own standing on a subtle panel, and the winner after a gold trophy once results are final. A live event glows in the theme colour. No hero and no entrance on this tab.
- **Player popup (`showPlayerProfileDialog`, `umsquest_app/lib/widgets/player_profile_dialog.dart`):** opened from the podium, the rows, the Your Rank card and event standings. It pops in (scale 0.86 to 1 with `GameMotion.pop`, 300ms, with a fade; a 150ms fade with reduce motion) with a light haptic. The header is the hero: the header gradient (App Theme) with the contour pattern, a gloss and three sparkles; a "Player Profile" ribbon (`GameRibbon`: a dark translucent band with folded, notched ends) and a 48px round close button; the avatar (The Real Avatar Rule, 44px radius) with the level on a code-drawn treasure-gold shield over its foot; for places 1–3 a laurel ring in the medal colour (`LaurelPainter`), or, when the player wears a frame, the frame with the place as a small medal coin at its shoulder; #1 adds the crown, which shines once, over a soft gold glow. Then the name (two lines), the title (from lifetime points, `CampusTitle.nameFor`), and chips: Student (violet) or Campus Visitor, and "#4 · This week" (the place on the tab being viewed; the medal colour lightened 30% for the top three, so Treasure Ink reads at 5.3:1 or more). Under it, still `GameStatTile`s side by side: Total points (Points Blue) and Badges (Achievement Gold), counting up once; the bio when there is one; "Achievement Collection": four 56px slots with the newest badges, each glowing in its rarity colour, and a locked placeholder for each empty slot; "View All" (only for a public profile with badges) opens a sheet with every badge they earned, newest first. A big primary Close at the bottom (the X stays). A private profile shows only the avatar, name, rank chip and points, with "This explorer keeps their profile private". Tapping your own row opens your own popup with "This is how other explorers see you." and an "Edit my profile" secondary button to the Profile tab.
- **Public badge summary:** the popup never reads anyone's `userBadges`. Each player's app keeps a summary on its own `leaderboardEntries` document: `badgeCount`, `recentBadges` (up to four `{id, rarity}`, newest first) and `badgeIds` (every earned badge, newest first, for View All), written after new badges and once per session (`BadgesService.publishBadgeSummary`, an update, so it never creates an entry). Entries without it show 0 badges and four locked slots.
- **Stat tile (`GameStatTile` and `GameCoin`, `umsquest_app/lib/widgets/game_stat_tile.dart`; owner liked it on Profile, 2026-12-07):** a raised tile, 16px corners: a wash of its colour lit from the top, a 1.2px rim and a 4px edge in its ink that drops to 1px when pressed (the tile sinks 3px and squashes, with a selection haptic). On it a 38px 3D coin (`GameCoin`: the gem lit from the top left, a 2px white ring, a darker edge 3px under it, a gloss on its top, a white icon with a soft shadow; treasure gold with a treasure-ink icon for badges), then the figure in its ink (20px, 900, counting up once) and the label (11.5px, 800, `textPrimary`). Wash and ink are given (Profile's tone tokens) or made from the gem. `onDark` (the dashboard hero): a translucent white tile with a white rim, white figures and the coin keeping its colour. Tiles in a row share the tallest one's height. Used for Profile's four stats, the dashboard hero's three (Points opens Rewards, Quests opens Quest History, Badges opens My Badges), the quick actions, and, still and `horizontal`, the Rewards and Badges tabs' counts and the player popup's. **Coin pill (`GameCoinPill`):** the same look as a pill: a wash lit from the top, a rim and an edge (2–3px) in its ink, a small coin (22px; 26px for the dashboard's streak) and the label in its ink at 900; still. The dashboard's streak, quest history's rewards and badge history's "Earned …". A Level 2 card's leading icon is a 40px `GameCoin` too (Daily Challenge (a check coin in `successGem` once met), Student Features in `studentGem`, the guest's "Save your progress" on Profile and "Save your account" on the leaderboard in `streakGem`, the unranked Your Rank card's flag in the theme colour, and "Badges are automatic" on a gold coin); calm Level 3 rows (notifications, feedback) keep their flat icon tiles, and nav tiles keep their square `GameIconTile`.
- **Quick-action tile (`ActionTile`, `umsquest_app/lib/widgets/action_tile.dart`):** a `GameStatTile` with no figure: the coin in the action's colour on a wash of it, and the label (12px, 800) inside the tile. Explore, Quests, Rewards and Ranks each keep their own colour.
- **App header (`GameHeader`, `umsquest_app/lib/widgets/game_header.dart`):** every screen's header except the dashboard hero and the quiz's in-play bar. The Forest Canopy → Deep Sea gradient (it follows the App Theme reward) with the contour pattern in 8% white (seeded by the title, so each screen's differs) and a 10% white gloss across the top, square at the bottom, a 24px 900-weight white title (up to two lines) with an optional quiet subtitle under it, then fixed slots: a round back button (`onBack`), a picture before the title (`leading`), one action after it (`trailing`: a round `GameHeaderButton` (16% white with a 22% white rim) or a `GameHeaderTextButton` pill, both 48px to tap), and what sits underneath (`bottom`: `GameTabs`, a caption, or Profile's player card). Don't build a header by hand. The five main tabs (Home's hero aside) use it the same way, so switching tabs never jumps: the same title size, the same leading icon slot, the same padding, one optional trailing pill or button on the right (a real countdown, never a made-up season), and the tabs in the same place.
- **Quest card (`QuestCard`, `umsquest_app/lib/widgets/quest_card.dart`; owner's layout, 2026-12-07):** one horizontal card for the Quests tab and the dashboard's Today's Quests. On the left (32% of the card, 100–150px) the picture: the cover photo uploaded in the admin portal, or the theme gradient with its icon and pattern; it fades out over its right edge (a mask, so the panel shows through without a seam), with the difficulty pill (and Student) at its top left, a white tick when done and a lock (and a 45% black wash) when locked. The rest is a panel in the quest theme's deep colour (the theme's dark end, lightened 14% towards its light end at the top left and darkened 20% at the bottom right, with a faint contour pattern): white text reads at 4.6:1 or more on every theme. On it: the name (white, 900 weight, 16.5px, two lines, a soft shadow), "+40 XP" (treasure-gold bolt) and "+80 pts" (a pale `pointsOnDark` star, 3:1 or more), a "2 of 4" pill for a quest under way, "Opens …" or "Unlock with a reward" when locked, the time pill ("10 min", 32% black), and the action: the gold button, the same size and style on every card ("▶ Play" on the Quests tab, "Go ›" on the dashboard; no sparkle except on the featured quest), or a "Done" pill (white, success green) or a "Locked" pill (dark glass) in its place. The layout follows the room: the time beside the name and the button beside the text on a wide card; on a narrow one or with large text the button drops under the text, sharing its row with the time when they fit. The card glows in the theme's light colour and squashes when pressed. The type and place lines are gone from the card (they are on the quest's own screen).
- **Dashboard hero:** a `GameCard.hero` (`umsquest_app/lib/widgets/game_card.dart`), a whole card with the page content starting below it (nothing slides up under it): the player's identity, three raised stat tiles (`GameStatTile`, `onDark`) and, when there is one, the **Next quest** panel (`NextQuestPanel`, framed: today's first playable quest in a lighter panel that squashes on its own: its cover photo or theme tile, a treasure-gold "RECOMMENDED QUEST" label (owner decision 2026-12-07), the name, the reward and the gold Play button with a sparkle; icon only on compact phones). It is the dashboard's one focus.
- **Dashboard secondary cards:** everything under the hero is a `GameCard` with a 40px `GameCoin`, glowing in its own colour: the Daily Challenge in streak amber (warning tokens, a `streakGem` flame coin), success green once the goal is met; Student Features (students only) in student violet. Both stand on an edge in their colour, and their bars are chunky in the gem colour (like the XP bar). Order: quick-action tiles, Daily Challenge, Student Features, Today's Quests (photo cards), Featured Locations (photo cards). The hero is the only gradient card; photo and theme artwork bring the rest of the colour.
- **Admin panel:** white, 24px corners, 24px padding, the admin panel shadow, Fredoka 18px heading with an optional mint count pill.
- **Admin stat card:** white, 22px corners, 22px padding. On hover it lifts 2px and shows a pale mint border.

### Inputs / Fields
- **Admin:** white, 1.5px Hairline border, 12px corners, 11px × 13px padding. On focus the border turns Signal Mint with a `0 0 0 3px rgba(22,185,122,0.14)` ring. Search boxes are 44px tall with 14px corners. Selects use a custom chevron. A required field is marked with a red asterisk.
- **App:** filled with `inputFill` (white, or Moss Card in dark) on the same green-tinted borders.

### Navigation
- **Tabs (`GameTabs`, `umsquest_app/lib/widgets/game_tabs.dart`):** the one way to switch what a screen shows (Daily / Weekly / Special, Rewards / Badges, General / Student / Events). It sits in a `GameHeader`: a recessed track (12% black with a 16% white rim), 48px tall, with a glossy gold pill (treasure-gold-light down to treasure-gold, on a soft shadow) that slides to the chosen tab (`GameMotion.state`, no slide with reduce motion) and a selection haptic. The chosen label and icon are Treasure Ink (8.6:1); the others are white. The same on every screen that has tabs. Labels stay on one line and shrink a little rather than wrap. Filters inside the page (badge categories) are chips, not tabs.
- **Header chips (`GameChips`, same file):** a second, lighter choice under the tabs in a header (the leaderboard's Weekly / Monthly / All Time): separate 36px pills, 48px tall to tap, the chosen one gold with Treasure Ink like the tab pill, the others recessed (12% black, 16% white rim); a selection haptic; labels shrink rather than wrap. Switching a tab or chip crossfades the content (200ms) and keeps the old standings until the new ones load.
- **App bottom nav (`AppBottomNav`, `umsquest_app/lib/widgets/app_bottom_nav.dart`; raised at the owner's request, 2026-12-07):** five equal tabs (Home, Map, Quests, Ranks, Profile) on a raised tray: the card colour lit from the top (`cardGloss`), 22px top corners, a 1.2px top rim of the theme colour mixed into the Dew Line and a soft shadow above it. The current tab is a 36px 3D coin (`GameCoin`) in the App Theme's colour with its label in `accentText` at 900; the others are a 23px rounded icon and label in Slate (`textSecondary`, 4.5:1 or better; Lichen was too faint). Labels are 11px and shrink rather than wrap; every slot keeps the coin's height so the labels line up. Each tab squashes when pressed with a selection haptic, and a screen reader hears "Profile, current tab". A tab is always highlighted: a screen with no tab of its own (Rewards) highlights the tab it was opened from (`navTab`), and tapping that tab goes back to it. **What a tap does** is `openTab` (`umsquest_app/lib/screens/app_tabs.dart`), the same from every screen: Home pops back to the dashboard however deep the player is; Quests, Ranks and Profile replace whatever is above the dashboard, so there is only ever one tab screen on it and Back or Home from any tab lands on the dashboard; Map opens over the current screen. The dashboard refreshes its numbers whenever it shows again (`RouteAware`, `appRouteObserver` in `main.dart`).
- **Section links ("See All →", "Open Map →"):** text buttons with a 48px tall tap area, never a zero-padding text link.
- **Admin sidebar:** Midnight Navy. Items are 15px at 600 weight, 14px corners, 12px × 16px padding, in muted blue-grey. Hover turns the item Raised Navy with white text; active is Signal Mint with white text and a mint glow. Count badges are red pills.

### Drawers and dialogs (admin)
The details drawer slides in from the right (520px wide, 0.2s) over a navy scrim. Confirmation modals are 440px, 22px corners and pop in at 0.16s, with a round tinted icon (red for danger, mint for primary). Toasts are navy pills at the bottom.

### Game Signature Elements (app)
The pieces that make the app a treasure map. Reuse them; don't create a parallel version on another screen.
- **Campus scene and logo:** the illustrated scene on the auth and splash screens and the code-drawn `UmsQuestLogo` (`umsquest_app/lib/widgets/campus_scene.dart`).
- **Game map pins:** drawn in code (`umsquest_app/lib/widgets/map_marker_art.dart`), coloured by place category.
- **Explorer token:** the player's character on the map in 3D and navigation mode (`createExplorerImage`, used by both map screens).
- **Glowing navigation trail:** chevrons and coins along the route (`TrailArt` in `umsquest_app/lib/map/web_trail_layer.dart`).
- **Discovery celebration:** the full-screen `DiscoveryOverlay` with its `_ConfettiPainter` (`umsquest_app/lib/widgets/navigation_overlays.dart`), shown when the player reaches a place for the first time. The confetti plays one run and fades out over its last third; it never loops.
- **Quest and campus themes:** beach, library, forest, mosque and others each pair a light and a dark colour as a gradient with an icon. They are fixed artwork and stay the same in light and dark mode. On a card with no cover photo they carry the code-drawn pattern (`patternInk`).

### Reward Moments (app)
Reward moments are the Celebration category (The Intensity Levels Rule): a short burst once when they appear, then still, outside a screen's hero and sparkle budget. The celebration is scaled to the reward, and every reward goes through `umsquest_app/lib/widgets/reward_moment.dart`. Don't use a snackbar or a plain dialog for something won.
- **Compact card (`showQuestCompleteMoment`):** a normal completed quest. A gold-glowing `GameCard` slides up from the bottom with a treasure-gold tick that pops in once with three small sparkles around it, "QUEST COMPLETE!" with a sparkle, the quest name, a short line ("Checked in!") and the XP and points chips (`RewardGainChips`). A reward haptic. It closes by itself after 2.8 s or on a tap; screen-reader users keep it until they tap it. The quiz's own result screen plays this part for quizzes (score ring fills in one beat, the same chips).
- **Full screen (`showRewardMoment`):** a level-up (`showLevelUpMoment`, with the `LevelMedallion`), a new badge (`showBadgesUnlocked`, one per badge, "Next (n more)") or a claimed reward. The header gradient fills the screen, with the contour pattern in 8% white; the art sits on a glow in its own colour (the badge's rarity, the reward's colour, or treasure gold), pops in, and one confetti burst flies out of it and fades. Five small sparkles (gold and white) around the art twinkle during the celebration, then rest. Never loops. Treasure-gold eyebrow, white 900-weight title, then the GameButton. A claimed reward's main button is the thing to do with it ("Apply theme", "Wear it now", "View certificate", "Play now", "Open album") with "Later" beside it.
- **Order after a quest:** compact card, then level-up if the quest's XP crossed a level, then each new badge, then the guest "save your progress" prompt.
- **Reduce motion:** the card and the screen fade in; no slide, pop, twinkle or confetti (the sparkles are simply there). Everything they say is still shown.
- **Map discovery stays its own moment:** `DiscoveryOverlay` is not replaced by these.

### Errors and waiting (app)
- **Words (`friendlyError`, `umsquest_app/lib/utils/friendly_error.dart`):** every error a player sees goes through it. Plain sentences ("You seem to be offline. Check your connection and try again."), never a raw exception or Firebase code; the raw error goes to the debug log. Messages the app wrote for players (`Exception('...')`, `StateError`) pass through. Snackbars read "Could not save. " followed by the friendly sentence.
- **A screen that couldn't load (`GameErrorState`, `umsquest_app/lib/widgets/game_error_state.dart`):** a cloud icon in Error Text, the friendly message in Text Primary and a compact "Try again" GameButton that reloads. Never red text on its own.
- **Daily reset:** a calm "New daily quests in 5 h" line (`dailyResetLabel` in `campus_theme.dart`), updated when the screen rebuilds; no ticking seconds countdown.

### Game Components and Motion (app)
One shared set, used everywhere. A new effect is added once as a shared widget or helper and then reused, never written inline for one screen.
- **Built with Flutter only:** widgets, implicit animations (`AnimatedContainer`, `AnimatedOpacity`, `AnimatedScale`), explicit `AnimationController`s and `CustomPainter`. No new image, font, Lottie or sound assets without the owner's say-so, and no packages with native code. Pure-Dart animation packages (such as `flutter_animate`) only after asking.
- **Press feedback (`GamePressable`, `umsquest_app/lib/widgets/game_pressable.dart`):** every tappable card and tile squashes to 0.97 (`GameMotion.press`, `arrive` back), its glow tightens, and it gives `GameHaptics.select()` (buttons keep `press()`). With reduce motion there is no squash; the glow change is instant.
- **Count-up (`CountUpText`, `umsquest_app/lib/widgets/count_up_text.dart`):** stats, points and XP figures count from their last value in one beat (`GameMotion.reward`). `GameStatTile` does it for its figure. Only when the value appears or changes, never on every rebuild.
- **List entrance (`GameEntrance`, `umsquest_app/lib/widgets/game_entrance.dart`):** the first items of a list fade in and rise 12px, 250 ms each (`GameMotion.state`), 40 ms apart, at most the first six, and only the first time the list appears (not on refresh, not while scrolling). In a list that builds lazily as it scrolls, the screen passes its own `played` set and an id per item, so an item that already arrived is simply there when it scrolls back; sideways strips don't use it.
- **Shine and pulse (`GameShine`, `umsquest_app/lib/widgets/game_sparkle.dart`):** only for something new or unclaimed (a claimable reward, a new badge, the next quest's Play). One soft diagonal sweep (`shine`, 0.9 s) when it first appears and again when the player comes back to the screen, then it rests; it never loops. At most two shining things on screen. With reduce motion: a still gold outline instead.
- **Sparkles (`GameSparkle`, same file):** small code-drawn four-point stars (the discovery twinkle's shape) in treasure gold or white. Only on the Level 1 hero (the gold button's sparkle counts, and the button sits in the hero), at most five on a screen, still. They twinkle only in full-screen reward moments, during the celebration.
- **Durations:** mostly 150–400 ms. Presses and toggles are 90–150 ms, state changes and sheets 200–300 ms, and reward or discovery moments up to about 400 ms per beat. Longer celebrations are a short sequence of beats, not one slow animation. A few existing animations run 600–900 ms; bring them into range when that code is next touched.
- **Easing:** decelerate in (`Curves.easeOutCubic`) for things arriving, accelerate out for things leaving, and a gentle overshoot (`Curves.easeOutBack`) only for reward pops.
- **Reduce motion:** when `GameMotion.reduced(context)` is true (the system's `MediaQuery.disableAnimations`), swap movement, scale and confetti for an instant change or a short fade (`GameMotion.fadeOr`), and keep the information (the reward text, the badge) on screen. New and touched motion must honour it.
- **While navigating:** no confetti, particles, blur or looping effects over the live map. The trail and the explorer token are the only moving things until the player arrives.
- **Shared helpers:** durations, curves and the reduce-motion check live in `GameMotion` (`umsquest_app/lib/theme/game_motion.dart`): `press` 120 ms, `state` 250 ms, `reward` 400 ms per beat, `celebration` 1400 ms for a whole full-screen moment made of overlapping beats, `arrive` / `leave` / `pop` curves, and `GameMotion.reduced(context)`. Use these values, never a one-off `Duration` or curve.
- **Haptics:** Flutter's built-in `HapticFeedback` only, through `GameHaptics` (`umsquest_app/lib/theme/game_haptics.dart`): `select()` for toggles and tabs, `press()` for the primary button, `reward()` for a discovery or reward. The bottom nav already uses `select()`.
- **Touch targets:** at least 48 × 48 px, including small icon buttons and chips that can be tapped. The visual can be smaller if the hit area is padded out.
- **Text scale:** every game component must still fit at text scale 1.3 on a 320 px wide phone, using `AppLayout` (`umsquest_app/lib/widgets/app_layout.dart`) for padding and size classes.
- **Smooth on mid-range phones and the iPhone PWA:** no BackdropFilter on cards or anywhere in a scrolling list; glows are plain BoxShadows; each animated piece sits in a `RepaintBoundary`; photos are decoded once at the size they're shown (`cacheWidth`) and cached; patterns are painted once; nothing loops.

## Do's and Don'ts

### Do:
- **Do** read app chrome colours from `AppColors.of(context)` getters and add any new token there with its light and dark values, rather than hardcoding hex in a screen.
- **Do** use `AppColors.brandGreen` and the header gradient getters wherever the App Theme should apply, so a theme reward re-colours them.
- **Do** keep the app's design identical on Android and the PWA; it is one Flutter codebase drawing to a canvas.
- **Do** draw every icon with `AppIcon` (`umsquest_app/lib/widgets/app_icon.dart`), never `Icon`, and run `python tool/gen_icon_paths.py` after using a new `Icons.*`. It draws the icon from its outline in Dart code (`icon_paths.g.dart`), because the Android release keeps only the icons it used when it was built, and a Shorebird patch can't add to that font: a new icon would show the wrong symbol on Android only (owner report, 2026-12-07). Icons painted on a canvas (map pins, the campus scene) use `AppIcon.paintCentered`. A debug build reports any icon without an outline.
- **Do** let the app follow system text size up to 1.3×, and shrink labels to fit (as the bottom nav does) rather than letting them overflow on 320px phones.
- **Do** use the mint focus ring (`0 0 0 3px rgba(22,185,122,0.14)`) on every admin input and control that takes focus.
- **Do** keep numbers in Inter in the portal and at 700–800 weight in the app.
- **Do** build every new game effect once as a shared widget or helper and reuse it, so motion and celebration feel the same on every screen.
- **Do** keep app animations mostly between 150 and 400 ms, and replace motion with an instant change or a fade when `MediaQuery.disableAnimations` is on.
- **Do** make every tappable thing at least 48 × 48 px and keep meaningful text at 4.5:1 contrast or better for reading in sunlight.
- **Do** make every tappable card and tile a `GamePressable`: squash, glow change and a haptic.
- **Do** use the organiser's cover photo on quest and place cards, under a scrim, and the theme gradient with its code pattern when there is none.
- **Do** give every screen its intensity level: one hero at most, game cards for play, calm flat lists for settings, forms, history and notifications.
- **Do** show players with `UserAvatar` in `FramedAvatar`, with any rank decoration around or beside it.

### Don't:
- **Don't** make app dark mode neutral grey or near-black; it stays green-tinted (Night Canopy #10201A).
- **Don't** re-colour content in dark mode: badge art, quest and campus theme gradients, rarity and category colours, and photos stay as they are.
- **Don't** give any app surface other than a `GameButton` a hard, unblurred edge shadow.
- **Don't** use BackdropFilter blur on cards or in lists, run more than two shine effects on one screen, or loop any effect.
- **Don't** put sparkles anywhere but the hero, give a second card hero treatment, or glow and gloss a Level 3 list.
- **Don't** use gold for decoration: it means achievement (rank #1, crowns, rewards, the selected tab, the one Play action).
- **Don't** draw cartoon characters or placeholder faces for players, or let rank decoration cover a photo or frame.
- **Don't** show rank movement, percentages, seasons or prizes the data doesn't hold.
- **Don't** use Fredoka for body text, tables, inputs or figures in either app.
- **Don't** use mint in the portal as decoration; it marks active, primary, focus or live.
- **Don't** change what is binding: the brand (UMSQuest name and UmsQuestLogo), the AppColors palette and the Theme Reward Rule, the signature game elements (campus scene, game pins, explorer token, glowing trail, discovery confetti), and the admin portal's existing styles. No fonts other than the default and Fredoka.
- **Don't** improve one screen's components, layout, feedback or motion in isolation; every change follows this design system and goes through shared components.
- **Don't** hard-code a colour in a player-app screen or widget; add it to `AppColors` with light and dark values.
- **Don't** add image, font, Lottie or sound assets, or packages with native code, without asking the owner; they cannot ship as a Shorebird patch.
- **Don't** run confetti, particles, blur or looping effects over the map while the player is navigating.
- **Don't** make the app look like a generic SaaS dashboard: no rows of flat grey cards, stat tiles and charts as the main screen.
- **Don't** use slot-machine or casino effects: flashing lights, spinning reels, rapid colour cycling, countdown pressure or near-miss teasing. Shine is slow and soft, and only on something new or unclaimed.
- **Don't** show anything that isn't real: no placeholder counts, made-up ranks or invented timers.
- **Don't** draw illustrations on cards or add picture assets: card art is the uploaded cover photo, or the theme gradient with its code pattern. Sparkles stay small and few, kept for key moments (the next quest, something new or unclaimed, a reward).
- **Don't** put gradients on everything. In the player app they belong to the header, the Level 1 hero, the buttons (green and gold), the selected tab pill, photo scrims and quest and campus theme artwork. Ordinary game cards are the card colour with gloss and glow, and page backgrounds stay plain.
