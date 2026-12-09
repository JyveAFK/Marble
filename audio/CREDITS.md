# Audio credits and licences

Every sound and the music loop in this folder were synthesised from scratch by
`tools/audio/make_sounds.py` (sine partials, filtered noise and simple envelopes, no samples
or third-party material). They are released under **CC0 1.0** (public domain dedication),
so they can ship in any build with no attribution needed. Re-run the script to rebuild them.

| File | What it is |
|---|---|
| sfx/roll_loop.wav | Rolling rumble, looped per marble; volume and pitch follow speed |
| sfx/clack_1..3.wav | Marble hitting marble |
| sfx/peg_1..2.wav | Marble tapping a peg |
| sfx/thud_1..2.wav | Landing on / knocking the channel, start gate |
| sfx/diverter.wav | Glancing off a diverter board or a switch gate |
| sfx/switch_flip.wav | Toggle / sweep switch changing route |
| sfx/funnel_hit.wav | Bumping the funnel bowl |
| sfx/countdown_beep.wav, sfx/go.wav | Start countdown (3, 2, 1) and gate opening |
| sfx/finish_bell.wav | First marble over the line |
| sfx/finish_chime.wav | Your marble over the line |
| sfx/results.wav | Results screen |
| music/race_loop.ogg | 16-bar race music loop (124 bpm, A minor) |

To swap in recorded or licensed sounds later, keep the file names (or edit
`audio/sound_bank.gd`) and add each source and licence to this table.
