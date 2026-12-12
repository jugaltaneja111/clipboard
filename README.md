# Clipstash

Clipstash is an iPhone clipboard history app. It keeps text, links, and pictures you copy, on the phone itself. There is no account, no ads, no paywall, and the app does not connect to the internet.

iPhone does not let any app watch the clipboard in the background. Clipstash saves a clip only when one of these happens:

- You open Clipstash, or switch back to it.
- You open the Clipstash keyboard.
- You share text, a link, or a picture into Clipstash.
- You run a Shortcuts shortcut that opens `clipstash://save`. You can put that shortcut on Back Tap, the Action Button, or Siri. It opens Clipstash and saves what you copied.

Tap a clip to copy it again. You can search, filter, pin, rename, and delete. Phone numbers can start a call, email addresses can start a message, addresses can open in Maps, and links can open in Safari.

## Download the app

1. Open the [Releases page](https://github.com/jugaltaneja111/clipboard/releases).
2. Open the latest release, named **Clipstash 1.0.10**.
3. Under **Assets**, download **Clipstash.ipa**.

That file is not signed with a paid Apple certificate. [Sideloadly](https://sideloadly.io) signs it with your Apple ID when you install it. You do not need a paid Apple Developer account.

You can also download the same file from a green GitHub Actions run: open the **Actions** tab, open the **Build unsigned IPA** workflow, open a successful run, and download the **Clipstash-ipa** artifact. The Releases page is the easier place.

## Install with Sideloadly on Windows

You need a Windows PC, a USB cable, and a free Apple ID that you control. Turn on two-factor authentication for that Apple ID if it is not already on. Sideloadly will ask for the Apple ID password and for the verification code Apple sends to your other devices. That login goes to Apple. Clipstash never sees it.

1. Download Sideloadly for Windows from [sideloadly.io](https://sideloadly.io) and install it.
2. If Sideloadly does not see the iPhone, install **iTunes for Windows from Apple’s website**, not the iTunes app from the Microsoft Store. Then restart the PC. Connect the iPhone, and tap **Trust** when the phone asks.
3. On the iPhone, if you can already see it, turn on Developer Mode: **Settings → Privacy & Security → Developer Mode → On**, then restart the phone and confirm. If the switch is missing, do the install below first. The switch often appears after that, and you turn it on before the app will open.
4. Open Sideloadly. Drag **Clipstash.ipa** into the window. Choose your iPhone.
5. Open Sideloadly’s advanced options.
   - Leave **Remove Extensions** unchecked. The keyboard and the share sheet are extensions. Removing them deletes those features.
   - Set a bundle ID you can remember, for example `com.yourname.clipstash`. A bundle ID is the private name iPhone uses for this install. It is not the name on the home screen. Write it down and use the **same** one every time you re-sign. A different bundle ID is a different app, and the old history stays with the old install.
   - You can turn on automatic refresh so the PC re-signs the app before it expires, when the phone is connected by USB or Wi-Fi.
6. Enter the Apple ID and click **Start**. If Apple shows a verification code on your other device, type it into Sideloadly.
7. When Sideloadly says the install finished, go to the iPhone: **Settings → General → VPN & Device Management**. Tap the Apple ID email you used, then tap **Trust**.
8. Open Clipstash. If iPhone says the developer is not trusted, repeat the previous step. If it says Developer Mode is required, use the switch in step 3, restart, and open Clipstash again.

## Every 7 days

A free Apple ID signature lasts **7 days**. After that, Clipstash stops opening until you sign it again.

Connect the iPhone and install the same **Clipstash.ipa** again in Sideloadly, with the **same Apple ID** and the **same bundle ID**. Do not delete Clipstash first. Installing over the existing app keeps the history. Automatic refresh in Sideloadly does this for you when the computer is on and the phone is connected.

A paid Apple Developer account ($99 a year) makes the signature last up to a year. Clipstash itself does not require one.

## Turn on the keyboard

The keyboard types a saved clip into whatever text field you are using. It needs **Full Access**. Without that, iPhone does not let a keyboard read the clipboard or the saved list.

1. Open **Settings**.
2. Tap **General**, then **Keyboard**, then **Keyboards**.
3. Tap **Add New Keyboard**.
4. Under **Third-Party Keyboards**, tap **Clipstash**.
5. Tap **Clipstash** in the keyboard list.
6. Turn on **Allow Full Access**, then tap **Allow**.

While you are typing, touch and hold the globe key and choose Clipstash. The globe key on the Clipstash keyboard switches back to your other keyboard. You can also tap the globe until Clipstash appears.

In the Clipstash keyboard, pinned clips are listed first. Tap the magnifying glass to search. Tap a clip to insert it. Pictures cannot be typed into a text field, so tapping a picture copies it. Paste it into the app yourself. The status line says **Image copied. Paste it to insert.**

## Allow paste

The first time Clipstash reads the clipboard, iPhone asks permission.

1. Open Clipstash and tap **Allow** if it asks to paste from another app.
2. If you chose **Don't Allow Paste**, open **Settings → Clipstash → Paste from Other Apps → Allow**.

That settings row appears only after Clipstash has tried to read the clipboard. You may also see a small “Pasted from Clipstash” banner. That is iPhone’s own notice. Clipstash is not sending the clip anywhere.

## Save Clipboard shortcut

Open Clipstash once after installing so it can register its Shortcuts actions. Then build a shortcut that does not switch to Clipstash:

1. Open the **Shortcuts** app.
2. Tap the **plus** button in the top corner.
3. Tap **Add Action**. Search for **Get Clipboard** and tap it.
4. Tap **Add Action** again. Search for **Save Clipboard** and choose the **Clipstash** action.
5. Tap **Content** and choose **Clipboard**. Content is a text field, so a copied link is saved as the address and the page is not downloaded. The line should read **Save Clipboard to Clipstash**.
6. Leave **Picture** empty unless the copied item is a picture. For a picture, set **Picture** to **Clipboard**.
7. Tap the arrow on that action and turn off **Show When Run** if you do not want the “Saved to Clipstash” banner.
8. Tap **Done**. Name the shortcut **Save Clipboard**.

Attach it to Back Tap:

1. Open **Settings**.
2. Tap **Accessibility**, then **Touch**, then **Back Tap**.
3. Tap **Double Tap** or **Triple Tap**.
4. Under **Shortcuts**, tap **Save Clipboard**.

If you already built this shortcut, open it and set **Content** to **Clipboard** again. The slot must be text, not a file.

Copy something, then double-tap or triple-tap the back of the iPhone. Clipstash saves the text or the link and stays in the background. The keyboard shows it the next time it opens.

Action Button, on iPhone 15 Pro and newer: Settings → Action Button → swipe to Shortcut → choose **Save Clipboard**.

To use Siri, open the shortcut, tap the info button, and tap **Add to Siri**.

If Save Clipboard is not in the Shortcuts list, usually on a free Apple ID, use Open URL instead. That version does open Clipstash. Add **Get Clipboard**, then **Open URL**, and set the URL to `clipstash://save?text=` followed by the Clipboard variable.

## Share sheet

In Safari, Photos, Mail, or another app, tap **Share**, then **Clipstash**. If you don’t see it, scroll the row of apps to the end, tap **More**, and turn Clipstash on.

Clipstash accepts text, links, and pictures. It does not download a web page to get its title. The name you see is the site address, or a title the share sheet already included.

## What works with a free Apple ID

Sideloadly can install the app, the keyboard, and the share sheet with a free Apple ID. A few Apple limits still apply:

- The signature expires every **7 days**. Re-sign as described above.
- A free Apple ID can have only **3 sideloaded apps** installed on the phone at the same time. Clipstash counts as one. If the install says the device has reached the maximum, delete another sideloaded app. Do not delete Clipstash if you want to keep its history.
- A free Apple ID can register only about **10 app IDs every 7 days**. The keyboard and the share sheet can count as extra IDs. If Apple says the maximum App ID limit has been reached, wait until the week rolls over and try again. You cannot delete those IDs yourself. Leave **Remove Extensions** off.
- **Shared history.** Sideloadly removes the App Group on a free Apple ID, so Clipstash shares text clips and settings through the keychain instead. The keyboard footer should say **Synced with app**. Pictures stay on the side that saved them. In Sideloadly, leave **Remove Extensions** off, and if it offers to remove entitlements, keep the keychain sharing entitlement. Use the same Apple ID each week so the keychain stays with the app.
  - Settings → About shows the sync method: **Keychain**, **Shared folder**, or **This app only**.
- A paid certificate, including ones used by Feather or ESign, can include App Groups. Clipstash reads the groups from the installed profile and uses the same one in the app and the keyboard. In those signers, keep extensions and PlugIns. Do not remove them. If the profile is for one explicit app ID, the keyboard and share sheet only work when the signer also signs those extensions. Settings → About shows the group that was chosen.
- A paid Apple Developer account can use an App Group. SideStore, AltStore, and Impactor can register it when the account is allowed to. They often rename the group with your team ID. Clipstash reads the name from the install, so you do not edit it by hand. After that, the question-mark screen should say shared history is on, and the keyboard, the share sheet, and the app use one list.
- If Clipstash flashes and closes the instant you open it, install it again and let Sideloadly remove unsupported entitlements if it offers to. The app is meant to open either way.

## If something goes wrong

- **The iPhone does not appear in Sideloadly.** Install Apple’s iTunes from apple.com, not the Microsoft Store. Trust the computer on the phone. Try another USB cable or port.
- **Untrusted Developer.** Settings → General → VPN & Device Management → your Apple ID → Trust.
- **Developer Mode.** Settings → Privacy & Security → Developer Mode. Restart the phone.
- **Maximum number of installed apps.** A free Apple ID allows 3 sideloaded apps. Remove one you are not using.
- **Maximum App ID limit.** Wait 7 days, or use a different Apple ID. Do not remove Clipstash’s extensions.
- **The keyboard is missing.** Install again with **Remove Extensions** turned off, then add the keyboard in Settings.
- **The keyboard says it needs Full Access.** Settings → General → Keyboard → Keyboards → Clipstash → Allow Full Access.
- **Clipstash is not in the Shortcuts app.** That is expected with a free Apple ID. Use the Open URL shortcut in the Save Clipboard section above. It opens Clipstash to save.
- **Nothing is saved when you open the app.** Settings → Clipstash → Paste from Other Apps → Allow.
- **History disappeared after a refresh.** The bundle ID or the Apple ID changed, so iPhone installed a second copy. Use the original bundle ID and Apple ID next time.

## Privacy

Clips stay in Clipstash’s private storage on the iPhone. The app does not have a server. Very large pictures are stored with the long side reduced to 1600 pixels, and a single text clip is shortened after 200,000 characters, so one copy cannot fill the phone. The keyboard shows pinned clips plus the 250 most recent matches, because a keyboard is only given a small amount of memory. The app list itself is not capped.

Your own encrypted iPhone backup can include this history. That backup belongs to you. Clipstash does not sync through an account.

## For developers

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). It is not committed. The app target is iOS 17 and embeds a keyboard extension and a share extension. Shared Swift lives in `Shared/Core` (the database, categories, and import URL) and `Shared/UI` (pasteboard and colors).

GitHub Actions runs `.github/workflows/build-ipa.yml` on a Mac. It runs the unit tests, builds Release with `CODE_SIGNING_ALLOWED=NO`, then ad-hoc signs the app and both extensions with `Shared/Clipstash.entitlements` and zips `Payload/` into `Clipstash.ipa`. The ad-hoc signature is not an Apple Developer signature. It only keeps the App Group entitlement visible so a signer that supports App Groups can register `group.app.clipstash.shared`. Sideloadly replaces the signature.

On a Mac you can repeat that with:

```bash
brew install xcodegen
bash scripts/build-ipa.sh
```
