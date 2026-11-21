<p align="center">
  <img src="docs/images/en/title.jpg" alt="One More Strike title screen" width="860">
</p>

<h1 align="center">One More Strike · 한 번 더 망치질</h1>

<p align="center">
  <b>Deliver now, or strike one more time?</b><br>
  A 2D blacksmith gamble built for gamepads — mouse and keyboard work too
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇️ Download the latest version</b></a> ·
  <a href="#-install-macos">Install</a> ·
  <a href="#-how-to-play">How to play</a> ·
  <a href="#-controls">Controls</a> ·
  <a href="README.md">한국어</a>
</p>

---

## 🔨 What is it?

- Take orders, **strike** your blade to raise its level, then deliver it. Higher levels pay more — but the blade is **more likely to break**.
- The odds on screen are **exactly the numbers used for each roll**, and a needle shows where the roll landed.
- A 3-chapter, 12-order **campaign** (25–35 minutes), **bonus goals ★**, **16 market tools**, **events**, **32 achievements**, and an **Endless Forge** mode unlocked after the campaign.
- Fully playable with a **gamepad** (Xbox · PlayStation · Switch Pro), **mouse** or **keyboard**. Gamepads rumble on every result.
- **English / 한국어**, switchable in Settings.

## ⬇️ Download

Get one of these from the [**Releases page**](../../releases/latest):

| File | Size | |
|---|---|---|
| `OneMoreStrike-macOS-v1.1.0.dmg` | ~74 MB | ✅ **Recommended** — open it and drag the app to Applications |
| `OneMoreStrike-macOS-v1.1.0.zip` | ~66 MB | Unzip and run |

Requires macOS 11+ on Apple Silicon or macOS 10.13+ on Intel (one universal app). Windows is coming later.

## 💻 Install (macOS)

<p align="center"><img src="docs/images/en/install-dmg.svg" alt="Drag the game icon onto the Applications folder" width="760"></p>

1. Double-click **`OneMoreStrike-macOS-v1.1.0.dmg`**.
2. Drag the **game icon** onto the **Applications** folder.
3. Eject the disk image, then launch **One More Strike** from Launchpad or Finder ▸ Applications.

**First launch warning.** This is an independent build that is not notarized by Apple, so macOS asks you to allow it **once**:
- **macOS 15 (Sequoia) or later**: double-click the app and click **Done** on the warning → **Apple menu ▸ System Settings ▸ Privacy & Security** → scroll to **Security** → click **Open Anyway** next to "One More Strike was blocked" → confirm with your password → **Open Anyway**.
- **macOS 14 or earlier**: **Control-click** (right-click) the app ▸ **Open** ▸ **Open**.
- Terminal users: `xattr -dr com.apple.quarantine "/Applications/OneMoreStrike.app"`

**Controller (optional).** Pair it in **System Settings ▸ Bluetooth** (Xbox: hold the pair button · DualSense/DualShock: hold PS + Create/Share · Switch Pro: press the sync button) or plug in a USB cable. The title screen shows "Controller connected". If it disconnects mid-game, the game pauses until you reconnect.

Progress is **saved automatically** — pick **Continue** on the title screen. Save data lives in `~/Library/Application Support/OneMoreStrike/`.

## 🎮 How to play

```mermaid
flowchart LR
    A["1 Choose an order"] --> B["2 Prepare a blade"]
    B --> C["3 Forge<br/>Strike · Quench"]
    C -- "One more!" --> C
    C -- "Broken" --> B
    C -- "Deliver" --> D["4 Reward · bonus goals ★"]
    D --> E["5 Events · Market"]
    E --> A
```

**1. Choose an order.** Usually you pick between a **steady** order (lower target) and a **lucrative** one (higher target, bigger reward). Compare the blade, target level, reward, final-strike break chance and bonus goals.

<p align="center"><img src="docs/images/en/02-choose-order.jpg" alt="Choosing between two orders" width="760"></p>

**2–3. Forge.** Here's what each part of the screen means:

<p align="center"><img src="docs/images/en/04-forge-guide.jpg" alt="Forge screen guide, numbered 1 to 7" width="860"></p>

