# Vedika widgets for SwiftUI

Nine ready-made astrology widgets for iPhone, iPad, Mac and Apple Watch: horoscope, panchang, choghadiya, Rahu
Kaal, moon phase, numerology, tarot, birth chart and compatibility. They take your colours and font, have a light
and a dark theme, and need no key to try.

Version 0.1.1. iOS 15, macOS 12, watchOS 8 or newer. No other packages are pulled in.

## Start in five minutes

**1. Add the package.** In Xcode choose File > Add Package Dependencies and paste
`https://github.com/vedika-io/vedika-widgets-swift.git`. Or in `Package.swift`:

```swift
.package(url: "https://github.com/vedika-io/vedika-widgets-swift.git", from: "0.1.1")
```

and add `.product(name: "VedikaWidgets", package: "vedika-widgets-swift")` to your target. It is not on CocoaPods.

**2. Paste this view** into your app and show it. It uses the free sandbox, which returns demo readings and allows
10 calls a minute, 50 an hour and 100 a day. Past a limit a widget shows an error until the limit resets.

```swift
import SwiftUI
import VedikaWidgets

struct ReadingsView: View {
    // Your colours. Change this and every widget recolours; nothing is fetched again.
    @State private var theme = VedikaTheme(seed: "#0d9488", mode: "light", skin: "minimal")

    // The free sandbox: demo readings, no key.
    private let provider = VedikaDataProvider()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Lets the person using your app pick an accent, and light or dark.
                VedikaThemePicker(theme: $theme)
                VedikaWidget(type: "moon-phase", theme: theme.map, provider: provider)
                VedikaWidget(
                    type: "birth-chart",
                    input: ["datetime": "1990-05-15T10:30:00", "latitude": 19.076, "longitude": 72.8777, "timezone": "+05:30"],
                    theme: theme.map,
                    provider: provider
                )
            }
            .padding()
        }
    }
}
```

To see all nine at once, show `VedikaGallery()`. It sends ten sandbox calls, so open it once a minute at most.

## The widgets

| `type` | Shows | What it needs |
|---|---|---|
| `daily-horoscope` | The day's horoscope | `params`: `sign` (one of the twelve English names, `aries` if left out) |
| `panchang` | The day's panchang | Nothing. Optional place |
| `choghadiya` | Good and bad times of the day | Nothing. Optional place |
| `rahu-kaal` | Today's Rahu Kaal | Nothing. Optional place |
| `moon-phase` | The Moon's phase | Nothing |
| `numerology` | Life path number | `birthDate` |
| `tarot-draw` | Three tarot cards | Nothing. Optional `question` |
| `birth-chart` | The birth chart | Birth details |
| `compatibility` | Match score | `male` and `female`, each with birth details |

Everything except `sign` goes in `input`.

- **Birth details** are `datetime`, `latitude`, `longitude` and `timezone`, as in the example above. You can
  leave `timezone` out only when `datetime` carries its own offset, such as `1990-05-15T10:30:00+05:30`.
- **A place** is `latitude`, `longitude` and `timezone`. Without one the reading is for New Delhi.
- If something required is missing, the widget says so and sends no request.

There are three views:

- `VedikaWidget` draws the full design: chart, score ring, cards and time bands.
- `CustomerWidget` is a compact text panel that follows your app's font. See [White-label](#white-label).
- `VedikaWatchWidget` is a small tile for the watch. It takes `rahu-kaal` and `moon-phase`. It is a view for your
  own watch app; there is no ready-made complication.

## Your colours, light and dark

Everything is on `VedikaTheme`. Only `seed` is worth setting on day one.

| Property | Meaning |
|---|---|
| `seed` | Your accent colour, `"#rrggbb"` |
| `mode` | `"light"` or `"dark"` |
| `neutral` | The colour that tints backgrounds and borders |
| `radius` | Corner radius, a whole number |
| `density` | `"compact"` for tighter spacing in `CustomerWidget` |
| `skin` | `"gond"` (decorated) or `"minimal"` |
| `fontFamily` | A font your app registers. Used by `CustomerWidget` and `VedikaThemePicker` |
| `overrides` | Exact colours for single roles, such as `["surface": "#ffffff"]` |

Text colours are adjusted so they stay readable on your accent. Colours you set in `overrides` are used as they
are, so check those yourself.

- **Let your users choose:** show `VedikaThemePicker(theme: $theme)` as above. It changes the accent, the mode and
  the skin and keeps your other settings.
