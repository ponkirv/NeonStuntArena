# Neon Stunt Arena

A macOS stunt-car game: drive a low-poly coupe around a neon arena, boost off ramps, fly through glowing rings, and land flips for points.

![The white wedge coupe in the neon arena](docs/media/hero.jpg)

![Mid-air backflip](docs/media/air.jpg)

![Scored backflip landing with the combo multiplier](docs/media/hud.jpg)

[Demo clip (MP4, 26 s, 8.6 MB)](docs/media/demo.mp4)

## Features

- Driving on a grid floor with ramps, 6 rings, and invisible walls that respawn the car when it goes out of bounds.
- Boost on Space, with a meter that drains while held and refills when released.
- Air control for frontflips, backflips, and barrel rolls. Without boost, air pitch and roll torque is reduced. Reaction-control gas jets fire while the car rotates in the air under boost.
- Scoring for airtime, flips, and rolls, multiplied by a combo that grows with each scoring landing and breaks on a crash.
- Four objectives: hit 60 mph, land a backflip, collect all 6 rings, and stay airborne for 2 seconds.
- Chase and hood cameras, a pause menu, and an upright reset.

## Tech

- Swift 6 with strict concurrency checking (`complete`).
- SwiftUI for the app shell and HUD, RealityKit for the 3D scene and physics.
- `StuntCore`, a pure Swift package with the driving, scoring, trick, combo, objective, and boost rules. It imports no Apple frameworks, and its tests use Swift Testing.
- The Xcode project is generated with XcodeGen from `project.yml`.

## Requirements

- macOS 27
- Xcode 27 (Swift 6 language mode, macOS 27 SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

Signing is set to "Sign to Run Locally" (ad-hoc, no development team), so no Apple Developer account is needed to build and run.

## Build and run

```bash
./verify.sh
open NeonStuntArena.xcodeproj
```

`verify.sh` regenerates the Xcode project, builds the app, and runs the `StuntCore` tests.

In Xcode, choose the NeonStuntArena scheme and press Run. Click the window once if the keyboard does not respond.

To regenerate the project without building:

```bash
xcodegen generate
```

## Tests

`StuntCore` has 58 Swift Testing tests. Run them with `./verify.sh`, or directly:

```bash
swift test --package-path Packages/StuntCore
```

## Controls

| Key | On the ground | In the air |
| --- | --- | --- |
| W / Up | Throttle | Nose down (frontflip) |
| S / Down | Brake and reverse | Nose up (backflip) |
| A / Left | Steer left | Roll left |
| D / Right | Steer right | Roll right |
| Space | Boost | Boost |
| R | Set the car upright | Cancels the current trick |
| C | Switch between chase and hood cameras | Same |
| Esc | Pause | Pause |

## Project layout

```
project.yml              XcodeGen project definition
verify.sh                regenerate, build the app, test StuntCore
App/                     SwiftUI shell, HUD, and RealityKit scene
Packages/StuntCore/      rules package and Swift Testing tests
docs/media/              screenshots and demo clip
```

## Credits

Inspired by Aymeric Rabot's browser game [Roadster Stunt Arena](https://ragingbot.app/roadster). The arena and car are original designs.

## License

[MIT](LICENSE)
