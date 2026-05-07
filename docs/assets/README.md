# Visual Assets

Guide for contributing visual assets to `llm-coding-arena`.

## Structure

```
docs/assets/
├── banner.png               (1983×793 — hero image, light theme)
├── banner-dark.png          (1983×793 — dark theme variant)
├── flow-overview.png        (1536×1024 — benchmark + audit pipeline)
├── architecture.png         (1536×1024 — two-half decoupled architecture)
├── getting-started-flow.png (1536×1024 — onboarding decision tree)
├── demo.png                 (1536×1024 — run, audit, verify, report demo)
└── screenshots/
    ├── feature-main.png        (1586×992 — quality_report.md sample)
    └── feature-secondary.png   (1536×1024 — audit.json viewer)
```

The original programmatic placeholders have been replaced with production documentation artwork. See [`image-generation-prompts.md`](image-generation-prompts.md) for the documentation map and future asset briefs.

## Specifications

| Type | Dimensions | Format | Max size |
|------|-----------|---------|----------|
| Banner (light + dark) | 1983×793 | PNG | 500 KB |
| Diagram | 1536×1024 | PNG | 300 KB |
| Screenshot | 1536×1024 preferred | PNG | 2 MB |
| Demo | 1536×1024 | GIF preferred, PNG fallback | 2 MB |

## Recommended tools

- **Diagrams**: [Excalidraw](https://excalidraw.com/), [draw.io](https://app.diagrams.net/), [Mermaid](https://mermaid.live/) (preferred fallback because we already use Mermaid in `<details>` blocks)
- **Screenshots**: [Carbon](https://carbon.now.sh/) for code, [Ray.so](https://ray.so/) for code, real captures for app UI
- **Banner**: [Figma](https://figma.com/), [Canva](https://canva.com/), [Adobe Express](https://www.adobe.com/express/)
- **GIF**: [Kap](https://getkap.co/) (macOS), [ScreenToGif](https://www.screentogif.com/) (Windows), [peek](https://github.com/phw/peek) (Linux)

## Accessibility

- Every `<img>` reference in the README and docs MUST have descriptive `alt` text.
- Avoid embedding informational text inside images; if you must, also include a `<details>` Mermaid fallback for screen readers.
- Consider contrast for both dark and light modes — the banner has two variants for this reason.

## Naming convention

- kebab-case, descriptive: `feature-authentication-flow.png`
- Never: `image1.png`, `screenshot.png`, `untitled.png`, `tmp.png`

## Updating assets

The first placeholder set was generated with Python + Pillow. Current files are production documentation images; replace them only with equal or better artwork:

```python
from PIL import Image, ImageDraw, ImageFont
img = Image.new("RGB", (1983, 793), "#1a1a2e")
# ... adapt as needed for future generated documentation artwork
img.save("docs/assets/banner.png", "PNG", optimize=True)
```

If you replace an asset, please:

1. Match the exact dimensions (the README assumes them).
2. Optimize the PNG (`pngquant` or `oxipng`) before committing.
3. Update this README if dimensions, file names, or usage locations change.

## License of contributed assets

By contributing visual assets, you license them under MIT (same as the rest of the repo). Don't contribute assets you can't license that way (e.g. screenshots that include third-party copyrighted UI without permission).
