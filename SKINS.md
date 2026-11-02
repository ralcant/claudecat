# Skins

A skin is one JSON file that sets the cat's colors and, if you like, everything it says.
Every field is optional: anything you leave out falls back to the default tabby.

```json
{
  "name": "Mochi",
  "pattern": "tabby",
  "colors": {
    "fur": "#A48C70",
    "stripe": "#4E4034",
    "cream": "#EAE0D0",
    "paws": "#B8A387",
    "ears": "#E3AA9B",
    "nose": "#CC8270",
    "eyes": "#C9BE5E",
    "outline": "#2B221B",
    "whiskers": "#FFFFFF"
  },
  "text": {
    "working": ["Kneading your tokens…", "Supervising."],
    "needsYou": "Mochi needs a human.",
    "done": ["Purrfect. Back to you."],
    "petting": ["prrrrr… right there"],
    "annoyed": ["Hey! Not the tail."],
    "sleepy": ["Resting my eyes…"]
  }
}
```

| Field | What it does |
|---|---|
| `name` | Shown by `claudecat skin` |
| `pattern` | `"tabby"` draws stripes, the forehead M and a ringed tail. `"solid"` draws none |
| `colors.fur` | Main coat |
| `colors.stripe` | Stripes (tabby only) |
| `colors.cream` | Muzzle, chin, chest and the light fur around the eyes |
| `colors.paws`, `ears`, `nose`, `eyes` | As named. `ears` is the pink inside the ear |
| `colors.outline` | Line color. Use a lighter one for very dark cats so they stand out on the dark card |
| `text.working` | Lines shown while Claude thinks without running a tool. Tool activity ("Editing upload.ts") always wins |
| `text.needsYou` | Shown when Claude is waiting for you and Claude Code gives no reason |
| `text.done`, `petting`, `annoyed`, `sleepy` | One line is picked from each list |

## Using a skin

```bash
claudecat skin                    # list built-ins and show the current one
claudecat skin tuxedo             # built-ins: tabby, ginger, tuxedo, void, grey
claudecat skin ~/Downloads/mochi.json
claudecat skin ~/Downloads/mochi.zip   # a zip with one .json inside also works
claudecat skin reset
```

The overlay picks up a new skin within a second; there's nothing to restart.

## Making one with Claude

With the plugin installed, run `/claudecat:skin` in Claude Code and attach a photo of your cat
(or describe it). Claude writes the skin, switches to it, renders a preview and adjusts it.
Without the plugin, paste this file into any Claude chat with a photo and ask for a skin.

To share a skin, send the .json file.
