---
description: Make a claudecat skin from a photo or description of a cat, or switch skins
argument-hint: "[describe your cat, attach a photo, or name a built-in skin]"
---

The user wants to change how their claudecat looks or talks. Their request: $ARGUMENTS

The claudecat binary is `"${CLAUDE_PLUGIN_ROOT}/bin/claudecat"`.

- If they named a built-in skin (tabby, ginger, tuxedo, void, grey, calico, tortie, cow) or asked to reset, run
  `"${CLAUDE_PLUGIN_ROOT}/bin/claudecat" skin <name>` (or `skin reset`) and stop.
- Otherwise make a new skin:
  1. Read `${CLAUDE_PLUGIN_ROOT}/SKINS.md` for the format.
  2. From the photo or description, pick colors that match the cat: base fur, stripe color (or
     `"pattern": "solid"` if it has no stripes), the lighter muzzle/chest/belly color, paw color,
     inner-ear pink, nose, eye color, and a dark outline (claudecat adds a glow around dark
     cats on its own). For calicos, torties and spotted cats, add
     `patches` in the spots SKINS.md lists. Use the cat's name if they gave one. Add a few
     lines of `text` in the cat's personality if they described it; otherwise leave `text` out.
  3. Write it to `~/.claude-cat/skins/<name>.json` and run
     `"${CLAUDE_PLUGIN_ROOT}/bin/claudecat" skin ~/.claude-cat/skins/<name>.json`.
  4. Run `"${CLAUDE_PLUGIN_ROOT}/bin/claudecat" snapshot` and look at the PNGs it writes to
     `~/.claude-cat/preview/` (working.png, petting.png, annoyed.png). Compare with the photo and
     adjust the colors once if something is clearly off.
  5. Tell the user the skin is active, and that they can share the .json file with friends, who
     install it with `/claudecat:skin` or `claudecat skin <file>`.
