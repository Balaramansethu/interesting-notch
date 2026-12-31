<p align="center">
  <img src="media/logo.jpg" alt="TBN on steroids: a Memoji in sunglasses sitting in a MacBook notch, in front of an orange sun" width="460">
</p>

<h1 align="center">Interesting Notch</h1>

<p align="center">
  <b>The notch was a black rectangle that did nothing. So I gave mine a face, a mouth and an attitude problem.</b>
</p>

---

Interesting Notch puts your Memoji in the MacBook notch. It watches you type, counts down to your meetings, roasts you when you slack off, and guards the laptop while your work runs overnight.

> **About the GIFs:** they are drawn from the app's own Memoji art by [`scripts/make_readme_gifs.swift`](scripts/make_readme_gifs.swift). They show what each feature does, but they are illustrations, not screen recordings. The dancer GIF is the one exception: it is the real 3D figure, drawn by the same code the app uses.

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

- **196 lines**, half English and half Thanglish, picked by how doomed you are.
- **59 poses**, four ways to leave and four ways to come back.
- Tap the Memoji to make it swap now. Tap "+N later" for the full day.

<p align="center"><img src="media/next-up.gif" alt="The next-up card with the Memoji ducking and returning with new lines" width="320"></p>

A small sample of what it says:

| When | In English | In Thanglish |
|---|---|---|
| Meeting is hours away | "Future Bala will deal with it" | "Naalaikku paathukalam, Bala" |
| Under an hour | "Push one commit. Any commit, Bala" | "Vela paakara maari nadi, Bala" |
| Under 15 minutes | "Too late to fake a fever, Bala" | "Sethaan da sekaru" |
| During the meeting | "Blink twice if you need help, Bala" | "Purinja maari thalai aattu, Bala" |
| Four or more meetings left | "Your calendar is a crime scene, Bala" | "Yaaru da idha schedule pannadhu?" |
| Nothing left today | "Go outside. The sun misses you, Bala" | "Laptop ah moodu, Bala" |

