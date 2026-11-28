# orin-waydroid

Android, with the Google Play Store, running on an **NVIDIA Jetson Orin Nano** next to your normal JetPack
desktop, using the Jetson's GPU. It uses [Waydroid](https://waydro.id), which runs Android in a container
(like a lightweight virtual machine) inside Ubuntu. orin-waydroid adds what the Jetson needs for that: an
Android-capable kernel and a graphics driver that lets Android use the Orin GPU.

| | |
|---|---|
| Board | Jetson Orin Nano developer kit (tested: p3767-0005 + p3768, "Super") |
| Needs | **JetPack 7.2** (L4T R39.2.x: tested on R39.2.0 and R39.2.2), Ubuntu 24.04 desktop |
| Android | LineageOS 20 (Android 13) with Google apps (Play Store) |
| Result | Play Store works. The Unity game *The Tower*: 60 FPS on a 60 Hz display, about 117 FPS with its 120 FPS setting on a 120 Hz display |

> **Experimental.** The GPU driver is a work-in-progress open-source driver (Mesa NVK on NVIDIA's `nvgpu`,
> [MR 34914](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/34914), plus our own fixes). Expect the
> odd bug and keep backups of anything important. Your normal JetPack system is never removed: the installer
> only *adds* a second boot option.

## Before you start

You need:

- A Jetson Orin Nano developer kit with **JetPack 7.2 installed and working** (it boots to the Ubuntu desktop).
- JetPack on a **microSD card or an NVMe SSD** (a USB drive works too). The installer puts everything on the
  disk your Ubuntu is running from, and finds it by itself. If you have JetPack on two disks, boot the one
  you want Waydroid on before installing; the installer warns you about the other one.
- An internet connection and about 8 GB of free space.
- A Google account (for the Play Store).
- A monitor and keyboard on the Jetson are strongly recommended for the install. You need them to use the
  boot menu if something goes wrong.

All commands below are typed into a **terminal on the Jetson**. Open one with **Ctrl + Alt + T** on the
Jetson's desktop, or log in over SSH from another computer. When a command starts with `sudo`, it asks for your
Jetson password. Nothing is shown while you type it; that's normal.

### Check that your JetPack version is supported

Copy this into the terminal and press Enter:

```sh
head -1 /etc/nv_tegra_release
```

Look at the start of the line it prints:

