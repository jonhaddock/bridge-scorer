# Bridge Scorer

Scores duplicate bridge matchpoint pairs events on a Mac. Built for macOS 11 (Big Sur) and later, on Intel and Apple silicon.

## Open the app

1. Download `Bridge-Scorer-Mac.zip` from the latest release on GitHub. Double-click it, then drag **Bridge Scorer** into Applications.
2. Double-click the app. macOS will refuse the first time, because the app isn't registered with Apple.
3. Open the Apple menu > System Settings > Privacy & Security, scroll down to Security, and click **Open Anyway**. On macOS 12 and earlier, it is System Preferences > Security & Privacy > General. This button only shows for about an hour after step 2.
4. Enter your Mac password. After that the app opens normally.

If macOS asks whether Bridge Scorer may use your Documents folder, allow it: that is where results are saved.

## Updates

Each time the app opens, it looks on GitHub for a new version. **About and updates**, at the bottom of the sidebar, shows your version and lets you check at any time. There you also choose what happens when there is a new version:

- **Ask me first** shows what's new and asks whether to update, wait or skip that version. The app downloads it, then closes and opens again.
- **Install it when I quit** downloads it quietly and puts it in place when you close the app.
- **Do nothing until I check** never looks by itself.

Your clubs, events and settings are kept. Nothing about them is sent: the app only asks GitHub for the latest version. macOS may ask again whether the app may use your Documents folder. Version 0.4 and earlier can't update themselves, so replace those by hand once.

## Score an event

1. Add your club, then its members (one by one, or paste a list).
2. Under Events, create an event. Type the date or pick it from the calendar beside it. **Change date** and **Rename** at the top of the event correct it later. Click members in partner order, or drag them into place. Drag a player onto another to swap them, or a pair by its number (≡) to swap seats. Dragging back to the members list takes someone out.
3. Set the number of tables and boards, and choose a movement.
4. Enter scores by board or by table and round. Press Return or the Down key to go to the next one, and Up to go back a line.
5. On the Results page, print any of these. Each opens in your web browser, ready to print. Tick **Print straight to PDF** to make an A4 PDF file instead, which opens in Preview. The app remembers your choice, and it applies to the table cards too.
   - **Print ranking**: the final placings.
   - **Print boards**: every result on each board, with matchpoints.
   - **Print ranking and boards**: both in one document, with the ranking first and the boards starting on a new page.
   - **Print scorecards**: each pair's own results.

What you can type for a score:

| Type | Meaning |
|---|---|
| `4S N +1` | Four spades by North, one overtrick |
| `3NT E =` | 3NT by East, made exactly |
| `2HX S -2` | Two hearts doubled by South, two down (`XX` for redoubled) |
| `2H N 7` | Two hearts by North, seven tricks made, so one down. With no sign, the number is always the total tricks |
| `420` or `-50` | North-South's score |
| `P` | Passed out |
| `A60/40` | Adjusted score, North-South's percentage first |
| `NP` | Not played |

## Seasons

- Under Events, **New season** adds one, such as 2026-27. The first time, the app offers to put your existing events into it.
- New events go into the season you are looking at. The menu on each event moves it to another season.
- **Season rankings** lists players, or pairs, by their average percentage over the season's finished events. An event counts once every result is in.
- **Count only the best** uses each player's best few results. **Events needed for a place** leaves people who played less often without a place. Each season keeps its own settings.
- **Print rankings** prints players, pairs and the winners of each event.
- Deleting a season keeps its events.

## Movements

- Howell: 2 to 8 tables. Mitchell: odd numbers of tables from 3. Skip Mitchell and share-and-relay Mitchell: even numbers from 4.
- The Howells were worked out for this app, so they may not match printed guide cards. Print the table cards from the app instead.
- Any movement can stop early, and Mitchells can be arrow-switched.
- **Show board numbers** on the movement page hides or shows the boards on screen. Printed table cards always have them.
- In a custom movement based on a Mitchell, **Arrow rounds** switches the last rounds, which gives one winner. **Switch** beside a round does the same for that round. **One overall winner** ranks everyone together even if nobody changes direction.
- A custom movement is saved for a number of tables and boards, and offered whenever an event matches. It can't be saved if a pair would play twice in a round or meet the same boards twice.

## Import a movement from a CSV file

In Custom movements, click **Import a CSV file**. The movement opens for you to check, and is only kept when you click **Save movement**.

```
Name,6W
Tables,6
Board sets,6
Boards per set,4
Winners,1
Round,Table,NS,EW,Set
1,1,1,7,1
1,2,2,8,2
...
```

