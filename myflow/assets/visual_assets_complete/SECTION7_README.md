# MyFlow Visual Assets V15.1 — Section 7 completed

This package keeps sections 1–6 from the V15 ZIP and adds Section 7 for all four N8 characters.

## Section 7 — 4 characters × 10 system states = 40 images

Characters: cat, dog, male, female.
States: task_done, new_event, no_data, processing, success, retry_error, group_connected, offline, take_a_break, ready.

- `assets/myflow/stickers/n8/<character>/<character>_<state>.png`: 512×512 PNG with background **approximately** removed from the generated sheet.
- `assets/myflow/stickers/n8/<character>/<character>_<state>_card.png`: 512×512 full-color tile, preserving the source artwork with its pastel background.
- `assets/myflow/stickers/section7_full_40_original.png`: source image (four rows of stickers).
- `SECTION7_40_STICKERS_PREVIEW.png`: visual check on a checkerboard.
- `section7_40_manifest.json`: all 40 mappings.

The old 10 generic cat sticker filenames remain at `assets/myflow/stickers/` for backward compatibility.

## Flutter example
```dart
final path = 'assets/myflow/stickers/n8/$character/${character}_${state}.png';
Image.asset(path, height: 96, fit: BoxFit.contain);
```
Register `assets/myflow/stickers/` (including nested folders if your Flutter version/settings require them) in `pubspec.yaml`.

## Quality and honest limitations
The 40 images are cropped from one AI-generated poster at relatively small source size, then upscaled; these are prototype-ready **not independent high-resolution originals**. The 512px 'transparent' images were cut out automatically and may have edge artifacts; use card versions for cleaner appearance if needed and regenerate per-state high-res artwork before final production. Some group-connected illustrations contain a second character by design. The main N8 40 emotion poses are stored separately under `mascot/n8/`.
