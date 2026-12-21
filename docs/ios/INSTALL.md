# Installing Nerra Keys on your iPhone (free, from Windows)

Nerra Keys isn't on the App Store. You install it yourself with **SideStore**
and a **free Apple ID**. You don't need a Mac or a paid developer account.

Tested setup: Windows PC, iPhone 17 Pro Max on iOS 27.3.

## One-time setup (about 15 minutes)

1. **Install SideStore from your PC.** Follow the official guide at
   <https://docs.sidestore.io>. On Windows the easiest route is
   [iloader](https://github.com/nab138/iloader). It installs SideStore and its
   pairing file over USB. Sign in with your Apple ID when it asks (a free
   one is fine; a secondary Apple ID is a good idea). These steps change
   from time to time, so follow the guide rather than copying them here.
2. **Turn on Developer Mode** on the iPhone: *Settings → Privacy & Security →
   Developer Mode*. Restart when asked.
3. **Trust your Apple ID** on the iPhone: *Settings → General → VPN & Device
   Management → (your Apple ID) → Trust*.
4. Open SideStore once and let it finish setting up, including the on-device
   VPN or loopback app the guide installs.

## Install Nerra Keys

1. Get `NerraKeys.ipa` on the iPhone (signed in to GitHub in Safari):
   - **Newest build:** open <https://github.com/not-ajb/Nerra-Keys/actions/workflows/ios.yml>,
     tap the newest green run, download the `NerraKeys-ipa` artifact, and
     unzip it in Files. Artifacts are kept for 90 days.
   - **Tagged release (once one exists):** download `NerraKeys.ipa` from
     <https://github.com/not-ajb/Nerra-Keys/releases>.
2. In SideStore, go to **My Apps → +** and pick `NerraKeys.ipa`.
3. When it finishes, open **Nerra Keys** from the Home Screen. When the
   app asks for access to your local network, allow it. It needs this to
   find your console.

## Keeping it working

- **Refresh every 7 days.** Apps signed with a free Apple ID expire after 7
  days. Open SideStore and tap **Refresh All** before then (SideStore can
  also refresh in the background). If the app expires, refresh it and it
  works again. Your data is kept.
- **Limits with a free Apple ID:** at most 3 sideloaded apps at once
  (SideStore counts as one), and at most 10 new App IDs per week.
- **Updating:** install a newer `NerraKeys.ipa` the same way. It replaces
  the old one and keeps your settings.

## Connect your console

Do this once, with the iPhone and the console on the same home Wi-Fi.

1. **Sign in to PSN.** Tap **Sign in to PSN** and sign in on PSN's own page.
   Nerra Keys keeps only your account ID, not your password. If the page
   won't load, you can type your 12-character account ID instead.
2. **Type the console's address.** On the console, open
   **Settings > Network > Connection Status > View Connection Status** and
   type the IPv4 address it shows, like `192.168.1.20`. The first time, iOS
   asks to let Nerra Keys find devices on your local network: tap **Allow**.
   If you tapped Don't Allow, turn it on in iPhone **Settings > Apps >
   Nerra Keys > Local Network**.
3. **Pair with the PIN.** On the console, open
   **Settings > System > Remote Play > Link Device** and type the 8-digit PIN.

The console is then saved on this iPhone. Each time you open Nerra Keys it
shows whether the console is Ready, Asleep or Offline, and **Wake** turns
it on from rest mode. Tip: give the console a fixed address in your router
so it doesn't change.
