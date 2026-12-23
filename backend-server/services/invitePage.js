/** The small page an invite link opens: one button into the app, and the code to type instead. */
function invitePage(code) {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta name="robots" content="noindex" />
  <meta property="og:title" content="There's a seat saved for you" />
  <meta property="og:description" content="Watch together on Marquee." />
  <title>There's a seat saved for you</title>
  <style>
    :root { color-scheme: light dark; --room: #FFB8A0; --ink: #3D0A1B; --mute: #5E2632; --fill: #6B1230; --on: #FFFFFF; --seat: #D8412F; --off: #F0A590; }
    @media (prefers-color-scheme: dark) { :root { --room: #571527; --ink: #FFEEE7; --mute: #E3BDB8; --fill: #FFB8A0; --on: #3D0A1B; --seat: #FF5C43; --off: #6A2A3C; } }
    * { box-sizing: border-box; }
    body { margin: 0; min-height: 100vh; min-height: 100dvh; display: grid; place-content: center; justify-items: center; padding: 32px 20px; background: var(--room); color: var(--ink); font: 500 17px/1.4 ui-rounded, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; text-align: center; }
    .seats { display: flex; gap: 14px; }
    .seats i { width: 87px; height: 99px; border-radius: 39px; background: var(--seat); }
    .seats i + i { background: var(--off); }
    h1 { max-width: 12em; margin: 32px 0 8px; font-size: 32px; line-height: 1.1; letter-spacing: -.02em; font-weight: 800; text-wrap: balance; }
    p { max-width: 21em; margin: 0; color: var(--mute); text-wrap: balance; }
    a { display: block; width: min(100%, 320px); margin: 28px 0; padding: 16px 22px; border-radius: 99px; background: var(--fill); color: var(--on); font-weight: 700; text-decoration: none; }
    a:focus-visible { outline: 3px solid var(--ink); outline-offset: 3px; }
    b { display: block; margin-top: 6px; font-size: 32px; letter-spacing: .08em; color: var(--ink); }
  </style>
</head>
<body>
  <div class="seats" aria-hidden="true"><i></i><i></i></div>
  <h1>There's a seat saved for you</h1>
  <p>Someone wants to watch with you on Marquee.</p>
  <a href="marquee://with/${code}">Open Marquee</a>
  <p>Or open You in the app, choose Watch with someone, and type this code. <b>${code.slice(0, 3)} ${code.slice(3)}</b></p>
</body>
</html>`;
}

module.exports = { invitePage };
