# IBM Plex Mono (Regular, SemiBold, Light, Light Italic)

Unmodified static TrueType fonts, version 2.3 (name table "Version 2.3", head revision 2.003).

- Upstream: Google Fonts, IBM Plex Mono (https://fonts.google.com/specimen/IBM+Plex+Mono;
  sources at https://github.com/IBM/plex)
- Copyright: 2017 IBM Corp.
- License: SIL Open Font License 1.1; see OFL.txt and the embedded font metadata.
- SHA-256:
  - `IBMPlexMono-Regular.ttf`: `04d49f898dcf5fe097490c7f7bb9c95e876e8b26a394fa10d13773fc6576d17e`
  - `IBMPlexMono-SemiBold.ttf`: `7265d84f609cc7b5e5d794d4320382cfa5604b93ff16c4092dbe05c9384a7cec`
  - `IBMPlexMono-Light.ttf`: `525190ca36bd69fd1f4afc1055233b8c4fbb4d6dd565d0e0aa25ee953ead9030`
  - `IBMPlexMono-LightItalic.ttf`: `aa1077258447cd1748e9c9c4915516cf68bebf4cc62e47dabfaa43b338faf3e9`

The one face of the editor and the interface, built into the executable
(`cmake/EmbeddedFonts.cmake`, referenced as `embedded:<file name without extension>`).
Regular (weight 400) is the primary face: every run is shaped and laid out with it.
The other three are its style faces, read only when a glyph is drawn: SemiBold (600)
for strong text, Light Italic (300) for emphasis, Light (300) for Markdown marks and
struck-through text. The four files share the same cmap, glyph ids, hhea metrics
(ascender 1025, descender -275, line gap 0, 1000 units per em) and an advance of 600
on every spacing glyph, so a glyph id shaped with Regular is drawn from a style face
as is, and the monospace cell never changes.
