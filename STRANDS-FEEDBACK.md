# «Нити»: the owner's feedback, in order

The dictation level style "Нити" (`GeniusTyper/Dictation/Strands.swift`) has been redone many times
on 2026-11-21/22. Every verdict of the owner's is kept here, so a new attempt does not repeat a
rejected one. **Read this before changing the style; add each new verdict at the end.**

References: two iPhone screen videos of the owner's (not in the repository):
1. iPhone dictation bar: a dot matrix, two strands braiding into lenses; in silence a flat line,
   speech opens a lens in the middle that spreads to both ends in ~0.5 s, the lenses drift right
   (~1 wave a second), a pause closes them to the middle. The strands have **no common axis**:
   the braid's middle bends too, lenses differ in size.
2. An app's voice line (single dotted line, liked on 2026-11-21): its newest end moves up and
   down with the voice all the time, like a chart recorder's pen, and what it drew runs right at
   about half the field a second. Lively, irregular shapes, clearly following the speech.

## What the owner wants (constant across all rounds)

- Lively: the motion must show the dynamics of speech (loudness, syllables, beats, hiss) at once.
- Not jerky or trembling, but not over-smoothed either.
- Crisp on the owner's 1× external monitor; no blur, no glow.
- No dots (asked 2026-11-21), smooth lines.
- Do not change the pill size unasked.

## Rounds and verdicts

| # | What was tried | Verdict |
|---|---|---|
| 1 | 0.24.0: three thin strands on a dot matrix (1.5 pt dots), glow | Blurred band on the monitor; strands lay flat in quiet speech |
| 2 | Extra strands lighting up on sudden sounds | "Look silly" |
| 3 | Strands with their own pace | "Live their own life", not responsive; asked to go back |
| 4 | Bigger dots (0.24.1, 2 pt / 3 pt grid), two mirrored strands | "Blurry, ugly"; then "pixels that don't even move, not crisp" |
| 5 | Ropes swinging in place | "Like someone doing CrossFit battle ropes"; reference flows left → right |
| 6 | Smooth lines, lenses opening from the middle, drifting right, pace by syllable rate, hiss ripple, dots in lenses | "Not bad", but wanted: faster when dictating faster, beats and hiss visible, no dots |
| 7 | Same, no dots; pace by speech rate + a speed-up on each sudden sound | "Jerky", speeds up in bursts; "one axis, primitive" |
| 8 | Smoothed pace, braid's middle bending (rope, no common axis) | "Bends but stands still"; a short phrase barely moves; speeds up only after a while |
| 9 | Trace of the voice running right at one speed (even sine scaled by loudness) | "Dead: frozen and floating" |
| 10 | Two pens following the voice with an underdamped spring, alternating kicks, 9 Hz hiss ripple | "Trembling like a shaking dog / jelly" |
| 11 | Same, smoothed drive, well damped spring, no ripple | "Too slow and smooth, dead, shows no speech dynamics" |
| 12 | Lively pens (between 10 and 11) seen through a glass drum: middle magnified, edges squeezed, as if a disc with marks were rotating (the owner's idea, 2026-11-22) | **Liked**: "прикольно, необычно, гипнотизирующе, залипательно". Keep the drum rounding |
| 13 | Round 12 drawn as a dot matrix like reference 2: 2 pt dots 3 pt apart, 40 × 9 in the 120 × 30 pt field, lit dots on a faint grid | "Too small, can't make anything out, practically no detail" (2026-11-22) |
| 14 | Options side by side: finer grid in the same field (60×15), a bigger field (200×40, 66×13 / 100×19 dots), the drum in lines in both sizes | "Complete nonsense, unusable". **The pill stays its size.** The pen-driven lines (round 12 too, on a second look) are "crooked, ugly, ridiculous" (2026-11-22) |
| 15 | Smooth regular braid (sine strands crossing a bending middle, as in rounds 6–8) on the glass drum, turning at one steady speed; the voice sets the braid's size at once, beats spread from the middle | Shapes fine, but "too smooth, sluggish, doesn't show the voice's dynamics, just a smooth line" (2026-11-22) |
| 16 | Round 15 with the braid's size set mostly by each syllable (not the steady loudness), less smoothing, beats pop the lenses, strands react differently, brightness follows the voice | (waiting) |

## Lessons

- What the owner liked: round 6 (smooth regular lenses, "not bad") and the glass drum's rounding
  (round 12). What they disliked in round 12 on a closer look: irregular pen-drawn shapes.

- Judge by a real-size render made with the app's code on the owner's monitor, not an enlarged
  web preview (round 1).
- Speed changes that follow speech must not lag (round 8) nor jump (round 7); a constant speed
  with the voice drawing the shape avoids both.
- Anything oscillating on its own clock (a ripple at 9 Hz, a ringing spring) reads as trembling
  (round 10); smoothing everything kills the speech (round 11). The voice must drive the shape
  directly, with only enough smoothing to take the microphone's raggedness out.
