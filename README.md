<p align="center">
  <img src="media/logo.png" alt="Interesting Notch: a Memoji peeking out from under a MacBook notch" width="600">
</p>

<p align="center">
  <b>Boring Notch was too boring. So I gave mine a face, a mouth and an attitude problem.</b>
</p>

---

The MacBook notch is a black rectangle that does nothing. [Boring Notch](https://github.com/TheBoredTeam/boring.notch) fixed that by putting music and a calendar in it.

I then spent one night fixing *that* by putting **myself** in it.

This is my personal build. My Memoji lives in the notch now. It watches me type, counts down to my meetings, roasts me in Thanglish when I slack off, and guards the laptop while my agents work overnight. It is not helpful in any traditional sense. I love it.

> **About the GIFs:** they are drawn from the app's own Memoji art by [`scripts/make_readme_gifs.swift`](scripts/make_readme_gifs.swift). They show what each feature does, but they are illustrations, not screen recordings.

## What it does

### 1. A Memoji that lives in the notch

When nothing is playing, the dead space beside the notch gets my Memoji. It cycles through 13 moods on its own: napping, peekaboo, thinking, bored, winking, meditating. It has a richer inner life than I do.

<p align="center"><img src="media/idle.gif" alt="The Memoji cycling through moods beside the notch" width="600"></p>

### 2. It watches me type

Start typing and it ducks behind its laptop, eyes down, darting left and right as if it's following my fingers.

- **Normal typing:** eyes on the keyboard.
- **Typing like a maniac:** shocked face.
- **Spamming backspace:** its head explodes. Fair.
- **Two minutes idle:** it falls asleep.

It only counts **how fast** keys are pressed. It never reads **what** I type, and it needs no extra permissions.

<p align="center"><img src="media/typing.gif" alt="The Memoji's eyes darting while typing, then reacting to fast typing, backspace and idling" width="600"></p>

### 3. The Now Playing bug, fixed

**The bug:** with the music source set to "Now Playing", Spotify could be blasting and the notch showed nothing. On newer macOS, the system simply answers "nothing is playing" to outside apps.

**The fix:** Now Playing mode still asks macOS first. If macOS shrugs and Spotify is playing, it asks Spotify directly. Same setting, but now it works.

<p align="center"><img src="media/now-playing.gif" alt="Before: nothing shows while Spotify plays. After: the song shows." width="600"></p>

### 4. A meeting countdown with rising panic

Fifteen minutes before any calendar meeting, a draining bar appears beside the notch. The bar goes green, yellow, orange, red. The Memoji goes smug, thoughtful, sweaty, screaming.

It reads the Mac's calendar, so Teams, Outlook and Google meetings all work once the account is added in System Settings.

<p align="center"><img src="media/countdown.gif" alt="The countdown bar draining from 15 minutes to now while the Memoji gets more worried" width="600"></p>

### 5. Skip the meetings that died

- **Cancelled by the organiser?** Hidden automatically. It never shows up.
- **Cancelled on a call, or you're just not going?** Hover the timer, click the ✕, and enjoy the celebration.

A skip lasts the day and only affects the notch. It doesn't touch the calendar or tell anyone you declined.

<p align="center"><img src="media/skip.gif" alt="Hovering the countdown shows a skip button; clicking it makes the Memoji celebrate" width="600"></p>

### 6. The "Next up" card

Open the notch and the calendar is one card: the next meeting, in big text, with how long is left. In the corner, the Memoji waves, ducks out of view and pops back with a new face and a new opinion.

- **142 lines**, most of them Thanglish, picked by how doomed I am.
- **59 poses**, four ways to leave and four ways to come back.
- Tap the Memoji to make it swap now. Tap "+N later" for the full day.

<p align="center"><img src="media/next-up.gif" alt="The next-up card with the Memoji ducking and returning with new lines" width="320"></p>

A small sample of what it says:

| When | It says |
|---|---|
| Meeting is hours away | "Future Bala will deal with it" |
| Under an hour | "Vela paakara maari nadi, Bala" |
| Under 15 minutes | "Sethaan da sekaru" |
| During the meeting | "Purinja maari thalai aattu, Bala" |
| Four or more meetings left | "Forget about touching grass today, Bala" |
| Nothing left today | "Laptop ah moodu, Bala" |

### 7. Roast mode, battery drama and a pet

A banner pops out of the notch when I've earned it.

- **Roasts:** too long in WhatsApp, Slack, a browser or an AI chat, and it says so. Still working past midnight gets "Thoongu da, Bala".
- **Battery drama:** sweating at 20%, fainting at 5%, starry-eyed at 100%.
- **The pet:** the Memoji has an energy bar and a water bar. Energy refills when I take a real break. Water refills when I tap the drop after drinking. Ignore either and it sulks and nags.

It only knows which **app** is in front, not which website, so YouTube in a browser gets away with it.

<p align="center"><img src="media/roast.gif" alt="Roast, battery and pet banners appearing beside the notch" width="600"></p>

### 8. Keep-awake, with a guard on duty

A button beside the home icon. Off, it's a sleeping Memoji. Tap it and the Mac stays awake, even locked, so overnight agent runs don't die when the screen goes dark.

- On the lock screen, the Memoji stands watch beside the notch and changes pose every minute.
- Unplugged and down to 10% battery, it stands down by itself.
- When I unlock: "Ellam safe, Bala. Naan paathukitten".

Closing the lid still sleeps the Mac. macOS wins that one.

<p align="center"><img src="media/guard.gif" alt="Turning keep-awake on, the Memoji guarding the lock screen, and reporting in on unlock" width="600"></p>

### 9. Lock and unlock sounds

The Mac plays one sound when it locks and another when it unlocks. Bring your own: drop `lock.mp3` and `unlock.mp3` into a `sounds` folder and rebuild. The folder is ignored by git, so your questionable taste stays private.

## Bugs squashed along the way

| Bug | What was wrong | Fix |
|---|---|---|
| Spotify missing in Now Playing mode | macOS reports nothing playing to outside apps | Fall back to asking Spotify directly |
| The app wouldn't open after building it | One bundled piece kept the original team's signature, and macOS refuses mixed signatures | Re-sign the whole app with one local signature |
| The typing reaction never fired | It waited for 7 key presses a second, which nobody types | Lowered it, and added a normal-typing reaction |
| Memoji arms and hands cut off | Every pose was zoomed in, then trimmed to its box | No zoom, wider box |
| Memoji glitched when swapping | The wave animation replayed while the new face came up | Swap the face while it's hidden |
| Banner had empty black space | Both sides were a fixed width | Each side now fits its content, and the notch shifts to stay centred |
| An update could wipe all this | Auto-update would install the official build | Update checks are off in this build |

## Build it yourself

You need a Mac, Xcode, and a tolerance for being judged by a cartoon.

```bash
git clone https://github.com/Balaramansethu/Intersting-notch.git
cd Intersting-notch
./rebuild.sh
```

`rebuild.sh` builds the app, signs it locally and installs it to `/Applications`.

**Use your own Memoji.** Mine is in the repo, and it will roast you using my name, which is confusing for everyone.

1. Open Messages and open the Memoji sticker picker once, so macOS saves your poses.
2. Run `./scripts/import_memoji.sh`.
3. Run `swift scripts/make_typing_eyes.swift` for the typing eyes. The eye positions are measured for my face, so yours may need the numbers nudged.
4. Search the code for "Bala" and put your own name in. There are 142 lines waiting to insult you personally.

**Settings worth turning on** in the app: "Show cool face animation while inactive", the calendar, and "Show on lock screen" for the guard.

## Fine print

- Built on [Boring Notch](https://github.com/TheBoredTeam/boring.notch) v2.7.3 by TheBoredTeam, who did the hard part. Everything here is licensed [GPL-3.0](LICENSE), same as theirs.
- This is a personal build, not an official release. It isn't notarized by Apple.
- No Memoji were harmed. One was made to stand guard all night without pay.
