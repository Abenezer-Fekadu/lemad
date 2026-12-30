# Lemad

Your bank already tells you where your money goes, one message at a time. Lemad reads those messages and makes one picture of them: the balance of every account, what comes in, what goes out, and every fee. It works on your device, and nothing leaves it.

<p><img src="docs/home.png" width="24%" alt="Home: balance of all accounts, and the month in and out"> <img src="docs/insights.png" width="24%" alt="Insights: the money of a month as a river"> <img src="docs/teach.png" width="24%" alt="Teaching a message by tapping its words"> <img src="docs/dark.png" width="24%" alt="The calendar, each day with its amounts, in the dark look"></p>

## What it does

- **Reads messages as they arrive** (Android) and tells you what it read: amount, name, fee, balance, category, and what you spent today. Put it in a category or write a note right in the notification.
- **Knows 33 Ethiopian banks and wallets**, and learns the others by itself.
- **Writes its own extractors.** When a bank changes its wording, Lemad notices that the old pattern no longer says everything, and writes a new version of it. You can look at each one, edit it, or make one by tapping words in a message.
- **Checks itself.** Each amount and fee is held against the balance before and after it.
- **All your accounts** together and apart. Name them, see how each one stands month by month, and put numbers together that are the same account. Transfers between them count as neither income nor spending.
- **Fees and VAT**: service fee, VAT and disaster levy, who took them, and how the last one came about.
- **Calendar**: each day in and out, coloured by how much, and everything about a day when you touch it; and what comes every month, with the day it is next expected.
- **Bills**: what you pay again and again is found by itself, and you hear of it two days before.
- **Goals**: an amount and a day, and how much to put aside each month. A goal can follow the balance of an account.
- **Says when something is odd**: much more than usual, paid twice, or a new fee.
- **Split a payment** over several categories.
- **A widget** with what you spent today and what is left of the budget (Android).
- **Backups with a password**, by hand or by themselves into a folder of yours (Android).
- **Check a payment** by its reference, its amount, or a photo or screenshot of the receipt: did it go through, fail or come back? Pictures are read on the device.
- **Groups** without a server: choose the payments that belong to a trip, a flat or a home, and send them as a link in any app. Lemad works out who owes whom, or keeps one budget for all.
- **Charts** by month, day, weekday, hour and category, in the Gregorian or the Ethiopian calendar. Money can be a river from where it came to where it went, bubbles, a ring to run a finger around, tiles, bars or lines, and what is left of the budget is water in a tank.
- **Your own way**: categories, budgets, notes, cash, nine colours, six typefaces, the size of the text, the bar, and what is on the home page.
- **Four languages**: English, አማርኛ, Afaan Oromoo and ትግርኛ.
- **Search** by name, amount, reference, account or category, or any of them together.
- **A lock** with PIN, fingerprint or face, a **summary each evening** of what you spent and on what, a **report of the month as a PDF**, and a spreadsheet.
- **Good to know**, a page with everything that is easy to miss.
- **Updates itself** from the releases here.

## Install

### Android

1. Download an APK from the [newest release](../../releases/latest) and open it. Android asks once whether your browser may install apps.
   - `lemad-<version>.apk` works on every phone.
   - `lemad-arm64-v8a-<version>.apk` is much smaller, and right for nearly all current phones.
   - `lemad-armeabi-v7a-<version>.apk` is for old phones, and `lemad-x86_64-<version>.apk` for emulators and Chromebooks.

   You can go from one to another at any time, and keep your data.
2. Android 13 and newer keep apps from outside the Play Store from reading messages until you say so. If you are not asked for the permission, go to Settings, Apps, Lemad, tap the three dots at the top right and choose **Allow restricted settings**. Then allow SMS under Permissions. Lemad shows these steps too.

After that it finds new versions by itself, and gets the small file that fits. Android 12 and newer install them without asking, once Lemad has updated itself for the first time.

### iPhone

Lemad is not on the App Store, and Apple lets no app read messages. Both have a way around.

**The app**, one of two ways:

