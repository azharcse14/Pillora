# Pillora: plan o architecture

iOS medicine reminder app. Swift 6, SwiftUI, SwiftData. Backend nei, third-party dependency nei.

**Mul protisruti:** thik shomoy reminder asha. Baki shob feature er pore. Kono design choice-e reminder miss howar shombhabona barle sheta baad.

## 1. Scope

| Ache | Nei (ar keno) |
|---|---|
| Medication add/edit/archive | Dose-er poramorsho: app shudhu user-er deya totho mone koray |
| Flexible schedule, as-needed oshudh | Drug interaction check: bhul hole khoti, licensed data lagbe |
| Reminder, Taken / Skip / Snooze | Nijer backend o account: on-device-ei kaj hoy |
| History, adherence, refill alert | Android |
| Widget, iCloud sync, Apple Watch (porer phase) | |

## 2. Mul shiddhanto

| Bishoy | Shiddhanto | Karon |
|---|---|---|
| Minimum OS | iOS 26 | AlarmKit ar HealthKit Medications API 26 theke; purono OS-er fallback code lagbe na |
| Storage | SwiftData, app-er nijer container | App Group-e paid account lagbe. Widget-er age (ba prothom release-er age) database App Group-e sorate hobe |
| UI pattern | View `@Query` diye pore, shob write `MedicationService` diye jay | Read-er jonno repository layer shudhu boilerplate. Write ek jaygay, karon protiti write-er por reminder replan korte hoy |
| Modularity | Ekta local package, 5-ta target | Dependency-r dik compiler enforce kore |
| Concurrency | Swift 6 language mode, service `@MainActor` | Data chhoto; background actor lagbe jodi profiling-e dhora pore |
| Project file | Xcode synchronized folder | File add korle `.pbxproj` conflict hoy na, XcodeGen/Tuist lage na |

## 3. Module

```mermaid
graph TD
  App[Pillora app] --> Features
  Widget[PilloraWidgets, phase 3] --> Persistence
  Widget --> DesignSystem
  Features --> Reminders
  Features --> DesignSystem
  Reminders --> Persistence
  Persistence --> Domain
```

| Target | Dayitto | Import korte parbe na |
|---|---|---|
| `Domain` | Schedule rule, occurrence hishab, notification plan, adherence. Pure value type o function | SwiftUI, SwiftData, UserNotifications |
| `Persistence` | `@Model` class, `VersionedSchema`, container, Domain-e mapping | SwiftUI |
| `Reminders` | `MedicationService`, notification center-er shathe sync, action handle | SwiftUI |
| `DesignSystem` | Color, typography, shared component | Persistence, Reminders |
| `Features` | Today, Medications, History, Settings, Onboarding screen | UserNotifications (shorashori) |

```text
Pillora/
├── Pillora.xcodeproj
├── App/                    # @main, dependency wiring
├── Config/Info.plist       # background refresh
├── PilloraKit/
│   ├── Package.swift
│   ├── Sources/{Domain,Persistence,Reminders,DesignSystem,Features}/
│   └── Tests/{DomainTests,PersistenceTests,RemindersTests}/
├── PilloraUITests/
└── docs/ARCHITECTURE.md
```

## 4. Data model

**Medication**: `id`, `name`, `form`, `strength` (jemon "500 mg"), `notes`, `createdAt`, `archivedAt?`, `stockCount?`, `refillThreshold`

**ScheduleVersion**: `medication`, `rule`, `times`, `amount`, `startDay`, `endDay?`, `activeFrom`, `activeUntil?`
- `rule`: `daily` | `weekdays(Set)` | `everyNDays(n)` | `cycle(on, off)`
- As-needed oshudh-er kono Schedule thake na.

**DoseLog**: `medication`, `key?`, `status: taken | skipped`, `actedAt`, `amount`, `stockDeducted`, ar naam/strength-er snapshot

Niyom:
1. **Occurrence store hoy na.** Schedule theke hishab hoy. Store korle schedule edit-er por purono row poriskar korar jhamela thake.
2. **Missed store hoy na.** Shomoyer por 2 ghonta "due", tarpor log na thakle missed.
3. **Schedule edit mane notun version.** Puronotar `activeUntil = now`, notun row `activeFrom = now`. Tai edit korle purono history bodlay na.
4. **Dose key = medication id + local din + shomoy.** Schedule id thakle, dose age kheye pore schedule edit korle app abar oi dose khete bolto. Notification ar app duita thekei Taken chaple ekta-i log hoy.
5. **Medication delete na, archive.** User "shob data muche felo" chaile asholei muche jabe.
6. **CloudKit-compatible schema prothom din theke:** `.unique` na, property-te default ba optional, relationship optional. Uniqueness `MedicationService` dekhe; sync ashar por duplicate key read-er shomoy merge hobe.

## 5. Reminder engine

Ekta pure function shob thik kore, ekta patla layer sheta iOS-e pathay:

```text
plan(schedules, logs, now, calendar, budget) -> [PlannedNotification]   // Domain
sync(plan) : pending request-er shathe diff kore add/remove             // Reminders
```

