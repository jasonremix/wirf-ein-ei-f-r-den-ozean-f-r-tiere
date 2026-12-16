# Critique log – WIRF EIN EI (9:16, 30 s)

## Round 1
| hook | read | motion | variety | brand | sync | min |
|  6   |  7   |   5    |    7    |   7   |  –   |  5  |

(sync not measured in round 1: score + SFX not yet mixed against the cut.)

Worst three (most damaging first):
1. [beats 12-24 and 36-56] The camera is too close in all the 3-D shots made for 9:16. Only about 6 studs fit across a portrait frame at 17 studs. The result: the catapult is a brown wall, the loaded egg is outside the frame in the charge shot, the phoenix's head is cut off, and the world animals are cropped blobs. The viewer never sees the thing the type names. FIX: frame for the narrow horizontal FOV. Catapult orbit from the front-side at R 26→19, h 10→7.5, so the shot sees over the stop bar into the bucket. Charge camera straight behind the bucket (x offset 1.6→1.0), looking at y −10 so the egg sits in the lower third. Reveal orbit R 26→18 (log), looking at y 5.6 above the body, on the side that keeps the 500 m buoy out of frame. Montage cameras R 18–23 with the sun behind them.
2. [beats 8, 24, 36, 56] The cuts open on the wrong frame:
   - u8 is plain blue sky: the tilt into the sky lands on nothing.
   - u24 has a third full-frame cream flash (over budget).
   - u36 and u56 open fully white.
   FIX: the island shot carries the hook's tilt on, so the island drops in from the top on the downbeat (at.y −150 → 0, outCubic 7.9–9.1). Delete the launch flash. The burst and end-card flashes peak at 0.6 and 0.55, so the new image reads through them.
3. [beats 0-8, 24-32] Effects read as noise:
   - The trail is a wide opaque white beam that passes the camera in the chase.
   - Broad sun highlights on the ocean look like foam or clouds.
   - The rays paint over the phoenix's body.
   FIX:
   - Trail: width 0.95→0.03, alpha 0.42 × (1−k)^1.8, faded out within 19 studs of the camera.
   - Sun on the water: a soft path (pow 60 × 0.16) plus pin-point sparkles (pow 2400).
   - Rays: hollow centre (transparent inside 30 % of R), alpha 0.32.
   - Hatch beam opacity × 0.34.

Also fixed:
- The type over the phoenix now sits in the top third, with the animal below it.
- The NEU! badge is inside the safe area.
- 78 TIERE: the camera tilts up so the island sits under the type, and the first animals pop on the cut.
- The landing point moved past the 500 m line (z 940 ≈ 590 m).
- The CTA is bigger, lands at u58.5, and stays inside the safe area through its overshoot.

Checks failed: three full-frame flashes; cut at u8 opens on blank sky.
Verdict: ANOTHER ROUND

## Round 2
| hook | read | motion | variety | brand | sync | min |
|  7   |  7   |   7    |    8    |   8   |  8   |  7  |

sync.py: 37 of 43 hits land within 20 ms (median 7.5 ms). The misses are slow-attack whooshes plus the 'sub' at b8 (+229 ms).

Worst three (most damaging first):
1. [beats 48-56] Montage animals are mid-leap when the frame catches them: the body rises about 4 studs 0.3 s after the burst. They are cut off at the top under "6 WELTEN", and the egg before the burst hides behind the world name. FIX:
   - Montage cameras out to R 22-27, looking at y 6.2.
   - The look target tilts up 2.2 studs with the leap (uc+0.85 → uc+1.45).
   - The world name moves under "6 WELTEN" (y 560), so the whole of the lower frame belongs to the hatch.
2. [beats 7.3-8.6] The whip has two empty frames: pure sky from the hook, then pure sea from the island shot. FIX: the hook tilts up only until the horizon reaches the frame edge (+42). The island shot starts at −75 instead of −150, so the island is on screen from the first frame of the cut, sliding down in the same direction.
3. [phone sheets] Small UI lines are thin at arm's length (×GLÜCK, GÖTTLICH, HIMMELSKÖNIGREICH). FIX: ×GLÜCK 92→108 px, GÖTTLICH 80→92 px, all world names 106 px through fitSize. Also: the b8 island accent is now a thud with a transient instead of the soft sub.

Checks failed: whip at u8 had blank frames.
Verdict: ANOTHER ROUND

## Round 3
| hook | read | motion | variety | brand | sync | min |
|  8   |  8   |   8    |    8    |   8   |  8   |  8  |

sync.py: 38 of 43 hits land within 20 ms (median 7.5 ms). The five misses are slow-attack whooshes and the bell at b56.4, which sits in the tail of the end-card impact. Master: −14.0 LUFS, −1.1 dBTP.

Evidence:
- Hook: on b0 the real egg flies at the lens with WIRF already springing in.
- Read: every line reads on the phone pages, and the type sits inside the 9:16 safe area (top 250, bottom 430).
- Motion: every cut shows its new image on the downbeat. Full flashes happen only at b36 (burst) and b56 (end card), at 0.6 and 0.55. The whip at b8 slides in one direction with no blank frame.
- Variety: a new picture every 2–4 beats (≤ 1.9 s). Scale runs from the egg macro to the island wide, and colour moves through tropical, ice, sky, volcano and galaxy.
- Brand: only the game's own models, hatch timelines, font and icon, with one orange accent. Cyan is the game's own colour for divine rarity.

Worst three that remain (accepted for this cut):
1. [b36] The burst frame is still mostly white: the hatch's own Flash sphere plus the 0.6 overlay. It is the planned structural flash, and the phoenix silhouette reads through it.
2. [b55] The galaxy dragon is mid-leap and partly cropped on the frame before the iris. It is on screen for 0.2 s before the portal opens.
3. [b50] The sky world's cloud egg is white on a pastel sky, so contrast is low. These are the world's real colours. A darker zenith would be a look change, not a fix.

Also fixed this round: the splash starts 0.07 s early so the water is already rising on b32, and the falling egg sinks into it. The splash column is a bright, unlit white.

Checks failed: none.
Verdict: READY