- **On the home screen.** Open `https://lemad.vercel.app/` in Safari, tap Share and choose Add to Home Screen. It opens like an app, works without a connection, and is always the newest version. This needs nothing else.
- **As a real app**, with notifications and Face ID. Install [AltStore](https://altstore.io) or [SideStore](https://sidestore.io) and add the source `https://lemad.vercel.app/altstore.json`. They sign the app with your own Apple account, and renew it every seven days.

**The messages**: the Shortcuts app of the iPhone may see them. An automation passes on each message that contains "ETB", or collects them in a file that you open now and then. The steps are in the app under Manage, *Messages by themselves*, or on the web under Your data, *From an iPhone*. Older messages can be pasted.

### Web

The same page works in any browser, on any computer. Paste messages, open a backup from the phone, or a file from SMS Backup & Restore.

## Privacy

There is no account, no server and no tracking. Messages from people are passed over and not kept. Lemad goes online for two things, and both can be turned off: to ask GitHub for a new version, and for new extractors. The whole [privacy policy](https://lemad.vercel.app/privacy.html).

The PIN keeps others out of the app. The data on the device is protected by the device itself.

A backup with a password is a `.lemad` file: a line of JSON that says how the key is made (PBKDF2 with SHA-256, 310,000 rounds, a salt), and after it the backup, packed with gzip and encrypted with AES-256-GCM. Nobody can open it without the password. A backup without one is plain JSON, so keep it somewhere safe.

## How it is made

| | |
|---|---|
| `packages/engine` | Reads messages, writes extractors, keeps the ledger. Plain Dart, no Flutter. |
| `app` | The app, in Flutter, for Android, iOS and the web. |
| `app/assets/pack.json` | The banks and extractors that Lemad comes with. |

An extractor is a message with fields where things change:

```
You have transferred ETB {amount} to {party} on {*} from your account {account}. Your service charge is ETB {fee} and VAT(15%) ETB {vat}. Your current balance is ETB {balance}.
```

The fields are `amount`, `balance`, `fee`, `vat`, `levy`, `total`, `party`, `partyAccount`, `account` and `ref`, and `{*}` stands for anything.

### A new format for everyone

Each phone looks at `app/assets/pack.json` on `main` about once an hour while Lemad is used, and once a day otherwise. It takes the file if it changed, and reads the messages it did not understand again. So a push is enough, with no new version of the app.

**From the phone.** Teach Lemad the message, or let it learn by itself. Then open Manage, *Formats on GitHub*. It makes a new `pack.json` with what you choose; paste it into the file on GitHub and commit. No names, accounts or numbers from the messages are in it, only the words around them.

**On GitHub.** Edit `pack.json` and correct a `format`, or add one. A pack with a mistake in it is not taken by any phone, and the check on GitHub says what is wrong.

**With tests**, which is best for the formats that many use:

1. Add the message to `packages/engine/test/formats.dart`, with what should be read. Replace every name and number.
2. In `packages/engine`, run `dart run tool/pack.dart`. It writes the extractor into the pack.
3. Run `dart test`, and push to `main`.

### Languages

The words are in `app/assets/lang`, one file for each language, by the English ones. `{0}` and `{1}` are filled in by the app and may change places. To correct a word, edit it there. The Amharic, Afaan Oromo and Tigrinya texts were not yet checked by native speakers, so corrections are welcome. `flutter test` says what is missing.

### Build

```sh
cd app
flutter run                 # on a phone or an emulator
flutter build web --release
flutter test
```

### Release

Raise `version` in `app/pubspec.yaml` (both parts: `1.6.1+10`), say what is new in `app/assets/changes.json`, and push to `main`. GitHub builds the signed APKs (`tool/apk.sh`) and an IPA, and publishes them. The APK for every phone has to stay the first in a release, as Lemad 1.6.2 and older take the first one.

The web app is on Vercel, which builds it from every push to `main` as `vercel.json` and `tool/vercel.sh` say. The old address on GitHub Pages only says where it is now (`site`).

The same run makes the bundle for Google Play, to be downloaded from the page of the run as `google-play`. That version leaves updates to Google Play and shows letters in place of the logos of the banks. `--dart-define=LEMAD_LOGOS=true` brings the logos back. To build it yourself:

```sh
flutter build appbundle --release --dart-define=LEMAD_VERSION=1.6.0 --dart-define=LEMAD_REPO=Abenezer-Fekadu/lemad --dart-define=LEMAD_STORE=play
```

The texts, pictures and answers for the store are in `store`.

It needs two secrets, under Settings, Secrets and variables, Actions:

| Secret | |
|---|---|
| `LEMAD_KEYSTORE_BASE64` | The signing key, as `base64 -w0 lemad.jks` gives it |
| `LEMAD_KEYSTORE_PASSWORD` | Its password |

Keep the key. Android only updates an app with one that is signed by the same key.

## Licence

MIT, except the logos in `app/assets/banks`. They are trademarks of the banks and wallets, taken from [ethiopian-bank-logos](https://github.com/nikodimosn/ethiopian-bank-logos), and only say which account is which. Lemad is not made or endorsed by any of them. If yours should not be here, open an issue.

The typefaces Hanken Grotesk, Bricolage Grotesque, Nunito, Fraunces, Space Grotesk, Sora and Noto Sans Ethiopic are under the SIL Open Font License; the texts are in `app/assets/fonts`.
