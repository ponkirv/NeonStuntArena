# Neon Stunt Arena

A small macOS stunt-driving game. You drive a low-poly coupe around a dark arena, boost off the ramps, fly through glowing rings, and land flips for points.

It is a personal project for Irving, inspired by Aymeric Rabot's browser game [Roadster Stunt Arena](https://ragingbot.app/roadster). The arena is original geometry. There is no Tesla branding, and none of that game's assets.

## Requirements

- macOS 26
- Xcode 26, which includes the Swift 6 language mode and the current macOS SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

Signing is **Sign to Run Locally** (automatic, ad-hoc identity `-`, no development team). The project does not commit a team ID. `verify.sh` passes `CODE_SIGNING_ALLOWED=NO` so the command-line build does not need a certificate.

## Run

```bash
./verify.sh
open NeonStuntArena.xcodeproj
```

In Xcode, choose the NeonStuntArena scheme and press Run. Click the window once if the keyboard does not respond.

To regenerate the project without building:

```bash
xcodegen generate
```

The rules package can be tested without Xcode, including on Linux:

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
| R | Set the car upright, keeping its heading | Cancels the current trick |
| C | Cycle chase and hood cameras | Same |
| Esc | Pause | Pause |

The pause menu can resume or restart. Restart clears the score, combo, rings, and objectives. R does not.

Forward is the car's local −Z axis, which is also the direction a RealityKit camera looks.

## Scoring

Points are awarded only on a clean landing (the car's up axis is within about 60° of vertical). Tricks are counted in 180° steps, with 25° of slack, from the rotation accumulated during the flight. A 360° flip is `180 × 2`. Landing on the roof is a crash: no points, and the combo returns to ×1. Landing on the side scores nothing and leaves the combo alone.

| Event | Points, before the combo |
| --- | --- |
| Airtime | 1,000 per second, after 0.25 s |
| Backflip or frontflip | 1,500 per 180° |
| Barrel roll | 1,200 per 180° |

The combo starts at ×1 and increases by one after each scoring landing, up to ×10. The banner shows the multiplier that was just applied. A one-second 360° backflip on a fresh combo is 4,000 points (`1,000 + 1,500 × 2`).

Yaw does not count. One physics sample only contributes the short way around (at most 180°), so a single glitched frame cannot invent a 360°.

## Objectives

- Hit 60 mph
- Land a backflip (a clean landing that includes at least one 180° of nose-up rotation; a 360° is the usual way, because 180° ends on the roof)
- Collect all 6 rings by driving through the hoop
- Stay airborne for 2 seconds (this completes in the air, even if the landing is a crash)

## Boost

Space drains the meter at 0.34 per second (about three seconds from full). It refills at 0.12 per second only while Space is released. Holding boost on an empty meter does not refill it. On the ground, boost multiplies engine force by 1.75. In the air it also pushes forward.

## Layout

```
project.yml              XcodeGen project
verify.sh                regenerate, build the app, test the package
App/                     SwiftUI shell and RealityKit scene
Packages/StuntCore/      scoring, tricks, combo, objectives, boost, arena data
```

`StuntCore` imports no Apple frameworks. The app reads a physics sample each frame, calls `GameSession.advance`, and applies the forces it returns.

## Scope

Version 1 is one arena, one car, chase and hood cameras, four objectives, and the scoring rules above. It does not include a track editor, replays, multiplayer, or the loop obstacles from the reference video. Force magnitudes in `VehicleTuning` are a starting point and have not been felt on a Mac.

## If the Mac build fails

These calls match the current RealityKit and SwiftUI docs, but this repo was not compiled with Xcode. Check these first:

- `RealityView` on macOS passes `inout RealityViewCameraContent`. The app sets `content.camera = .virtual` and `content.environment.background = .color(.black)`.
- `SceneEvents.Update` is observed with `content.subscribe`, and the handler uses `MainActor.assumeIsolated` because the event arrives on the main thread. The subscription is stored on `ArenaController`.
- Dynamic bodies use `PhysicsBodyComponent`, `CollisionComponent`, and `PhysicsMotionComponent`. Reset and pause switch the body to `.kinematic`, write a zero velocity, then return it to `.dynamic`. The simulator ignores velocity writes while the body is dynamic.
- Forces use `clearForcesAndTorques`, `addForce`, and `addTorque` on `ModelEntity`.
- Ground contact is a downward `Scene.raycast`. Hits on the car are ignored.
- Materials use `SimpleMaterial` (`color` / `metallic` / `roughness`) and `UnlitMaterial(color:applyPostProcessToneMap:)`. Lights use the `.light` shortcut on `SpotLight`, `PointLight`, and `DirectionalLight`.
- Keyboard input is an AppKit local event monitor. Command and Control chords are left for the system.
- `String(localized:)` keys live in `App/Localizable.xcstrings`. `String(format:locale:)` applies the numeric formats.