It says your name, not mine. See [It sets itself up](#it-sets-itself-up).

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
- When I unlock: "All safe, Bala. I kept watch", or "Ellam safe, Bala. Naan paathukitten".

Closing the lid still sleeps the Mac. macOS wins that one.

<p align="center"><img src="media/guard.gif" alt="Turning keep-awake on, the Memoji guarding the lock screen, and reporting in on unlock" width="600"></p>

### 9. Lock and unlock sounds

The Mac plays one sound when it locks and another when it unlocks. Bring your own: drop `lock.mp3` and `unlock.mp3` into a `sounds` folder and rebuild. The folder is ignored by git, so your questionable taste stays private.

### 10. It knows what you're watching

Play something on a streaming site and the notch shows the series, season, episode number and episode name, with the show's artwork, where it used to show a big browser logo.

- **Netflix:** series, season, episode, episode name and artwork.
- **Prime Video, JioHotstar, YouTube and others:** whatever the page shares, which is usually the title and episode.
- Works in Chrome, Edge and Safari.

It needs one browser setting turned on: **View → Developer → Allow JavaScript from Apple Events**. That lets apps you've approved read what's on your open pages, so only turn it on if you're comfortable with that. So far it has been checked against real Netflix pages only.

### 11. A sound output button

An AirPlay icon beside the song title opens a list of where sound can play: the Mac's speakers, AirPods, AirPlay speakers, a TV. Click one to switch. The icon turns blue when sound is going anywhere other than the Mac.

### 12. A Memoji that actually dances

Play music and the wiggly bars beside the notch are gone. In their place, the Memoji stands up as a full 3D figure, in a hoodie, jeans and sneakers, and dances to the song.

- **It listens.** It finds the beat of whatever the Mac is playing and steps on it. Quiet song, calm moves. Loud song, it goes for it.
- **45 moves and 5 quick accents:** moonwalk, body roll, spins, high kicks, jump turns, and a few with a Tamil accent: vesti step, whistle podu, parai bounce and kuthu throw.
- **It doesn't repeat itself.** A move never plays twice in a row and stays away for at least nine steps. Each time it returns it is changed: mirrored, with another move's arms, or facing a new way. A simulated half hour produced over 400 different looks.
- **Music apps only.** Sound from a browser keeps the plain bars, so it won't dance through your Netflix.

<p align="center"><img src="media/dance.gif" alt="Music playing: the full-body 3D Memoji dances beside the notch, with a zoomed-in view below" width="600"></p>

The honest part:
- The body is fitted to one outfit, the hooded top my Memoji wears. If your Memoji wears something else, or you have none, you get a simpler drawn dancer doing the same moves.
- To hear the beat, macOS asks for permission to record system audio. Say no and it still dances, at a steady 120 beats a minute.
- The 3D figure is drawn by Apple's own Memoji engine, which Apple doesn't document. A macOS update could break it; if it does, the drawn dancer takes over.

### 13. A peek at what's next

Rest the pointer on the next-song button and a small glass panel drops under the notch with the next three songs: cover, name and artist. Move away and it's gone. Skip a song while you're there and the list keeps up.

- **Real glass.** The Mac's own frosted glass in its most see-through dark setting, so the window behind shows through and the words stay readable.
- **No "…".** A long song name wraps to a second line.
- **Look, don't touch.** It shows the queue. Clicking a song in it does nothing.
- **The heart works on Spotify too.** With the same sign-in, the heart button adds the playing song to your Liked Songs. Click it again and it takes the song out. If you connected before the heart was added, the first click opens Spotify's page once so you can allow it.
- **The heart matches Spotify's tick.** It is already red when the song is in your Liked Songs, or in a playlist you made. Spotify's own green tick works the same way. A song you just added to a playlist can take up to five minutes to turn red. The click only adds to or removes from Liked Songs, so a song that sits in one of your playlists stays red.

The honest part:
- Spotify only. Spotify doesn't tell other apps what is queued, so the notch reads it from Spotify's web service. That takes a one-time sign-in, and Spotify only allows it with a Premium account.
- You need your own free "app" on Spotify's side, about two minutes of work:
  1. At [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard), create an app with any name and add the redirect address `interestingnotch-spotify://callback`.
  2. Copy its Client ID. You don't need the Client Secret.
  3. In the notch: Settings → Media → "What's next (Spotify)". Paste the Client ID, press Connect Spotify and agree in the browser.
- Nothing of yours is in this repo: your Client ID and your sign-in stay on your Mac.
- The sign-in can do three things: read what is playing and queued, read your playlists, and add or remove Liked Songs for the heart button. Nothing else. It is kept in a file inside the app's own folder, not in the Keychain, because a self-built app would make the Keychain ask for your Mac password after every rebuild. Spotify makes you sign in again after 180 days.
- There is no GIF of this one yet.

## It sets itself up

The first time it opens, it asks one question, and you can't skip it.

- **Your name:** it reads it from your Mac and fills it in. Change it if your Mac thinks you're called "admin".
- **Your Memoji:** it finds the Memoji stickers already on your Mac and offers to use them. Tick the box and your face replaces mine. It only copies them into the app's own folder; nothing leaves your Mac.
- **Your language:** English, Thanglish, or both. Every line exists in both, in equal numbers.

No files to edit and no scripts to run. To change your answers later, open Settings and click **Name, language and Memoji…**.

Two honest limits:
- If you've never opened the Memoji sticker picker, macOS hasn't drawn your stickers yet. Open it once in Messages, then run the setup again. Until then you get my Memoji.
- The darting typing eyes are painted for my face. With your own Memoji, the typing reaction shows the laptop pose without the eye movement.
- If you rename or rebuild the app under a new ID, macOS treats it as a new app. Settings start fresh and it asks for permissions again.

## Bugs squashed along the way

| Bug | What was wrong | Fix |
|---|---|---|
| Spotify missing in Now Playing mode | macOS reports nothing playing to outside apps | Fall back to asking Spotify directly |
| The app wouldn't open after building it | One bundled piece kept the original team's signature, and macOS refuses mixed signatures | Re-sign the whole app with one local signature |
| The typing reaction never fired | It waited for 7 key presses a second, which nobody types | Lowered it, and added a normal-typing reaction |
| Memoji arms and hands cut off | Every pose was zoomed in, then trimmed to its box | No zoom, wider box |
| Memoji glitched when swapping | The wave animation replayed while the new face came up | Swap the face while it's hidden |
| Idle Memoji flickered while typing | The reaction flipped at the cut-off as often as once a second, and each flip rebuilt the picture | Reactions hold steady, and the picture ducks, swaps and rises |
| Your own Memoji blinked on every swap | Each picture was read from a file the first time it was shown | Every pose is prepared ahead of time at launch |
| Idle Memoji's head slid under the notch | It tilted too far, pivoting from its base | Half the tilt, turning around its middle |
| A bouncing Memoji got its head sliced | The fastest faces bounced three times a second, past the edge of their box | Slower bounce, and room to move |
| The dancer's knees bowed outward | The moves were written for a flat drawing with no depth | Knees now bend forward, like knees |
| The next button turned into a yellow "not allowed" sign | A helper view was placed inside buttons that are drawn as one flat picture, where it can't be drawn | Measure the button's place without a helper view |
| Settings vanished after the rename | A new app ID makes macOS treat it as a new app | Nothing to fix in the app; turn your settings back on once |
| Banner had empty black space | Both sides were a fixed width | Each side now fits its content, and the notch shifts to stay centred |
| The heart did nothing on Spotify | It only knew how to like a song in Apple Music, so on Spotify it was a dead button | It now saves to Liked Songs through Spotify's web service |
| A song with Spotify's green tick had an empty heart | Spotify's tick is also on for a song that is only in one of your playlists, and the notch asked about Liked Songs only | The heart checks the playlists you made as well |
| An update could wipe all this | Auto-update would install the official build | The updater is taken out of this build, so it can't update itself |

## Get it

**Download:** get [`Interesting-Notch.dmg`](https://github.com/Balaramansethu/Intersting-notch/raw/main/release/Interesting-Notch.dmg), open it, and drag **Interesting Notch** into Applications.

This is a personal build and isn't notarized by Apple, so macOS will object the first time:

1. Open it once. macOS says it can't be opened.
2. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.

If macOS says the app is "damaged", run this once and open it again:

```bash
xattr -cr "/Applications/Interesting Notch.app"
```

**Or build it yourself.** You need a Mac, Xcode, and a tolerance for being judged by a cartoon.

```bash
git clone https://github.com/Balaramansethu/Intersting-notch.git
cd Intersting-notch
./rebuild.sh
```

`rebuild.sh` builds the app, signs it locally and installs it to `/Applications`. `scripts/make_dmg.sh` packages a DMG.

**Settings worth turning on** in the app: "Show cool face animation while inactive", "Use music visualizer spectrogram" (that is the dancer), the calendar, and "Show on lock screen" for the guard.

## Fine print

- Built on the open-source notch app by [TheBoredTeam](https://github.com/TheBoredTeam/boring.notch) (v2.7.3), who did the hard part. Everything here is licensed [GPL-3.0](LICENSE), same as theirs.
- This is a personal build, not an official release. It isn't notarized by Apple.
- No Memoji were harmed. One was made to stand guard all night without pay.
