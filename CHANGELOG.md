## 0.2.0-beta.1

- Top-down 2-D racing on Box2D. `RaceCar2DComponent` on a `TopDownCar2DComponent` (`TopDownCarSystem`: engine, brakes that never push past a stop, tyre grip that kills a slide, a hand brake that drifts, grass), driven by `HumanDriver2DSystem` (eased steering, brakes that reverse once stopped, a drift that charges a mini-turbo) or `AiDriver2DSystem` (the racing line, braking for corners, lanes and overtaking, backing out when stuck, a rubber band). Tracks: `RaceTrack2DComponent` (with `unitsPerMetre`), `RaceWaypoint2DComponent`, `RaceGridSlot2DComponent`. `RaceSystem2D` runs the race under the same rules and events as `RaceSystem`; `RaceCamera2D` leads the car from above; `RaceRecorder2DSystem` keeps ghost laps (`CarRig2D`). `RacingKit.systems2D` / `registerSystems2D` add them.
- The race rules are shared: `RaceRules` (what both race systems are), `RaceCarComponent` and `RaceTrackComponent` (what the 3-D and 2-D cars and tracks are; `RaceCarComponent.of(entity)` finds either). `TrackLine` lies on a `TrackPlane`: the ground of a 3-D world or a 2-D one. `PoseTape` records any `PoseRig`.
- A car put on its grid slot or back on the road no longer slides there from where it was between two rendered frames.
- Editor: the module offers its racing line points and grid slots in 2-D scenes too.

## 0.1.0-beta.1

First release: racing in 3-D on the engine's wheeled vehicles (Jolt).

- `RaceCar3DComponent`, driven by a player (`HumanDriverSystem`: throttle, brakes that reverse once stopped, steering eased and tightened at speed, a drift that charges a mini-turbo) or the computer (`AiDriverSystem`: the racing line, braking for what is coming, lanes and overtaking, backing out when stuck, items, a rubber band). `CarAssistSystem`: downforce, grass, a speed limit, turbos, spin-outs, drift swing, damage drag.
- Tracks: `RaceTrack3DComponent`, `RaceWaypoint3DComponent` (the racing line, `TrackLine`), `RaceGridSlot3DComponent`. `RaceSystem`: grid, countdown, laps and lap times, standings, wrong way, respawns (asked, stuck, fallen, lost), finish and results; `RaceEvent`s on the world's bus.
- Kart items: `ItemBox3DComponent`, `BoostPad3DComponent`; turbo, triple turbo, cone, tyre and shield, picked by place (`ItemSystem`).
- `DamageSystem`: health from impacts, parts shed in three stages and when wrecked; `PuffSystem`: tyre smoke, dust, turbo flame, damage smoke.
- `RaceCamera` (chase, far, hood, orbit, TV from `TrackCamera3DComponent`s) moved each rendered frame by `RaceCameraSystem`; `RaceCameraView` draws a second camera for split-screen.
- `RaceRecorderSystem`: whole races for replays (`PoseTape`, `CarRig`) and a player's laps as ghosts (`GhostLap`, saved as text).
- Through a shift of the world's floating origin a race goes on: the racing line is made again where its waypoints now are (no lap, place or respawn lost), a replay's frames and the ghosts move with the world (`PoseTape.shiftOrigin`), a track's kill height too; a ghost lap is saved in true coordinates (`GhostLap.encode(origin:)`, `decode(text, origin:)`), so it plays back whatever the origin when it is loaded.
- `CarHandling` (kart, race, sports, sedan, SUV, van, truck, tractor) and `CarSetup`: a car's collider, body and vehicle from its shape. Its centre of mass goes low enough for its `rollStability`: its stability (half its track over the height of its centre of mass) is that many times its `peakGrip`. A steady turn then slides a car before it lifts a wheel, even a tall, narrow one. A sudden swerve or a hit can still lift it, and then it drops back onto four wheels or, past its tipping point, rolls over and is put back on the road. No pitch/roll limit holds a car on two wheels. Its suspension is well damped (0.75), so a car rocked onto two wheels settles instead of swinging from side to side.
- `CarHandling.bodyHeight` caps how high a car's collider reaches; karts keep theirs at 0.6 m, as a real kart's bodywork is, so a bump from another kart meets it near its centre of mass and nudges it rather than rolling it.
- `RaceCar3DComponent.cornerGrip`: how hard the computer takes corners in a car, set from its tyres by `CarSetup.race`, so a tall car is driven within what it holds. The computer's steering is eased and tightened at speed, as a player's is, never flicked from lock to lock.
- A car deleted mid-race (in an editor) stays on the replay where it was last seen; the recorder goes on.
- Editor: `RacingModule` (`editor.dart`) with racing line points, grid slots, item boxes, boost pads and TV cameras as prefabs.
