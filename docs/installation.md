# Installing the earlier preview

**[Download the Advisor Preview APK](https://github.com/arham2129/gift-genie/releases/download/v2.1.0-preview.1/Gift-Genie-Advisor-Preview.apk)** · [Release notes](https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1) · [SHA-256](https://github.com/arham2129/gift-genie/releases/download/v2.1.0-preview.1/Advisor-Preview.sha256)

The preview works offline with simulated BSCS records for **Fall 2026** and **Spring 2027**. It uses sample degree plans and dated policy references. It has no live university connection and cannot approve a transfer, submit an appeal or send a message. Use synthetic data and never enter university credentials.

**Already using Demo?** The preview shares the Demo package ID and may update it in place. Standard is separate. Android may display the original 2.0.0 version label. The GitHub prerelease tag identifies this build.

1. Download the APK and checksum. On Windows, run `Get-FileHash .\Gift-Genie-Advisor-Preview.apk -Algorithm SHA256` in Downloads and compare the result with the checksum file.
2. On Android 5.0 or newer, open **Files → Downloads** and tap the APK. Allow installation from that source only if prompted, then turn the permission off afterward. This demonstration build uses a debug certificate.
3. Launch **GIFT Genie Demo → Genie → Advisor**. Pick an intake and ask “How many credits remain?” Both examples start in semester five.
