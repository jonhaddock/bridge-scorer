# Bridge Scorer

Scores duplicate bridge matchpoint pairs events, and prints or saves the results. For Mac, Windows and Linux.

| Your computer | Needs | Download |
|---|---|---|
| Mac | macOS 11 (Big Sur) or later, Intel or Apple silicon | [Bridge-Scorer-Mac.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Mac.zip) |
| Windows | 64-bit Windows 10 or later | [Bridge-Scorer-Windows.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Windows.zip) |
| Linux | 64-bit Intel or AMD, and a desktop | [Bridge-Scorer-Linux.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Linux.zip) |

These always give the latest version. Then follow the steps for [Mac](#install-on-a-mac), [Windows](#install-on-windows) or [Linux](#install-on-linux): the first time you open it, your computer may warn you, because the app isn't registered with Apple or Microsoft.

**Help with:** [installing](#install-on-a-mac) · [updates](#updates) · [scoring an event](#score-an-event) · [results files](#where-results-are-saved) · [seasons](#seasons) · [movements](#movements) · [importing a movement](#import-a-movement-from-a-csv-file) · [exporting a movement](#export-a-movement) · [your data](#your-data) · [Firebase setup](#cloud-sync-with-firebase) · [Firebase access rules](#access-rules) · [Firebase problems](#if-something-goes-wrong)

**Help**, at the bottom of the app's sidebar, opens the part of this page about the screen you are on.

## Install on a Mac

1. Download [Bridge-Scorer-Mac.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Mac.zip). Double-click it, then drag **Bridge Scorer** into Applications.
2. Double-click the app. macOS will refuse the first time.
3. Open the Apple menu > System Settings > Privacy & Security, scroll down to Security, and click **Open Anyway**. On macOS 12 and earlier, it is System Preferences > Security & Privacy > General. This button only shows for about an hour after step 2.
4. Enter your Mac password. After that the app opens normally.

If macOS asks whether Bridge Scorer may use your Documents folder, allow it: that is where results are saved unless you choose another folder.

To remove the app, drag it from Applications to the Bin.

## Install on Windows

1. Download [Bridge-Scorer-Windows.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Windows.zip). In your Downloads folder, right-click it and choose **Extract All**. Don't open the app from inside the zip, because it couldn't update itself there.
2. Move **Bridge Scorer** to a folder of your own where it can stay, such as one in Documents. Avoid Program Files, where the app isn't allowed to update itself.
3. Double-click it. If Windows says **Windows protected your PC**, click **More info**, then **Run anyway**. This is normally only asked once.
4. To find it easily, right-click it and choose **Pin to Start**, or right-click its button on the taskbar while it is open and pin it there.

If Windows 11 says that **Smart App Control** blocked it, there is no way to allow just one app. It would have to be turned off for the whole computer, so read [Microsoft's explanation](https://support.microsoft.com/windows/smart-app-control-faq-285ea03d-fa88-4d56-882e-6698afdb7003) before deciding.

If a firewall asks, the app needs the internet only for updates and [cloud sync](#cloud-sync-with-firebase).

To remove the app, delete the file.

## Install on Linux

1. Download [Bridge-Scorer-Linux.zip](https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Linux.zip) and extract it into a folder of your own, such as one in your home folder. The app can't update itself in a folder that only an administrator can change.
2. Double-click **Bridge Scorer**. If nothing happens, right-click it and choose **Run as a Program** (its name varies).
3. If that isn't offered, open the file's Properties and allow it to run as a program.

Or do it all in a terminal:

```
mkdir -p ~/BridgeScorer && cd ~/BridgeScorer
wget https://github.com/jonhaddock/bridge-scorer/releases/latest/download/Bridge-Scorer-Linux.zip
unzip Bridge-Scorer-Linux.zip
"./Bridge Scorer"
```

The app uses X11, or XWayland on a Wayland desktop, which most desktops include. It was tested on Ubuntu.

To remove the app, delete the file.

## Updates

Each time the app opens, it looks on GitHub for a new version. **About and updates**, at the bottom of the sidebar, shows your version and lets you check at any time. There you also choose what happens when there is a new version:

- **Ask me first** shows what's new and asks whether to update, wait or skip that version. The app downloads it, then closes and opens again.
- **Install it when I quit** downloads it quietly and puts it in place when you close the app.
- **Do nothing until I check** never looks by itself.

Your clubs, events and settings are kept. Nothing about them is sent: the app only asks GitHub for the latest version. On a Mac, macOS may ask again whether the app may use your Documents folder.

If the app says it can't replace itself, download the new version from GitHub and put it in place of the old one. Your data is kept somewhere else, so it isn't affected.

## Score an event

1. Add your club, then its members (one by one, or paste a list).
2. Under Events, create an event. Type the date or pick it from the calendar beside it. **Change date** and **Rename** at the top of the event correct it later. Click members in partner order, or drag them into place. Drag a player onto another to swap them, or a pair by its number (≡) to swap seats. Dragging back to the members list takes someone out.
3. Set the number of tables and boards, and choose a movement.
4. Enter scores by board or by table and round. Press Return (Enter) or the Down key to go to the next one, and Up to go back a line. When a pair has no opponents, its boards show greyed out as Not played, and there is nothing to type for them.
5. On the Results page, print any of these. Each opens in your web browser, ready to print. Tick **Print straight to PDF** to make an A4 PDF file instead, which opens in the program you use for PDFs. The app remembers your choice, and it applies to the table cards too.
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

### Where results are saved

Results go to Documents > Bridge Scorer. To use another folder, open **Settings** and press **Choose folder…**. Each computer has its own setting. After you press a print button, the app shows where the file is, with a button to show it in Finder, File Explorer or your file manager.

Each file's name starts with the date and the name of the event or season:

| Printed or saved | File name |
|---|---|
| Ranking and boards | `2026-12-11-duplicate-friday-1-results.pdf` |
| Ranking | `2026-12-11-duplicate-friday-1-ranking.pdf` |
| Boards | `2026-12-11-duplicate-friday-1-boards.pdf` |
| Scorecards | `2026-12-11-duplicate-friday-1-scorecards.pdf` |
| Table cards | `2026-12-11-duplicate-friday-1-table-cards.pdf` |
| Season rankings | `2026-12-18-2026-27-rankings.pdf` |

- Web pages end in `.html` and spreadsheets in `.csv`. If you save a web page as a PDF from your browser, it usually suggests the same name.
- The date on season rankings is that of the last event counted in them.
- Printing again replaces the file. After you change an event's date or name, the next print makes a new file beside the old one.
- If two events on one date have the same name, the later one has `-2` after its name.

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
- Every round needs at least one line. If a round is meant to be blank, add a line above the table with the number of rounds, such as `Rounds,5`.
- The lines above the table are optional. Without them, the name comes from the file, and the numbers of tables and sets come from the table. Boards per set is set to 4 for you to check.
- `Winners,1` gives one overall winner.
- A file with only Set, NS and EW can be imported if it matches a standard movement exactly. Otherwise it needs rounds and tables.

## Export a movement

In Custom movements, click **Export…** beside a movement and choose where to save it. The file is in the format above, so it can be imported on another computer or sent to someone else who uses the app. It holds the movement only, with no players or scores.

## How it scores

- Two matchpoints for each result beaten, one for each tie. Ranked by percentage of the matchpoints available.
- Boards with fewer results than the others are scaled with the Neuberg formula.
- A 60% adjusted score rises to the pair's own percentage on their other boards if that is higher; a 40% one falls in the same way.

## Your data

Your data is separate from the app, so updating, moving or deleting the app leaves it alone. **Show data folder** in the app opens a folder with:

- `clubs`: one file for each club, with its name, members and seasons.
- `events`: one file for each event, with its players, movement and scores.
- `movements.json` and `settings.json`: your custom movements, and choices such as the results folder.
- `deleted`: the files of events you deleted. To bring one back, quit the app, drag the file into `events` and open the app again.

Entering a score only writes that event's file. Beside each file is a `.bak`, which is the save before the last one. If a file is damaged, the app opens its `.bak` and tells you. Each event also keeps its players' names, so a lost club file can be rebuilt from its events.

The folder is here:

| System | Data folder |
|---|---|
| Mac | `~/Library/Application Support/Godot/app_userdata/Bridge Scorer/data` |
| Windows | `%APPDATA%\Godot\app_userdata\Bridge Scorer\data` |
| Linux | `~/.local/share/godot/app_userdata/Bridge Scorer/data` |

To move to another computer, of any kind, open the app there once and quit it. Then copy the contents of this folder into the one there. If you chose a results folder, choose it again in Settings. To use several computers at once, set up cloud sync instead.

These files are all on one disk, so copy the whole folder somewhere else now and then.

## Cloud sync with Firebase

Optional. **Settings**, at the bottom of the sidebar, connects the app to a Firebase project that you own. Every computer connected to it then has the same clubs, events and movements. Each one keeps a full copy, so scoring carries on without Wi-Fi.

### What you need

- A Google account, for the [Firebase console](https://console.firebase.google.com/). The free Spark plan is enough for a club ([prices](https://firebase.google.com/pricing)).
- The email address of each person who will score, including yourself.

The links below ask which project you mean, then open the right page. If Firebase has moved something, the names in bold are what to look for.

### Step 1: create the project

In the [Firebase console](https://console.firebase.google.com/), create a project. Any name will do. Google Analytics isn't needed.

### Step 2: add the scorers

1. Open [**Security > Authentication**](https://console.firebase.google.com/project/_/authentication/providers) and press **Get started** if it is there.
2. On the **Sign-in method** tab, turn on **Email/Password** and save. Leave the email link option off.
3. On the [**Users**](https://console.firebase.google.com/project/_/authentication/users) tab, press **Add user** for each scorer. Give each an email and a password. These are only for Bridge Scorer, not the passwords of their email accounts.

Firebase's own help: [password sign-in](https://firebase.google.com/docs/auth/web/password-auth).

### Step 3: create the database

Open [**Databases & Storage > Firestore**](https://console.firebase.google.com/project/_/firestore) and press **Create database**. Firebase also has a Realtime Database, which is a different thing and isn't used here.

- Edition, if asked: **Standard**
- Name, if asked: leave it as `(default)`
- Location: **europe-west2 (London)**, or another near you ([list](https://docs.cloud.google.com/firestore/docs/locations)). It can't be changed later.
- Mode: **production**

Production mode refuses everybody until you do the next step.

### Access rules

Step 4. The rules tell Firebase who may see and change your data. Having an account isn't enough: each scorer's address also has to be in the rules.

1. In Bridge Scorer, open **Settings**. In the access rules box, type the scorers' emails, one on each line.
2. Press **Copy access rules**.
3. Open [**Firestore > Rules**](https://console.firebase.google.com/project/_/firestore/rules).
4. Delete everything there, paste, and press **Publish**. Until you publish, nothing changes.

You can also copy the rules from here and put in the addresses yourself. Use lower case, with quotes round each address and commas between them:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /bridge-scorer/{record} {
      allow read, create, update: if request.auth != null
        && request.auth.token.email in ['anne@example.com', 'bill@example.com'];
    }
  }
}
```

- Each address must be exactly the one under Authentication > Users. `gmail.com` and `googlemail.com` count as different.
- New rules usually work within a minute, but can take several.
- To add a scorer later, add their user first, then publish new rules with everyone's address.
- To remove one, publish rules without them, then delete their user. What is already on their computer stays there.
- Never use Firebase's test mode or rules that say `if true`. They would let anyone read your members' names.

Firebase's own help: [Firestore rules](https://firebase.google.com/docs/firestore/security/get-started), [publishing rules](https://firebase.google.com/docs/rules/manage-deploy).

### Step 5: connect each computer

1. In the Firebase console, open [**Project settings > General**](https://console.firebase.google.com/project/_/settings/general). Under **Your apps**, add a web app (`</>`). Any name will do, and hosting isn't needed.
2. Copy the `firebaseConfig` it shows, from `const` to the last bracket. You can find it there again later ([Firebase's help](https://support.google.com/firebase/answer/7015592)).
3. In Bridge Scorer, paste it into **Settings** and press **Connect**.
4. Sign in with an email and password from step 2.

Start with the computer that has your data, and copy its data folder somewhere safe first. On the others, do only parts 3 and 4, with the same `firebaseConfig`.

### If something goes wrong

| The app says | What to do |
|---|---|
| The access rules don't let your address in | Your password was right, but the address isn't in the published rules. Do [Access rules](#access-rules) again, and check the address letter by letter. On the Rules tab, `if false` means the new rules weren't published. Make sure it is Firestore's Rules tab, not Realtime Database's or Storage's. Wait a few minutes, then press **Sync now**. |
| That email and password don't match | Check the address under Authentication > Users. **Email me a link to set my password** sends a new one. |
| Signing in with a password isn't turned on | Do step 2, part 2. |
| The Firestore database hasn't been created yet | Do step 3. If you did, its name must be `(default)`. |
| Firebase doesn't recognise the key | Press **Turn off cloud sync**, then do step 5 again with a fresh copy. |
| Firebase can't be reached | Carry on scoring: changes are sent when it is back. The rest of the message says what failed; the next lines say what to check. |
| … couldn't be looked up | Check the internet connection. If websites open, a DNS filter, parental control or security app may be blocking the address. |
| … didn't answer | See whether a firewall, security app or VPN blocks Bridge Scorer, and try without it or on another network, such as a phone's. The app doesn't use a proxy that is set in the computer's settings. |
| A secure connection couldn't be made | Check the computer's date, time and time zone. If they are right, a security app, VPN or work network is probably inspecting secure connections. Exempt `googleapis.com` or Bridge Scorer from that. |
| Something else answered | The Wi-Fi has a sign-in page. Open any website and sign in there. |
| Today's free Firebase allowance is used up | Carry on scoring. Syncing starts again the next day. |

Whatever it says, your scores are still saved on your computer.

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
3. Press the play button. To build a new app, use Project > Export and pick the system. On Linux, `tools/build.sh build` makes all three downloads.

Scoring is in `scripts/`, screens are in `ui/`. Run the checks with
`godot --headless --path . res://tests/run_tests.tscn`. `tools/test_sync.sh` checks cloud sync against Firebase's emulators on your own computer.

## Publish a new version

1. Change `config/version` in `project.godot`, and both Mac version lines in `export_presets.cfg`.
2. Write what's new in `CHANGELOG.md`, under a heading with the version, in place of what was there. The app shows this to people before they update.
3. Push to `main`. GitHub runs the checks, builds the three apps, tries an update on a Mac, a Windows and a Linux computer, and publishes the release if that version isn't out yet.

Keep the names of the three zip files. The app looks for the one for its own system, and the download links above use them too.

The app looks for updates in the repository named under `[updates]` in `project.godot`. Releases have to be public.

Never add real members' names or results, or a real Firebase configuration, to this repository.
