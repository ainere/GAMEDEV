# MO - Game Demo/Render Showcase

One Unity scene in URP, lit to demonstrate baked global illumination, mixed and realtime lights, light probes, reflection probes, custom shaders, particle systems and post-processing. The player starts on a pier at night, walks into a lighthouse, climbs the spiral stair and steps out onto the gallery beside the rotating beacon.

| Zone | Setting | Lighting shown |
| :--- | :--- | :--- |
| Coastal pier | Outdoor | Cool moonlight from a Mixed directional light against five warm Mixed lanterns, wet deck reflections, sea mist |
| Keeper's room | Indoor, ground floor of the tower | Fully baked lamps and emissive surfaces, baked bounce light, a cool moon shaft through the window |
| Spiral stair | Indoor | Baked wall lanterns, with a corridor of light probes lighting the hand lantern, the railing and everything else that is not lightmapped |
| Lantern room and gallery | Indoor, then outdoor | Two rotating realtime spot lights with shadows, a box-projected reflection probe, a wet iron deck, beam cones |

The techniques, settings and reasons are described in the [technical design document](Docs/Technical%20Design%20Document.md).

Demo video: [Demo/Render-Showcase-demo.mp4](Demo/Render-Showcase-demo.mp4)

## Open and play

1. Open this project in Unity **6000.6.0f1**.
2. Open `Assets/MidnightLighthouse/Scenes/MidnightLighthouse.unity`.
3. Enter Play mode. The lighting is already baked and stored with the scene, so no bake is needed.

To make an executable, use File > Build Profiles, choose Windows and build. The scene is the only one in the build list. This branch holds the editable Unity project. The executable used for the demo video is built locally and is not included.

| Key | Action |
| :--- | :--- |
| W A S D or arrow keys | Move |
| Mouse | Look |
| Left Shift | Run |
| Space | Jump |
| F | Take out or put away the hand lantern (a realtime light). Put away, it is hidden and its light is off |
| F12 | Save a screenshot |
| Esc | Pause and release the cursor. Click to resume, or press Q to quit |

The number keys switch one technique off and on, so its contribution can be compared from the same spot.

| Key | Technique |
| :--- | :--- |
| 1 | Post-processing |
| 2 | Baked lightmaps |
| 3 | Light probes |
| 4 | Reflection probes |
| 5 | Realtime lights |
| 6 | Particles |
| 7 | Fog |
| 8 | Light beams |
| 0 | Turn everything back on |

## How it is built

Most of the lighting is baked. The interior lamps, the brazier and the beacon lamp are Baked point lights, and the lamp glass, stove grate and beacon lamp are emissive surfaces that contribute to the bake. The moon and the five pier lanterns are Mixed lights in Shadowmask mode, so their bounce light and static shadows are baked while moving objects still receive direct light. Seven lights are realtime: the swinging lantern by the door, the two beacon spot lights, three blinking buoys and the hand lantern.

The bake uses the Progressive GPU lightmapper at 40 texels per unit and fits in one 2048 by 2048 lightmap. A group of 657 light probes covers the walk, and six baked reflection probes cover the pier, the terrace, the keeper's room, the stair well, the lantern room and the gallery.

Materials are plain, single-colour URP Lit materials. Four hand-written HLSL shaders do the work that Lit cannot: the sea, the night sky, the light beam cones and the wind movement of the grass, flag and rope. The mist, moths, dust, embers, flames, sea spray and drips are standard Particle Systems, so their settings can be read in the Inspector.

Post-processing uses three URP Volumes. A global Volume sets the night grade, and two local box Volumes blend in a warmer interior grade and a stronger bloom around the beacon.

## Project contents

- [Scenes](Assets/MidnightLighthouse/Scenes): the scene and its baked data (lightmap, light probes, reflection probe cubemaps).
- [Shaders](Assets/MidnightLighthouse/Shaders): `Water`, `NightSky`, `LightBeam` and `WindSway`.
- [Scripts](Assets/MidnightLighthouse/Scripts): the player controller, the hand lantern, the light animation (rotation, flicker, blink, swing) and the technique toggles.
- [Generated](Assets/MidnightLighthouse/Generated): the meshes, materials, Volume profiles and particle textures the scene uses.
- [Settings](Assets/Settings): the URP pipeline and renderer assets.

## Assets

The project uses no third-party art, models or textures, and it has no sound. Every mesh is a simple shape generated for this project, and every particle texture is generated. The only packages are Unity's own, mainly the Universal Render Pipeline 17.6.0 and the Input System 1.20.0. No downloaded package supplied any lighting, so all lights, probes, bake settings, Volumes and shaders in the scene were set up for this submission.

Find the other course submissions in the [GAMEDEV directory](https://github.com/ainere/GAMEDEV/tree/main).
