# Technical design document: Midnight Lighthouse and Coastal Pier

## 1. Overview

| Item | Value |
| :--- | :--- |
| Engine | Unity 6000.6.0f1 |
| Render pipeline | Universal Render Pipeline 17.6.0, Forward+ rendering path |
| Colour | Linear colour space, HDR on |
| Platform | Windows executable, 1920 by 1080 |
| Camera | First person |
| Scene | `Assets/MidnightLighthouse/Scenes/MidnightLighthouse.unity` |

The scene is a lighthouse on a small rock at night, reached by a timber pier. It has outdoor and indoor areas joined by one walk, so the same visit shows cool exterior light, warm interior light and the change between them.

The subject was chosen for its lighting. A night scene has a low ambient level, which makes each light source readable, and a lighthouse supplies a reason for every kind of light the assignment asks for: fixed lamps that can be baked, a moon that suits a Mixed light, and a rotating beacon that has to be realtime.

Materials are single-colour URP Lit materials with no textures. The geometry is made of simple generated shapes. This keeps attention on the lighting, which is what the assignment grades.

## 2. Scene layout

The walk runs in a straight line and then upward.

| Zone | Description | Purpose |
| :--- | :--- | :--- |
| 1. Coastal pier | A timber pier about 40 m long over open sea, with five lantern posts | Mixed lighting outdoors: moonlight and lantern pools, reflections on wet timber and water |
| 2. Keeper's room | The round ground floor of the tower: stove, desk, shelf, hanging lantern | Baked global illumination indoors, with emissive surfaces and a moon shaft from the window |
| 3. Spiral stair | A stair around the inside wall, open to the well, with four wall lanterns | Light probes on moving objects in a space lit only by baked lights |
| 4. Lantern room and gallery | The glazed room at the top with the beacon, and the iron walkway around it | Realtime shadowed spot lights, box-projected reflections, beam cones, the widest view |

## 3. Lighting

### 3.1 Approach

Lighting is baked wherever the light source does not move. Baked lights cost nothing per frame, and the Progressive lightmapper gives them bounce light, soft shadows and area falloff that realtime point lights cannot produce at the same cost. Realtime lights are used only where the light itself moves or changes.

The mixed lighting mode is **Shadowmask**. In this mode a Mixed light has its indirect light and its shadows from static objects baked, while its direct light stays realtime. Static geometry therefore keeps sharp specular highlights from the moon and lanterns, and moving objects are lit by the same lights without any realtime shadow cost for the static scene.

### 3.2 Light list

The scene has 23 lights.

| Light | Type | Mode | Count | Intensity and range | Shadows | Reason for the mode |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Moon | Directional | Mixed | 1 | 0.9 | Soft | Never moves, so its bounce and static shadows are baked. Direct light stays realtime for the water highlights and for moving objects |
| Pier lanterns | Point | Mixed | 5 | 10, range 9 m | Soft | Fixed posts. Baked bounce on the deck, realtime direct light on moving objects and on the wet timber |
| Interior and exterior lamps | Point | Baked | 10 | 1.7 to 9.1, range 4 to 13 m | Soft, baked | Fixed lamps: hanging lantern, four stair lanterns, desk lamp, stove, brazier, pier landing lamp and the beacon lamp |
| Door lantern | Point | Realtime | 1 | 4.5, range 8.5 m | Soft | Swings on its bracket and flickers, so its shadows move |
| Beacon spots | Spot, 14 degree cone | Realtime | 2 | 950, range 150 m | Soft | Rotate with the optic at 6 degrees per second |
| Buoy lights | Point | Realtime | 3 | 3.5, range 9 m | None | Blink and bob on the water |
| Hand lantern | Point | Realtime | 1 | 3, range 7 m | None | Carried by the player, switched with F |

The beacon turns once a minute. With two lenses on opposite sides, a beam passes any given direction every thirty seconds.

The five pier lanterns are spaced so that no point is reached by more than four Mixed lights at once. Shadowmask mode stores four shadow channels per texel, and the moon uses one of them.

### 3.3 Baked global illumination

| Setting | Value |
| :--- | :--- |
| Lightmapper | Progressive GPU |
| Lighting mode | Shadowmask |
| Lightmap resolution | 40 texels per unit |
| Maximum lightmap size | 2048 |
| Directional mode | Directional |
| Samples | 64 direct, 1024 indirect, 512 environment |
| Bounces | 4 |
| Ambient occlusion | On |
| Baked light radius | 0.12 m, for soft shadow edges |

