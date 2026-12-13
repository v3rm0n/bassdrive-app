# Shortwave app icon

The icon uses the five slanted bars from the Bassdrive wordmark. Its gradient
runs from pale yellow through signal yellow to sunset orange on charcoal.

Edit `tool/app_icon/render_icon.swift`, then regenerate the assets on macOS
with Swift, Ruby and Flutter installed.

```bash
tool/app_icon/generate.sh
```

The square icon supplies iOS, Android, Linux, MSIX and media artwork. Android
also uses the transparent foreground for adaptive icons, themed icons and
startup. The generator draws the iOS launch mark, web icons, Windows ICO
and macOS icons separately to preserve their margins and masks.
