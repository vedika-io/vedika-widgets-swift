# Changelog

## 0.1.3

- Choghadiya times are those of the place, as on the other cards. They were shown in the viewer's own time zone.
- The Panchang card is dated by the day its answer is for. From midnight to 05:30 in India it showed the day before,
  beside the right weekday.
- A `vk_admin_` value is refused in `apiKey` too, and so is a secret key written after other text, such as
  `Bearer vk_live_...`.

## 0.1.2

- The kit code is now MIT licensed.

## 0.1.1

First public release.

- Nine widgets, drawn in full (`VedikaWidget`) or as compact text panels in your app's font (`CustomerWidget`),
  and a watch tile for Rahu Kaal and moon phase (`VedikaWatchWidget`).
- One `VedikaTheme` for accent, light and dark, radius, spacing and font, and a picker your users can change it with.
- **Birth details need a time zone.** Birth chart and compatibility ask for a date-time, a latitude, a longitude and a
  time zone. The time zone can be left out when the date-time carries its own offset, for example
  `1990-05-15T10:30:00+05:30`. When something is missing the widget names it and sends no request.
- **Readings for now.** Panchang, choghadiya and Rahu Kaal given a place but no date-time send the current time.
- **Errors.** Any status outside 200 to 299 throws `VedikaError.http(status)`. A request that cannot be sent, or an
  answer that cannot be read, throws `VedikaRequestError`. The answer's text is never shown.
- **Keys.** A value starting with `vk_live_` or `vk_ent_` is refused in `apiKey` before any request. Any other token is
  sent only to an `https` address, a relative path, or `localhost` while you develop.