Result: one 2048 by 2048 lightmap with its directional and shadowmask textures, 657 light probes and 6 reflection probes. The bake takes about 50 seconds.

Three sources contribute to the bake besides the lights:

- Emissive surfaces. The lamp glass, the stove grate and the beacon lamp use emissive materials flagged as baked emissive, so they light the surfaces next to them. The glow of the stove on the floor comes from the grate together with a small Baked point light at the stove mouth.
- Ambient light. The environment lighting is a three-colour gradient (sky, equator, ground) in dark blues. It is baked into the lightmap and the probes, and it sets the colour of the shadows outdoors.
- Bounce light. Four bounces carry the warm lamp light around the white interior walls, which is why the keeper's room is evenly warm with only three small lamps in it.

Large fixed geometry is lightmapped. Small or thin objects such as railings, ropes and props are lit by light probes instead, which saves lightmap space and avoids seams on thin shapes.

### 3.4 Light probes

A Light Probe Group with 657 probes lights everything that is not lightmapped: the hand lantern, the swinging door lantern, the rotating optic, the buoys, the railings and every particle system that uses a lit material.

Probes are placed by hand-chosen rule for each area and are denser where the light changes quickly:

- Pier: three across and three heights every 2.4 m, closer together than one lantern pool, so the alternation of warm and cool light is kept.
- Door: a dense line through the doorway, where warm interior light meets cool exterior light.
- Keeper's room and well: rings at several heights, then a column up the open well.
- Stair: two probes every 15 degrees along the walking line, at foot height and head height. This is the probe corridor for Zone 3.
- Lantern room and gallery: rings inside the glass, on the walkway and outside the rail.
- Open sea: a sparse outer shell, so buoys and spray far from the tower still receive sensible ambient light.

### 3.5 Reflection probes

| Probe | Box projection | Resolution | Covers |
| :--- | :--- | :--- | :--- |
| Pier | No | 128 | The pier and the water beside it |
| Terrace | No | 128 | The rock terrace and the brazier |
| Keeper's room | Yes | 256 | The ground floor room |
| Stair well | Yes | 128 | The stair and the open well |
| Lantern room | Yes | 256 | The glazed room and the brass optic |
| Gallery | No | 256 | The wet iron walkway |

All six are baked. The three interior probes use box projection, which corrects the reflection for the room's walls so that the brass and glass in the lantern room reflect the room in the right place. The warm glow visible on the glazing beside the beacon is the lamp reflected through this probe. The outdoor probes do not, because there are no walls to project onto. Probe blending is on, so the reflection changes gradually when the player crosses from one probe to the next.

Two decisions concern the reflection outside the probes:

- The scene's default reflection is a custom cubemap rendered from the sky only. Unity's automatic default is captured from the world origin and includes scene geometry, which put the inside of the tower into reflections far out at sea.
- The sea does not use reflection probes. The sea is one mesh, and a mesh takes its probe from its position as a whole, so it had picked up the lantern room probe. It reflects the sky cubemap instead.

### 3.6 Fog and sky

Fog is exponential squared with a density of 0.0052 in a dark blue. It gives depth to the pier and hides the far edge of the sea. The sky is a procedural skybox (section 4.2). The same sky provides the default reflection.

## 4. Materials and shaders

Opaque surfaces use URP Lit with one colour and chosen metallic and smoothness values. Smoothness carries most of the material difference: wet timber and wet iron are smooth so that they pick up the lanterns and the probes, and whitewash and stone are rough.

Four shaders were written in HLSL for the cases Lit does not cover.

### 4.1 Water

- Three Gerstner waves move the vertices. Their amplitude fades between 70 m and 240 m so the horizon stays flat.
- Five layers of noise-gradient ripples build the surface normal. Noise was chosen over summed sine waves because sines produced a visible grid in the moon's reflection.
- Refraction samples the camera opaque texture, and the depth texture gives absorption by depth and a foam line where water meets the rock and the pier piles.
- Reflection uses the sky cubemap with a Fresnel term. A separate specular term from the moon produces the glitter path on the water.
- Alpha fades to zero over the last few centimetres at a contact edge, which removes the hard intersection line.

### 4.2 Night sky

A skybox computed from the view direction alone: a vertical gradient with a horizon glow, stars, a faint galaxy band, a moon disc with a halo, and a cloud layer. Because it uses no screen-space data, it renders correctly into the cubemap used for reflections. Fog is not applied to it, since fog at the far plane would flatten it to one colour.

