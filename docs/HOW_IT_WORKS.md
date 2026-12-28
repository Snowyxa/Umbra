# How Umbra works

## What it measures

| | How | Source |
|---|---|---|
| Heart rate, beat gaps | Live stream + the band's memory | WHOOP BLE protocol (WhoopBLE, MIT) |
| HRV | RMSSD in sleep, Malik filter, ln + 7-night blend | Task Force 1996; Plews et al. |
| Resting HR | Lowest 5-minute average in sleep | |
| Breathing rate | From beat gaps (respiratory sinus arrhythmia), Fourier transform, 9–30 a minute. Slower waves are blood pressure | Task Force 1996 |
| Recovery | HRV, resting HR, sleep, breathing rate and skin temperature vs your 30-night normal | |
| Strain 0–21 | Banister TRIMP, levels off towards 21 | Banister 1991 |
| Sleep + stages | Heart rate, its steadiness, and a still wrist. With a faster heart than usual, 30+ minutes without a stir is enough. The night starts at the first 30+ minutes without a stir. It ends at the last real wake-up: 10+ minutes awake, then less than 15 still | van Hees 2015, Webster 1982 |
| Sleep needed | Usual need + 5 min per strain point over 10 + missed sleep (half fades each day, 2 h at most) | WHOOP's parts, Umbra's sizes |
| Sleep consistency | Last 4 nights, every two compared: time both asleep ÷ time at least one asleep | WHOOP's idea, Umbra's formula |
| Sleep performance | Hours ÷ needed, minus up to 10% for efficiency under 90% and up to 10% for consistency under 80% | WHOOP's parts without sleep stress, Umbra's weights |
| Workouts | Heart rate 40% of the way from resting to max for 12+ minutes. Pieces with a break up to 15 min become one, if the average in the break stays above 20% | Umbra's sizes |
| Workout names | Compared with the ones you named: time, length, heart rate and how much your wrist moved. Under 60% sure it stays "Activity" and Training asks | WHOOP's idea, Umbra's formula |
| Next gym day | The one you did longest ago. Days come from your sets (half or more on chest, back, shoulders or legs) or your marks, the 6 weeks up to your last session. From 6 sessions on, a day has to be done twice, and it goes when you passed it over for 6 sessions (or two rounds, if that's more) | Umbra's sizes |
| Exercises of a gym day | Your own list once you changed it. Until then: what you did in your last 3 sessions of that day | Umbra's sizes |
| Name of a gym day | The main part, plus up to 2 muscles you trained (2 sets or more, or named by you) in most of your last 3 sessions of that day | Umbra's sizes |
| Processing | A found workout while the heart rate goes less than 15 minutes past its end, at most an hour | Umbra's sizes |
| Calories | Resting (Cunningham / ten Haaf) + active: the extra on top of it (Swain, else Keytel). A workout shows its part of the active calories. Lifting counts at most 6 METs, in the workout and in the day, because heart rate overstates it | Compendium of Physical Activities |
| VO₂ max | 15.3 × max HR ÷ calm awake HR. Keeps the last number until there's enough awake time. One day moves it a seventh of the way | Uth 2004 |
| Stress 0–3 | Heart rate per 15 minutes against your last 14 days: awake with awake (your normal = 1), asleep with asleep (your normal = 0.5). Without workouts and minutes of walking around (average motion over 0.2 g). Averages count awake only | Umbra's sizes |
| Umbra Age | Sleep, regularity, VO₂ max, zones, steps, strength → years | Yin 2017, Windred 2024, Kodama 2009, Arem 2015, Banach 2023, Momma 2022 |
| Pace of aging | Umbra Age of the last 30 days − of the last 180, only habits both have. 1× + 0.5× per year, from −1× to 3× | WHOOP's scale; the 0.5 is Umbra's choice |
| Estimated max (weights) | kg × (1 + reps ÷ 30), up to 12 reps | Epley |
| Sets per muscle (only the Coach uses it) | Last 7 days: main muscle 1, helping muscles ½. 10 is the mark | Schoenfeld 2017 |
| Cycle phases | Ovulation 14 days before the next period; length = the middle one of your last 6 | Textbook, from the dates you tap |

**Stages are an estimate.** Each minute is compared with that night and up to 14 nights before it, so a night with less REM
shows less REM. The two bars (deep 1.1, REM 1.0) were set on simulated nights and four real ones. They haven't been
checked against a sleep lab.

**Steps** are the iPhone's, plus the ones it missed. The band keeps a counter in every record (`BandSteps`). Umbra only uses
it in seconds the band says you walk or run, and leaves out impossible jumps. It isn't exactly one per step, so Umbra first
compares it with the iPhone: at least 5 hours with 500 or more on both, from the last 90 days, and then the middle ratio.
After that an hour gets the band's steps only when the iPhone missed at least 100 and a quarter of its own count.
The iPhone keeps 7 days, so older days don't change anymore.

**Blood oxygen is experimental.** The band works out a percentage itself, 30 seconds every 20 minutes while you sleep.
Umbra takes the middle of each time and averages those, from 3 times on (`BloodOxygen`). Another project compared the byte with WHOOP's
app: on one band it matched for 8 nights, on another it didn't for 2. Some bands never fill it in. So it's shown
without a verdict, and it doesn't count for recovery, warnings or the PDF report.

## What becomes yours

All of it looks at the last 30 days, so it follows you when you change.

| | Starts as | Then | Needs | Limits |
|---|---|---|---|---|
| Sleep need | 8 h | The usual length of nights with HRV up and resting HR down | 14 nights, full at 30 | 7 – 9.5 h |
| Strain target | Set by recovery alone | Moves with the strain you woke up well from | 10 days | −4 to +3, never up on a red day |
| Recovery mix | HRV 60, resting HR 20, sleep 15, breathing 5, temperature 5 | Each moves with how well it matched your check-in | 14 check-ins | Half to 1.5× |
| Habits | Nothing | Recovery with the habit against without it | 5 mornings each, 3 points apart | |

These are Umbra's own rules, not WHOOP's, and not tested in a study. A habit that goes together with low recovery
is not proof that it caused it.

## How many nights each number needs

A night counts once resting heart rate and HRV were measured in it. For Umbra Age, every night with sleep counts. The waiting times are WHOOP's.

| Number | Nights | Until then |
|---|---|---|
| Recovery | 4 | Shown in grey from the second night |
| Stress | 4 | Hidden; after that it compares with your last 14 days |
| Health Monitor | 7 | Last night's values, without a verdict |
| VO₂ max, HRV trend | 14 | Hidden |
| Umbra Age | 21 | Hidden; keeps learning until 90 |

## Raising VO₂ max

Health → VO₂ max uses one session: 4 × 4 minutes at 90–95% of your max heart rate, 3 easy minutes in between.
Helgerud 2007 and Hov 2023 found it works better than calm training or short sprints. The average for your age is from
the FRIEND registry, the 12-minute run is Cooper's.

## When a new day starts

A day runs from one night to the next, like WHOOP's.

- **After midnight** yesterday stays on screen, and what you do still counts for it.
- **When you open Umbra after 3 hours of sleep or more**, the new day starts at once. If you fall asleep again, the
  rest of your night is added to it. WHOOP also starts a day only once it has your sleep.
- **While Umbra is closed**, it waits until you've been up for 15 minutes. Then it moves to the new day, with your sleep and recovery in it.
  After a short sleep (under 3 hours) it waits 90 minutes, in case you fall asleep again.
- **No night found?** When you open Umbra from 09:00 on, it moves on anyway. While it's closed, it moves on at noon, or 2 hours after your usual wake time if that's later. At 18:00 at the latest.
- **By hand:** the › next to TODAY starts the new day when the page is still on yesterday.
- Strain, heart-rate zones and activities are counted from night to night. Steps, resting calories and the stress
  chart follow the clock.
- The Training tab follows the day on screen. A session you finish before 06:00, while the evening before is still
  showing, counts for that evening.

## Your data

- Health data is on the phone. Umbra has no server.
- **Raw band data:** every byte the band sends is kept, one file per day, in the Files app
  (On My iPhone → Umbra → Raw band data). After an update that decodes more, Profile → Data and help →
  **Re-read band data** fills in your old days.
- **Export:** Profile → Data and help → Share last 24 hours or last 7 days. One file with every minute and
  what Umbra made of it, to check and tune the numbers.
- **App stats:** Share app stats, 30 days. The dashboard numbers as a table (CSV). Yesterday's day file and this
  table are also saved by themselves in Files → Umbra → Day files. Yesterday's file is only written again when
  something in it changed.
- **Backups:** Keychain lifeboat (survives reinstall) and automatic full backups in Files → Umbra → Backups.

## How the Coach looks back

- Umbra itself works out the numbers for a question about earlier days, a workout or "why" (`LookBack`). The AI gets
  them with the question and only puts them into words.
- It looks at the last 30 days. "This week" is the last 7 days against the 7 before. Strain, steps, stress and calories
  leave today out, because today isn't finished.
- "Why" lists what differs from your normal. That makes it a likely reason, not proof.

## When the AI runs

- The Coach's model takes 1 to 3 GB of memory, and iOS closes other apps to make that room. So it's only loaded when you send a
  message that needs it. It goes 30 seconds after the answer, and at once when you leave the Coach or Umbra.
- Three models to pick from: Standard (MiniCPM5 2B, English only), Light (Qwen 3 1.7B) and, on iPhones with 8 GB of memory, Large
  (Qwen 3 4B). MiniCPM5 writes its orders in the answer itself, so `CoachToolText` reads them.
- Standard gets extra training on top: a 50 MB add-on (LoRA), made from made-up chats and downloaded once from this
  repository (release `coach-1`), with its checksum in the app. The model itself isn't changed, so the app can take the
  training off again for general questions.
- Apple's own AI reads a new recipe once: right after you save it, or when you open Kitchen.

## What the Coach answers without training

- **Risky questions** (emergencies, medicine, amounts) get a fixed text from the app (`CoachSure`). Checked against public
  health pages; no doctor has read them.
- **Your alarm** ("is my alarm on?"): the app knows that itself.
- **General questions** ("why do muscles cramp?", `CoachFacts`): Standard answers them without the extra training and
  without your data. "What is…?" is looked up on Wikipedia when that's on, and only used when the page title matches.

## What the Coach may change

- **A question or a remark changes nothing** (`CoachGuard`): checked in code, whatever the model wanted to do.
- Clear orders (combine, undo, on or off, theme, open a page) are carried out by the app itself, without the AI.
  Everything else goes to the AI, which can do the same things.
- **Times of an activity** too ("it started 15 minutes earlier", `ActivityFix`): the app does the sums. The AI may only use
  times you really said. "Didn't it start earlier?" looks at your heart rate up to 45 minutes before the start, and asks first.
- **Alarms** ("quarter past six", "no alarm", "half an hour earlier", `AlarmOrder`): read by the app. If the message holds more, the AI
  reads it, and the app checks the time against what you said. A time you didn't say is never used.
- **Undo** puts back the Coach's last change to activities, settings or your week, unless you changed something there since.
- It can't delete your data, or touch the band's pairing or firmware.

## Opening Umbra

- The logo is drawn first. The pages and your numbers load behind it.
- Finished days (up to six months) are worked out once and saved. A day is worked out again when its data,
  steps or activities change, and so are the days after it, because they are compared with it.
- An update of the app or a change to your profile works out every day again.
- A tab is made the first time you open it, and then stays.

## While you're looking

- Live heart rate brings today up to date once a minute. That happens in the background (`DayWork`): the old numbers stay
  on screen until the new ones are ready.
- The animation around Umbra Age (`Vortex`) follows nothing: not your heart rate, not the band. Dots with about the same
  brightness are painted together, away from the screen's own thread. All colours come from your theme. The orb and the orbits change once your age is known.

## Alarm

The band vibrates at your alarm time (set in the Sleep Planner, programmed again on every connection).
The phone rings 2 minutes later as a backup. Pick the strength and feel it in Band settings →
Advanced → **Alarm vibration**.

## Syncing

- **Home and Health:** the band sends live heart rate. **Other tabs (after a minute) and the background:** the live
  stream is off to spare the band's battery (both channels: WHOOP's own and the standard one).
