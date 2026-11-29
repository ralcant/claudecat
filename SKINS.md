# Make it look like your cat

A skin is one small JSON file: your cat's colors, its name, and (optionally) the things it
says. There are three ways to make one. All of them end with the same command:

```bash
claudecat skin ~/Downloads/mochi.json
```

The cat on your screen changes within a second. To share your cat with a friend, send them the
file.

## 1. With the plugin: one command

In Claude Code, run:

```
/claudecat:skin
```

and attach one to three photos of your cat (or describe it: "grey with white socks and green
eyes, her name is Mochi, she's dramatic"). Claude picks the colors, writes the skin, switches to
it, renders a preview of the cat in a few poses, compares it with your photos and adjusts it.

## 2. With any Claude chat (claude.ai, the desktop app, the mobile app)

1. Start a new chat and attach one to three photos of your cat. Good photos:
   - one facing the camera, showing the face and eye color;
   - one showing the coat from the side or back (stripes, patches);
   - daylight if you can; lamps make fur look orange.
2. Paste this prompt, filling in the name and personality line:

   ````
   Make a "claudecat" skin for my cat from these photos. Reply with only a JSON file in this
   format, no commentary:

   {
     "name": "<my cat's name>",
     "pattern": "tabby" or "solid",
     "colors": {
       "fur": "#RRGGBB",       main coat color
       "stripe": "#RRGGBB",    stripe color (tabby only)
       "cream": "#RRGGBB",     muzzle, chin, chest and the light fur around the eyes
       "paws": "#RRGGBB",
       "ears": "#RRGGBB",      the pink inside of the ears
       "nose": "#RRGGBB",
       "eyes": "#RRGGBB",      iris color
       "outline": "#RRGGBB"    line color
     },
     "text": {
       "working": ["5-8 short lines the cat says while it waits"],
       "needsYou": "one line for when it needs my attention",
       "done": ["2-3 lines for when the work is finished"],
       "petting": ["2-3 lines for being petted"],
       "annoyed": ["2-3 lines for when someone touches its tail"],
       "sleepy": ["2-3 lines for when it dozes off"]
     }
   }

   Rules:
   - Pick colors from the photos, not from what's typical for the breed.
   - Use "tabby" if the coat has stripes or swirls, otherwise "solid".
   - For a cat with white areas (tuxedo, bicolor), use white or off-white for "cream" and "paws".
   - The cat is drawn on a near-black card. For a very dark cat, make "outline" a lighter
     brown-grey so it stays visible.
   - Keep every text line under 40 characters, in the cat's voice. Its personality: <describe it>.
   ````

3. Save Claude's reply as a file, for example `mochi.json`. In the Claude apps you can ask
   "give me that as a downloadable file".
4. Run `claudecat skin mochi.json`.

If something looks off, tell Claude what to change ("the fur should be greyer, the eyes more
amber") and install the new version the same way.

### Examples

Four photos run through the prompt above, with the JSON Claude returned and the cat it draws.
They're in [design/examples](design/examples), and the interactive preview shows them animated.

| Photo | Skin | Result |
|---|---|---|
| <img src="design/examples/mango.jpg" width="120"> | [mango.json](design/examples/mango.json): orange tabby, white muzzle and paws | <img src="design/examples/mango/working.png" width="260"> |
| <img src="design/examples/oreo.jpg" width="120"> | [oreo.json](design/examples/oreo.json): tuxedo, with a lighter outline because the cat is so dark | <img src="design/examples/oreo/working.png" width="260"> |
| <img src="design/examples/smokey.jpg" width="120"> | [smokey.json](design/examples/smokey.json): blue-grey with amber eyes (the file name said green; the photo wins) | <img src="design/examples/smokey/working.png" width="260"> |
| <img src="design/examples/patches.jpg" width="120"> | [patches.json](design/examples/patches.json): a calico; the black patches can't be drawn, so it reads as orange-and-white | <img src="design/examples/patches/working.png" width="260"> |

Photo credits are in [design/examples/CREDITS.md](design/examples/CREDITS.md). To preview a skin
without switching to it: `claudecat snapshot ~/Desktop/preview --skin mango.json`.

## 3. By hand

Copy one of the built-ins and edit the colors. Every field is optional, and anything you leave
out falls back to the default tabby. Here is the full format:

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
| `colors.whiskers` | Defaults to white |
| `text.working` | Lines shown while Claude thinks without running a tool. Tool activity ("Editing upload.ts") always takes priority |
| `text.needsYou` | Shown when Claude is waiting for you and Claude Code gives no reason |
| `text.done`, `petting`, `annoyed`, `sleepy` | One line is picked from each list |

**What a skin can't do yet.** The drawing is the same cat shape for everyone; a skin changes its
colors and words. Long fur, folded ears, calico or tortoiseshell patches, and odd-colored eyes
aren't drawn, so pick the closest single colors.

## Managing skins

```bash
claudecat skin                    # list built-ins and show the current one
claudecat skin tuxedo             # built-ins: tabby, ginger, tuxedo, void, grey
claudecat skin ~/Downloads/mochi.json
claudecat skin ~/Downloads/mochi.zip   # a zip with one .json inside also works
claudecat skin reset              # back to the default tabby
claudecat snapshot                # render the current skin's poses to ~/.claude-cat/preview/
claudecat snapshot ~/Desktop/p --skin mochi.json   # preview a skin without switching to it
```
