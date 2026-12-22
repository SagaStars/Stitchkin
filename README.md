# Stitchkins — Developer README
```
 ▄▄▄▄ ▄▄▄▄▄ ▄▄ ▄▄▄▄▄  ▄▄▄▄ ▄▄ ▄▄ ▄▄ ▄▄ ▄▄ ▄▄  ▄▄      ▄ ▄▄▄▄▄ ▄▄▄▄   ▄▄▄   ▄▄  ▄▄▄▄  ▄▄▄▄ ▄▄▄▄▄
▒█▀▀▀ ▀██▀▀ ▄▄ ▀██▀▀ ██▀██ ██▄▄█ ██▄▀▀ ▄▄ ███▄██      ▀██▀▀██ ██▀██ ▄█▀██  ██ ▄█▀▀▀ ██▀██ ▀██▀▀
▀▀▓▓▄  ▒▒   ▓▓  ▒▒   ██ ▀▀ █▀▀██ ██▀█▄ ▓▓ ▓▓ ▀▓▓       ██▀▀▀  ▓▓▀█▄ ▓▓ ▓▓ ▄▄█ ▓▓▀▀  ██ ▀▀  ▒▒  
▀▀▀▀▀  ▀▀   ▀▀  ▀▀   ▀▀▀▀▀ ▀▀ ▀▀ ▀▀ ▀▀ ▀▀ ▀▀  ▀▀       ▀▀     ▀▀ ▀▀  ▀▀▀  ▀▀▀ ▀▀▀▀▀ ▀▀▀▀▀  ▀▀  
```
<!-- Project Stack -->
![Roblox](https://img.shields.io/badge/Platform-Roblox-e30000?logo=roblox&logoColor=white)
![Rojo](https://img.shields.io/badge/Sync-Rojo-00b300?logo=roblox&logoColor=white)
![Wally](https://img.shields.io/badge/Packages-Wally-5c6bc0?logoColor=white)
![Rokit](https://img.shields.io/badge/Toolchain-Rokit-f57c00?logoColor=white)

---     

> **Maintained by:** @SagaStars 🌠 Head of Programmer  
> **Architecture:** One-place only, main-code only

> **Toolchain:** Rokit · Rojo · Wally · Git

---

## ⚠️ Ground Rules

| Rule | Detail |
|------|--------|
| **Never push to `main`** | All work goes on a feature/bugfix branch |
| **One branch per task** | Keep history clean and PRs reviewable |
| **Always pull before branching** | Prevents merge conflicts downstream |

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Toolchain Setup (Rokit, Rojo, Wally)](#2-toolchain-setup)
3. [Clone the Repository](#3-clone-the-repository)
4. [Daily Workflow](#4-daily-workflow)
5. [Branch Management](#5-branch-management)
6. [Pushing & Pull Requests](#6-pushing--pull-requests)
7. [Resolving Merge Conflicts](#7-resolving-merge-conflicts)
8. [Rojo Server Configuration](#8-rojo-server-configuration)

---

## 1. Prerequisites

Ensure Git is installed and your GitHub credentials or SSH key are configured before proceeding.

```bash
git --version
```

---

## 2. Toolchain Setup

This project uses **Rokit** to pin exact versions of Rojo and Wally across the team. Run these once after cloning.

### 2.1 Install Tools via Rokit

```bash
rokit add rojo
rokit add wally
```

### 2.2 Install Package Dependencies via Wally

Downloads all external libraries defined in `wally.toml`:

```bash
wally install
```

### 2.3 Package for Rojo Sync

Prepares the downloaded packages into a structure Rojo can sync into Studio:

```bash
wally package
```

> **Order matters.** Always run `wally install` before `wally package`. 

## 3. Rojo Server Configuration

This repo splits the game into two places. Each place has its own Rojo project file and port.

| Place | Command | Port |
|-------|---------|------|
| MainGame | `rojo serve default.project.json` | `8000` |

### Start the Correct Server

**Main Game only:**

```bash
rojo serve default.project.json
```

**Both simultaneously** — open two terminal tabs and run both commands side by side.

### Connect in Roblox Studio

1. Open the target place file in Studio
2. Go to **Plugins → Rojo** to open the plugin widget
3. Set the port to match your running server:
   - Game → `http://localhost:8000`
4. Click **Connect**

> **Plugin won't connect?** Confirm your terminal is actively running the server and that the port in Studio matches exactly.

---

*For toolchain version changes, update `rokit.toml` and notify the team before merging.*
```
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⣴⣾⡇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⢀⣀⣤⣾⠋⠀⣿⡄⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⢹⣟⠉⠉⠁⠀⠀⠛⠳⣦⣀⣀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠙⣷⡤⠀⠀⠀⠀⣠⣴⣷⠏⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⣿⠃⢀⣴⡄⠀⣿⠁⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⣟⡶⠟⠁⠙⢦⡟⠁⠀⠀⠀⠀⢀⠖⣉⡆⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢠⠅⡼⢀⠈⢇⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⢀⣶⡀⠀⠀⠀⠀⠀⠀⠀⠀⠘⡄⠉⠋⢀⠏⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⣀⡤⠾⠃⠻⣄⣤⠄⠀⠀⠀⠀⠀⠀⠈⠉⠉⠁⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠉⢛⠆⡀⡀⣾⠁⠀⢰⡿⣿⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠿⠋⠈⠛⠇⠀⠀⣿⠃⠻⣆⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⣀⣴⡿⠃⠀⠀⠉⠋⣩⡿⠋⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠛⢿⣷⣄⣠⡄⠀⠀⢺⡏⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠙⣿⡄⣠⢤⣄⠀⣷⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⣿⣿⠏⠀⠈⠛⠿⠂⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠸⠿⠁⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⡴⣲⠤⣀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⢘⢸⢠⣤⠈⢇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⢸⡘⠦⠼⠀⡸⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
⠀⠀⠀⠀⠀⠀⠀⠀⠀⠙⠒⠖⠚⠁⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀
