# Vyrel Movie Store for iPhone

Brings the movies of your PC Vyrel Movie Store onto your iPhone (posters, VJs, series with seasons, My List, resume).
Plays them over Wi-Fi, or offline after you press **Account > Download all movies to this iPhone**.
Installed with Sideloadly.

## 1. Build the .ipa on GitHub (once)

1. Create a new repository on github.com (private is fine) and upload ALL the files of this zip
   (keep the `.github` folder). Easiest: on the repository page press **Add file > Upload files**
   and drag the contents of the unzipped folder in.
2. Open the **Actions** tab. If asked, press "I understand my workflows, go ahead and enable them".
3. Choose **Build iPhone app** > **Run workflow**. Wait about 5 minutes for the green tick.
4. Open the finished run, scroll to **Artifacts** and download **CineVault-iPhone**. Unzip it: inside is `CineVault.ipa`.

## 2. Install with Sideloadly

1. Plug the iPhone into the computer, open Sideloadly, drag `CineVault.ipa` in.
2. Enter your Apple ID and press Start. On the iPhone: Settings > General > VPN & Device Management > trust your Apple ID.
3. A free Apple ID app expires after 7 days: sign it again with Sideloadly (your data stays).
4. When iOS asks "Vyrel Movie Store would like to find devices on your local network", press Allow.

## 3. On the PC

Copy the files of `CineVault_PC_update` over your Vyrel Movie Store project folder (the one with CineVault.vbproj),
build in Visual Studio, start Vyrel Movie Store, sign in as admin and press **iPhone** (top right). It shows an address
such as `http://192.168.1.20:8750`. Type it into the iPhone app and sign in with your Vyrel Movie Store account.
If it cannot connect, press **Allow in firewall** in that window. PC and iPhone must be on the same Wi-Fi,
and Vyrel Movie Store must be open on the PC.

The app plays MP4, M4V and MOV with the iPhone's own player, and MKV, AVI, WMV (and FLV, WEBM, MPG, TS) with a built-in VLC player
(audio and subtitle choice is in the captions button while playing). The first GitHub build is slower because it downloads VLC (about 780 MB).

## 4. Put ALL the movies on the iPhone (once, at home)

1. PC: Vyrel Movie Store open (iPhone button shows the address). iPhone: same Wi-Fi, plugged in to charge, enough free space.
2. iPhone app: sign in, open **Account**, press **Download all movies to this iPhone**. Keep the app open until it finishes
   (the screen stays on). Posters and banners are saved automatically too.
3. After that the movies play with no PC and no Wi-Fi. If the PC is off, the app shows only the movies saved on the iPhone.
4. Movies are not stored in GitHub (videos are far too big for it). GitHub only builds the app; the movies are copied
   from the PC to the iPhone by the app itself.
5. MKV, AVI and WMV files are downloaded too and play with the built-in VLC player.