- **The band's memory** is downloaded every 15 minutes while Umbra is open, every hour in the background, and when you
  open Umbra (not when that was done in the last 90 seconds). With 20% battery or less: every hour (`BandPower`).
- **Music comes first.** Earphones, Wi-Fi and the band share one radio. While another app plays sound, the background waits
  90 minutes, and opening Umbra downloads at most every 5. Those downloads, and all in the background, pause after every part.
  Umbra only looks whether something plays; it never touches the sound.
- A band that comes and goes doesn't download each time in the background. After links that break right away, iOS waits 2, 5,
  15 and then 60 seconds before the next try. Without a known band, Umbra only searches while it's open.
- Coming back into range in the background only downloads; it doesn't start the live stream.
- Leaving Umbra after a long time reads the memory once more first when needed, so the live stream can go off right away.
- In the background the band's small messages wake Umbra up; iOS adds a moment now and then (Background App Refresh).
- **Battery on the (i) page:** how long a full charge lasts, from the drop since the last charge (`BatteryPace`), and how
  long live heart rate was on in that time (`BandUse`).
- **Battery log** (`BatteryLog`): per day the drop, live and broadcast hours, downloads, connections, charging and the app
  version, 90 days back. It's in the shared day and week files, in the error log, and in Files → Umbra → Day files
  (`umbra-battery.csv`). Time and drop between two readings are spread over the days in between.
