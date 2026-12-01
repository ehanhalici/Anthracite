# Noto Emoji (monochrome)

Unmodified variable TrueType font (glyf + gvar), name table version 2.001.

- Upstream: https://github.com/googlefonts/noto-emoji (monochrome Noto Emoji)
- Copyright (name table): Copyright 2013, 2022 Google Inc. All Rights Reserved.
- License: SIL Open Font License 1.1; see OFL.txt and the embedded font metadata.
- SHA-256: `bdc0f78a19e5e722ace494ca7e582e75d4c77c5be3cd6352e2251fea144f32ea`.
- Imported unchanged from the Nix package noto-fonts-monochrome-emoji 3.000.

Emoji fallback face: tried after the primary, Arabic and symbol faces, for emoji
code points none of them cover (😀 U+1F600, 🚀 U+1F680, ✅ U+2705). The outlines are
monochrome, drawn in the text colour. Only the default instance is used: the `gvar`
variations are ignored. Glyphs keep their own advance (wider than a monospace cell).
The face's GSUB `ccmp` is applied: a skin tone modifier or a ZWJ sequence becomes one glyph.
Its glyph-deleting Multiple lookup is kept inert (see `docs/yazi_tipi_glif_motoru.md`).
`ANTHRACITE_EMOJI_FONT` selects an alternate font file or `embedded:` reference.
