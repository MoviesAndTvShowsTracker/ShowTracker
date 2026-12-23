<div align="center">

<img src="docs/screenshots/icon.png" width="112" alt="Marquee app icon" />

# Marquee

**A watch diary for everything you see on a screen.**

Log films and episodes, rate them, write a line about them, and find out how many nights you've spent in the dark.

![iOS 26](https://img.shields.io/badge/iOS-26-3D3B2E?style=flat-square&logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-Liquid%20Glass-FF4F8B?style=flat-square&logo=swift&logoColor=white)
![React](https://img.shields.io/badge/React-18-5C6B4A?style=flat-square&logo=react&logoColor=white)
![Node](https://img.shields.io/badge/Express-MongoDB-3D3B2E?style=flat-square&logo=nodedotjs&logoColor=white)
![TMDB](https://img.shields.io/badge/data-TMDB-5C6B4A?style=flat-square&logo=themoviedatabase&logoColor=white)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/hero-dark.png" />
  <img src="docs/screenshots/hero-light.png" alt="Marquee on iPhone: a film page, Home, a show page, Stats, and the You tab" width="100%" />
</picture>

</div>

---

## Why Marquee

Most trackers are a checklist. Marquee is a **diary**. Every watch gets a date, so a rewatch becomes a new entry, not a changed checkbox. You can add a rating and a note to any film or episode. Over time it turns into a record of your year in films and TV.

- 🎬 **Films and TV in one place.** One app for the film you saw on Friday and the show you're halfway through.
- 📅 **Every watch is dated.** Log a rewatch years later and the first watch stays on record.
- ⭐️ **Half-star ratings and notes.** Rate films, whole shows, or single episodes, and keep a searchable journal of everything you wrote.
- 📊 **Stats you'll actually read.** Screen time, streaks, weekly and monthly totals, your best episodes, and a "you watch like…" persona.
- 📺 **Up next, always.** Home shows the next episode of every show you're watching. Mark it watched with one tap.
- 🧳 **Bring your history.** Import from TV Time, and export your whole diary whenever you want.

## A closer look

<table>
  <tr>
    <td align="center" width="33%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/home-dark.png" />
        <img src="docs/screenshots/home-light.png" alt="Home" width="240" />
      </picture>
      <br /><sub><b>Home</b> · up next for every show</sub>
    </td>
    <td align="center" width="33%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/show-dark.png" />
        <img src="docs/screenshots/show-light.png" alt="Show page" width="240" />
      </picture>
      <br /><sub><b>Show page</b> · one next action, every episode</sub>
    </td>
    <td align="center" width="33%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/stats-dark.png" />
        <img src="docs/screenshots/stats-light.png" alt="Stats" width="240" />
      </picture>
      <br /><sub><b>Stats</b> · screen time and streaks</sub>
    </td>
  </tr>
</table>

<sub>Screenshots switch with your GitHub light or dark theme.</sub>

## Features

| | |
|---|---|
| **Diary** | Dated logs for films and episodes, rewatches kept as separate entries, half-star ratings, and notes. A diary calendar and a searchable notes journal. |
| **TV tracking** | Watching, paused and finished shows. Up next per show. Batch-mark a season, rate single episodes, see season averages and your best episodes. |
| **Stats** | Screen time split between TV and films, week, month and year views, streaks based on your time zone, and a viewing persona. |
| **Discover** | Trending and top 10 this week, trailers, cast and crew pages, and search across films, shows and people. Filter by your streaming services. |
| **Widgets** | *Up next* opens the episode you're on. *This week* shows what's on in the next seven days, or how much you've watched. *Streak* counts days in a row. |
| **Your data** | Sign in with Apple, Google or email. Import from TV Time, export your full diary, and delete your account from the app. |

## Design

The iOS app's design is called **the House**: a small cinema with velvet seats that light up as you watch. By day the lights are up; at night they're down.

| | Name | Day | Night | Used for |
|---|---|---|---|---|
| ![](https://img.shields.io/badge/-%20%20%20%20-FFFFFF?style=flat-square) | Ground | `#FFFFFF` | `#22080F` | The canvas |
| ![](https://img.shields.io/badge/-%20%20%20%20-24141A?style=flat-square) | Ink | `#24141A` | `#FFEEE7` | Text |
| ![](https://img.shields.io/badge/-%20%20%20%20-6B1230?style=flat-square) | Velvet | `#6B1230` | `#FFB8A0` | The main button and what's chosen |
| ![](https://img.shields.io/badge/-%20%20%20%20-D8412F?style=flat-square) | Seat red | `#D8412F` | `#FF5C43` | Lit seats: ratings and progress |
| ![](https://img.shields.io/badge/-%20%20%20%20-FFE3D9?style=flat-square) | Tint | `#FFE3D9` | `#571527` | One highlighted card per screen |

Liquid Glass is used only on chrome (tab bar, toolbars, sheets). Posters and content stay solid. Read the full system in [`ios/DESIGN.md`](ios/DESIGN.md).

## How it's built

```
┌──────────────┐   ┌──────────────┐
│  iOS app     │   │  Web app     │
│  SwiftUI     │   │  React 18    │
│  + widgets   │   │  + Tailwind  │
└──────┬───────┘   └──────┬───────┘
       │   JWT over HTTPS │
       └────────┬─────────┘
         ┌──────▼───────┐        ┌────────────┐
         │  API         │───────▶│  TMDB/OMDb │
         │  Express     │ cached │  (server-  │
         │  + Mongoose  │        │   side)    │
         └──────┬───────┘        └────────────┘
         ┌──────▼───────┐
         │  MongoDB     │
         └──────────────┘
```

| Folder | What it is |
|---|---|
| [`ios/`](ios) | Native SwiftUI app for iOS 26, using `@Observable`, async/await, a widget extension and UI tests. The project is generated with XcodeGen. |
| [`main-folder/`](main-folder) | React 18 web client (Create React App + Tailwind), deployed on Vercel. |
| [`backend-server/`](backend-server) | Express + Mongoose API with JWT auth, deployed on Render. Holds all diary, stats and import logic. |

All TMDB calls go through the API, which rate-limits them and caches results in memory and in MongoDB. API keys never ship inside a client.

## Under the hood

A few things that took more than a CRUD route:

- **Watches are events, not flags.** A film watch is a dated *play*. Rewatching adds a play, and duplicate plays are merged (`services/filmWatchService.js`, `filmDedupe.js`). TV rewatches have their own session and episode models, so the first run through a show stays intact.
- **Stats are cached and invalidated on write.** The dashboard is computed once per user and stored in `UserStatsCache`. Every route that changes watch data calls `invalidateUserStats()`. Weeks, streaks and periods are calculated in the user's own time zone (`services/statsCalendar.js`).
- **TMDB goes through the server only.** Clients call `/api/tmdb/*`, an allow-listed proxy. Behind it, `lib/tmdb.js` rate-limits requests, caches them in memory and in MongoDB (`MediaMetaCache`), and uses `singleFlight` so concurrent requests for the same title make one upstream call.
- **Cheap refreshes.** Diary endpoints send weak ETags, and a client that already has the data gets an empty `304`.
- **Hardening.** Per-route rate limits, a middleware that rejects any `$`-prefixed key to block NoSQL operator injection, security headers, and JWTs that are revoked when you change your password. Apple and Google sign-in tokens are verified on the server.
- **Safe imports.** The TV Time importer unzips a GDPR export but writes only the four CSVs it needs (`lib/safeZip.js`), then replays them into the same diary models.
- **Native iOS.** SwiftUI with `@Observable` and async/await, a Keychain-stored session, posters loaded through a downsampled image cache, and WidgetKit widgets that read shared data through an App Group. The Xcode project is generated from `project.yml` with XcodeGen, so there's no hand-edited `.pbxproj`.
- **Tests without a database.** Backend logic tests (stats calendar, rewatches, film plays, stats ranges and more) are plain Node `assert` scripts in `backend-server/scripts/test-*.js`.

## Run it locally

**You'll need:** Node 18+, a MongoDB connection string, and a [TMDB API key](https://www.themoviedb.org/settings/api). For iOS you also need Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
# 1. API (port 5001) and web app (port 3000)
cd backend-server
cp .env.example .env          # fill in MONGODB_URI, JWT_SECRET, TMDB_API_KEY
npm install && (cd ../main-folder && yarn)
npm start

# 2. iOS
cd ios
cp .env.example .env
xcodegen generate && open Marquee.xcodeproj
```

> The API runs on **5001** because macOS reserves port 5000 for AirPlay Receiver.

### Demo data

To try the app with a full diary, seed a demo account: 30 films and six shows, with ratings and notes spread over a year.

```bash
# add DEMO_EMAIL and DEMO_PASSWORD to backend-server/.env, then:
cd backend-server && npm run start:api
node scripts/seed-demo-account.js
```

You can run the seed again safely. To regenerate the screenshots in this README, sign in as that account:

```bash
DEMO=1 API=http://localhost:5001 ios/scripts/shots.sh                    # light
DEMO=1 API=http://localhost:5001 APPEARANCE=dark ios/scripts/shots.sh    # dark
```

### Tests

```bash
cd main-folder && yarn test                       # web
node backend-server/scripts/test-stats-calendar.js # API logic (plain Node asserts, no DB)
node backend-server/scripts/test-tv-rewatch.js
```

iOS unit and UI tests are in `ios/MarqueeTests` and `ios/MarqueeUITests`.

## Contributing

Issues and pull requests are welcome. A few house rules:

- Write commit messages as short imperative sentences, e.g. *"Count TV rewatches toward estimated watch time."*
- JS style: `if (`, spaces around `=`, and the opening brace on the same line (`function demo() {`).
- Any route that changes watch data must call `invalidateUserStats(userId)`.
- Read [`ios/DESIGN.md`](ios/DESIGN.md) before any UI work, and don't add a second accent colour.

## Credits

Film and TV data and images come from [TMDB](https://www.themoviedb.org/). Marquee uses the TMDB API but is not endorsed or certified by TMDB. Scores come from [OMDb](https://www.omdbapi.com/). Screenshots show a demo account.
