# Bike component icon redesign

`gallery.html` compares the shipped `BikeIcons` font (v1.9) with 15 candidate sets.
Open it in a browser; picks are saved in that browser and can be copied as text.

A candidate is a drawing family (what is drawn) combined with a rendering (how it is drawn).
Each family draws the 30 parts on a 24 px grid, and each part is tagged as a body, line, dot, key part, context or detail.

- `src/classic.mjs`: Classic, the viewpoints of v1.9 redrawn with even strokes.
- `src/icons.mjs`: Profile, with one recognition cue per part. Also holds the shared shape helpers.
- `src/bold.mjs`: Bold, solid-first pictograms, with a different idea where one reads faster.
- `src/persp.mjs`: 3/4, parts in perspective.
- `src/v19.mjs`: the original v1.9 caliper and shifter outlines, scaled onto the grid.
- `src/affine.mjs`: projects path data so turned discs keep an even stroke.
- `src/render.mjs`: the families and the renderings (stroke weight, fill, corners, tint, ghosted context, tile).
- `src/gallery.mjs`, `gallery.css`, `gallery.client.js`: the page.

Rebuild from the repo root:

```bash
FONT=assets/fonts/BikeIcons.ttf DART=lib/icons/bike_icons.dart node docs/research/bike-icons/src/gallery.mjs docs/research/bike-icons/gallery.html
```

A chosen set still has to be flattened before it can replace `BikeIcons.ttf`: strokes, masks and knock-outs must become plain filled outlines.
Sets tagged "2 glyph layers" (duotone, shaded, context, tile) are not single-colour, so they need two stacked glyphs or SVG assets instead of one font glyph.
The code points in `lib/icons/bike_icons.dart` can stay the same.
