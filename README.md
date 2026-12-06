# ArmoryCheck

Right-click a player in **World of Warcraft: Forever** and choose **Copy Armory Link**
to put that character's Blizzard Armory URL on your clipboard.

Works from:

- the target frame (and other unit frames: focus, party, raid, self)
- a player name in chat (the menu Blizzard opens when you right-click a name)
- the friends list, guild/community member lists, and the channel roster

## Install

Copy the `ArmoryCheck` folder into:

```
World of Warcraft/_forever_/Interface/AddOns/ArmoryCheck/
```

The folder must contain `ArmoryCheck.toc` directly. Restart the client or
`/reload`.

## Link format

Forever has no realms, so the Armory identifies a character by both names,
lowercased and joined with a dash:

```
https://worldofwarcraft.blizzard.com/en-us/forever/us/armory/character/first-surname
https://worldofwarcraft.blizzard.com/en-gb/forever/eu/armory/character/first-surname
```

The US/EU segment comes from `GetCurrentRegion()`. If only a first name is
available (some group contexts expose first names only), the item copies the
Armory search URL instead:

```
https://worldofwarcraft.blizzard.com/en-us/forever/us/armory?q=First
```

Armory profiles exist from level 10 and update after the character logs out.

## Notes

- Battle.net friends and Discord users are not Forever characters and are skipped.
- The add-on does not decide identity for you: it copies a URL and leaves opening
  it to your browser.
- Unit names can be secret in restricted maps and PvP/encounter lockdowns. When
  the name is restricted, the menu item is hidden instead of producing a broken URL.

## Development

The add-on targets Interface `16001` (Forever 1.60.1, modern 12.x UI API). It does
not use Classic-era APIs.

Offline checks exercise the real Lua files against a fixture that rejects unknown
globals:

```sh
lua5.1 tests/test_addon.lua
```

Build a release artifact with:

```sh
./package.sh
```

This writes `dist/ArmoryCheck-<version>.zip` and `dist/release.json`. Attach both
to the GitHub release. The `release.json` is what tells WowUp's GitHub provider
that the zip is a Forever build; without it (or a `-forever` filename suffix),
WowUp reports a missing asset on a Forever install. WowUp shows the asset
filename as the version for GitHub addons, so each release needs a new filename.

Not affiliated with Blizzard Entertainment.
