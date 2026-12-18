# Spectrum brand

Spectrum's complete brand, laid out like the other 40 for 40 brand folders (Day 34's Wrapsody and Pundora): `brand.json` for people and coding agents, the PDF, the logo, the sample screens and `tokens.css`. It writes down the Black Tie look that's already in the app (`apps/mobile/lib/ui/theme.dart`, `bezel.dart`) and on the landing page (`workers/api/landing/spectrum/`), so it isn't a new direction.

- `brand.json`: every rule. Change this one.
- `spectrum-brand-guidelines.pdf`: the same rules as a 10 page deck.
- `tokens.css`: colours, type, spacing and radii for the web.
- `logo/`: the ring mark and the wordmark, as SVG.
- `samples/`: the seven app screens, drawn by the landing page's own `phone.js`.
- `build.py`: rebuilds the PDF, tokens, logo and samples from `brand.json`, and checks the contrast ratios.

```bash
python3 brand/build.py
```

It needs Google Chrome and nothing else, since the fonts come from `apps/mobile/assets/fonts`. Set `CHROME` if Chrome isn't in the usual macOS place. When the look changes in the app or on the landing page, change `brand.json` to match and rebuild.
