<p align="center"><img src="docs/media/banner.svg" alt="Pillora: never lose track of a dose" width="100%"></p>

<p align="center">
<a href="https://github.com/azharcse14/Pillora/actions/workflows/ci.yml"><img src="https://github.com/azharcse14/Pillora/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
</p>

<p align="center">
<a href="#features">Features</a> ·
<a href="#gallery">Gallery</a> ·
<a href="#run">Run</a> ·
<a href="#siri">Siri</a> ·
<a href="#privacy">Privacy</a> ·
<a href="#good-to-know">Good to know</a> ·
<a href="#development">Development</a>
</p>

**Pillora** is a medicine reminder for iPhone, in English and Bangla. It reminds you when a dose is due, keeps a history of what you took, and warns you before you run out. It needs no account and no internet.

<p align="center"><img src="docs/media/tour.webp" alt="Marking a dose as taken, then opening the medicine list and the history" width="300"></p>

## Features

Click a feature to open it.

<details open>
<summary><b>Reminders</b></summary>
<br>

Mark a dose as taken, skip it or snooze it for 10 minutes, right from the notification. If you do nothing, Pillora reminds you again. Medicine names stay hidden on the lock screen unless you turn them on.

</details>

<details>
<summary><b>Schedules</b></summary>
<br>

Every day, on chosen weekdays, every few days, or in cycles such as 21 days on and 7 off. You can also add medicines that you only take as needed.

<img src="docs/media/editor.webp" alt="The form for adding a medicine" width="270">

</details>

<details>
<summary><b>Alarms for critical medicines</b></summary>
<br>

Turn on an alarm for a medicine you must not miss. It is made to ring even in Silent mode or a Focus, and comes on top of the normal reminder.

</details>

<details>
<summary><b>Widgets</b></summary>
<br>

See the next dose on the home screen and mark it as taken there. The lock screen widget shows the time and the number of doses, never the names.

</details>

<details>
<summary><b>History and stock</b></summary>
<br>

A calendar shows how each day went, with your adherence for the month. You can export it all as a CSV file. Pillora also counts your stock and tells you when it runs low.

<img src="docs/media/history.webp" alt="A month of history" width="270">

</details>

<details>
<summary><b>Import from Apple Health</b></summary>
<br>

Choose medicines you already keep in the Health app. Health does not share dose times, so you set those in Pillora.

<img src="docs/media/health.webp" alt="A medicine from Apple Health, ready to import" width="270">

</details>

## Gallery

Click a picture to see it full size. The data is made up.

<table>
<tr>
<td width="25%" align="center"><a href="docs/media/today.webp"><img src="docs/media/today.webp" alt="Today, with one dose due"></a><br>A dose is due</td>
<td width="25%" align="center"><a href="docs/media/taken.webp"><img src="docs/media/taken.webp" alt="Today, after taking the dose"></a><br>Taken</td>
<td width="25%" align="center"><a href="docs/media/medications.webp"><img src="docs/media/medications.webp" alt="The medicine list"></a><br>Medicines</td>
<td width="25%" align="center"><a href="docs/media/history.webp"><img src="docs/media/history.webp" alt="The history calendar"></a><br>History</td>
</tr>
</table>

## Run

You need a Mac with Xcode 26 or later, and iOS 26 or later.

```sh
git clone https://github.com/azharcse14/Pillora.git
cd Pillora
open Pillora.xcodeproj
```

Choose a simulator and press Run.

To use your own iPhone, pick your team under **Signing & Capabilities** for both `Pillora` and `PilloraWidgets`. A free Apple account is enough. If Xcode says an identifier is taken, change the bundle IDs and the App Group to your own, in the project, in `Config/*.entitlements` and in `Store.swift`.

## Siri

| Say | What happens |
|---|---|
| "What's my next dose in Pillora" | Tells you the next medicine and its time |
| "I took my medicine in Pillora" | Asks you to confirm, then marks the doses that are due |

Siri works in English, and only while the iPhone is unlocked.

## Privacy

Everything stays on your iPhone. There is no server, no account and no tracking. Pillora reads only the Health medicines you choose and writes nothing to Health.

## Good to know

- Pillora helps you remember. It does not give medical advice, so do not make it your only safeguard for a critical medicine.
- Apps installed with a free Apple account stop opening after 7 days. Run Pillora from Xcode again before then.
- Alarms have not been tested on a real iPhone yet, and the iOS 27 simulator cannot allow them.

## Development

Press <kbd>⌘U</kbd> in Xcode to run the tests. There are no third-party dependencies.

- `App/`: app start, alarms and Siri.
- `Widgets/`: home and lock screen widgets.
- `Shared/`: the "Taken" button used by the widget and the alarm.
- `PilloraKit/`: everything else.
  - `Domain`: schedules and reminder planning, in plain Swift.
  - `Persistence`: the SwiftData database, history and export.
  - `Reminders`: notifications and every change to the data.
  - `Features`: the screens.
- `docs/ARCHITECTURE.md`: the design and the reasons behind it (in Banglish).
