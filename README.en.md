# Redmi 5 Plus (vince) → small 24/7 server

> **Beta:** developed on a single device; a fresh install has not yet been tested end to end.

[Türkçe](README.md)

Turns an old phone into a headless (CLI) server running postmarketOS/Nura.

**Features:** charge limit (40–60%), web panel in Turkish and English (battery, system, files, WiFi, Bluetooth, mobile data, Docker), ntfy alerts, optional virtual keyboard and experimental overclock.

## Risks (read first)
- **Everything on the phone is erased.** The bootloader must be unlocked. You do this at your own risk.
- **vince only.** Developed on a single device; touch may not work with other display panels.
- The panel has root rights and uses plain `http`. **Never expose it to the internet** (no tunnel, no port forwarding). Use Tailscale for remote access.
- The charge limit is software; it does not work while the phone is off. Do not use a swollen battery.
- Overclocking is experimental. The gain is about 5%.

## 0. Back up
While still on MIUI (rooted), copy the `boot`, `recovery`, `persist`, `modemst1`, `modemst2` and `fsg` partitions to your computer, and download the MIUI fastboot ROM for your model. The backups contain your IMEI; do not share them.

## 1. Patched kernel and system (on a Linux computer)
Install [pmbootstrap](https://docs.nura.eco/pmbootstrap/main/installation.html). In `pmbootstrap init` choose channel `v26.12`, vendor `qcom`, device `msm8953`, UI `console`, service manager `openrc`.

Patch: [hhaa12321/mi5x-charge-control](https://github.com/hhaa12321/mi5x-charge-control) (`kernel/patches`).
1. Copy the `.patch` file into `device/community/linux-postmarketos-qcom-msm8953/`.
2. In `APKBUILD`, add the file name to `source=` and increase `pkgrel` by 1.
3. Build and install:

```sh
pmbootstrap checksum linux-postmarketos-qcom-msm8953
pmbootstrap build --force --arch aarch64 linux-postmarketos-qcom-msm8953
pmbootstrap install --add openssh,nano,docker
```

With the phone in fastboot: `pmbootstrap flasher flash_lk2nd`, then `fastboot reboot` and hold **volume down**. Then:

```sh
pmbootstrap flasher flash_rootfs --partition userdata
fastboot reboot
```

## 2. First connection (USB cable)
```sh
ssh USER@172.16.42.1
nmcli --ask device wifi connect "NETWORK_NAME"
```

## 3. Install the server
On the computer: `scp vince-sunucu-kur.sh USER@172.16.42.1:`

**Root is required.** On the phone type `pkexec sh`, enter your password and wait for the `#` prompt:

```sh
sh /home/USER/vince-sunucu-kur.sh
reboot
```

The script asks its questions in Turkish. Answer `e` for yes; Enter means no.

| Prompt | Meaning |
|---|---|
| `Panel icin yeni parola` | New panel password (at least 4 characters; longer is safer) |
| `TUM portlar` | Open all ports to your home network? |
| `Sanal klavye` | Install the virtual keyboard? |
| `overclock` | Enable the experimental overclock? |

At the end it prints the panel address. **Ready-made kernel:** put the patched `.apk` from Releases next to the script; if the patch is missing, the script offers to install it. Reboot and run the script again.

**Alerts:** subscribe in the ntfy app to the `vince-...` topic the script prints. It is random for each install; keep it private.

## SIM and Bluetooth
- SIM inserted later: **Network → Mobile data → Re-detect SIM** (about 1 minute), then turn data on.
- The default APN is `internet`; change it in the panel if your carrier differs.
- Disable the SIM PIN before inserting it. There is no PIN entry, calls or SMS.
- Mobile data was tested with one carrier and an eSIM adapter. Bluetooth pairing is untested with real devices.

## Updating
The script pins the kernel, so `apk upgrade` leaves it alone. If you use the overclock, run `/usr/local/bin/oc-uygula` after upgrading and reboot.

## Troubleshooting
- No WiFi: connect by USB with `ssh USER@172.16.42.1`.
- Panel unreachable after changing network or router: run the script again. Do not use `nft flush`; it cuts your SSH access.
- When asking an AI for help, give it this file and remove your IMEI, ntfy topic and tokens from any output.

## Credits
Charge patch: hhaa12321. System: postmarketOS/Nura and msm8953-mainline.
