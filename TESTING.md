# How to test Spot-it on your Mac

Step by step, no experience needed. Do the steps in order. Each part works on its own, so if one part gets stuck you can still try the next.

## 0. Install the tools (once)

1. **Xcode** from the Mac App Store (version 16 or newer). Open it once and let it install its extra components.
2. **Homebrew**: open the **Terminal** app and paste the install line from https://brew.sh
3. Then, in Terminal:

   ```sh
   brew install node python git
   ```

   Check they worked: `node --version` should say v22.12 or higher, `python3 --version` should say 3.12 or higher.

## 1. Get the code

In Terminal:

```sh
cd ~/Desktop
git clone https://github.com/manavnagar2019-glitch/si-challenge.git
cd si-challenge
```

(GitHub may ask you to sign in. Or in GitHub Desktop: File ▸ Clone Repository ▸ si-challenge.)

To try a teammate's branch later: `git checkout tim` (or `manav`, `anu`, `jihun`). Go back with `git checkout main`.

## 2. Test the mock backend (graffiti + litter)

```sh
cd mock-backend
npm test
```

You should see `# pass 301` and `# fail 0`.

Now run it as a server:

```sh
npm start
```

Leave this Terminal window open (it says it's listening on http://127.0.0.1:3000). Open a **second** Terminal window and send it a fake graffiti report and a fake litter report:

```sh
cd ~/Desktop/si-challenge/mock-backend
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-anonymous.json
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-litter-minimal.json
```

Both should answer with `received`. Stop the server with **Control-C** in the first window.

## 3. Test the report JSON (contract tests)

From the `si-challenge` folder:

```sh
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python tests/test_internal_contract.py
```

Every line should say `PASS`.

## 4. Test the AI description (vision)

This downloads about 1 GB the first time and is slow on CPU (a minute or two per photo).

```sh
cd vision
python3 -m venv .venv
.venv/bin/pip install -r requirements-smolvlm.txt
.venv/bin/python -m unittest Testing.test_main Testing.test_smolvlm
.venv/bin/python main.py Testing/Images/clear_graffiti.jpg
```

The last line prints a description of the photo.

## 5. Run the app on your Mac

1. Double-click `Spotted.xcodeproj` (the project file is still named Spotted; the app shows as Spot-it).
2. In the left sidebar click the blue **Spotted** project ▸ target **Spotted** ▸ **Signing & Capabilities** ▸ **Team**: pick your Apple ID (Add an Account… if it's empty; a free Apple ID works).
3. At the top, set the run destination to **My Mac** and press the **▶ Run** button.
4. In the app: Choose image file… ▸ pick `vision/Testing/Images/clear_graffiti.jpg` ▸ type coordinates (for example 35.9606, -83.9207) ▸ confirm location ▸ write a description ▸ pick a graffiti location ▸ Anonymous ▸ **Submit**.
5. To send to your own computer instead of the hosted mock, start `npm start` in `mock-backend` (step 2) and set **Send to** ▸ **Local mock on this Mac**.

## 6. Run the app on your iPhone

1. Plug the iPhone into the Mac with a cable and tap **Trust** on the phone.
2. On the iPhone: Settings ▸ Privacy & Security ▸ **Developer Mode** ▸ on (it restarts).
3. In Xcode, pick your iPhone as the run destination and press **▶ Run**.
4. First time only: on the iPhone go to Settings ▸ General ▸ VPN & Device Management ▸ tap your Apple ID ▸ **Trust**. Then run again.
5. Take a photo of something, tap **Use my current location**, fill in the rest and **Submit**. The iPhone always sends to the hosted mock, so it needs internet.

With a free Apple ID the app stops opening after 7 days; just press Run again to reinstall.

## 7. All the automatic tests at once

```sh
scripts/test-all.sh
```

It runs the mock, contract, vision, Swift and Xcode build checks and skips whatever isn't installed.

## If something goes wrong

- **"bundle identifier is not available"** in Xcode: change `com.team2.spotit` to something unique like `com.yourname.spotit` (same Signing screen).
- **`npm: command not found`** or **`python3` is old**: redo step 0.
- **Vision test says `No module named 'torch'`**: you skipped `pip install -r requirements-smolvlm.txt` in step 4.
- **Litter isn't in the app yet**: that's expected. The mock backend accepts litter today; the app screen is Jihun's next task.
