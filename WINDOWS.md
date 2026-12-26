# Installation depuis Windows / Windows + iPhone

## 1. Compilation cloud (GitHub Actions)
- Create a GitHub repository; a private repository keeps your code private. Check your Actions allowance and spending limit before running jobs.
- Extract this ZIP. Upload **the contents of the VideoGoLite folder** to the repository root, including the hidden .github folder, using GitHub Desktop or Git for Windows.
- In GitHub, choose the Actions tab, "Build VideoGo Lite IPA", "Run workflow", then confirm. If the workflow fails, open the failing job and retain its log so the code can be repaired.
- After a successful run, download the artifact called VideoGoLite-unsigned-IPA. Extract the downloaded artifact ZIP to obtain VideoGoLite.ipa. The IPA is unsigned.

## 2. Installation from Windows
- Download Sideloadly from https://sideloadly.io/ and follow its official Windows setup instructions.
- Connect your iPhone via USB and trust your computer on the iPhone if prompted.
- Load VideoGoLite.ipa into Sideloadly, select your device, and sign with your own Apple ID. Do not send your Apple credentials to anyone.
- Follow iOS prompts for Developer Mode/trust as necessary. A free Apple ID generally requires app re-signing after seven days. 

The GitHub workflow is ready to run, but has not been executed yet. A successful Xcode build is not guaranteed until the runner actually checks the project.
