---
name: godot-presentation-playback
description: Playing back what the game model already decided in Godot 4 — a presentation queue of skippable animation states, replaying a score/combat trace step by step, tween timing budgets and global speed settings, tap-to-skip, counters that tick, juice (pop, punch, shake, flash, clone bursts) with reduce-motion, and pooled sprite hordes with render tiers. Use when adding or changing any animation, tween, combat playback, damage/score count-up, summon or hit effect, screen shake, game-speed setting, skip button, or when many sprites must appear at once, playback desyncs from the result, animations overlap or hang, a skipped animation leaves stale visuals, or frame rate drops during a big playback.
---

# Presentation Playback

Owns *showing a result the model already computed*. The model (scorer, encounter, run) never
waits for an animation and never learns an animation was skipped. Where the trace comes from
is `roguelike-scoring-pipeline`; pixel-perfect rendering rules are `godot-pixel-art-rendering`.

## Rules

1. **The model resolves first, the view replays.** Combat computes its full result (and
   trace) synchronously, the state changes at once, then a sequencer plays it. Skipping,
   speed-up and reduce-motion can then never change outcomes.
2. **Every animation is a state in one queue.** A `PresentationState` has `_start(host)`
   (creates tweens, connects the last tween's `finished` to `done()`) and `_jump_to_end()`
   (kills its tweens and applies the final look). The queue plays states in order; `skip()`
   jumps the current and all queued states to their end, and `finished` fires exactly once.
3. **No `await` inside a state.** A skipped or freed state leaves a suspended coroutine
   waiting on a tween that was killed and will never emit. Use signal connections that die
   with their emitter.
4. **Time is budgeted, then scaled.** Each phase has a nominal duration from the spec; if the
   whole playback exceeds its cap, compress step durations uniformly; then multiply by the
   speed setting (×1/×2/×4). Compute the timeline once before playing, not per step.
5. **Rest state is pixel-exact.** Scale punches, rotations and shakes are transient (short
   tweens); every state's end look is scale 1, rotation 0, positions rounded to whole pixels.
   `_jump_to_end()` must restore exactly this.
6. **Counters interpolate display values only.** A number label tweens its *shown* value
   toward the trace's `after` value; the real value is already in the model.
7. **Hordes are pooled and tiered.** Pre-allocate the sprite pool at scene load (the spec's
   cap + margin); show/hide and re-texture, never `instantiate` per step. Map true counts to
   visible counts with a capped curve (e.g. linear to 12, log beyond, hard cap), and switch
   to smaller sprites (minis) or banners past tier thresholds. The badge always shows the true
   number. Move to `MultiMeshInstance2D` only when profiling on the target device says so.
8. **Placement is seeded by the view, not the game RNG.** Jitter by group index (or a
   presentation-only RNG), so replays and previews never consume gameplay randomness.
9. **Reduce motion is a profile of the same states**, not separate code paths: fewer bursts,
   no shake or flash, shorter tweens — chosen once when the queue builds the timeline.
10. **Input during playback is limited to skip.** Tap anywhere → `queue.skip()`; all other
    game input is disabled by the owning FSM state, not by checking `is_playing` flags in
    every handler.

## Shape that worked for trace playback

- A typed view interface (`CombatView extends Control`) with one method per beat
  (`tween_score`, `show_counts`, `charge`, `show_result`, `snap_final`); the screen extends it.
- Each state gets the view in its constructor, creates **one** parallel Tween, and passes it to
  the view methods, which only add tweeners — so skipping kills one Tween per state.
- The screen owns skipping: `queue.skip_all()` then `view.snap_final(final numbers)`; states
  need no per-state end look.
- Long scoring chains speed up like Balatro's: step *n* of a stage lasts `base × decay^n`
  with a floor (e.g. 0.95, floor 0.5 = at most twice as fast), restarting per stage (cards,
  then jokers) and per hand. A total-time squeeze on top breaks the floor, so pick one: a
  designer-stated "never faster than ×2" means no squeeze. Put the timing in a pure static
  function so a test can assert "each step 5 % shorter, never below the floor".
- Items that act on several targets in turn (a joker over each card) read best item-major: the
  scorer emits all of one item's steps together, so the view can wobble that item for its turn.
- Snap must also reset transients on nodes *outside* the stage (top-bar slots, score boxes):
  a killed tween leaves them mid-wobble or mid-punch.
- Soldiers on the field = each scored hand's own Count (hands scored one by one); the playback
  adds the hand's column at its base Count and updates only that column per step. Sharing one
  running Count across groups made sizes depend on resolve order and confused players.

## Procedure — adding an animation

1. Write the state class with `_start` / `_jump_to_end`; no `await`.
2. Enqueue it from the owner when the model emits the event (or when building the trace
   timeline).
3. Test: play → `finished` once; skip before start, mid-way and after end → final look
   exact, `finished` once, no leaked tweens or orphan nodes.
4. Check it at ×1, ×4 and reduce-motion on a capture or a short recording.

## Traps

| Trap | Symptom | Fix |
| --- | --- | --- |
| `await tween.finished` in a skippable step | Playback hangs after skip; leaked coroutine | Connect `finished` → `done()`; no await |
| Tween created on a node that is freed mid-playback | Errors about freed instance; tween keeps running | Create tweens on the host (`host.create_tween()`), kill in `_jump_to_end` |
| Separate `is_animating` flags in UI handlers | Some button still works during playback | FSM state "PLAYBACK" with a legality table |
| Per-step `instantiate()` of sprites | Hitches as counts grow; GC spikes on web | Pool pre-allocated at load |
| Clone burst per sprite at 240 sprites | Frame drops at the climax | Cap bursts per group; reduce motion cuts to one per group |
| Durations summed per step at ×1 then scaled per step | Long fights exceed the cap at ×1 | Compute the whole timeline, compress, then scale |
| Shake applied to the camera/root at a fractional offset | Blurry frame during shake | Integer offsets; restore exactly |
| Playback reads model values live | Shows the *next* encounter's numbers after an early state change | Replay only the trace / event payloads captured at resolve time |
| An aura / glow sprite much larger than the unit it marks, one per unit | Fine with one unit; with two or three side by side the rings cross into random lines over the whole field | Put the "this is strong" signal where the player already looks: Balatro sets the score on fire when the hand beats the blind. Heat the score boxes from one pure rule (`burning(...)`, unit-tested), keep the field to bodies and badges |
| Fire / glow drawn as separate sprites placed on a box's edge | A row of candles or grass on top of the box; the effect and the box read as two things | Grow the effect out of the box: a shader rect that overlaps the box's top rows in the box's own face colour (inside its corner cut) and shares its outline, noise rising above with lighter bands toward the hot core; at a pixel canvas, binary alpha, palette colours and stepped time. Make the effect rect the box's first child with `top_level` (containers skip it), so it draws over the box's panel and under its label. Draw nothing inside the box: a root glow behind the number reads as blotches on the text. Close the corners: continue the corner cut upward as the silhouette's limit, keep the lowest row above the box solid, and let the outline pass cover the empty corner pixel beside the box's top row (otherwise face colour touches the background there). Build the silhouette as a height per column, never as a per-pixel noise threshold: a threshold leaves floating pixels and holes that read as a broken flame, and patching gaps afterwards still misses some. Give the heights structure (tongues on a grid, alternating big / small, with dips between them): a smooth noise quantised to whole rows forms long flat shelves ("a loaf"). Colour by shape (face rim, mid layer, hot core) rather than by raw noise (speckles). Tune the noise on a CPU copy of the shader function (a contact sheet of parameter sets × frames) before porting |
| A procedural effect capped by a hard height limit | Tongues that reach the cap are cut flat; a neighbour panel's border at the same height makes it read as cropped | Fade the noise's gain with height so tips die out before the cap; measure on the CPU copy that no pixel ever burns on the last row (hundreds of frames, every intensity); leave layout room so the tips never meet another panel — including the effect's own panel border; measure the tip row against the border row in a capture. Verify a procedural effect with numbers on many frames (floating pixels, holes, flat shelves, pixels on the cap row) as well as by eye: a contact sheet of 4 frames hides the bad frame |
| Negative `z_index` to put an aura behind its unit | The aura vanishes: z order is per canvas layer, so it sinks under the screen background too | Keep z at 0 and order by tree: add the aura pool before the unit pool, and draw badges / labels on a child added last |
| One state class per beat kind (combo, step, strength, charge…) | Many near-identical classes, each with its own tween / skip code | One `Beat` state that takes a `Callable(tween, duration)` and a nominal duration; the view methods add tweeners to that tween |