### 4.3 Light beam

An additive, two-sided shader on an open cone mesh. It draws the two beacon beams and the moon shafts through the tower windows. Brightness falls off along the length and toward the edge of the cone, and rises when the view runs along the beam axis, so a beam looks stronger when it points at the camera. A drifting noise breaks the beam up the way dust would, and the beam fades out close to surfaces and close to the camera so it never shows a hard edge. Fog attenuates the beam without adding fog colour to it. The beams cost one transparent draw each and no extra lights.

### 4.4 Wind sway

A lit, alpha-clipped, two-sided shader for the sea grass, the flag and the rope rails. Vertex colour stores how free each vertex is to move. The same displacement runs in the forward, shadow, depth and depth-normals passes, so shadows and ambient occlusion match the moving shape. Lighting is wrapped diffuse with a simple back-light term, and it reads ambient light from the light probes.

## 5. Particle systems

All effects use Unity's Particle System. The scene has 36 systems. Their textures are three small generated sprites (a soft dot, a mist puff and a streak).

| Effect | Where | Material | Notes |
| :--- | :--- | :--- | :--- |
| Sea mist | Pier, rock and around the gallery | URP Particles Lit, soft particles | Lit by light probes and nearby lights, so mist turns warm near a lantern |
| Moths | Each pier lantern and the door lantern | URP Particles Lit | Small orbiting points that catch the lantern light |
| Dust motes | Tower interior and lantern room | URP Particles Lit | Visible where they cross lamp light and the moon shaft |
| Embers | Stove and brazier | URP Particles Unlit, additive | HDR colour, so they are picked up by bloom |
| Flames | Brazier | URP Particles Unlit, additive, soft particles | A glow volume over the coals |
| Sea spray | Rocks at the waterline | Lit mist and droplets | Emitted in bursts at intervals |
| Drips and splashes | Under the gallery | Streak sprite, with a splash sub-emitter | Water falling from the wet deck |

Lit particle materials were chosen for mist, moths and dust so that they respond to the lighting. Mist that stayed one colour everywhere would look pasted on.

## 6. Post-processing

Post-processing uses the URP Volume framework with one global Volume and two local box Volumes. The local Volumes override only the parameters listed, so everything else continues to come from the global Volume. The camera uses SMAA at high quality.

| Effect | Global (night) | Tower interior | Lantern room |
| :--- | :--- | :--- | :--- |
| Tonemapping | ACES | | |
| Bloom | Threshold 0.95, intensity 0.9, scatter 0.74 | Intensity 1.15, scatter 0.76 | Threshold 0.9, intensity 1.7, scatter 0.82 |
| Post exposure | +0.45 | +0.2 | -0.15 |
| Contrast and saturation | +12 and +8 | +14 and +2 | |
| White balance | Temperature -7 (cool) | Temperature +5 (warm) | Temperature +5 |
| Split toning | Blue shadows, warm highlights | | |
| Vignette | 0.3 | 0.36 | |
| Film grain | 0.16 | | |
| Chromatic aberration | 0.05 | | 0.1 |
| Blend distance | Global | 1.5 m | 1.2 m |

The global profile grades the exterior cool and lifts exposure so the night stays readable. Entering the tower blends toward a warmer white balance and stronger bloom over 1.5 m at the door. The lantern room lowers exposure and widens the bloom, because the beacon lamp is the brightest object in the scene.

Screen space ambient occlusion runs as a URP renderer feature and adds contact shading on moving objects, which the baked occlusion cannot cover.

## 7. Optimisation

- Sixteen of the 23 lights are Baked or Mixed, so most direct shadows and all bounce light are precomputed.
- Only three realtime lights cast shadows: the door lantern and the two beacon spots. The buoys and the hand lantern do not.
- All baked lighting fits in one 2048 by 2048 lightmap. Small objects are probe-lit, which is what keeps the atlas to one page.
- Lamp housings and emissive surfaces do not cast shadows. This removes shadow casters that would have no visible effect and also prevents a housing from blocking its own lamp in the bake.
- Geometry is merged by material, giving 100 mesh renderers and about 136,000 triangles for the whole scene.
- Reflection probes are baked, at 128 or 256 pixels. None is updated at runtime.
- Volumetric light is imitated with cone meshes and one additive shader in place of a volumetric fog pass.
- In Shadowmask mode, the shadows that static objects cast from the moon and the lanterns come from the baked shadowmask at any distance. Realtime shadow maps are needed only for moving objects, and the shadow distance is limited to 70 m.
- Forward+ removes the per-object light limit, so the pier lanterns and realtime lights can overlap without objects dropping lights.

