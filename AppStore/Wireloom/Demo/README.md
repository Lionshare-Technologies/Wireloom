# Demo feeds for App Store screenshots

`serve_demo.py` serves twelve invented news outlets on `http://localhost:8765/`, so Stories, Coverage, Coverage Gaps and the Feeds tab fill with clean, made-up news. Nothing in it names a real publication, person or place. It needs only the `python3` that comes with macOS.

- `serve_demo.py`: the server, the icons and pictures (drawn in Python), and a self-test.
- `demo_data.py`: the outlets, stories and article text.

Article dates are counted back from the moment the server starts. Start it shortly before you subscribe, and keep it running until the screenshots are done. If you restart it, erase the simulator and subscribe again.

## Steps (iPhone 17 Pro, then iPad Pro 13-inch)

1. In Terminal, from the repository: `python3 AppStore/Wireloom/Demo/serve_demo.py`. Leave the window open.
2. In Simulator, choose the device, then Device › Erase All Content and Settings. Run Wireloom on it from Xcode.
3. Go through the introduction: Continue; on AI Summaries choose Apple Intelligence (Local) if it is offered, otherwise Claude (you add the key later, step 4 of the screenshots); on Sync with iCloud choose Not Now (or Continue); on Choose Your Sources choose Skip for Now. The feeds then go into the On My iPhone (or On My iPad) account, which syncs nowhere.
4. Put the OPML file in Files: in the simulator's Safari open `http://localhost:8765/demo.opml`, choose Download. It is saved to Files › On My iPhone › Downloads.
5. In Wireloom: Settings › Import Subscriptions, choose the On My iPhone account if asked, then Browse › On My iPhone › Downloads › `wireloom-demo.opml`. The twelve feeds are added with their lean labels and refreshed at once.
6. Wait about ten seconds, then pull to refresh once. Stories and Coverage Gaps fill in.
7. Clean the status bar: `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`
8. Take each screenshot below with File › Save Screen (Command-S). It is saved to the Desktop at the device's size: iPhone 17 Pro 1206 × 2622, iPad Pro 13-inch 2064 × 2752.

The labels come in with the OPML file. To check or change one by hand: Settings › Stories › Feed Lean Labels (iPhone and iPad), or Settings › Stories › Label Feeds… on the Mac.

## The six screenshots

1. **Stories list.** The Stories tab. The rail story has the newest article, so it is at the top, followed by the Dunmere library, the Kittiwake probe and the kite festival.
2. **Coverage.** Open the rail story ("Tamsin Valley level crossing safety act", seven sources), open any of its articles and scroll down to the Coverage section: seven sources across all five leans.
3. **Coverage Gaps.** The Coverage Gaps tab lists three stories. Use "Port Halvery overnight buses": a Strong coverage gap on the Right, seven sources, none on the Right where about 2 were expected. Open it to show the gap at the top of the Coverage section.
4. **AI summary.** Open an article in the rail story, tap Summarize, then Summarize Story. It needs Apple Intelligence available in the simulator, or your own Anthropic API key under Settings › Stories with Claude chosen.
5. **Feeds tab.** The Feeds tab, then its filter button › Healthy: all twelve outlets in rows with Full text and their lean dot.
6. **Dark mode.** Switch the simulator to dark (Shift-Command-A), open the rail story's article from the Kestrel Bulletin, and capture its headline and picture. Switch back afterwards.

The source picker (Settings › Stories › How Stories Work, then Continue to Choose Your Sources) is left out for now: it shows real outlets with their suggested leans, and will come back once lean assignments come from a third-party source.

## The Mac

Use a separate macOS user account for the screenshots, so your own feeds are not touched.

1. Start the server (step 1 above), then in Terminal: `curl -o ~/Desktop/wireloom-demo.opml http://localhost:8765/demo.opml`
2. Open Wireloom. In the introduction: Continue, choose a summary option, Not Now for iCloud, Skip for Now for sources.
3. File › Import Subscriptions…, choose On My Mac and the file on the Desktop. Wait a few seconds, then File › Refresh (Command-R) once. The Mac shows the same stories: Stories and Coverage Gaps in the sidebar, Coverage below each story article.
4. Size the window to 1440 × 900 points: `osascript -e 'tell application "System Events" to tell process "Wireloom" to set size of front window to {1440, 900}'` (Terminal needs Accessibility permission the first time).
5. Capture the window without its shadow: `screencapture -i -w -o ~/Desktop/mac-1.png`, then click the window. On a Retina display this gives 2880 × 1800. For 2560 × 1600, use 1280 × 800 points.

## Outlets

| Outlet | Lean |
|---|---|
| Eastbank Tribune | Left |
| Fernside Daily | Left |
| Harbor Ledger | Lean Left |
| Westmark Journal | Lean Left |
| Quillon Wire | Center |
| Stonebridge Review | Center |
| Corvale Gazette | Center |
| Kestrel Bulletin | Center |
| Ridgeline Times | Lean Right |
| Alder Examiner | Lean Right |
| Wrenfield Observer | Right |
| Larch Dispatch | Right |

## Stories

| Story | Sources | What the app shows |
|---|---|---|
| Tamsin Valley level crossing safety act | 7, all five leans | No gap. The Coverage screenshot. |
| Port Halvery overnight buses | 7, none on the Right | Strong coverage gap on the Right |
| Marrowfield street tree plan | 6, none on the Right | Strong coverage gap on the Right |
| Velland Reserve Bank holds rate | 7, none on the Left | Strong coverage gap on the Left |
| Orrin free school lunches | 6, two per lean | No gap |
| Upper Wendle fiber broadband | 4 | No gap |
| Kittiwake probe reaches lunar orbit | 7 | Too recent to judge at first, then no gap |
| Greyspire Pass closed by snow | 6, two per lean | Too recent to judge at first, then no gap |
| Gullhaven harbor redevelopment | 5 | Too recent to judge at first, then no gap |
| Tolbridge astronomical clock restored | 3 | Too recent to judge at first, then no gap |
| Dunmere library reopens | 4 | Too recent to judge at first, then no gap |
| Saltmarsh Common kite festival | 2 | Too recent to judge |

Each outlet also has three single-source articles, so its feed looks busy.

## Checking the data

`python3 serve_demo.py --check` builds every feed in memory, checks it, and runs a Python copy of the app's story grouping and coverage gap rule against it, printing the table above with the numbers behind it. Run it after editing `demo_data.py`.
