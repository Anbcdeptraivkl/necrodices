# Finalize Before Release — Necrodicer

Status **2026-12-10**. The v2 loop is complete and the designer has played the Web build
([IMPLEMENTATION_PLAN §17](IMPLEMENTATION_PLAN.md#17-status-2026-12-10)). This plan covers what is
left before a public itch.io release and the first two updates after it. Rules stay in
[GAME_SPEC.md](../GAME_SPEC.md); a proposal below becomes work only after a decision row in
[DECISIONS.md](../DECISIONS.md).

Owner: **D** = designer, **A** = agent. Task IDs are used in commits and reviews.
✅ done · ⏳ in progress · ☐ todo.

## 1. Why release on itch.io first

- itch.io does not promote games by algorithm. Plays come from outside links, devlogs and a
  front-page feature, which cannot be planned. Treat the release as a free browser build that
  brings in strangers and feedback, not as revenue.
- The genre is crowded: about 43 games tagged `balatro-like` and 684 tagged `dice` + `roguelike`
  (2026-12-10). Of the first 15 of each list, none is about summoning undead. Lead with that.
- The Halloween date (2026-10-30) has passed. The lich story (Update 1) frees the game from the
  season.

**Pitch.** *Roll bone dice. Raise an undead horde. Crush the hunters — and whatever ate the
kingdom.*

**What sells it, in order.**
1. The horde: Power × Count becomes a visible army of up to hundreds of units charging the hunter,
   with the burning score.
2. An open theme: a necromancer dice roguelike.
3. A roster to collect: 39 units, with Ritual and Rainbow forms.
4. Hand-drawn pixel art, plays in the browser, one run is eight Nights.

**What is missing.** A reason to play again (the profile stores only runs, wins and best Night),
a story or a named enemy, and any play evidence from someone who is not the designer.

## 2. Gate 0 — decisions (D, before Gate 1 work starts)

| ID | Decision | Default if not decided |
| --- | --- | --- |
| G0-1 | Release date for the itch.io build | Choose after R-2 |
| G0-2 | Price: free or pay what you want | Free, with donations allowed |
| G0-3 | Story in the release or in Update 1 | Update 1 |
| G0-4 | Art batches 6b (dice extras, glyphs) and 7b (`bg_map`, `shop_decor`): ship, cut or delay | Delay to after release |
| G0-5 | First-run difficulty: keep the D-G19 curve or soften Night 2 for new players | Decide on R-2 evidence |

## 3. Gate 1 — release build (must have)

| ID | Task | Owner | Done when | State |
| --- | --- | --- | --- | --- |
| R-1 | **Codex Discovery.** Monsters, trinkets, potions, gems, runes, gear and hunters stay hidden (silhouette, `???`) until first seen in any run: summoned, shown in the Market or fought. Combos stay visible: they are rules. Counter per tab (`23/39`). Stored in `profile.json`; never resets with the run. Like Balatro's Discovery stage, without its Unlock stage | A (rule: decision row + GAME_SPEC; art for the silhouette: D approves) | Core test: seen set survives save / load and a new run. UI test: an unseen entry shows no name or text. Capture of a half-discovered Codex | ☐ |
| R-2 | **Stranger playtest.** 3–5 players who have not seen the game play the Web build; fill the playtest record in the `game-design-review` skill for each | D | Records answer: the memorable moment, whether they wanted another run, where they quit, what became routine | ☐ |
| R-3 | **Fixes from R-2.** Only defects and confusion; new features go to Updates | A + D | Every R-2 defect closed or logged as a known issue | ☐ |
| R-4 | **Rainbow colour pass** (D-A24) | D | `ART OK`; designer sign-off | ☐ |
| R-5 | **Web QA on itch.io.** Draft page (restricted), embed 960×540 with the fullscreen button. Check Chrome, Edge and Firefox on desktop; Chrome on Android if mobile is listed. Audio starts after the first click. Save and Continue survive a page reload inside the itch iframe. Browser frame-time during the largest horde | A (checklist, build) + D (devices) | Checklist filled with browser / OS / result; no console errors; frame-time recorded | ☐ |
| R-6 | **Version on the title screen** (`config/version` 0.0.1 → release number) so feedback names the build | A | Title shows the version; the release ZIP name matches it | ☐ |
| R-7 | **Store page kit.** Cover 630×500, 4–5 screenshots, one GIF (horde growing + burning score), short description with the pitch, tags (`necromancer`, `dice`, `roguelike`, `balatro-like`, `pixel-art`, `deckbuilder`), controls, credits and font licence (OFL) | A (captures, draft text) + D (choice, voice) | D approves every image and the text | ☐ |
| R-8 | **Release build.** All checks green, Web export, upload, public page, first devlog | A + D | Public itch.io page plays to Victory in the browser | ☐ |

Order: R-1 and R-4 in parallel → R-2 → R-3 → R-5, R-6, R-7 → R-8.

## 4. Update 1 — the lich's story (proposed, needs G0-3 and a decision row)

A lich, sealed by the kingdom decades ago, wakes for revenge and finds the kingdom taken by a
power from beyond the stars. The story is told indirectly, never in cutscenes.

| ID | Task | Owner | Done when |
| --- | --- | --- | --- |
| S-1 | **Lore outline:** the lich, the kingdom, the invader; one sentence per Night | D (A drafts on request) | D approves |
| S-2 | **Four named bosses** added under new IDs (existing IDs never change): The King, The Hero, The Brain (Parasite Host), The True King (Alien Lord). Each has a rule that changes what the player does, not only HP. Starting ideas: The King forbids one element per summon; The Hero survives the strongest squad once; The Brain parasitises one die; The True King has two phases or reuses earlier rules. Suggested Nights 4 / 6 / 7 / 8 | D (rules) + A (data, core, tests) | `test_content` covers each rule with and without; bot rerun meets GAME_SPEC §12 |
| S-3 | **Boss sprites** | D | `ART OK` |
| S-4 | **Corruption by Night:** from Night 3, hunters gain eyes / tentacles and one new accent colour, stronger each Night | D (art) + A (tint / variants in code if chosen) | Captures of Nights 1, 4 and 8 side by side |
| S-5 | **Indirect lore:** one intro line per named boss, a lore entry in the Codex revealed when the boss is beaten (builds on R-1), a short ending text after the True King | D (voice) + A (wiring) | Text in `data/text`; UI test reaches the ending |
| S-6 | Balance rerun with the new bosses | A | §12 targets met; DECISIONS row |

Frame the invader as cosmic, eldritch magic rather than science fiction: it keeps the pixel
Halloween palette coherent and fits the dark-fantasy trend.

## 5. Update 2 — a reason to play again (proposed)

| ID | Task | Owner | Done when |
| --- | --- | --- | --- |
| U-1 | **Starting grimoires:** 3–4 alternative starting dice sets, each unlocked by a Night reached or a win (Balatro's decks as the reference). This is the Unlock stage that R-1 left out | D (sets) + A (data, profile, Title picker) | Each grimoire tested; bot run per grimoire |
| U-2 | **Unlock toasts and Codex progress** on Game Over / Victory | A | Capture |

No idle or clicker layer: the horde already gives the "number goes up" feeling, and a borrowed
idle loop would not fit the rest of the run (`game-design-review` rule 6).

## 6. After release — Steam gate

Consider a Steam page only when itch.io shows that players come back: repeat plays, ratings and
comments, not page views. If yes, open the Steam page early for wishlists and aim for the next
Steam Next Fest (check its dates then).
