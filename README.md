# Butterflies 3D

Three-dimensional butterflies with detailed procedural textures, gentle wing flaps, precise flower perching, free flight, and pollination.

## Features
- Three natural species (`monarch`, `morpho`, and `swallowtail`) painted at runtime via `core.encode_png` and `core.encode_base64`.
- Adaptive flower perching using each flower's `selection_box` and `visual_scale`.
- Short-term flower memory, ground-relative exploratory flights, individual flower claiming, and 3D obstacle avoidance.
- Gentle pollination, natural pollen clearing during flight, species-diverse spawning, and distance despawning.
- Optional compatibility with existing net items (`fireflies:bug_net` and `mobs:net`) and `flowerbeds` (rare cross-species pollination on adjacent `flowerbeds` blocks without overriding native cloning).

## License
MIT (code and procedurally generated textures).

## AI Disclosure
Code structure and procedural texture generation were developed with AI assistance (Google Gemini) and reviewed, tested, and refined in Luanti by 1K0sm0s1.