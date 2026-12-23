# Demo feeds for App Store screenshots

`serve_demo.py` serves twelve invented news outlets on `http://localhost:8765/`, so Stories, Coverage, Coverage Gaps and the Feeds tab fill with clean, made-up news. Nothing in it names a real publication, person or place. It needs only the `python3` that comes with macOS.

- `serve_demo.py`: the server, the icons and pictures (drawn in Python), and a self-test.
- `demo_data.py`: the outlets, stories and article text.

Article dates are counted back from the moment the server starts. Start it shortly before you subscribe, and keep it running until the screenshots are done. If you restart it, erase the simulator and subscribe again.

Run a normally signed build. A build made without code signing has no iCloud entitlement and quits at the Sync with iCloud step of the introduction.

## Steps (iPhone 17 Pro, then iPad Pro 13-inch)

1. In Terminal, from the repository: `python3 AppStore/Wireloom/Demo/serve_demo.py`. Leave the window open.
2. In Simulator, choose the device, then Device › Erase All Content and Settings. Run Wireloom on it from Xcode.
3. Go through the introduction: Continue; on AI Summaries choose Apple Intelligence (Local) if it is offered, otherwise Claude, and paste your Anthropic API key when it asks; on Sync with iCloud choose Not Now (or Continue); on Choose Your Sources choose Skip for Now. The feeds then go into the On My iPhone (or On My iPad) account, which syncs nowhere.
4. Put the OPML file in Files: in the simulator's Safari open `http://localhost:8765/demo.opml`, choose Download. It is saved to Files › On My iPhone › Downloads.
5. In Wireloom: Settings › Import Subscriptions, choose the On My iPhone account if asked, then Browse › On My iPhone › Downloads › `wireloom-demo.opml`. The twelve feeds are added with their lean labels and refreshed at once.
6. Wait about ten seconds, then pull to refresh once. Stories and Coverage Gaps fill in.
7. Clean the status bar: `xcrun simctl status_bar booted override --time 15:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`. Pick a time later than the newest story's.
8. Take each screenshot below with File › Save Screen (Command-S). It is saved to the Desktop at the device's size: iPhone 17 Pro 1206 × 2622, iPad Pro 13-inch 2064 × 2752.

The labels come in with the OPML file. To check or change one by hand: Settings › Stories › Feed Lean Labels (iPhone and iPad), or Settings › Stories › Label Feeds… on the Mac.

## The five screenshots

1. **Stories list.** The Stories tab, newest story at the top.
2. **Coverage Gaps.** iPhone: the Coverage Gaps tab with its three stories and the tip. iPad and Mac: open "Port Halvery overnight buses" and scroll to the Coverage section, a Strong coverage gap on the Right.
3. **Feeds.** iPhone and iPad: the Feeds tab with the twelve outlets. Mac: select one outlet in the sidebar and its first article.
4. **AI summary.** Open an article in the Port Halvery story, choose Summarize, then Story. It needs Apple Intelligence available, or your own Anthropic API key with Claude chosen. Apple Intelligence is not available in simulators on an Intel Mac.
5. **Dark mode.** Switch the simulator to dark (Shift-Command-A) and open the Dunmere library article from the Alder Examiner. Switch back afterwards.

The source picker (Settings › Stories › How Stories Work, then Continue to Choose Your Sources) is left out for now: it shows real outlets with their suggested leans, and will come back once lean assignments come from a third-party source.

## The Mac

Use a separate macOS user account for the screenshots, so your own feeds are not touched.

1. Start the server (step 1 above), then in Terminal: `curl -o ~/Desktop/wireloom-demo.opml http://localhost:8765/demo.opml`
2. Open Wireloom. In the introduction: Continue, choose a summary option, Not Now for iCloud, Skip for Now for sources.
3. File › Import Subscriptions…, choose On My Mac and the file on the Desktop. Wait a few seconds, then File › Refresh (Command-R) once. The Mac shows the same stories: Stories and Coverage Gaps in the sidebar, Coverage below each story article.
4. View › Hide Status Bar, so the article's address does not show at the bottom of the window.
5. Capture the window without its shadow: `screencapture -i -w -o ~/Desktop/mac-1.png`, then click the window. Keep the pointer off links. The main window is 1345 × 900 points at its widest on a 1680 × 1050 display, which gives 2690 × 1800; `frame.py` places that in a 2880 × 1800 screenshot.
6. For light captures while the Mac is in Dark Mode, open Wireloom with `open Wireloom.app --args -NSRequiresAquaSystemAppearance YES`.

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
| Tamsin Valley level crossing safety act | 7, all five leans | No gap |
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
