# Answers for Play Console

Drafts for the forms under Policy and programs, App content. Whoever sends them is answerable for them, so read each one before you do. The wording of the forms changes now and then.

## App access

Not all of the app can be seen without a bank's messages, so choose "All or some functionality is restricted" and add:

> No login needed. To see everything with sample data, tap "Look around first" on the first screen.
>
> To test the SMS permission: tap Start, read the disclosure, tap "Allow reading messages" and allow SMS. Bank SMS on the phone are then listed. SMS from personal phone numbers are skipped by design, so a text from a normal phone will not appear.
>
> Without bank SMS: open Manage > Your data > Paste messages and paste the sample bank message. The transaction appears in Activity.

The sample bank message, if there is room for it:

> Dear Abebe You have paid ETB 290.00 to Feres Transport(70011) on 29/12/2026 07:48:25. Your transaction number is DNKS1SRR25. Your current balance is ETB 827.22. Thank you for using telebirr

## Ads

No, the app has no ads.

## Content rating

Category: utility, productivity, communication or other. No to violence, sexuality, language, controlled substances and gambling. No to users communicating with each other. No to sharing location. No to digital purchases.

## Target audience

18 and over. It does not appeal to children on purpose.

## Data safety

Google counts data as collected only when it leaves the device.

- Does the app collect or share any of the required user data types? **No.** Messages, transactions and balances are worked on and kept on the device only.
- A picture of a receipt that someone chooses is read on the device (ML Kit, with its model in the app) and not kept. The parts of that library that send usage data to Google are taken out in `AndroidManifest.xml`. Keep it that way, or this answer changes.
- Files and codes that people send themselves (a backup, a report, the payments that they put into a group) are started by them and go where they choose. Automatic backups are off until they choose a folder and a password, and are encrypted.
- Privacy policy: https://lemad.vercel.app/privacy.html

The app downloads a public file of message formats from GitHub. Nothing about the user is in that request.

## Financial features

Lemad shows and sorts what is in bank messages. It does not lend, pay, move money, trade or advise. Tick only what describes that, such as budgeting or personal finance management if it is listed. Otherwise choose "My app doesn't provide any financial features". No licence is needed for either.

## Health, government and news

No to all three.

## SMS and Call Log permissions

This is the one that is looked at closely. The app uses `READ_SMS` and `RECEIVE_SMS`. It is not the default SMS app.

- Core functionality: **SMS-based money management**
- Describe the core functionality (at most 500 characters):

> Lemad is a money manager that tracks spending, income, balances and bank fees from the SMS of banks and mobile wallets. In Ethiopia banks offer apps no other way to get transactions. READ_SMS finds those already on the phone. RECEIVE_SMS records new ones and gives budget alerts when a bank SMS arrives, even if the app is closed. Without them its main purpose is lost. SMS are processed only on the device and never sent off it. Personal SMS are skipped. The app explains this before asking.

- Is there another way without the permission? There is no other automatic one. People may paste messages by hand.
- Video: a link to a recording, see below.

## The video

Google wants to see the permission in use. Record the screen of a phone with the Play version, about one minute, and put it on YouTube as unlisted. Use messages that show nothing private.

1. Open Lemad for the first time. The welcome page shows.
2. Tap Start. Stay on the page that says what is read, what for and where it stays, long enough to read it.
3. Tap Allow reading messages, and allow it when Android asks.
4. Show the transactions that were found, on Home and in Activity.
5. Open one, so that the message it came from can be seen.
6. Let a new bank message arrive, for example by sending a small amount, and show the notification and the new transaction.

## Before it can go public

- A personal developer account made after 13 November 2023 needs a closed test with at least 12 testers who stay in it for 14 days without a break. Then ask for production access in Play Console.
- When you first set up Play App Signing, choose to use your own key and upload `lemad.jks`. Only then can people who have the version from GitHub move over without losing their data.
- Each new upload needs a higher number after the `+` in `version` in `app/pubspec.yaml`.
