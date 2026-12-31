# BLE91 user guide

This guide covers everything you do with a BLE91 watch: installing it, using the watch and the app, adding modes, and going back to Ollee's software. It describes version 0.9.2 of the app and the watch software.

BLE91 runs on the Ollee Watch One board inside a Casio F-91W. It is an unofficial project: Ollee does not make or support it.

<!-- contents -->
## Contents

- [Part 1: Get started](#part-1-get-started)
  - [Before you install](#before-you-install)
  - [Install the app](#install-the-app)
  - [Install BLE91 on the watch](#install-ble91-on-the-watch)
  - [Pair the watch](#pair-the-watch)
- [Part 2: Use the watch](#part-2-use-the-watch)
  - [Buttons](#buttons)
  - [Move between screens](#move-between-screens)
  - [Clock](#clock)
  - [Light](#light)
  - [Set a value on the watch](#set-a-value-on-the-watch)
  - [Alarm (`AL`)](#alarm-al)
  - [Stopwatch (`ST`)](#stopwatch-st)
  - [Countdown (`CN`)](#countdown-cn)
  - [Battery and sleep (`00`)](#battery-and-sleep-00)
  - [Set the time by hand](#set-the-time-by-hand)
  - [Turn Bluetooth on or off](#turn-bluetooth-on-or-off)
  - [Lost mode (`WA`)](#lost-mode-wa)
  - [Change the battery](#change-the-battery)
- [Part 3: Modes](#part-3-modes)
  - [Add a mode](#add-a-mode)
  - [Phone - laptop (`PL`)](#phone---laptop-pl)
  - [2FA codes (`2F`)](#2fa-codes-2f)
  - [Phone requests (`Ht`)](#phone-requests-ht)
  - [Home Assistant (`HA`)](#home-assistant-ha)
  - [Decision ball (`8`)](#decision-ball-8)
  - [Pomodoro (`Po`)](#pomodoro-po)
- [Part 4: The app](#part-4-the-app)
  - [Watch](#watch)
  - [Settings](#settings)
  - [Update the app](#update-the-app)
  - [Update the watch](#update-the-watch)
  - [Privacy](#privacy)
- [Part 5: Problems and the way back](#part-5-problems-and-the-way-back)
  - [Common problems](#common-problems)
  - [The watch shows `bOOt`](#the-watch-shows-boot)
  - [Start recovery by hand](#start-recovery-by-hand)
  - [Return to Ollee's software](#return-to-ollees-software)
<!-- /contents -->

# Part 1: Get started

You need a Casio F-91W with an Ollee Watch One board, and an Android phone. After setup you can also use the app on a Mac.

## Before you install

- BLE91 works only on board version **HW 01.05.00**. The app reads the version first and installs nothing on any other board.
- Installing BLE91 erases Ollee's software and every setting on the watch.
- You can go back later. The BLE91 app includes Ollee's official software for this.
- The watch connects to one device at a time. Close the Ollee app and any other watch app, and keep the watch next to the phone.

## Install the app

1. Copy the APK file to the phone and open it.
2. If Android asks, allow the app you opened it from to install unknown apps. Then tap **Install**.
3. Open BLE91, tap **Find watch** and allow Bluetooth access.

### Install the app on a Mac

1. Download the Mac file, unzip it and move BLE91 to **Applications**.
2. Open BLE91. macOS says that it cannot verify the app, because Apple has not checked it. Click **Done**, not **Move to Trash**.
3. Open **System Settings**, **Privacy & Security**, scroll down to **Security** and click **Open Anyway**. Enter your Mac password.
4. Allow Bluetooth access.

macOS asks once for every version you download. After that, BLE91 opens normally. If you do not see **Open Anyway**, open BLE91 again and go back to this page.

## Install BLE91 on the watch

Follow these steps if the watch still runs Ollee's software. If it already runs BLE91, go to [Pair the watch](#pair-the-watch).

1. Tap **Find watch**. The app shows **Ollee software**. Tap **Check the board**. Nothing on the watch changes yet.
2. If the board is 01.05.00, the app says that the copy for the way back is ready. Tap **Erase and install**.
3. Keep the watch next to the phone and the app open. The watch shows `bOOt` during the installation, then starts with BLE91.

If the app says **Didn't work**, the watch has not changed. Check that it is not connected to another phone and tap **Try again**.

## Pair the watch

Pairing always starts on the watch, so no phone can pair unless you allow it.

1. On the watch, press **M** (bottom left) until you see `00`.
2. Hold **L** (top left) for 2 seconds. The watch shows `bL OPEn` and stays open for pairing for 2 minutes.
3. The watch shows a 6-digit code. Type it in the app and tap **Confirm**.
4. When the app says **Correct. Press A.**, press **A** (right) on the watch. The watch briefly shows `bL On` and the app shows **Paired**.

If the code is wrong, the watch closes pairing. Hold **L** again and start over. If the app cannot find the watch, tap the watch glass 3 times with your finger, then tap **Search again** in the app.

The watch remembers up to four devices. Pair another phone or a Mac with the same steps. A fifth device replaces the oldest pairing.

[Back to contents](#contents)

# Part 2: Use the watch

Each topic below explains the buttons on the watch first, then the matching settings in the app.

## Buttons

| Button | Position | What it usually does |
|---|---|---|
| **L** | Top left | Light, next field, lap |
| **M** | Bottom left | Next screen |
| **A** | Right | Start, change, confirm |

"Hold" always means 2 seconds. In tables, **A long** and **L long** mean the same thing.

- While an alarm rings, the first press only stops the sound. While the display sleeps, the first press only wakes it.
- After 3 minutes without a press, the watch returns to the clock.

## Move between screens

The watch has two menus. You choose in the app which screen goes where.

- **Press M**: go to the next screen. After the last screen, the menu starts again.
- **Hold M**: open the second menu. Hold it again to return to the clock. If the second menu is empty, nothing happens.

The main menu starts in this order: clock, alarm (`AL`), stopwatch (`ST`), countdown (`CN`), battery and sleep (`00`), set the time.

**In the app:** open **Faces** to change the order. Touch and hold the lines at the start of a row and drag it.

- The main menu has 5 places and the second menu has 6.
- The clock always comes first, and `00` cannot leave the main menu.
- The countdown moves with the stopwatch and takes no extra place.
- Removing a screen from a menu keeps its settings.

## Clock

The clock shows the day, date, hours, minutes and seconds. Press **A** to switch between 12 and 24 hours, and **L** for the light. The watch sets its own time whenever it connects to the phone.

| Sign | Meaning |
|---|---|
| `24H` | 24-hour format |
| `PM` | Afternoon, in 12-hour format |
| `LAP` | A phone or computer is connected. Blinking: the connection is not complete yet |
| Bell | At least one alarm is on |
| Chime | The hourly chime is on |

## Light

- **Short light**: press **L** on the clock. The light stays on for 2 seconds.
- **Steady light**: hold **M** and press **L**. Do the same again to turn it off. This works in both menus.
- **Second menu with the light on**: hold **M** for 2 seconds and, without letting go, press **L**.

In the second menu, **L** alone does not turn on the light, because modes use this button for their own functions. For the steady light, always press **M** first. If you press **L** first, it does its normal job.

The steady light turns off by itself:

- when the display goes to sleep
- when you return from the second menu to the clock
- after 2 minutes without a press

The light uses far more battery than the clock, so turn it off when you have finished reading.

**In the app:** **Settings**, **Watch light** sets the length of the short light (1, 2, 3 or 5 seconds) and its colour.

## Set a value on the watch

The alarm, the countdown and the time use the same buttons. The blinking field is the one you change.

- **A**: add one. Hold it to count faster.
- **L**: go to the next field. In the alarm and the countdown, the last field ends the setting.
- **M**: save and return to the clock.

After 60 seconds without a press, the watch saves the value.

## Alarm (`AL`)

The watch holds six alarms. They are stored on the watch and ring without the phone. This screen shows the first alarm; you set the others in the app.

- **A**: switch between alarm on, hourly chime on, both on, both off.
- **Hold A**: play the alarm sound for 2 seconds.
- **L**: set the alarm time and turn the alarm on.

When an alarm rings:

- **M** or **A** stops it.
- **L** snoozes it for 5 minutes, if snooze is on for that alarm. If not, **L** stops it too.
- If you do nothing, it rings for 20 seconds. With snooze on, it rings again 5 minutes later, up to 3 times.

**In the app:** open **Faces** and tap the alarm. Each alarm has its own time, days, rhythm and snooze.

- If you choose no days, the alarm rings once.
- The rhythms are **Classic**, **Slow**, **Fast** and **Rising**. **Play on watch** lets you hear the one you chose.
- The alarm marked `AL` is the one you can also set on the watch.
- **Hourly chime** is on the same page.

If you remove the alarm from both menus, the alarms and the hourly chime stay silent. Your alarm times are kept.

## Stopwatch (`ST`)

- **A**: start and stop.
- **L while running**: take a lap. The display freezes while the time keeps running. Press **L** again to continue. The number at the top is the lap count.
- **L while stopped**: reset.

The stopwatch keeps running when you go to another screen. The time on the display starts again from zero every 60 minutes.

## Countdown (`CN`)

The countdown comes right after the stopwatch.

- **A**: start and pause.
- **L before starting**: set the duration.
- **L while paused**: go back to the full duration.

When the time is up, the countdown screen opens, the watch beeps for 10 seconds and the light turns on. Any button stops both.

**In the app:** you can start and stop the stopwatch and the countdown, and choose the countdown time. If you remove them from the menus, both pause.

## Battery and sleep (`00`)

Press **A** to go through four pages. The digit at the top is the page number.

| Page | What it shows |
|---|---|
| 1 | About how many days the battery will last, or `--` if not known yet |
| 2 | Battery voltage in millivolts |
| 3 | Screen sleep. **L** changes it |
| 4 | Seconds until the display sleeps: 30, 60, 90 or 120. **L** changes it. Hidden when sleep is off |

The number of days is an estimate based on your use over the last few days.

You also manage pairing on this screen:

- **Hold L**: open pairing for 2 minutes (`bL OPEn`). **M** closes it.
- **Hold A**: forget all paired devices. The watch asks with `bL CLEAr`. Press **A** to confirm. Any other button, or waiting 30 seconds, cancels.

### Screen sleep

Sleep saves battery by turning the display off when you do not press a button. The watch keeps running and alarms still ring. Press any button to wake the display.

| On the watch | In the app | Meaning |
|---|---|---|
| `nOSLEP` | **Off** | The display never turns off (default) |
| `23-7` | **Night** | Sleeps only between 23:00 and 07:00 |
| `ALL` | **Always** | Sleeps at any time of day |

The hourly chime is silent during sleep hours. The display stays on while a running stopwatch or countdown is on screen.

## Set the time by hand

You need this only if you do not use a phone. It is the last screen of the main menu. It looks like the clock, but the seconds blink.

The fields are seconds, hours, minutes, month, day and year. In the seconds field, **A** resets the seconds to zero. If they were at 30 or more, the minute goes up by one.

## Turn Bluetooth on or off

Tap the watch glass with your finger, with less than half a second between taps:

- **3 taps**: Bluetooth on. The watch shows `bL On`.
- **5 taps**: Bluetooth off. The watch shows `bL OFF`.

If the watch cannot connect to any device for 2 hours, it turns Bluetooth off to save battery. Tap the glass 3 times to connect again.

## Lost mode (`WA`)

If the watch cannot connect to your phone or computer for 36 hours, it shows `LOSt`, `CHAt` and your phone number in turn. Whoever finds the watch can then reach you.

**To turn it on:** write your number in **Lost mode** in the app and switch it on.

- **A** stops the pages on one screen, or lets them continue.
- The screen closes by itself when the watch connects again.
- Time with Bluetooth turned off by 5 taps does not count.
- If the watch restarts, the 36 hours start again.

## Change the battery

The watch uses a CR2016 battery. After a battery change the clock starts from zero and corrects itself when the phone connects. Alarms, settings, pairings and modes are kept.

> [!WARNING]
> Do not press any button while you insert the battery. The watch reads that as a request for recovery and shows `bOOt`.

[Back to contents](#contents)

# Part 3: Modes

Modes are small programs you add to the watch from the app. Each one has its own screen.

| On the watch | Mode | What it does | Phone nearby? |
|---|---|---|---|
| `PL` | [Phone - laptop](#phone---laptop-pl) | Rings your phone or locks your Mac | Yes |
| `2F` | [2FA codes](#2fa-codes-2f) | Shows the 6-digit codes that websites ask for | Only to add accounts |
| `Ht` | [Phone requests](#phone-requests-ht) | Calls a web address with one button | Yes |
| `HA` | [Home Assistant](#home-assistant-ha) | Controls devices at home | Only for setup |
| `8` | [Decision ball](#decision-ball-8) | Gives a random answer to your question | No |
| `Po` | [Pomodoro](#pomodoro-po) | Times your work and breaks | Only for setup |

## Add a mode

1. With the watch connected, open **Faces**, then **Modes** in the app.
2. Tap a mode and choose **Main menu** or **Second menu**. The app sends the mode to the watch.
3. On the watch, press **M** until you see the mode. If you put it in the second menu, hold **M** for 2 seconds first.

In every mode, **M** goes to the next screen. For the light, hold **M** and press **L**.

**Remove from watch** deletes a mode. If a mode shows **Stopped**, it had an error and the watch closed it. Everything else keeps working. Tap **Restart**, or remove the mode.

### Add a mode by another author

Other authors share their modes as `.romod` files. The app puts a `*` before their names, and the watch asks you before it installs one.

1. Open **Faces**, **Modes**, tap **Add mode from file** and choose the file.
2. Read the description and the author details, then tap **Continue** and choose a menu.
3. The watch shows `?` and the author's fingerprint: 12 characters on two pages. Compare it with the one the author published.
4. If it matches, press **A**. If not, press **L**. After 30 seconds the watch cancels.

## Phone - laptop (`PL`)

Ring a phone you cannot find at home. If the watch is connected to a Mac, the same button locks the Mac. The watch can also warn you when you leave your phone behind.

### Set it up

1. Add the mode.
2. In the app, check that **Settings**, **Connection**, **Background connection** is on. It is on by default. If it is off, the mode works only while the app is open.
3. To lock a Mac, turn on **Settings**, **Mac lock**, **Lock from watch** in the Mac app.

### Ring the phone or lock the Mac

Open the `PL` screen. It shows `PHOnE` or `PC`, depending on the connected device. Press **A**:

- **Phone**: it rings even when it is on silent. Press **A** again or tap **Stop** on the phone to end it. It stops by itself after 60 seconds.
- **Mac**: it locks at once. You need your password to unlock it.

### Left-behind alert

With this alert on, the watch beeps twice if you move away from your phone and do not come back within 5 minutes. It is off by default.

- To turn it on or off, hold **L** on the `PL` screen, or use **Left-behind alert** in the app.
- To change the time, use **Alert after (min)** in the app: 1 to 60 minutes.

The alert also works while another screen is open. It stops if you take the mode out of both menus.

### What the screen says

| Screen | Meaning | What to do |
|---|---|---|
| `PHOnE` or `PC` | A phone or a computer is connected | Press **A** |
| `----` | No device is connected | Bring the phone closer |
| `rInG` | The phone is ringing | Press **A** to stop it |
| `nO bL` | No connection, so the phone did not ring | Move closer and try again |
| `L On`, `L OFF` | Left-behind alert turned on or off | Nothing |

## 2FA codes (`2F`)

After your password, many websites ask for a 6-digit code that changes every 30 seconds. This is called two-factor authentication (2FA). An app on the phone usually makes the code; this mode makes the same code on the watch. You can add up to 6 accounts.

### Add an account

1. On a computer, open the security settings of the website and turn on two-factor authentication. Choose "authenticator app".
2. The website shows a QR code. Click the link next to it that says something like "can't scan" or "enter manually". You see a **key** made of letters and digits.
3. In the BLE91 app, open **2FA codes**, tap **Add account** and paste the key.
4. Type a short name for the watch, such as `GitHub`. You can use up to 6 letters, digits or hyphens.
5. Tap **Save to watch**.
6. The website asks for a code to finish. Read it from the watch and type it in.
7. Save the **backup codes** from the website on paper or in your password manager. You need them if you lose the watch.

### Read a code

1. Open the `2F` screen. You see the name of an account.
2. Press **A** for the next account.
3. Press **L** to see the code. The number at the top right shows how many seconds it is still valid.
4. Press **L** again to go back to the name.

If only a few seconds are left, wait for the next code. In the first and third digit, a 7 looks like `]`, because the watch glass cannot draw a 7 there. If you see `]`, type 7.

If the screen shows `nOnE`, there is no account yet. If it shows `----`, the time is not set or the entry cannot be read. Connect the phone so the watch gets the time. If that does not help, delete the account and add it again.

### Good to know

- The key is stored only on the watch. The app keeps no copy, and nobody can read it back over Bluetooth.
- The watch does not encrypt the keys in its memory. If you lose the watch, turn off 2FA for these accounts on the websites and set it up again.
- The code depends on the time. If you set the watch to a wrong time by hand, websites reject the code.
- The mode does not support 8-digit codes or codes that last 60 seconds. In technical terms, it supports SHA-1, 30 seconds and 6 digits.

## Phone requests (`Ht`)

Some devices and services do something when a certain web address is opened: they switch a light, open a door or start an automation. This mode opens such an address with one button. The connected phone or Mac sends the request, not the watch.

### Example: switch a smart plug

Say you have a first-generation Shelly plug at `192.168.1.50`. This address switches it on or off:

```text
http://192.168.1.50/relay/0?turn=toggle
```

1. In the app, open **Phone requests**.
2. Tap the **A** row and type the address.
3. Choose **GET** under **Method** and **Code** under **On the watch**. Tap **Save**.
4. On the watch, open the `Ht` screen and press **A**. You see `SEnd`, then `200`, which means the plug accepted the request.

The manual of your own device lists its addresses. Look for "HTTP API" or "webhook".

### Options

You can give a different address to each of the four presses: **A**, **A long**, **L** and **L long**.

| Option | Meaning |
|---|---|
| Method: GET | Like opening the address in a browser. Choose this if you are not sure |
| Method: POST | Some services need this; their manual says so |
| On the watch: Code | Shows the result as a number. `200` worked, `404` wrong address, `401` not allowed |
| On the watch: Reply | Shows the first 6 characters of the answer, such as a temperature |

If you leave out `http://` or `https://`, the app uses `https://`. Most devices at home need `http://`, so type it yourself.

### What the screen says

| Screen | Meaning | What to do |
|---|---|---|
| `PrESS` | Waiting for a button | Press a button |
| `SEnd` | The request is on its way | Wait |
| `200`, other numbers or text | The result | Nothing |
| `Err` | No answer within 15 seconds, or the address cannot be reached | Check the address and the phone's network |
| `nO bL` | The phone is not connected | Bring the phone closer |
| `----` | This button has no address, or the answer was empty | Check the address, or choose **Code** |

### Good to know

- To reach a device at home, the phone must be on your home Wi-Fi.
- **Settings**, **Connection**, **Background connection** must be on, so the mode works while the app is closed. It is on by default.
- If an address contains a password or a key, anyone who can open your phone can see it in the app.

## Home Assistant (`HA`)

Home Assistant is a program that controls the smart devices in your home. This mode turns the watch into a **remote control with two buttons**. The watch announces each press over Bluetooth, and you decide in Home Assistant what happens. After setup you do not need the phone.

### What each press sends

Two buttons and three kinds of press give you six commands. Home Assistant sees each one separately:

| On the watch | Trigger in Home Assistant |
|---|---|
| Press **A** once | `"press" button_1` |
| Press **A** twice | `"double_press" button_1` |
| Hold **A** for 2 seconds | `"long_press" button_1` |
| Press **L** once | `"press" button_2` |
| Press **L** twice | `"double_press" button_2` |
| Hold **L** for 2 seconds | `"long_press" button_2` |

So `button_1` is **A** and `button_2` is **L**.

After the first press, the watch waits 0.4 seconds for a second one. If you press the same button again in that time, it sends a double press. If not, it sends a single press. This is why a single press arrives about half a second later.

### What you need

Home Assistant needs a Bluetooth receiver near the watch. One of these is enough:

- Bluetooth in the computer that runs Home Assistant, or a USB Bluetooth adapter
- an ESPHome or Shelly device set up as a Bluetooth proxy, which passes Bluetooth signals on to Home Assistant

In Home Assistant, open **Settings > Devices & services**. If **Bluetooth** is not in the list, add it first. A large home may need more than one receiver.

### Step 1: Create a key

1. In the BLE91 app, add the **Home Assistant** mode and open its page.
2. Tap **Create a key**. The app saves the key on the watch and shows it.
3. Tap **Copy** and send the key to the device where you use Home Assistant.

> [!IMPORTANT]
> With this key, only your Home Assistant can read what the watch sends. Do not share it.

### Step 2: Add the watch to Home Assistant

1. On the watch, open the `HA` screen and press **A**. It shows `SEnt`.
2. In Home Assistant, open **Settings > Devices & services**. **BTHome** appears among the discovered devices. BTHome is the common language the watch uses.
3. Compare the device name with the **Device** row in the BLE91 app, for example `BLE91 1A2B`. The last four characters must match.
4. Add the device. When Home Assistant asks for a **Bindkey**, paste the key you copied.
5. On the watch, press **A** once and then **L** once. Home Assistant learns a button only after its first press. If you skip this step, you cannot find that button in your automations.

### Step 3: Give a button a job

This example switches the living room light when you press **A** once:

1. Under **Settings > Automations & scenes**, create a new automation.
2. As the trigger, choose **Device** and select the watch.
3. From the list of triggers, choose `"press" button_1`.
4. As the action, choose the living room light and **Toggle**, which turns it on if it is off, and off if it is on.
5. Save. Open the `HA` screen on the watch, press **A** and check the light.

Repeat these steps for the other presses and choose another trigger in step 3 of this list. All triggers are in the table [What each press sends](#what-each-press-sends). For example, `"long_press" button_2` could turn off all lights when you hold **L**.

Menu names can differ slightly between Home Assistant versions.

### What the screen says

| Screen | Meaning |
|---|---|
| `rEAdY` | Waiting for a button |
| `SEnt` | The watch sent the command. This does not confirm that Home Assistant received it |
| `nO KEY` | The watch has no key. Tap **Create a key** in the app |
| `Err` | The watch could not send. Bluetooth may be off: tap the glass 3 times |

### How safe it is

- The watch encrypts each press with your key.
- About 6 seconds after a press, the watch sends a second signal without a button. From then on, Home Assistant ignores a recording of that press if someone sends it again.
- Home Assistant keeps the record of the last signal, not the watch. It loses that record when it restarts. Someone with the right tools can also get around the check.

> [!WARNING]
> Do not use the `HA` buttons for a door lock, an alarm or anything else that keeps people out.

If you used `HA` with version 0.9.1 or earlier, update the app, connect the watch and tap **Create a new key** on the mode's page. Enter the new key in Home Assistant. Old recordings do not work with the new key.

### If it does not work

| Problem | What to do |
|---|---|
| The device does not appear | Hold the watch next to the receiver and press **A** a few times. Check that **Bluetooth** is set up in Home Assistant |
| Home Assistant rejects the key | Copy it again from the app. It has 32 characters and no spaces |
| `button_2` is missing from the triggers | Press **L** once on the watch and reload the page |
| Two single presses arrive as a double press | Wait more than half a second between them |
| It worked before but not now | If you created a new key, Home Assistant asks for it under **Devices & services**. Enter the new key there |

## Decision ball (`8`)

A small game for when you cannot decide. There is nothing to set up.

1. Think of a question with a yes or no answer.
2. Press **A**. The watch shows one of five answers at random: `YES`, `nO`, `50-50`, `SurE` or `SOOn`.

You never get the same answer twice in a row.

## Pomodoro (`Po`)

Pomodoro is a way of working: 25 minutes of work, then a 5-minute break. After four rounds you take a long break of 15 minutes. This mode counts the time and tells you when to switch.

### Install it

Pomodoro does not come with the app. It is an example of a mode by a separate author, so you add it from a file.

1. Download `pomodoro.romod` to your phone.
2. Follow the steps in [Add a mode by another author](#add-a-mode-by-another-author).
3. Check that the watch shows the fingerprint `h83984 2nC9HC`.

### Use it

1. Open the `Po` screen. It shows `WO 1 25:00`: first round of work, 25 minutes.
2. Press **A** to start. Press it again to pause.
3. When the time is up, the watch beeps 3 times and the light turns on. The break starts by itself.
4. After the long break the timer stops. Press **A** for a new set.

The timer keeps running when you go to another screen.

| Button | What it does |
|---|---|
| **A** | Start or pause |
| **L** | While paused: go back to the start |
| **L long** | Skip to the next part, for example to end a break early |
| **A long** | Open the settings |

At the top left, `WO` means work, `SH` short break and `LO` long break.

### Change the times

The app is the more comfortable way: open the page of the mode and tap **Settings**. To do it on the watch:

1. Hold **A**. The top left shows the field you are changing: `WO`, `SH`, `LO`, or `rn` for the number of rounds before the long break.
2. Press **A** to raise the number. After the highest value it starts again at the lowest.
3. Press **L** for the next field.
4. Hold **A** to save and leave. If you go to another screen first, your changes are lost.

[Back to contents](#contents)

# Part 4: The app

The app has three sections: **Watch**, **Faces** and **Settings**. [Part 2](#part-2-use-the-watch) explains the settings of each screen; this part covers the rest.

## Watch

This section shows whether the watch is connected.

| Row | What it is for |
|---|---|
| Time sync | When the time was last set. **Set now** sets it again |
| Battery | Charge, estimated days left, voltage and average use over the last 4 days |
| Lost mode | Your saved number |

When the watch is not connected, you see the last connection and the last battery reading. **Not connecting?** tells you what to do.

### Owner card

With **Add owner** you can save your name, e-mail address and phone number on the watch. All three are optional.

The card helps whoever finds the watch to reach you. **Anyone who connects to the watch with the BLE91 app can read it**, without pairing. Write only what you are happy to show. To delete a field, empty it and save to the watch again.

### Screen texts

You can change the short texts on the watch, such as the names of the days. With the watch connected, open **Faces**, tap a screen or a mode, then tap **Screen texts** and choose a text.

- Tap a segment to turn it on or off, or use **Start from letters**.
- **Show on watch** displays the result on the watch.
- **Reset** brings back the original.

You can change up to 32 texts. Some positions cannot show every letter, because parts of the watch glass are connected. The app tells you when that is the case.

## Settings

| Row | What it is for |
|---|---|
| Theme | Light or dark |
| App language | English, German, Turkish, or the language of the phone. The days on the watch follow it |
| Watch light | Length and colour of the short light |
| Connection | Background connection and the check for updates |
| Notifications | Low battery, new software, watch lost |
| Mac lock | Only on a Mac |
| Versions | App and watch versions, updates for both, return to Ollee's software |
| About the app | Licences and the connection log |
| Forget watch | Removes the pairing with this device |

### Background connection

When **Background connection** is on, the app connects to the watch and sets its time even while the app is closed. Android shows a permanent notification for this. Phone - laptop and Phone requests need this setting.

### Mac lock

- **Lock from watch**: the Mac locks when you press **A** on the `PL` screen.
- **Lock when disconnected**: the Mac locks as soon as it loses the watch, even while you are using it.

The watch can only lock the Mac. You always need your password to unlock it.

### Forget the watch

**Forget watch** removes the pairing on both sides and keeps the settings on the watch. If the watch is not connected, only this device forgets it. To clear the watch too, open `00`, hold **A** and confirm with **A**. This removes **all** pairings on the watch.

## Update the app

The app looks for a new version on GitHub once a day and shows **Update available** when there is one. It downloads nothing until you tap.

On Android:

1. Open **Settings**, **Versions** and tap **Update the app**, then **Download**.
2. The first time, Android asks whether BLE91 may install apps. Allow it.
3. Tap **Update**. If Google Play Protect asks to scan the app, choose whether to send it to Google. To continue without a scan, open **More details** and tap **Install without scanning**.
4. The app closes during the installation. If it does not come back, open it again. Your settings and pairing are kept.

The app verifies the download before it opens the installation. If the file does not match, the app deletes it and installs nothing.

On other devices, you install the new version yourself:

- **Mac**: the app opens the download page. Download the new version, quit the app and replace the old one. Then open it as described in [Install the app on a Mac](#install-the-app-on-a-mac).
- **iPhone**: update the source code on your computer and install the app again.

To look for a new version yourself, tap **Check again** in **Versions**. To stop the daily check, open **Settings**, **Connection** and turn off **Check for updates**.

## Update the watch

New watch software comes inside the app, so update the app first. When the app has newer software than the watch, it shows **Update available**.

1. Open **Settings**, **Versions** and tap the install button.
2. Keep the watch next to the phone. It shows `bOOt` and cannot be used for about 2 minutes.
3. The watch starts with the new version. Settings, alarms, pairings and modes are kept.

If the update stops halfway, the watch is not damaged and waits with `bOOt`. Bring it closer and tap **Install again**.

BLE91's own modes update together with the app. The app does not touch modes by other authors.

## Privacy

- There is no account, no server and no tracking.
- The app uses the internet for two things: **Phone requests**, which go only to the addresses you typed, and the check for a new app version on GitHub.
- The version check sends nothing about you or your watch. GitHub sees your IP address, as with any website. You can turn the daily check off.
- 2FA keys go to the watch and are not kept on the phone.
- The Home Assistant key and your request addresses are stored on this device.
- The connection log stays on this device and contains no codes or keys. It leaves the device only if you share it.

[Back to contents](#contents)

# Part 5: Problems and the way back

Start with the table. If the watch shows `bOOt` or does not react at all, use the sections below it.

## Common problems

| What happens | What to do |
|---|---|
| The app cannot find the watch | Tap the glass 3 times. When you see `bL On`, search again |
| The light blinks red every second | Bluetooth did not start. The watch restarts a few times by itself and then runs without Bluetooth. Take the battery out and put it back in |
| The watch is frozen | Take the battery out and put it back in |
| The watch shows `bOOt` | It is waiting for software. See [The watch shows `bOOt`](#the-watch-shows-boot) |

## The watch shows `bOOt`

The watch is waiting for software. It is not damaged.

1. Keep the watch next to the phone and close other watch apps.
2. Open BLE91 and tap **Install software**.

If a return to Ollee's software stopped halfway, the page shows **Install Ollee's software** instead. Tap it to finish the return, or tap **Install BLE91** to stay with BLE91.

In all other cases BLE91 offers only its own software. To go to Ollee's software, install BLE91 first and then follow [Return to Ollee's software](#return-to-ollees-software).

## Start recovery by hand

Use this only if the app asks for it or nothing else helps. The watch does not work again until you install software.

1. Hold **L** and **A** together for 5 seconds. The watch shows `bOOt`.
2. If that does not work, take the battery out, hold any button and put the battery back in.
3. Install the software as described in [The watch shows `bOOt`](#the-watch-shows-boot).

## Return to Ollee's software

This erases BLE91, its modes, all settings and all pairings. It works from the phone and from the Mac, without internet and without the Ollee app.

1. Connect the watch and keep it next to the phone or Mac.
2. In BLE91, open **Settings**, **Versions**, **Return to official Ollee software**.
3. The return file says **Ready**. Tap **Return to official software** and wait.
4. Open the Ollee app and connect the watch. If Ollee has a newer version, install it there.

BLE91 installs Ollee's software 00.01.11 for board HW 01.05.00, unchanged. The software belongs to Ollee.

If you built the app yourself, the file is not included. On Android, tap **Take it from the Ollee app**.

While the watch runs BLE91, the Ollee app does not recognise it. Only a watch that shows `bOOt` accepts software from either app, and it needs no pairing for this.

[Back to contents](#contents)