- The table is required, with those five headings and one line for each table in each round. Lines can be in any order, and an idle table is left out.
- NS and EW are pair numbers. In an arrow-switched round, put the pair actually sitting North-South under NS.
- Set is the board set, not the board number. Sets are numbered from 1.
- The lines above the table are optional. Without them, the name comes from the file, and the numbers of tables and sets come from the table. Boards per set is set to 4 for you to check.
- `Winners,1` gives one overall winner.
- A file with only Set, NS and EW can be imported if it matches a standard movement exactly. Otherwise it needs rounds and tables.

## How it scores

- Two matchpoints for each result beaten, one for each tie. Ranked by percentage of the matchpoints available.
- Boards with fewer results than the others are scaled with the Neuberg formula.
- A 60% adjusted score rises to the pair's own percentage on their other boards if that is higher; a 40% one falls in the same way.

## Your data

**Show data folder** in the app opens a folder with:

- `clubs`: one file for each club, with its name, members and seasons.
- `events`: one file for each event, with its players, movement and scores.
- `movements.json` and `settings.json`: your custom movements, and which club was open.
- `deleted`: the files of events you deleted. To bring one back, quit the app, drag the file into `events` and open the app again.

Entering a score only writes that event's file. Beside each file is a `.bak`, which is the save before the last one. If a file is damaged, the app opens its `.bak` and tells you. Each event also keeps its players' names, so a lost club file can be rebuilt from its events.

These files are all on one disk, so copy the whole folder somewhere else now and then.
Results go to Documents > Bridge Scorer. After you press a print button, the app shows where the file is, with a **Show in Finder** button. The folder is named after the event's date and name, so if you change either, what you print next goes into a new folder.

### Coming from version 0.1

Quit the old app and replace it with this one. The first time it opens, it splits your existing data into the new files. The old file is kept, with "(first version)" in its name, in the folder above the data folder. Don't go back to 0.1 afterwards, because it can't read the new files.

## Cloud sync with Firebase

Optional. **Settings**, at the bottom of the sidebar, connects the app to a Firebase project that you own. Every computer connected to it then has the same clubs, events and movements. Each one keeps a full copy, so scoring carries on without Wi-Fi.

### Set up, once

1. Open the [Firebase console](https://console.firebase.google.com/) and create a project. Google Analytics isn't needed, and the free Spark plan is enough.
2. Under Security > Authentication, press **Get started** and turn on Email/Password. Under Users, add each scorer.
3. Under Databases & Storage > Firestore, press **Create database**. Choose Standard edition if asked, keep the name `(default)`, pick `europe-west2 (London)` and start in production mode. The location can't be changed later.
4. In the app's Settings, list the scorers' emails and press **Copy access rules**. Paste them over everything on Firestore's Rules tab and publish.
5. In Project settings > General, under Your apps, add a web app. Copy the `firebaseConfig` it shows.
6. Paste that into Settings on each computer, press **Connect**, and sign in.

Start with the computer that has your data. To add a scorer later, add their user first, then publish new rules. To remove one, publish rules without them and delete their user. Anything already on their computer stays there.

### How it behaves

- Changes are sent a second or two after you make them. Others see them within about 15 seconds, or a minute if the app is behind another window.
- Two people can score the same event. If both enter a different result for the same board and table, the first to reach the cloud is kept. The app says so, and puts the other version in the `replaced` folder inside the data folder.
- Deleting an event deletes it everywhere, unless someone changed it meanwhile. Each computer that had it keeps its file in `deleted`.
- A lost or damaged data file is put back from the cloud, and is never treated as a deletion.
- When a computer with its own data joins, both sets are combined. Clubs and members with the same name are matched. A copy of its data from before is kept beside the data folder.
- Access rules let listed scorers read and change data, and nobody else. Firebase holds your members' names and results, so only list people who should see them.
- Your sign-in is kept in `firebase.json`, beside the data folder. Your password isn't stored. Don't share that file.

## Change the app

1. Download Godot 4.6.3 (standard version) from https://godotengine.org/download/archive/4.6.3-stable/. Newer versions build apps that need macOS 13 on Apple silicon Macs.
2. Download this repository. In Godot, choose Import and pick `project.godot`.
3. Press the play button. To build a new app, use Project > Export > macOS.

Scoring is in `scripts/`, screens are in `ui/`. Run the checks with
`godot --headless --path . res://tests/run_tests.tscn`. `tools/test_sync.sh` checks cloud sync against Firebase's emulators on your own computer.

## Publish a new version

1. Change `config/version` in `project.godot`, and both version lines in `export_presets.cfg`.
2. Write what's new at the top of `CHANGELOG.md`, under a heading with the version. The app shows this to people before they update.
3. Push to `main`. GitHub runs the checks, builds the Mac app, tries an update on a Mac, and publishes the release if that version isn't out yet.

The app looks for updates in the repository named under `[updates]` in `project.godot`. Releases have to be public.

Never add real members' names or results, or a real Firebase configuration, to this repository.
