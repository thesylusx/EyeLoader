# App icon

Upload your icon to this folder with the exact name:

    AppIcon/icon.png

Rules:
- PNG, square, 1024 x 1024 px recommended (other square sizes are scaled to 1024).
- Use a full-bleed design without transparency (transparent areas become black). iOS rounds the corners itself.

The build workflow converts it into `EyeLoader/Assets.xcassets/AppIcon.appiconset/icon-1024.png` (alpha removed)
before building, so nothing else has to be edited. Replace `icon.png` and run the build again to change the icon.