| # | Area | What it shows |
|---|---|---|
| **1** | Current order | Client, target, reward if you **deliver now** vs **one level higher**, bonus goals (★ met · ☆ in progress · ✕ failed), your blade's level and heat |
| **2** | Next strike odds | Great / Success / Hold / Break — the **exact** odds used for the roll, with tool modifiers (`mods +x pts`), strike cost, guard and equipped tools |
| **3** | The blade | Changes shape every 4 levels and glows as it heats up |
| **4** | Heat gauge | Cold · Ideal · Overheated. ▲ marks the heat after your next strike |
| **5** | Actions | **Strike** · **Quench** · **Deliver** |
| **6** | Progress | Chapter and order (the last dot of each chapter is a major commission) |
| **7** | Stars · Gold · Scrap | Gold is also your **final score** |

| Result | Effect |
|---|---|
| ★ **Great** | +2 levels |
| ▲ **Success** | +1 level |
| ▬ **Hold** | No change (you still pay) |
| ✕ **Break** | The blade shatters and leaves **scrap** — invest it in your next blade |

<p align="center"><img src="docs/images/en/06-result-great.jpg" alt="A Great strike" width="760"></p>

- **Heat**: cold steel barely moves; overheated steel lands more Greats but **breaks more**. **Quench** (free) lowers heat by 35.
- **Deliver or one more?** Each level above the target adds **+30% (compounding)** to the reward — and more risk.
- **Bonus goals**: each one met gives a **star** and **+30% of the base reward**.

**4–5. Market and events.** After each delivery the **market** opens: buy up to 4 **tools** that change odds, heat, costs or rewards for the rest of the run. Between orders, **events** offer a choice of two outcomes.

<p align="center"><img src="docs/images/en/11-market.jpg" alt="The market" width="760"></p>

Deliver all 12 orders to reach the **ending** and earn a grade (S 22,000g · A 15,000g · B 9,000g).

<p align="center"><img src="docs/images/en/14-ending.jpg" alt="Ending and grade" width="760"></p>

## 🕹 Controls

| Action | Gamepad (Xbox / PlayStation) | Keyboard | Mouse |
|---|---|---|---|
| Select · **Strike** | **A / ×** | Space · Enter | Left click |
| Back · Menu | **B / ○** | Esc · Backspace | Right click |
| Move · Choose | D-pad · Left stick | Arrow keys · WASD | Hover |
| Quench | X / □ | Q | Quench button |
| Deliver | Y / △ | E | Deliver button |
| Pause | Start (Menu) / Options | P · Esc | Right click |
| Adjust · Turn page | Left / Right | ← → | ◀ ▶ click · wheel |
| Fullscreen | Settings menu | F11 · ⌃⌘F | Settings menu |

Holding a button strikes only once, and button hints follow the last device you used.

<p align="center"><img src="docs/images/en/17-settings.jpg" alt="Settings with language and vibration" width="640"></p>

## 💡 Tips

1. The practice order can't fail — there's no break chance until +4.
2. Keep high-level blades at **ideal heat**; quenching is free.
3. A broken blade isn't the end: melt scrap into your next one or attach a guard.
4. In the market, tools that change the odds directly (Heavy Anvil, Master's Tongs) are a safe start.

## 📚 More

- Detailed rules, odds tables, sound design and test results (Korean): [docs/GUIDE.md](docs/GUIDE.md)
- Source: [`OneMoreStrike/`](OneMoreStrike) (Godot 4.7)
- Credits: engine [Godot](https://godotengine.org) (MIT); fonts Noto Sans KR and Black Han Sans (SIL OFL 1.1) — [notices](OneMoreStrike/THIRD_PARTY_NOTICES.md). Full third-party engine notices (FreeType and others): [GODOT_COPYRIGHT.txt](OneMoreStrike/GODOT_COPYRIGHT.txt), also shipped in the DMG `Licenses` folder and inside the app. Inspired by the enhancement-game genre and ForgeTax (GraveYardDev); this is an **independent work, not affiliated with ForgeTax or its developer**, and it uses no names, visuals, sounds, text, numbers or code from other games.