## 8. Techniques by zone

| Technique | Pier | Keeper's room | Stair | Lantern room and gallery |
| :--- | :--- | :--- | :--- | :--- |
| Baked lightmaps | Lantern bounce on the deck | All lamp light and bounce | Wall lantern light | Beacon lamp glow on floor and deck |
| Mixed lights | Moon and five lanterns | Moon through the window | | Moon on the gallery |
| Realtime lights | Buoys, hand lantern | Hand lantern | Hand lantern | Beacon spots |
| Light probes | Hand lantern, ropes, mist | Hand lantern, dust | Probe corridor for the hand lantern and railing | Hand lantern, optic, railing |
| Reflection probes | Pier probe on wet timber | Box-projected room probe | Stair well probe | Box-projected room probe, gallery probe on wet iron |
| Custom shaders | Water, sky, wind sway | Moon shaft beam | Moon shaft beam | Beacon beams, water, sky |
| Particles | Mist, moths, spray | Dust, stove embers | Dust | Dust, high mist, drips |
| Post-processing | Global night profile | Interior profile | Interior profile | Lantern room profile |

## 9. Pre-existing and authored work

No art, lighting or effects package was downloaded for this project, so no lighting was applied in advance by a package.

| Item | Source | Authored for this project |
| :--- | :--- | :--- |
| Universal Render Pipeline 17.6.0 (Lit, Particles shaders, Volume effects, SSAO feature) | Unity package | The settings chosen for each material, Volume and feature |
| Progressive GPU lightmapper | Unity engine | Every bake setting in section 3.3 and the choice of what is lightmapped |
| URP pipeline and renderer assets | Unity URP project template | Shadow distance set to 70 m, shadow maps to 4096, opaque texture at full resolution |
| Default Volume profile on the pipeline asset (Bloom, Tonemapping, Vignette) | Unity URP project template | The scene's global Volume overrides the tonemapping mode, the bloom threshold, intensity and scatter, and the vignette intensity. The one template value still in effect is Bloom's skip iterations setting |
| Character Controller, Particle System, Input System 1.20.0 | Unity engine and package | The player controller and other scripts that use them |
| Unity Pipeline 1.0.1 | Unity package | An Editor automation tool. It contributes nothing to the scene or its lighting |
| Lights, Light Probe Group, Reflection Probes | | Placement, modes, intensities, ranges and shadow settings of all 23 lights, 657 probes and 6 reflection probes |
| Shaders | | `Water`, `NightSky`, `LightBeam` and `WindSway`, written in HLSL |
| Geometry and materials | | All meshes (generated shapes) and all materials |
| Particle effects | | All 36 Particle Systems and their generated textures |
| Post-processing | | The three Volume profiles and the local Volume layout |
| Scripts | | Player controller, hand lantern, light rotation, flicker, blink, swing, technique toggles |
| Sound | | None. The scene has no audio |

## 10. Problems found and how they were solved

- Lamps lit almost nothing after the first bake. The baker has no near plane for shadows, so the lantern housing around each light blocked it completely. Lamp housings and emissive surfaces were set not to cast shadows.
- The whole scene baked far too dark. The ambient colours in the lighting settings are read as sRGB values, and linear values had been entered, which made the ambient about thirteen times too dark. The colours are now converted before they are assigned.
- Pale patches appeared on the open sea. They were traced, by switching shader terms off one at a time, to the reflection sources described in section 3.5.
- The moon's reflection showed a regular grid. The cause was the sum of sine waves in the first ripple function, and it was replaced by noise-gradient ripples.
- The beam cones were opaque at first. Their intensity was reduced and the view-dependent boost was added, so a beam is faint from the side and bright along its axis.
- Surfaces flickered in the tower doorway. The room floor, the sill of the door opening and the stone threshold had all been built at the same height, so three surfaces lay in one plane and the depth test could not order them. The same fault was found at the top step below the terrace and on the rims of the crates. Each was rebuilt so that no two surfaces share a plane.

## 11. Executable and video

The executable is built for Windows at 1920 by 1080 with vertical sync on. The number keys 1 to 8 switch post-processing, baked lightmaps, light probes, reflection probes, realtime lights, particles, fog and light beams off and on, and 0 restores them. Each technique can therefore be compared against the same view without it.
