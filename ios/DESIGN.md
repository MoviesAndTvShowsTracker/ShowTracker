# Marquee for iPhone: the House

The short, working version.
Native SwiftUI, iOS 26 and later. The web app has its own look.

**The idea:** a small cinema with velvet seats. Your seats light up as you watch. By day the lights are up; at night they are down.

## Colour (`MarqueeTheme`)

| Token | Day | Night | Use |
|---|---|---|---|
| `ground` | `#FFFFFF` | `#22080F` | Screen background |
| `soft` | `#F7EFF0` | `#3B1320` | Controls, grouped rows |
| `line` | `#F0E5E7` | `#451A28` | Hairlines only |
| `ink` | `#24141A` | `#FFEEE7` | Text |
| `muted` | `#66525A` | `#D3AAA9` | Secondary text |
| `fill` / `onFill` | `#6B1230` / `#FFFFFF` | `#FFB8A0` / `#3D0A1B` | Main button, selected control |
| `seat` | `#D8412F` | `#FF5C43` | Lit seats, progress, the dial. **Shapes only, never text** |
| `seatOff` | `#F5DFDC` | `#54202E` | Unlit seats, empty progress |
| `tint` | `#FFE3D9` | `#571527` | One highlighted card per screen |

**Rooms.** You opens on `.stage(scheme)`: apricot by day, velvet by night. The top of Stats, the end of the watchlist and
the last line of Stats use `.velvet` at any hour. A room is a whole section, edge to edge, with its own ink. Never a card.

First-day screens use `RoomColours`: apricot by day, velvet by night. No second accent, decorative gradients, glows or tinted posters.

## Type (`.houseText(role)`, Figtree)

`display` 46, `title` 32, `heading` 23, `section` 19, `row` 17, `body` 17, `caption` 15, `small` 13. Nothing smaller.
Every role follows the phone's text size and Bold Text. At accessibility sizes, rows stack instead of cutting words off.
Dates in words use `.house`, not `.dateTime`, so they agree with the rest on any phone's calendar.
Numbers that change in place use `.monospacedDigit()`. System fonts are for SF Symbols only.

## Shape

- Side margins 20. Steps 4, 8, 12, 16, 24, 32. Sections 32 apart. Text columns stop at 620.
- Corners: posters 7, 10 or 14; cards 26; sheets 34; controls are full pills. Touch targets at least 44 × 44.
- Shadows only on things that float: tab bar, undo bar, menus.
- **Glass on chrome only:** tab bar, floating buttons, menus, sheet backgrounds. Never on posters, rows or whole screens.

## Motion (`MarqueeMotion`)

| Token | For |
|---|---|
| `press` | Touch-down |
| `seat` | A seat lights, a check lands. The only one that bounces |
| `settle` | Sheets, image swaps, bars, menus |
| `glide` | Library tiles changing places |
| `lights` | Light spreading across the auditorium |
| `reduced` | What movement becomes under Reduce Motion |

The new state is saved and tappable before the animation starts. Everything can be interrupted. Nothing loops, and nothing
moves that the person didn't cause, except launch and the import.

**Things you push.** `Glide` holds one moving number: it follows the finger, keeps the speed you let go with, and can be
caught mid-flight. The favourites and their colour ribbon use it. `SidewaysPan` is the only sideways drag:
it waits until the finger has clearly gone sideways, so the page still scrolls. Don't write another.

## Pictures made of numbers

- One seat is one night or one month. Brighter means longer. The same seats move when you sort them; they never fade out and back.
- The heading says the finding ("40 hours ahead of last year"), the picture proves it, and touching it changes the heading.
- Draw many seats in one `Canvas`, never as hundreds of views. Give VoiceOver one adjustable element.
- A section with too little behind it isn't shown. A day over 18 hours or 30 logs is an import: it counts in totals, never as a record.

## Two people

- Two seats, `SeatPair`. Red is always whoever holds the phone; `fill` is the person they watch with. Both lit: they close up into one.
- A seat lit alone means that person is ahead. Never a face, a score or a percentage.
- Say who's where in words too ("Sam is 2 ahead"), and name the person, never "partner" or "friend".
- One press can write in two diaries, so the button says "We". When it isn't clear who watched, ask "Was Sam there?".
- Nothing crosses over without both saying yes. Their rating shows only after you've watched the episode. Never when they watched, and never their notes.
- Logging for both needs a signal: it's never queued. "Just me" always works.
- In a season for two, your seats are above theirs. Slide along it to ask about one episode.

## Touch (`Haptics`)

`tick` a step, `seat` a pick or a list, `thud` something enters the diary, `ripple` a season finished, `fullHouse` an import
finished, `error` a failure. On the same frame as the change.

## States

- **First load:** `SkeletonBlock` in the shape of what's coming. **Later loads:** the saved copy at once, refreshed quietly.
- **Slow server:** `SlowServerLine`. **Old copy:** `StaleLine`. **Nothing to show:** `EmptyState` with one way forward.
- **Couldn't load:** `ErrorStateView`, or `InlineErrorBanner` when there's something to keep on screen.
- **No signal:** logs, favourites, watchlist and ratings go to `Outbox` and are sent later. Say so once.

## Words

Short, warm, plain. Sentence case. No exclamation marks, no capital-letter labels, no facts strung together with dots.
"Paused. Find it in Library.", not "Status updated".

## Pictures people share (`Features/Share`)

A small cinema, 1080 by 1920: the still is the screen, with a curved bottom edge, and the lit seats under it are the rating or the
episodes. Your nights use the seats from Stats; favourites use the fan. Logo and name at the bottom left, nothing else.
Night, Day, or on the person's own photo, which gets a dark wash so words read over anything. That is the only gradient.
Words are in the first person ("My 2026"). Never notes. A partner's name only when the switch is on, and it starts on only when
they've seen everything in the picture.

## Never ship

- A greeting headline, a wall of number tiles, a card inside a card
- A seat used as an ornament
- Popcorn, clapperboards, film reels, film grain, confetti
- Raw `AsyncImage`: use `CachedAsyncImage`

**Last check on each screen:** hide the logo. If it could belong to another tracker, it isn't finished.