- **Phone log** (`PhoneLog`, `PhoneMeter`): per day the time on screen, processor time, most memory, Bluetooth data, downloads and
  how long the Coach's AI was in memory. In the same files (`umbra-phone.csv`), and in Profile → Data and help → Battery and phone.
- **Broadcast left on by another app:** the band remembers that setting itself. With your switch off, Umbra asks the
  band once per connection. Only when the band says "on" Umbra writes "off", and then asks again (`BroadcastCheck`).
- The live stream stays on in the background when the memory can't be trusted: three downloads in a row fail, the firmware is
  locked, or the band has no recent records (`BandPower`).
- The band frees a piece of memory only after Umbra saved it. A piece with missing packets is asked again. If exactly
  the same packets are missing three times, and more than half arrived,
  Umbra keeps what it got and moves on (`HistorySync`).
- **The iPhone's battery:** moving pictures stand still when a page covers them. In Low Power Mode decoration moves
  less (`PowerSaver`) and the on-device AI doesn't tidy up recipes. In the background steps are read every 6 hours at most.
- **The band's clock** can be lost after an empty battery. The band then stops saving, or saves with impossible dates.
  On every connection Umbra reads the clock, sets it when it's more than a minute off, and reads it again (`BandClock`).
  Records with impossible dates stay on the band until its clock is right. After that they're skipped, so newer
  data can come in; their raw bytes stay on the phone.
- **Pairing:** only a device with WHOOP's own service is saved as your band. A chest strap is passed over.
- **Broadcast heart rate** switched off while the band is away is sent again on the next connection.
- **Green** = everything is in. **Orange** = more than 65 minutes still has to come in. **Red** = no band.
- "Last sync" is the moment up to which your data is really on the phone.
- Swiping Umbra away stops syncing (iOS doesn't restart it). Umbra tells you once when that happens.

## Notifications

Umbra closed, band battery (20% and 10%), recovery ready, unusual night, and bedtime (off by default).
Switch them in Profile → Notifications.

## Kitchen from the Share sheet

Share → Umbra only drops the link and closes. Umbra reads the recipe when you open it. A link that
fails stays on the Kitchen page with the reason and a Retry button.
