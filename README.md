# SwipeTunes

Swipe-to-discover music for YouTube Music listeners. Pick one of your playlists,
hear 30-second previews of similar artists, swipe right to keep a song, and sync
your likes back into a YouTube playlist.

## How it works

```
YouTube playlist ──► seed artists ──► Deezer: artist radio + related artists' deeper tracks ──► batch
   (1 quota unit/page)   (exact name match)        (public API, no quota)                   (≥75% playlist,
                                                                                              ≤25% your likes)
     YouTube playlist ◄── "Sync to YouTube" (~150 units/song) ◄── liked songs (saved locally)
```

- **Seeds**: artists are read from your chosen YouTube playlist
  (`"<Artist> - Topic"` channels first, then `Artist - Title` names). Names are
  matched to Deezer exactly (ignoring accents and punctuation), so ambiguous
  names don't resolve to the wrong artist.
- **Recommendations**: each seed's Deezer *artist radio* (a fresh mix on every
  call) plus deeper tracks from related artists. When one hop finds too few
  artists, as with an album, it expands to a second hop. Each batch allows at
  most 2 cards per artist, de-duplicates re-releases, and shows the strongest
  matches first. This costs no YouTube quota.
- **Discovery only** (on by default, toggle on the Seed playlist tab): skips
  artists already in your playlist.
- **Learning is per playlist**: likes only shape batches for the playlist they
  were made under, so salsa likes never leak into a techno playlist. They fill
  at most 25% of a batch, and liked artists are boosted, never excluded.
- **Blocking is forgiving**: an artist is blocked only after 3 skips across at
  least 2 batches within 30 days, and never if you've liked them. Songs
  you've already swiped never come back.
- **Saving**: likes and history are stored on the device right away. "Sync to
  YouTube" adds them to a private **SwipeTunes Likes** playlist. Progress is
  saved per song, so if the daily quota runs out you can sync the rest tomorrow.

## Features

- Draggable card with tilt and LIKE/NOPE stamps; buttons animate the same way
- Undo (up to 20 swipes), autoplay toggle, preview progress bar
- Keyboard: `←` skip, `→` like, `Space` play/pause, `Ctrl/Cmd+Z` or
  `Backspace` undo, `Enter` open on YouTube Music
- Liked tab with sync status, swipe-to-remove (with undo)
- History tab with All/Liked/Skipped filters
- Session restore and silent token refresh. Tokens are kept in the OS
  keychain or credential store, not in plain-text preferences.
- Light and dark themes with WCAG AA text contrast; responsive layout
  (navigation rail on wide windows)

## Requirements

- Flutter **3.47 or newer** (uses the standalone `material_ui` package)
- Windows, macOS or Linux. Google sign-in uses a desktop loopback flow, so
  mobile builds can't sign in yet.
- **Windows:** enable Developer Mode (`start ms-settings:developers`).
  Flutter needs symlinks to build apps with plugins.
- Audio on Windows and Linux uses `just_audio_media_kit`, which bundles libmpv
  during the build.

## Google OAuth setup

1. In Google Cloud Console, enable the **YouTube Data API v3** and create an
   OAuth client of type **Desktop app**.
2. Copy `oauth.env.example.json` to `secrets/oauth.env.json` and fill in the
   client ID and secret.
3. Run:

```bash
flutter pub get
flutter run -d windows --dart-define-from-file=secrets/oauth.env.json
```

The default scope is `https://www.googleapis.com/auth/youtube`, which is
needed to create playlists and add songs. If you signed in with an older
build that only requested `youtube.readonly`, sign out and back in.

If you see `invalid_client`, make sure the client ID and secret come from the
same Desktop OAuth client.

## YouTube quota

The YouTube Data API allows 10,000 units per day per Google Cloud project.

| Action | Cost |
| --- | --- |
| Load playlists / read a seed playlist | 1 unit per 50 items |
| Create a playlist | 50 |
| Sync one liked song (search + insert) | ~150 |

Swiping costs no YouTube quota.

## Development

```bash
flutter analyze
flutter test
```

Code layout:

- `lib/controllers/`: `AuthController` (session), `LibraryController`
  (likes, history, taste), `YouTubeController` (playlists, seed, sync),
  `DiscoverController` (deck, undo, playback)
- `lib/services/`: API clients (`google_auth_service`, `youtube_data_service`,
  `deezer_service`), `recommendation_engine`, `seed_artists`, storage,
  `preview_player`
- `lib/pages/`, `lib/widgets/`: UI. Theme tokens are in `lib/theme.dart`.

Controllers take their services through constructors, so tests swap in fakes
(see `test/support/fakes.dart`).
