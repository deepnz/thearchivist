# The Archivist

A private catalogue for the films and television you care about, built for Apple TV.

Search the iTunes catalogue, add a title, and it takes its place in your collection
with a catalogue number of its own — `MV-0001` for films, `SV-0001` for TV shows. File it
into as many watchlists as you like, tag it by genre, mark it watched, and open it
straight in the Apple TV app when you want to watch it.

Your collection lives in your own private CloudKit database and syncs across every
Apple TV signed in to your account. There is no sign-up, no account to create, and no
server of mine in the middle.

## Features

- Search films and TV shows in your own iTunes storefront, with results as you type
- Add a search result to your library or to any watchlist from the same page
- Sequential catalogue numbers, archive-style
- Genre tagging, including custom genres
- Watchlists, with a title free to belong to several at once
- Watched markers visible at a glance in the grid
- Filter by type and genre, sort five ways
- Deep link into the Apple TV app for playback

## Requirements

- tvOS 17.0 or later
- Xcode 16 or later
- An iCloud account signed in on the device, for sync

## Building

```sh
open TheArchive/TheArchive.xcodeproj
```

Select the **TheArchive** scheme and run on an Apple TV simulator or device.

Running on a physical device needs your own signing team and a CloudKit container,
since the bundle identifier and container in the project are mine. Change
`PRODUCT_BUNDLE_IDENTIFIER` and the iCloud container in *Signing & Capabilities*, then
deploy the schema to production in the CloudKit dashboard before a release build.

### Tests

```sh
xcodebuild test -project TheArchive/TheArchive.xcodeproj \
  -scheme TheArchive -destination 'platform=tvOS Simulator,name=Apple TV'
```

The unit tests cover the models, view models, search pacing and ranking, the CheapCharts
and iTunes Lookup services, saving, storefront handling, the CloudKit helpers, and the
poster image pipeline.
CI runs them on an Apple TV simulator for every pull request
(`.github/workflows/ci.yml`).

## Architecture

MVVM, about 5,500 lines of Swift across 39 files. SwiftUI throughout, with no
third-party dependencies.

```
TheArchive/TheArchive/
├── Models/          LibraryItem, Watchlist, iTunesResult, genres
├── ViewModels/      Library, Search, Watchlist, what a title's page can do
├── Services/        CloudKit, save queue, CheapCharts, iTunes Lookup, storefront, poster images, event log
├── Views/           Library, Search, a title's page, Watchlists, shared poster image and keyboard prompt
└── Theme/           Type scale, colour, shared components
```

**Storage.** CloudKit's private database, one `LibraryItem` record per title and one
`Watchlist` record per list. A `LibraryCounter` record hands out the sequential
catalogue numbers. Records keep their `CKRecord` so updates carry the server change
tag and don't clobber a newer write: a save that meets one keeps what was changed on both
sides (`StoredRecord`). Every edit shows at once and is saved behind it, one save at a
time for each record (`SaveQueue`); one that fails is sent again when the connection
returns, as long as the app is still open.

**Network.** Title search goes to CheapCharts, which returns iTunes store IDs; the
iTunes Search API stopped returning catalogue video in September 2026 (see
`CheapChartsService`). Everything after that is Apple's: iTunes Lookup for the stored
metadata and a title's description, Apple's image CDN for poster artwork, and
`tv.apple.com` deep links for playback. Search terms are the only thing sent outside
Apple. Search runs as you type, so `SearchPacer` keeps it inside what both services
allow in a minute.

**Images.** Posters are downsampled to the size they are drawn at and kept in a memory
cache, with the downloaded artwork in a disk cache under Caches
(`PosterImagePipeline`), so scrolling back through the grid does not refetch, and
posters already seen still show offline.

**Focus.** tvOS is driven by a remote, so focus order is deliberate throughout rather
than left to the default traversal — moving down from the tab bar or across from the
sidebar lands on the posters, the sidebar and the genre row are entered at the active
choice, and section jumps are explicit. A page that closes puts focus back where it was,
or on the next title if that one has gone, and Back in a long grid goes to its top first.

## Design

A mashup of basketball box score, JRPG menu, and Japanese editorial: Playfair Display
for titles, Courier Prime for data, gold on near-black. `TheArchive/DESIGN_SPEC.md`
has the full rationale.

## Note on the name

The app shipped as **The Archivist**; the App Store name *The Archive* was taken. The
bundle identifier, Xcode target, and directory names still read `TheArchive`, which is
cosmetic and deliberately left alone — changing the bundle identifier would break the
signed build and its CloudKit container.

## Licence

All rights reserved.