| You see | Meaning |
|---|---|
| `# R39 (release), REVISION: 2.0, ...` | JetPack 7.2: **supported** (tested) |
| `# R39 (release), REVISION: 2.2, ...` | JetPack 7.2 with updates: **supported** (tested) |
| `# R39 (release), REVISION: 2.` + another number | a newer JetPack 7.2 update: probably works. The installer asks before continuing |
| `# R36 ...`, `# R35 ...` or anything else | **not supported**. Install JetPack 7.2 first (NVIDIA's [JetPack page](https://developer.nvidia.com/embedded/jetpack): SD card image or SDK Manager) |

The installer checks this too (step 2), along with a few other things.

## Install, step by step

**1. Download orin-waydroid.**

```sh
sudo apt install -y git
cd ~
git clone https://github.com/Tempest3/Orin-Waydroid.git orin-waydroid
cd orin-waydroid
```

**2. Check your system.** This changes nothing. It should end with `[ok] system looks supported`. If it
reports a problem, it says what's wrong.

```sh
./install.sh check
```

**3. First run: install the Waydroid kernel.**

```sh
sudo ./install.sh
```

It downloads the kernel (about 45 MB) and adds it as a **second** entry in the boot menu, called
"waydroid kernel". Your normal kernel stays the first entry and is not changed. It asks one question, then
asks you to confirm the install:

- *"Start the Waydroid kernel automatically?"*: answer **yes** (recommended) if you want Android available
  whenever the Jetson is on, or if the Jetson has no monitor. Answer **no** to keep starting plain JetPack by
  default and choose "waydroid kernel" in the boot menu when you want Android. The menu shows on the monitor
  for 3 seconds at power-on.

**4. Restart the Jetson.**

```sh
sudo reboot
```

If you answered *no* above, choose **waydroid kernel** in the boot menu, using the arrow keys and Enter.

**5. Second run: install Android.** Open a terminal again and run the same command:

```sh
cd ~/orin-waydroid
sudo ./install.sh
```

This takes 10–30 minutes. It installs Waydroid, downloads the Android images (about 1.5 GB) and switches
Android to the GPU. It asks two questions about how you'll use Android:

- *"Control Android remotely or by touch (hide the mouse pointer)?"*: answer **yes** if you'll mostly control
  Android from another device with a remote-desktop (VNC) app, or with a touchscreen. Otherwise Android's
  mouse arrow shows up in the remote picture. Answer **no** (the default) if you use a mouse on the Jetson's
  own monitor, because the pointer must stay visible then.
- *"Do you want the 3-button nav bar to auto-hide?"*: the back / home / recent-apps bar at the bottom.
  **No** (the default) keeps it always visible, with apps fitted above it; easiest from a phone. **Yes** lets games and videos
  use the whole screen, but you then have to swipe up from the very bottom edge to get the bar back. Over a
  remote-desktop app on a phone that can be awkward, especially if the phone uses gesture navigation itself
  (the swipe goes to your phone instead).

Every answer can be changed later (see [Changing your choices](#changing-your-choices)).

**6. Start Android.** Run this as your normal user, without `sudo`, on the Jetson's desktop:

```sh
waydroid show-full-ui
```

The very first start takes a few minutes. After that, Android also appears in the desktop's app list.

**7. Register for the Play Store.** Google requires this once for devices like this one:

```sh
sudo ~/orin-waydroid/install.sh gapps-id
```

It prints a number (your Google Services ID). Open <https://www.google.com/android/uncertified> in a web
browser, sign in, paste the number and submit. Wait a few minutes (sometimes up to an hour). Then restart
Android with `waydroid session stop` followed by `waydroid show-full-ui`, open the Play Store and sign in. On
the first start the Play Store updates itself in the background; give it a few minutes before signing in.

## Changing your choices

All of these are run on the Jetson, inside the `orin-waydroid` folder (`cd ~/orin-waydroid`). Without the last
word, each command shows the current setting.

| Command | What it does | When to use it |
|---|---|---|
| `sudo ./install.sh default waydroid` | the Waydroid kernel starts automatically | you use Android most of the time, or the Jetson has no monitor |
| `sudo ./install.sh default primary` | the normal JetPack kernel starts automatically | you mostly use the Jetson for other work and only sometimes want Android (pick "waydroid kernel" in the boot menu then) |
| `sudo ./install.sh navbar always` | nav bar always visible; apps can't hide it or draw behind it, they get the screen above it | you control Android from a phone or tablet over VNC |
| `sudo ./install.sh navbar auto` | nav bar hides in full-screen apps (Android's normal behaviour) | you use a mouse or touchscreen on the Jetson and want games/videos full screen |
| `sudo ./install.sh pointer hide` | Android's mouse pointer is invisible | remote control (VNC) or touchscreen |
| `sudo ./install.sh pointer show` | the mouse pointer is visible | you use a mouse on the Jetson's own monitor |

When each change takes effect:

- `default`: at the next restart of the Jetson. Both kernels always stay in the boot menu.
- `navbar`: right away.
- `pointer`: at the next start of Android (`waydroid session stop`, then `waydroid show-full-ui`).

**Answering the questions in advance** (useful when reinstalling or scripting): pass the answers as options and
the installer won't ask. For example, `sudo ./install.sh --make-default --pointer hide --navbar always`.

| Option | Answers the question |
|---|---|
| `--make-default` / `--no-make-default` | start the Waydroid kernel automatically: yes / no |
| `--pointer hide` / `--pointer show` | hide the mouse pointer: yes / no |
| `--navbar auto` / `--navbar always` | auto-hide the nav bar: yes / no |
| `--no-ui` | skip all UI tweaks (pointer and nav bar), keeping Waydroid's own defaults |
| `--yes` | don't ask anything; use the recommended answer for each question |

## Other commands

| Command | What it does |
|---|---|
| `./install.sh status` | shows what is installed and running, and your current choices |
| `./install.sh check` | checks whether this Jetson is supported (changes nothing) |
| `sudo ./install.sh ui` / `ui-off` | adds / removes all UI tweaks: the phone-style nav bar (evenly spaced, taller) plus your pointer and nav-bar choices |
| `sudo ./install.sh gpu-off` / `gpu` | switch Android to software rendering (slow, for troubleshooting) / back to the GPU |
| `sudo ./install.sh uninstall` | removes everything orin-waydroid added. It asks whether to delete Android and its data too. Restart into the normal kernel (`primary`) first |
| `./install.sh --help` | the full list of commands and options |

**Updating to a newer orin-waydroid release:** `cd ~/orin-waydroid`, then `git pull`, then `sudo ./install.sh`.
This updates Android's graphics driver and UI tweaks and keeps your choices. If the release notes say the kernel
changed, also run `sudo ./install.sh kernel` and restart.

**JetPack updates** (`sudo apt upgrade`) are fine within JetPack 7.2 (R39.2.x). The Waydroid kernel is a
separate file and isn't replaced by them. Don't upgrade to a different JetPack major version with
orin-waydroid installed.

**If the Jetson doesn't start properly** after choosing the Waydroid kernel, restart it and pick the first entry
(`primary`) in the boot menu. That's your unchanged JetPack system. Then see
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md), which also covers "Android has no internet", the Play Store
certification message and games that ignore swipes.

## What it changes

- **Kernel**: on the disk Ubuntu runs from (microSD, NVMe SSD or USB; `install.sh check` shows which), an extra extlinux entry `waydroid` booting `/boot/Image-waydroid` (6.8.12-1021-tegra-waydroid).
  This is the L4T R39.2 kernel rebuilt with binder/binderfs, PSI and the networking options Android's `netd`
  needs (`CONFIG_IPV6_MULTIPLE_TABLES`, without which Android has no network at all), plus NVIDIA's
  out-of-tree modules rebuilt to match. Its initrd is built from the stock one. The stock kernel, initrd and
  `primary` entry are never modified. Backups: `/boot/orin-waydroid-backup-*`.
- **Waydroid** 1.6.3 from the official repo (held at that version), LineageOS 20 GAPPS images.
- **GPU**: a small patch to Waydroid's LXC setup to pass the Orin GPU devices into the container, plus:
  - our Mesa build in Waydroid's vendor overlay (`/var/lib/waydroid/overlay/vendor/lib64`);
  - the matching Android properties in `/var/lib/waydroid/waydroid.cfg` (backup: `waydroid.cfg.pre-orin-waydroid`).
- **Input**: mouse-to-touch conversion (`persist.waydroid.fake_touch`) for The Tower, whose drags and swipes
  otherwise ignore the mouse. Only set if you haven't set it yourself (docs/TROUBLESHOOTING.md).
- **UI tweaks** (unless `--no-ui`):
  - Static Android resource overlays (`overlays/*.apk`, sources in `overlays/*/`, built by `build/overlays.sh`)
    in `/var/lib/waydroid/overlay/system/product/overlay`. One gives an evenly spaced 3-button nav bar
    (Waydroid's SystemUI otherwise picks a desktop layout on this display). One makes the bar 112dp tall
    (phone-sized). With `pointer hide`, one makes the mouse pointer transparent.
  - The init script `/var/lib/waydroid/overlay/system/etc/init/orin-waydroid-ui.rc` sets or clears
    `nav_bar_force_visible` and `nav_bar_kids_mode` at every Android start (`navbar always` / `auto`).
    The second turns on Android 13's kids-mode window layout, which keeps apps above the bar instead of behind it.

Details: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md). Problems: [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Building the release yourself (x86_64 Linux host)

```sh
build/all.sh                 # = fetch.sh, kernel.sh, mesa-android.sh all, package.sh → dist/
build/overlays.sh            # the UI overlay APKs (committed in overlays/; needs aapt2, apksigner, android.jar)
```

Everything is downloaded from upstream with pinned checksums into `work/` (~25 GB): NVIDIA L4T R39.2 public
sources, Mesa at a fixed commit + `patches/mesa`, Android NDK r29, libdrm and libelf.

Needs:
- git, curl, unzip, zstd, meson ≥ 1.4, ninja, pkg-config, python3 + mako + pyyaml, bison, flex, glslang;
- host LLVM/clang + libclc + SPIRV-LLVM-Translator + SPIRV-Tools development packages (for Mesa's `mesa_clc`);
- an aarch64 cross gcc ≥ 13 for the kernel. Releases use NVIDIA's R39.2 toolchain (Bootlin x-tools, from the
  Jetson Linux R39.2 download page), unpacked to `work/x-tools`.

Rust is installed via rustup if needed. Takes ~1 h on 16 threads. Tested on Fedora 44.

Copy `dist/` next to `install.sh` on the Jetson, or host it and use `--from <url>`.

## Status / known issues

- Only JetPack 7.2 (L4T R39.2.0 and R39.2.2) on the Orin Nano dev kit is tested.
- First Android boot and the first Play Store start are slow (dexopt, Google updates).
- Waydroid freezes Android when its window has been closed for a while (`waydroid status` shows FROZEN).
- The Mesa release build has assertions disabled. For bug reports, build with
  `MESA_BUILDTYPE=debugoptimized build/mesa-android.sh`; docs/TROUBLESHOOTING.md covers GPU fault logging.

## Credits

- Mesa NVK nvgpu backend: Mesa MR 34914 and its authors.
- Waydroid, LineageOS, Mesa (NVK, Zink, NAK) projects; NVIDIA for the open nvgpu/nvmap/display sources.

## License

The scripts and docs in this repository: MIT (see LICENSE). `patches/mesa` are under Mesa's licenses (MIT),
the kernel config and released kernel binaries under GPL-2.0 (sources: NVIDIA L4T R39.2 public sources).