- **Follow the phone:** set `theme.mode` from `@Environment(\.colorScheme)`.

## White-label

The widgets draw no Vedika logo, link or "powered by" line. `CustomerWidget` also keeps the word Vedika out of
every loading and error message (`VedikaWidget` names it when a call fails):

```swift
struct MoonView: View {
    let theme: VedikaTheme
    private let provider = VedikaDataProvider()
    private let request = try! CustomerWidgetRequest(type: "moon-phase")

    var body: some View {
        CustomerWidget(request: request, theme: theme) { endpoint, input in
            try await provider.fetch(endpoint, params: input)
        }
    }
}
```

`CustomerWidgetRequest` throws when the type is unknown or a required input is missing. Removing attribution needs a
paid plan; see [LICENSE](LICENSE).

## Go live: keep the key on your server

Anyone who installs an app can read what is inside it, so your Vedika key must stay on your server. The app
calls your server, and your server adds the key. The kit helps: a key that starts with `vk_live_` or `vk_ent_`
is refused before any request is sent.

An app you ship needs a Vedika plan; trying the widgets on the free sandbox does not ([LICENSE](LICENSE)).

**1. On your server**, forward the widgets' calls:

```js
// server.mjs, Node 18 or newer. Run: VEDIKA_API_KEY=... node server.mjs
import { createServer } from 'node:http';

// The nine readings the widgets ask for, and nothing else.
const ALLOWED = [
  /^GET \/v2\/astrology\/horoscope\/[a-z]+$/,
  /^GET \/v2\/astrology\/(panchang\/today|choghadiya|rahu-kaal)$/,
  /^GET \/v2\/daily\/moon-phase$/,
  /^POST \/v2\/astrology\/(numerology\/life-path|birth-chart|ashtakoot-match)$/,
  /^POST \/v2\/tarot\/draw\/three-card$/,
];

// Replace this with your app's own session check. Until you do, every call is refused.
const isSignedIn = (request) => false;

createServer(async (request, response) => {
  const send = (status, body) =>
    response.writeHead(status, { 'Content-Type': 'application/json' }).end(body);
  try {
    if (!isSignedIn(request)) return send(401, '{"error":"Sign in first"}');
    const url = new URL(request.url, 'http://localhost');
    const path = url.pathname.replace(/^\/widgets/, '');
    if (!ALLOWED.some((rule) => rule.test(`${request.method} ${path}`))) return send(404, '{"error":"Not found"}');
    let body = '';
    for await (const chunk of request) {
      body += chunk;
      if (body.length > 10_000) return send(413, '{"error":"Too large"}');
    }
    const reply = await fetch(`https://api.vedika.io${path}${url.search}`, {
      method: request.method,
      headers: { Authorization: `Bearer ${process.env.VEDIKA_API_KEY}`, 'Content-Type': 'application/json' },
      body: request.method === 'POST' ? body : undefined,
    });
    send(reply.status, await reply.text());
  } catch {
    send(502, '{"error":"Try again"}');
  }
}).listen(8787);
```

Put it behind `https`, and limit how often one person can call it: every call is billed to your account. You
get a key at [vedika.io/pricing](https://vedika.io/pricing).

**2. In the app**, point the provider at your server and send your own user's session:

```swift
let provider = VedikaDataProvider(
    mode: "prod",
    apiKey: sessionToken, // your app's own session, never a Vedika key
    baseURL: "https://your-server.example/widgets"
)
```

The session token goes to your server in the `Authorization` header, and only over `https`. Add `lang: "hi"` for
readings in Hindi. Do not put a Vedika key in `Info.plist`, an `.xcconfig` file or an asset: they all ship inside
the app.

## Run the example

On a Mac with Xcode 15 or newer:

```sh
git clone --branch v0.1.1 https://github.com/vedika-io/vedika-widgets-swift.git
cd vedika-widgets-swift/Demo
swift run customer-widget-demo
```

For the iPhone simulator, `Demo/project.yml` makes an Xcode project with
[XcodeGen](https://github.com/yonaskolb/XcodeGen): run `xcodegen generate` in `Demo` and open
`CustomerWidgetDemo.xcodeproj`.

## Help

Questions and bugs: [vedika-community](https://github.com/vedika-io/vedika-community/issues). API documentation:
[vedika.io/docs](https://vedika.io/docs). Changes: [CHANGELOG.md](CHANGELOG.md). Licence: [LICENSE](LICENSE).