### 64-er shima
iOS app proti 64-ta pending local notification request rakhe ([Apple DTS](https://developer.apple.com/forums/thread/811171)). Apple forum-e ekjon developer-er report: beshi dile shesh-e add kora gulo thake, shobcheye kacher gulo na (official docs-e jachai kora hoyni). Tai:

- Eki minute-er shob oshudh **ekta** notification-e group hobe.
- Shobcheye kacher reminder age, mot budget 60. Dine 4-ta alada shomoy hole proy 15 din cover hoy; follow-up on thakle kom.
- Snooze kokhono bad pore na: 3-tar beshi hole reminder-er budget kome.
- Stock kome gele din-e ekbar, shokal 10-tay, refill alert (ekta slot). Refill korle bondho.
- Shesh slot-e ekta "Pillora kholo, noile reminder bondho hoye jabe" notification, plan-er shesh reminder-er ek din age.

Repeating trigger bebohar korbo na: ete ajker dose age kheye felleo reminder ashe, ar `everyNDays` / `cycle` prokash kora jay na.

### Kokhon replan
App launch o foreground, protiti write, notification action, time zone ba ghorir bodol, ar `BGAppRefreshTask`. Shesh-ta best-effort, iOS guarantee dey na, tai er upor nirbhor kora jabe na.

### Shomoy
- Dose wall-clock shomoy-e: "shokal 8-ta" mane user jekhane ache shekhankar 8-ta.
- DST-te je shomoy nei, tar porer valid shomoy. Je shomoy duibar ashe, prothom-ta.
- 24 ghonta jog kore din gona nishedh, shob `Calendar` diye.

### Notification
- Action: **Taken**, **Skip**, **Snooze 10 min**.
- Follow-up: 15 min-e response na thakle ar ekbar (setting-e bondho kora jay, budget-e dhora hoy).
- Time Sensitive level, jate Focus-e atke na jay. Entitlement (paid account) na thakle iOS eta shadharon notification hishebe dekhay.
- Lock screen-e oshudher naam default-e **lukano**: "Oshudh khawar shomoy hoyeche".
- Permission na dile Today screen-e sthayi warning o Settings-er link.
- Database-er file protection `completeUntilFirstUserAuthentication`. Er cheye kora hole phone lock thaka obosthay "Taken" save hobe na.

### AlarmKit (phase 3, opt-in)
Shudhu user-er "khub joruri" mark kora oshudh-e. Ghono schedule-e alarm deri ba miss howar ekta [developer report](https://developer.apple.com/forums/thread/825427) ache, tai eta default na; age real device-e test.

## 6. Screen

| Tab | Kaj |
|---|---|
| Today | Ajker dose shomoy onujayi, ek tap-e Taken, undo, as-needed log |
| Medications | List, add/edit flow, stock, archive |
| History | Calendar, adherence %, oshudh onujayi filter |
| Settings | Notification, privacy, export, data delete |

Adherence = taken / (taken + skipped + missed). Bhobisshoter dose ar as-needed bad.

Export: CSV, daktar-ke dekhanor jonno. Stock: Taken dile kome, Undo dile thik je-tuku kome chilo ferot.

Accessibility shuru theke: Dynamic Type, VoiceOver label, status shudhu rong diye bojhano na. Text String Catalog-e, English ar Bangla.

## 7. Privacy

- Shob data device-e. Analytics ba third-party SDK nei.
- Log-e oshudher naam lekha jabe na.
- iCloud sync opt-in, user-er private database-e.
- Onboarding-e lekha thakbe: eta medical advice na, reminder fail korte pare.

## 8. Testing

| Level | Ki |
|---|---|
| Domain (Swift Testing) | Protiti rule, mash/bochhor-er shesh, leap day, DST duidik, time zone bodol, schedule version, budget o grouping |
| Persistence | In-memory container, mapping, disk theke abar khola, schedule edit-er por history |
| Reminders | Fake notification center: diff, duplicate Taken, snooze, permission nei |
| UI | Ekta mul flow: oshudh add, Today-te dekha, Taken |
| Real device | Lock, Focus, reboot, force-quit, time zone bodol; protiti release-er age |

Notification center-er protocol thakbe, karon test-e fake lagbe. Onno kono protocol dorkar na hole na.

## 9. Phase

| Phase | Kaj | Shesh hobe jokhon |
|---|---|---|
| 0. Foundation | Xcode project, package, CI, DesignSystem-er mul token | Faka app simulator-e chole, CI green |
| 1. Core (MVP) | Domain, Persistence, reminder engine, Today, Medications, Onboarding | Section 8-er real device checklist pass |
| 2. History | History, adherence, stock o refill alert, export | Schedule edit-er por purono history thik thake |
| 3. Platform | Widget, Siri/App Intents, AlarmKit | Widget theke Taken dile app o reminder duitai update hoy |
| 4. Sync | iCloud, Apple Watch, HealthKit theke import | Dui device-e Taken dile ekta log |

Phase 1-er bhitor order: `Domain` + test, tarpor `Persistence`, `Reminders`, shesh-e UI. Shobcheye jhukir jinish age.

## 10. Jhuki

| Jhuki | Byabostha |
|---|---|
| User onek din app na khulle reminder shesh | Budget, sentinel notification, action theke replan |
| Time zone bodlale pending notification-er achoron | Trigger-e time zone na deya; phase 1-e real device-e jachai |
| Dui device-e double reminder | Phase 4-e device proti reminder on/off |
| HealthKit-e dose lekha jay kina nishchit na | Shudhu import dhora; phase 4-er age Apple docs jachai |
| CI (`macos-26`, Xcode 26.6) ar local Xcode 27 alada | Dui iOS version-e test hoy; `swift-tools-version` 6.2-te rakha |

## 11. Shiddhanto

- Bundle ID: `com.azharcse14.pillora`
- Minimum iOS 26, shudhu iPhone, portrait
- Baki: paid Apple Developer account (Time Sensitive, App Group, iCloud o release-er jonno)
