# Implementation Plan — Necrodicer (NecroDices)

Status **2026-12-10**. The v2 loop is playable from Night Map through Victory/Game Over, and the
designer has played the Web build. See [the current status](#17-status-2026-12-10) for what is
done and open per milestone. Sections 1–10 describe the historical v1 plan. Section 11 records
the v2 rework; sections 12–16 are dated checkpoints.
Sources: [GAME_SPEC.md](../GAME_SPEC.md) (rules, normative), [ART_SPEC.md](../ART_SPEC.md)
(look and layout, normative), [DECISIONS.md](../DECISIONS.md) (deviations / resolved ambiguity).
This plan says **what gets built, in which order, by which class, and how we know it works**.
It never restates numbers that live in the specs or `data/`.

Calendar: GAME_SPEC §13 is an 11-day plan. Day 1 = **Tue 2026-10-20**, launch buffer =
**Fri 2026-10-30**, Halloween = Sat 2026-10-31. There is no slack: anything not on the
critical path (§8) is cut before a milestone slips.

---

## 1. Player promise and the one question per milestone

> The player rolls spooky dice, **binds them into monsters**, watches a horde of skeletons
> and pumpkins **multiply on screen** as relics fire left to right, and feels clever when an
> order swap turns 2,450 into 2,520 — then pushes one Night further.

| Milestone | The question it must answer (game-design-review rule 3) |
| --- | --- |
| M1 | Are the rules correct and is the baseline curve what the spec assumed? (engineering + sim) |
| M2 | Is one encounter readable and does rolling/binding feel like a decision? (first human play) |
| M3 | Does the shop create builds — do players buy differently on different runs? |
| M4 | Does every relic/boss do what its text says? (engineering) |
| M5 | Is the horde payoff satisfying and fast enough on a phone browser? |
| M6–M7 | Can a stranger learn it without us, and does the curve land (bot ≥ 50% reach Night 4, ≤ 15% win)? |

First human playtest happens at the end of M2, not after polish (game-design-review rule 5).

---

## 2. Architecture (where everything lives)

Layers (skill `godot-architecture`): lower layers never read upper ones; presentation never
mutates the model.

```
App FSM      (Game autoload)      BOOT → TITLE → RUN ⇄ OVERLAYS → GAME_OVER/VICTORY
Run FSM      (core/run_state.gd)  NIGHT_MAP → ENCOUNTER → CASH_OUT → SHOP → NIGHT_MAP … (phase saved)
Encounter FSM(core/encounter_state.gd) TURN_START → AWAIT_INPUT ⇄ REROLLING → COMMIT → TURN_END → COMBAT → RESULT
Interaction  (ui/overlay_stack.gd) pushdown: inspector target pick, tooltip, confirm, settings
Presentation (fx/presentation_queue.gd) queue of skippable states; plays ScoreTrace
```

### 2.1 `core/` — pure logic (RefCounted, no Node; all headless-tested)

| File / class | Owns | Spec |
| --- | --- | --- |
| `json_util.gd` `JsonUtil` | JSON load w/o error spam, float→int narrowing | — |
| `db.gd` `ContentDb` | Load + validate `data/*.json`; recipe table; strings | §9, §5.1 |
| `rules_registry.gd` `RulesRegistry` | Const lists of legal triggers/ops/conds/sources/modifiers/boss rules; validated against data | §9.1 |
| `rng_streams.gd` `RngStreams` | `ROLL/SHOP/ENEMY/BOSS` streams, state save/restore, weighted pick, seeded shuffle | §10.1 |
| `face.gd` `Face`, `die.gd` `Die` | Element + modifier per face; 6 faces; top face index | §2, §4.9 |
| `group.gd` `Group` | `unit_id`, faces (tray order), resolved elements, summon_index; `has_element`, essence | §2 |
| `recipes.gd` `Recipes` | `resolve(faces)`, WILD cartesian resolution w/ tie-break | §5.1, §5.2 |
| `relic_eval.gd` `RelicEval` | DSL interpreter: cond, value, apply; per-phase op legality | §9.1 |
| `score_ctx.gd` `ScoreCtx` | Essence, groups, money, rerolls/summons left, bosses defeated, running P/C, seen units | §5.3 |
| `scorer.gd` `Scorer` | `score(army, run, enc) -> ScoreResult{damage,p,c,trace}`; boss rules EXORCIST / WITCH_HUNTER | §5.3, §5.4 |
| `score_result.gd` `ScoreResult`, `TraceStep` | Trace contract | §5.4 |
| `encounter_state.gd` `EncounterState` | Summon-turn FSM + legality `can(verb)`; commands `toggle_select, reroll, bind, unbind, summon, attack_now, use_consumable`; Bell Ringer shackle; projected damage | §4.2–4.4 |
| `run_state.gd` `RunState` | Money, dice, relics (instances w/ counters, order), consumables, levels, night, encounter idx, equipment, bosses defeated, stats, run phase; `to_dict/from_dict` | §4.1, §7 |
| `night_gen.gd` `NightGen` | Mob/Champion/Boss picks, Enraged rules, equipment offer | §7.2, §6.9 |
| `economy.gd` `Economy` | HP per encounter, cash-out lines, interest, sell prices | §4.5, §6.10, §6.11 |
| `shop.gd` `ShopState` | Stock generation, buy / buy&use / sell / reroll, reroll cost per visit | §4.6 |
| `consumables.gd` `ConsumableFx` | Tome / Sigil / Ink / Spare Die application + targeting rules | §4.7, §4.8 |
| `save.gd` `SaveStore` | `user://run.json` (atomic write), `profile.json`, versioning, test dir redirect | §12.1 |
| `number_format.gd` `NumberFormat` | Short / full formatting | ART §8 |

### 2.2 Autoloads (few, dumb, preload-free)

`Display` (integer-scale canvas fit, D-A08), `Events` (signal bus §10.2), `Settings` (merged defaults), `Audio` (M5), `Game` (owns
`ContentDb`, current `RunState`, scene transitions, App FSM). Boot scene loads data after the
first drawn frame.

### 2.3 Scenes and UI (`scenes/`, `ui/`, `fx/`)

| Scene | Built from | Notes |
| --- | --- | --- |
| `boot/boot.tscn` | — | Preload-free; validates content; shows errors on screen |
| `title/title.tscn` | ART §6.5 | Continue (if save) / New Run / How to Play / Settings |
| `night_map/night_map.tscn` | ART §6.4 | 3 encounter cards, DEFEATED stamp, FIGHT |
| `encounter/encounter.tscn` | ART §6.2 | Top bar, relic bar, enemy zone, battlefield, score panel, essence row, dice tray, pending chips, status row, 4 action buttons |
| `shop/shop.tscn` | ART §6.3 | 3 item cards, equipment card, held consumables, reroll, dice strip, NEXT FIGHT |
| `end/game_over.tscn`, `end/victory.tscn` | §7.3 | Stats + New Run / Title |
| `overlays/*` | ART §6.6 | dice_inspector, cash_out, run_info (recipe book), settings, how_to_play, tooltip, confirm |
| `dev/sandbox.tscn` + `dev/presets.json` | — | Jump into any state (encounter with given dice/relics, shop with stock, big horde) |
| `dev/horde_test.tscn` | ART §9.2.6 | 60 / 240 sprite crowd test |

UI components (`ui/`): `pixel_button`, `die_view`, `group_chip`, `relic_slot` (drag reorder),
`consumable_slot`, `tooltip_panel`, `number_label`, `hp_bar`, `gesture.gd` (tap / long-press
/ drag thresholds), `overlay_stack.gd`. Theme: `ui/theme/pixel_theme.tres` from the 9-slices.

FX (`fx/`): `presentation_queue.gd` + `states/*.gd` (skippable, no `await`),
`combat_player.gd` (trace → timeline, compression to 6 s, speed ×1/×2/×4, tap-to-skip),
`horde_renderer.gd` (pool of 260 Sprite2D, visible-count curve, tiers, LEGION), shaders
`palette_swap.gdshader`, `flash.gdshader`, `dissolve.gdshader`, `outline.gdshader`.

### 2.4 Tools

| Tool | Purpose | Status |
| --- | --- | --- |
| `tools/check_data.py` | Validates data vs spec tables | ✅ |
| `tools/build_manifest.py`, `gen_placeholders.py`, `validate_art.py`, `palette.py` | ART §9 pipeline | ✅ (M0) |
| `tools/test.cmd` → `tests/_run.gd` | Headless suites, `--changed`, case filters | ✅ |
| `tools/run.cmd` | Run the game windowed | ✅ |
| `scenes/dev/display_probe.tscn` | Print scale / canvas for a `--resolution` | ✅ |
| `tools/balance_sim.gd` (+ `.cmd`) | Appendix A baseline (M1) and Appendix B run bot (M7) | M1 / M7 |
| `tools/screenshot.cmd` + `dev/capture.gd` | Sandbox preset → PNG | M2 |
| `tools/export_web.cmd` | Web export to `build/web` | M7 (smoke test in M2) |

---

## 3. Full game flow (screen ↔ state ↔ command)

```
BOOT ─data ok→ TITLE ─New Run→ RunState.new(seed) → NightGen(1) → NIGHT_MAP
NIGHT_MAP ─FIGHT→ EncounterState.new(run, encounter) ─(autosave)→ ENCOUNTER
ENCOUNTER: TURN_START(roll ROLL stream; Bell Ringer shackle BOSS stream)
           AWAIT_INPUT: select ⇄ reroll | bind | unbind | use consumable (inspector overlay)
                        projected = Scorer.score(army + pending)   # same scorer
           SUMMON → COMMIT (SUMMON-trigger counters, GOLD money) → TURN_END → next turn | COMBAT
           ATTACK NOW → COMMIT → COMBAT
COMBAT: result = Scorer.score(army) → state = RESULT immediately → CombatPlayer plays trace
        win → CASH_OUT overlay (Economy.cash_out lines; FIGHT_END relics) → SHOP (autosave)
             after Boss: bosses_defeated+1, night+1, NightGen(night) ; Night 8 boss → VICTORY
        lose → GAME_OVER (delete run save, update profile)
SHOP: buy / buy&use / sell / reroll / equipment / reorder relics / use consumables → NEXT FIGHT → NIGHT_MAP
TITLE ─Continue→ load run.json → route on saved phase (ENCOUNTER restarts from its start)
```

Each arrow is a command on the owning state object; each screen only calls commands and
reads `can_*`.

---

## 4. Milestones and tasks

Task IDs are referenced from commits / reviews. ✅ done · ⏳ in progress · ☐ todo.

### M0 — Scaffold (Day 1, Tue 10-20)

| ID | Task | Status |
| --- | --- | --- |
| M0-1 | Git repo + remote, `.gitignore`, `.gitattributes`, hooks, agent guide, skills | ✅ |
| M0-2 | `project.godot` per ART §2 (+ Compatibility renderer, custom user dir) | ✅ |
| M0-3 | Autoloads `Events/Settings/Audio/Game`; preload-free boot; Title placeholder | ✅ |
| M0-4 | All `data/*.json` transcribed from §6 + `check_data.py` | ✅ |
| M0-5 | Art manifest, palette, placeholder generator, validator | ✅ |
| M0-6 | Test runner + first suites (project settings, data load, recipes) | ✅ |
| M0-7 | Pixel theme from 9-slices; Fusion Pixel font (D-R05) | ✅ |
| M0-8 | Integer-scale display fit for non-16:9 windows (`Display` autoload, D-A08) + probe scene | ✅ |
| M0-9 | Switch to landscape 480×270 (D-A09): settings, DisplayFit, backgrounds 640×300, Title; ART_SPEC §6 layouts rewritten + wireframes (`docs/mockups/`) | ✅ (layouts approved) |

**Accept:** game boots to Title at 480×270 with integer scaling; `gen_placeholders.py`
creates every manifest file; `validate_art.py`, `check_data.py`, `tools\test.cmd` pass.

### M1 — Core rules (Days 1–2, 10-20 → 10-21)

| ID | Task |
| --- | --- |
| M1-1 | `RulesRegistry` + content test: every relic/consumable/equipment/boss row uses legal names; no unused registry entry |
| M1-2 | `Face`, `Die`, `Group`, `Recipes.resolve` + WILD resolution (§5.2, tie-break by unit table index) |
| M1-3 | `RelicEval` (conds, values with `per`, ops, counters, multi-block), `ScoreCtx` |
| M1-4 | `Scorer` + `TraceStep`; `round_half_up` helper; EXORCIST, WITCH_HUNTER in scorer |
| M1-5 | `RngStreams`; `EncounterState` FSM + legality table + commands; Bell Ringer; Inquisitor summons |
| M1-6 | `RunState` skeleton (enough for scorer/encounter: money, dice, relics, levels, bosses defeated) |
| M1-7 | `tools/balance_sim.gd`: Appendix A bot (partitions, greedy) in GDScript over core classes |
| M1-8 | Tests: §5.5 three fixtures; HEX rounding 3→5; 21 pairs / 4 triples / 52 invalid; WILD picks T3; encounter SM guards (§14); determinism: same seed ⇒ identical 100-turn bot log |

**Accept:** fixtures pass (2520 / 2450 / 1620); sim within ±5% of §5.6 (reference Python run
on 2026-10-20: mean 1579, median 1513, p10 924, p90 2346 — seed 1, 20k trials); all recipes
resolve; determinism log identical.

### M2 — Encounter playable (Days 3–4, 10-22 → 10-23)

| ID | Task |
| --- | --- |
| M2-1 | `pixel_theme.tres`, `pixel_button`, `number_label` (+ `NumberFormat` tests) |
| M2-2 | Encounter scene layout per ART §6.2 (regions anchored, containers inside; battlefield takes extra height) |
| M2-3 | `die_view` (body, glyph, modifier badge, select/bound/shackle overlays, roll anim 4×50 ms), tray container |
| M2-4 | `gesture.gd`; tap select, BIND/REROLL/SUMMON/ATTACK NOW wired to commands, `disabled` from `can()` |
| M2-5 | Pending group chips (tap = unbind), confirm overlay "Summon nothing?" |
| M2-6 | Score panel (projected P × C = dmg / HP; ≥ HP → `L2`), essence row, HP bar with projected segment |
| M2-7 | Enemy zone (sprite on pedestal, name, rule chip, HP), relic bar (static), top bar |
| M2-8 | Basic combat result: score → immediate win/lose banner (no horde yet) |
| M2-9 | Sandbox + presets; screenshot runner; web export smoke test on a private itch.io draft page (embed 960×540, fullscreen) |
| M2-10 | Test: projected damage == final damage for scripted encounters (property test over seeds) |

**Accept:** a full encounter can be played and won/lost on Web; projected = final every time.
**Then:** first human playtest (record per game-design-review procedure step 5).

### M3 — Run loop (Day 5, 10-24)

| ID | Task |
| --- | --- |
| M3-1 | `RunState` complete + run phase FSM; `NightGen` (boss rules, no repeat, Night 1 pool, Enraged) |
| M3-2 | Night Map scene; HP from `Economy.hp_for` |
| M3-3 | Cash-out overlay from `Economy.cash_out` lines (interest before payout; unused summons) |
| M3-4 | `ShopState` (weights, rarity, no dup, prereqs, reroll cost per visit, Haggler) + Shop scene |
| M3-5 | Consumables: Tome levels, Sigil/Ink via Dice Inspector overlay (target limits), Spare Die timing; usable in shop + AWAIT_INPUT |
| M3-6 | Equipment effects (dice, summons, rerolls, slots, reroll discount) |
| M3-7 | Game Over / Victory screens + run stats (best damage, most-summoned unit) |
| M3-8 | Debug flags: HP override, money, force shop item (not saved) |

**Accept:** a 24-encounter run completes with debug HP override; money math matches §4.5
(table tests).

### M4 — Content complete (Day 6, 10-25)

| ID | Task |
| --- | --- |
| M4-1 | One isolated scorer fixture per relic (25), incl. Black Grimoire ×1 step, Copycat, Overgrowth counter persistence + sell loses it |
| M4-2 | Fixture/scenario per consumable (18), equipment (8), boss rule (4 + Enraged) |
| M4-3 | Relic drag-reorder (Encounter + Shop; not during playback) → one `reorder` command |
| M4-4 | Tooltips (tap / long-press / hover) for relic, consumable, unit chip, rule, die |
| M4-5 | Witch Hunter disabled-relic look; Bell Ringer shackle overlay; Inquisitor summon count |

**Accept:** every relic / consumable / equipment / boss has a test or scripted scenario.

### M5 — Horde, playback, juice, art, audio (Days 7–8, 10-26 → 10-27)

| ID | Task |
| --- | --- |
| M5-1 | `presentation_queue` + states; `combat_player` timeline (§11.4), compression to 6 s, speed, tap-skip |
| M5-2 | `horde_renderer`: pool 260, visible curve §11.1, tiers §11.2, placement §11.3, LEGION banner |
| M5-3 | Palette-swap shader (Wisp mask + minis), flash, dissolve, Enraged outline + aura |
| M5-4 | Juice per ART §10 (summon pop, clone burst, lunge waves, slam, shake) with reduce-motion profile |
| M5-5 | Final art integration as delivered (anchors approved first, ART §9.2) — files replace placeholders 1:1 |
| M5-6 | Audio: SFX set, rising-pitch counter ticks (+1 semitone/step, cap 12), music after first tap |
| M5-7 | Perf: horde_test at 240 sprites ≥ 55 fps in a desktop browser (integrated GPU laptop), playable on a mid-range Android browser; MultiMesh only if not |

**Accept:** Night 6+ army with C ≥ 10,000 renders ≤ 240 sprites at ≥ 55 fps in a desktop
browser on an integrated-GPU laptop; playback ≤ 6 s at ×1.

### M6 — Persistence, settings, onboarding (Day 9, 10-28)

| ID | Task |
| --- | --- |
| M6-1 | `SaveStore`: atomic run save at encounter start + shop entry; profile; Continue routes on phase |
| M6-2 | Settings overlay (§12.2) persisted in profile |
| M6-3 | Tutorial coach marks (5, first run only, dismissable) |
| M6-4 | How to Play (4 pages, images captured from the game), Run Info recipe book (6×6 matrix + triples + level table) |

**Accept:** kill the tab mid-shop → Continue restores identical state (hash equal).

### M7 — Balance, QA, ship (Day 10, 10-29)

| ID | Task |
| --- | --- |
| M7-1 | Appendix B bot over 1,000 runs; tune `curve.json` / prices only in data |
| M7-2 | QA pass: no console errors; test matrix (desktop Chrome / Firefox / Edge / Safari, itch.io embed + fullscreen, then Chrome Android / Safari iOS landscape) |
| M7-3 | Web export preset (Thread Support off, Compatibility, `index.html`), `tools/export_web.cmd` → zip (< 1,000 files); itch.io page: Embed in page 960×540, fullscreen button, Click to play, Mobile friendly (landscape); app icon, version footer |

**Accept:** bot reaches Night 4 in ≥ 50% and wins ≤ 15% of 1,000 runs; no console errors.

Day 11 (10-30): buffer / launch. Halloween 10-31.

---

## 5. Test plan (maps to GAME_SPEC §14)

| Suite | Covers |
| --- | --- |
| `test_project` | Display/import settings |
| `test_data` | Content loads, recipe table, int narrowing |
| `test_registry` (M1) | Every data row legal; no unused DSL term |
| `test_recipes` (M1) | Matrix §6.3, 52 invalid triples, WILD |
| `test_scorer` (M1, M4) | §5.5 fixtures, HEX rounding, per-relic fixtures, trace last step == result |
| `test_encounter` (M1) | FSM guards, shackle, Attack Now, projected == final |
| `test_determinism` (M1, M3) | Same seed + script ⇒ same log / run hash after 3 Nights |
| `test_shop`, `test_economy` (M3) | No dup relic, prereqs, sell prices, reroll cost, cash-out lines |
| `test_save` (M6) | Round trip equality; Continue mid-encounter restarts with same RNG |
| `test_number_format` (M2) | Boundaries |
| `test_presentation` (M5) | Skip before/mid/after → final look, `finished` once |
| `balance_sim` (M1, M7) | §5.6 baseline; Appendix B run stats |

Evidence kinds stay separate (game-design-review rule 2): tests = correctness, sim = balance
pattern, playtest notes = fun.

---

## 6. Risks and mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| 11 days to Halloween, no slack | Miss the trend | Critical path §8; cut list §7; human playtest at M2, not later |
| `aspect=expand` + `scale_mode=integer` engine bug (godot#92055) | Jumping / inconsistent letterbox on resize | **Resolved in M0** (D-A08): aspect `keep` + `DisplayFit` canvas size; re-check in the itch.io embed + fullscreen in M2 |
| Layout proposal rejected late | Rework of every screen | Approve ART_SPEC §6 wireframes before M2 starts (M1 is pure logic, unaffected) |
| Web perf with 240 sprites + tweens | Choppy climax on phones | Pool from day one; perf check early in M5; MultiMesh fallback |
| Final art not ready | Ship with placeholders | Placeholder pipeline passes validator; art swaps 1:1; anchors approved first |
| Font coverage | Fusion Pixel subset is Latin only | **Resolved in M0** (D-R05, OFL); re-subset only if Vietnamese localization is pulled in |
| Night 8 HP (×110 baseline) unreachable or trivial | Curve wrong | M1 sim baseline; M7 Appendix B bot tuning in data only |
| One-loss-ends-run feels punishing | Low retention | Projected damage always visible + Attack Now; watch in M2/M3 playtests (design question, not code) |
| Mobile cold start | Blank screen seconds on low-end | Preload-free boot (done); keep autoloads light |

---

## 7. Cut list (in order, if a milestone slips)

1. Discovery-gated recipe book, endless, seed entry (already stretch).
2. WILD cycle-in-chip (stretch §5.2).
3. Enraged aura VFX → red modulate only.
4. How-to-Play images → text pages.
5. Clone-burst per sprite → per group.
6. Music → SFX only.

Never cut: projected damage, recipe book, save/continue, tap tooltips, determinism.

---

## 8. Critical path

`ContentDb → Recipes → RelicEval/Scorer → EncounterState → Encounter screen → RunState/Shop →
Save → Web export`. Horde/juice (M5) and onboarding (M6) hang off it and can be parallelised
once M2 lands (separate files: `fx/` vs `scenes/overlays/`).

---

## 9. Progress log

| Date | Done |
| --- | --- |
| 2026-10-20 | M0: repo + remote, skills (reused 6 from necwarband/necdrawmancer, added 4), agent guide, project.godot, autoloads, boot, data JSON + checker, art pipeline + 169 placeholders (`ART OK`), test runner (8 cases green), Title renders at 270×480 (movie-maker capture). Appendix A baseline reproduced in Python. |
| 2026-10-20 | Display switched to `keep` + integer + DisplayFit (D-A08, probe-verified); Fusion Pixel font (D-R05); 13 cases green. |
| 2026-10-20 | Switched to landscape 480×270 + itch.io-first (D-A09, D-A10): settings, DisplayFit (both axes, ≤ 640×300), 640×300 backgrounds, Title relayout, ART_SPEC §6 rewritten with wireframes; 12 cases green. |
| 2026-10-20 | M1–M7: core rules + tests, all screens and overlays, presentation / horde, final art (4 generator modules), audio, save / settings / tutorial / how-to, content fixtures, balance tuning, web export preset. 56 core cases + 6 UI flows green. |

---

## 10. Status by milestone (2026-10-20)

| M | State | Evidence | Left |
| --- | --- | --- | --- |
| M0 | ✅ | Boots to Title at 480×270 integer scale; `ART OK`, `DATA OK` | — |
| M1 | ✅ | `test_scorer` §5.5 fixtures 2520 / 2450 / 1620; `test_recipes` 21 pairs, 4 + 52 triples, WILD; `test_encounter`; determinism test; Appendix A in GDScript over 20k trials: mean 1579, median 1513, p10 928, p90 2340, 5.2 groups (spec ±5% ✓); `test_sim` regression | — |
| M2 | ✅ | Encounter screen per ART §6.2; `ui_test` drives roll → select → BIND → ATTACK through the real buttons; projected == final over 30 seeds (`test_encounter`) | Human playtest of one encounter (not run yet) |
| M3 | ✅ | Night Map, cash-out, Shop (buy / buy & use / sell / reroll / equipment), consumables + Dice Inspector, Game Over / Victory; cash-out lines tested; full runs played by the bot | — |
| M4 | ✅ | `test_content`: every relic (25, with / without), consumable (18), equipment (8), boss rule (5); relic drag-reorder (TopBar drag & drop → `RunFlow.reorder_relic`) | — |
| M5 | ✅ (desktop) | PresentationQueue + CombatPlayer (timeline compressed to 6 s, ×1/×2/×4, tap-skip), HordeRenderer (pool 260, §11.1 curve, tiers, LEGION), enemy flash / dissolve / Enraged shader, juice with reduce-motion, final art (units, enemies, dice, icons, backgrounds, VFX, logo), procedural SFX + 2 music loops | Frame-time check on a mid-range laptop browser and an Android browser (needs the Web build) |
| M6 | ✅ | Atomic run save at encounter start + after every shop command (D-G03), Continue routes on the saved phase (`ui_test continue_restores_shop` = identical state), Settings overlay, 5 coach marks, How to Play (4 pages, images captured from the game), Run Info recipe book | — |
| M7 | ◐ | Balance: Appendix B bot 1,000 runs → 55.7% reach Night 4, 0.2% win (D-G02); Web release exported with the 4.6.3 templates (`build/roll_the_bones_web.zip`, 10 MB, 9 files, `index.html` at the root); local smoke test in a browser: Title → New Run → Night Map → Encounter, no console errors | Upload to a draft itch.io page (embed 960×540 + fullscreen), browser QA matrix, human playtest |

### Next steps (in order)

1. ~~Install the 4.6.3 export templates, export, local smoke test~~ (done 2026-10-20).
2. Human playtest (game-design-review procedure step 5): one full run, note the memorable moment,
   friction, and whether Bell Ringer / Inquisitor HP still feels fair.
3. Draft itch.io page; QA in Chrome / Firefox / Edge / Safari; check audio unlock and saves in the iframe.
4. Performance check of `horde` preset in a browser; MultiMesh only if < 55 fps.

---

## 11. v2 — gameplay rework (2026-10-23)

Why: the first designer playtest (2026-10-23) found the soldier count incoherent (one combined
hand per fight), "4 dice, take 2" too easy, relics written for per-group triggers that the flow
did not have, and no anticipation in the roll / confirm / combat beats. GAME_SPEC v2.0 + D-G06…
D-G13 are the answer; the designer approved the draft with changes (all dice rolled every summon,
2 rerolls / 3 summons, Balatro money first, runes as face upgrades, no poker words).

```text
Player promise: roll a handful of bone dice, pick the ones that make a combo, watch the squad
  rise and its numbers bounce as dice and trinkets fire left to right, then send the army
  crashing into the hunter.
Biggest untested assumption: three squads + one resolve feel like one exciting fight, not three
  disconnected scores.
Smallest playable test: Night 1-2 with the v2 rules and placeholder-quality new art. Pass: a
  playtester can say why a squad was big and wants to roll again.
```

| M | Delivered | Evidence | Left |
| --- | --- | --- | --- |
| V2-M1 core | faces with points + runes, `Combos.detect` (WILD / TOMB), `Squad`, squad scorer + resolve, battle FSM (AWAIT_ROLL / PICK / DONE, explicit ATTACK since D-G14), luck / glass / counters at commit, spoils, market (cards, coffers, open coffer saved), potions / gems, gear, data v2, `tools/check_data.py` v2 | 58 headless cases green (§5.6 worked example 1,441; every trinket isolated; preview = summon over 30 seeds; determinism; save round trip) | — |
| V2-M2 battle screen | pick tray, squads list, ROLL / SUMMON button, REROLL, element pips, banner / slam, number pops | `ui_test win_loop` drives ROLL → pick → SUMMON → spoils through the buttons; captures `cup`, `encounter`, `summoning` | human playtest |
| V2-M3 market | card kinds, coffers + Coffer overlay, gear card, loadout | `ui_test coffer_take`; captures `shop`, `shop_coffer` | — |
| V2-M4 art | 32 units (6 legends 32×32), 30 trinkets, 17 potions, 8 gems, 12 coffers, 13 gear, 8 rune bodies + tiles, points badges, flame VFX, how-to pages re-captured | `ART OK (233 files)` | designer repaint |
| V2-M5 juice | staggered roll landing, per-die / rune / trinket bounce + pops, clone bursts, one charge per squad with HP drain, win / lose banners | captures `summoning`, `charge`, `horde`, `result` | frame-time check in a browser |
| V2-M6 balance | curve + boss multipliers by bot (D-G13) | 1,000 runs: 60.2% Night 4, 3.4% win; Night 1 Mob 97% | human playtest, web export |
| V2-M7 scoring beat | Latin-square starting dice (D-G15), trinket-major scoring order (D-G16), Balatro-style summon playback: lit / dimmed summoned dice, left→right shakes, trinket turns, chain speed-up 5 % per step, floor 50 % (D-P01) | 62 headless cases (`test_trinket_turns`, Latin square over 4 seeds, `playback` timing); captures `summoning`, `summon_relics`; 1,000 runs after the change: 60.2% Night 4, 3.1% win | human playtest of the feel at ×1 / ×4 |

## 12. November checkpoint (2026-11-29)

- **11 Nov.** Necrodicer title and logo, die-body UI kit, designer art ownership lock.
- **26 Nov (`d2cf1ee`).** Score fire replaces unit auras. Ectoplasm Blob, Rainbow Hydra, Flytrap,
  Static Cat and Thunder Beetle enter the roster under their existing IDs.
- **29 Nov.** Hunter title colour now signals rank on Night Map and in Battle. Enraged aura and
  sprite tint were removed. Enraged titles drop a leading `The` from the base name. Art validation reports six designer style exceptions in 238 files.
- **Art review.** Thunder Beetle renamed to Scarab. The approved dorsal Scarab and profile
  Static Cat sprites are in `assets/`.
- **Automated QA.** Godot 4.6.3 passes 68 core cases and 10 UI cases. `tools\ui_test.cmd --replay`
  runs two seeded playthroughs through the scene controls: six battles at normal HP (including
  unskipped playback, market reroll and Continue with an open coffer), and all 24 at 2% debug HP through Victory.
  The Game Over smoke case also exercises cancelling a premature Attack. The replays log each
  seed, encounter, damage, HP and summons remaining and use the UI test save directory.
- **Open.** The designer owns the manual playtest. Web export, itch.io browser QA and frame-time
  measurements still need evidence from a current build. Track the remaining art batches in
  [ART_REWORK_PLAN.md](ART_REWORK_PLAN.md#5-batches).

## 13. Desktop Web playtest build (2026-12-09)

- Exported `84e65d1` with Godot 4.6.3 and the single-threaded Web release preset.
- Local build and ZIP are in `build/playtest-84e65d1/`. The ZIP has nine files with
  `index.html` at the root. Serve the build with `Serve Necrodicer.cmd` on port 8063.
- Chrome smoke test covered Title → Night Map → first battle → Roll → Summon with no
  console errors. Core, UI, data and art checks passed.
- Designer playtest, itch.io iframe QA and browser frame-time measurements are open.

## 14. December playtest feedback pass (2026-12-09)

- One scored preview feeds the Battle panels on each refresh. Retain tray indices for
  picking and scoring. Inspect and Market face rows are sorted by points.
- The Codex shows six Special Combinations with the repeated core first in every row.
  Fumble, Bulk and Reward are display terms. Battle and Market use the shorter copy,
  new rarity colours and Gem/Rune feedback, and the four tutorial images were recaptured.
- Special units have grounded 32–64 px silhouettes and coloured outlines. Bulk numbers
  remain in group inspection. Shake belongs to Attack impacts. Added battle and boss loops,
  victory/defeat stingers and two special group sound cues.
- Across 1,000 fixed-seed bot runs, baseline reached Night 4 in 60.2% and won 3.1%.
  With six Rituals and original HP, 69.4% and 7.9%. With six Rituals and the 20% higher
  Night 2–8 base HP, 59.7% and 3.1%. In the final sample, 98.3% beat the first Mob.
- Final desktop Web build is in `build/playtest-2026-12-09-final/`, served locally on
  port 8064. Chrome smoke covers Title → Battle → Spoils → Market → reload and Continue.
  Manual playtest is for verifying the submitted feedback and reporting remaining defects.

## 15. December playtest follow-up (2026-12-09)

- The lethal indicator uses baked frames, and a UI regression test exercises the third and
  fourth picks for Duo and Ritual plus deselection. Attack score and controls have separate
  vertical space. How to Play numbers each page and uses complete UI clusters.
- Dice and coffers unlock at the first Night 3 Market. At unchanged HP, 1,000 `SIM` bot
  runs reached Night 4 in 40.3% and won 2.1%, down from 59.7% and 3.1% in the previous pass.
- Rainbow uses six appearances and an independent stream. Battle/Boss use separate
  arrangements, winning a fight starts the Victory cue, and special attacks use a dedicated hit.
- 73 core cases and 12 UI cases passed, including a real-HP replay through Night 2 and a
  24-battle reduced-HP replay through Victory. The updated Web export is
  `build/playtest-2026-12-09-r2/` on port 8065. Headless Chrome reached Spoils, Market and
  restored the save via Continue. Listening and performance on the designer's setup remain open.

## 16. Rainbow art checkpoint (2026-12-09)

- Bone Mammoth, Fire Hydra, Volt King Dragon, Ice Yeti, Leaf Druid and Metal Iron Boar
  are wired into Battle and Codex. Fire uses the original two-frame Hydra sheet.
- Briar Mimic and Cinder Manticore ship with the designer's latest edits. The three
  designer sheets retain their pixel hashes and art ownership. Rainbow keeps its
  existing elemental pool and scoring identity.
- Review build: `build/playtest-2026-12-09-rainbow/`. The designer's colour pass is next.
- Reviewed three silhouette revisions. Retained the first Mammoth and Druid for the
  designer's next pass. The accepted Iron Boar uses the revised low snout and bristled
  shoulders. Pose references:
  [Natural History Museum mammoth](https://www.nhm.ac.uk/discover/were-all-mammoths-woolly.html),
  [National Archaeological Museum centaur](https://www.namuseum.gr/en/monthly_artefact/that-monstrous-host-of-double-form-man-joined-to-steed-1/),
  [Mammal Society wild boar](https://mammal.org.uk/british-mammals/wild-boar).

## 17. Status (2026-12-10)

Checks on `30baa3f`: `DATA OK`, `ART OK (247 files, 8 designer style exceptions)`, 73 core cases
and 12 UI cases passed. Balance targets now follow the designer's curve (D-G19).

| M | State | Evidence | Left |
| --- | --- | --- | --- |
| V2-M1 core | ✅ | 73 headless cases | — |
| V2-M2 battle | ✅ | Designer Web playtest; feedback passes §14–15 | Written playtest record (below) |
| V2-M3 market | ✅ | `ui_test` replays through Market, reroll and Continue | — |
| V2-M4 art | ◐ | All units in `assets/`; Rainbow six silhouettes (D-A24) | Designer colour pass on Rainbow; [art batches](ART_REWORK_PLAN.md#5-batches) 6b (dice extras, glyphs) and 7b (`bg_map`, `shop_decor`) not started |
| V2-M5 juice | ◐ | Captures; battle / boss loops, stingers, special cues | Browser frame-time; listening on the designer's setup |
| V2-M6 balance + Web | ◐ | 1,000 runs: 98.3% Night 1 Mob, 40.3% Night 4, 2.1% win, Night 2 ends 31.9% (D-G19 ✓); Web export and Chrome smoke (§15) | itch.io draft page, iframe and fullscreen QA, browser matrix |

- **Playtest record.** The feedback was fixed, but no record yet says what the run felt like:
  the memorable moment, whether the player wanted another run, and what became routine. Fill the
  record in the `game-design-review` skill after the next session, ideally with a player who has
  not seen the game.
- **Release date.** The 2026-10-30 Halloween target has passed; no new date is set. Choose one
  before cutting art batches 6b / 7b or the Android frame-time check.
- **Under review (not adopted).** Story through four named bosses (a lich returns for revenge and
  finds the kingdom taken by an alien power) and a Codex that reveals entries once seen. They
  become tasks only after a decision row in DECISIONS.md.
- **Next.** The work before and after the itch.io release is in [RELEASE_PLAN.md](RELEASE_PLAN.md).
