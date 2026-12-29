# Redmi 5 Plus (vince) → Small 24/7 Server

> **Beta:** Developed on a single device. A clean installation has not yet been tested end to end.

**[Türkçe README](README.md)**

Turns an old phone into a headless (CLI) server with postmarketOS/Nura, then adds what 24/7 use actually needs: a charge-limit service, a web panel, ntfy alerts and a one-shot setup script.

**Features:** Charge limit (40–60%), Turkish/English web panel (battery, system, files, WiFi, Bluetooth, mobile data, Docker), ntfy notifications, optional virtual keyboard and experimental overclocking.

## Risks (read first)
- **For headless (CLI) installs only.** Not meant for desktop/GUI postmarketOS; the panel, virtual keyboard and screen control may conflict or be pointless there.
- **All data on the phone will be erased.** The bootloader must be unlocked. Proceed at your own risk.
- **vince only.** Touch input may not work with different display panels.
- The panel has root privileges and uses unencrypted `http`. **Never expose it directly to the internet or forward its ports.** For remote access, use a securely configured Tailscale connection.
- The charge limit is software-based and does not work while the phone is powered off. Never use a swollen battery.
- Overclocking is experimental; the reported gain is approximately 8%.

<table>
  <tr>
    <td><a href="https://github.com/user-attachments/assets/4789b13a-3c0f-4154-b4e3-17fdb8602c97"><img src="https://github.com/user-attachments/assets/4789b13a-3c0f-4154-b4e3-17fdb8602c97" width="200" alt="Panel 1"></a></td>
    <td><a href="https://github.com/user-attachments/assets/a250e791-122e-4f32-8297-295cabfd700a"><img src="https://github.com/user-attachments/assets/a250e791-122e-4f32-8297-295cabfd700a" width="200" alt="Panel 2"></a></td>
    <td><a href="https://github.com/user-attachments/assets/e566824b-f767-4f24-864a-5f74ea46f81b"><img src="https://github.com/user-attachments/assets/e566824b-f767-4f24-864a-5f74ea46f81b" width="200" alt="Panel 3"></a></td>
    <td><a href="https://github.com/user-attachments/assets/665bceb0-a67b-4b5d-8eeb-d7788814276f"><img src="https://github.com/user-attachments/assets/665bceb0-a67b-4b5d-8eeb-d7788814276f" width="200" alt="Panel 4"></a></td>
    <td><a href="https://github.com/user-attachments/assets/c3a44581-a2d3-46e5-8ff3-8e30ee7365d9"><img src="https://github.com/user-attachments/assets/c3a44581-a2d3-46e5-8ff3-8e30ee7365d9" width="200" alt="Panel 5"></a></td>
  </tr>
</table>




## 0. Backup

While on MIUI (with root), back up `boot`, `recovery`, `persist`, `modemst1`, `modemst2`, and `fsg` to your computer. Download the appropriate MIUI fastboot ROM. Backups may contain your IMEI; never share them.

## 1. Patched kernel and system: Linux computer

Install `pmbootstrap`, then run `pmbootstrap init`. Select channel `v26.12` (or the current stable release offered), vendor `qcom`, device `msm8953`, UI `console`, service manager `openrc`.

Patch: `kernel/patches` in `hhaa12321/mi5x-charge-control`.

1. Copy the `.patch` file into `device/community/linux-postmarketos-qcom-msm8953/`.
2. Add the patch filename to `source=` in `APKBUILD` and increase `pkgrel` by 1.
3. Build and prepare the system:

```sh
pmbootstrap checksum linux-postmarketos-qcom-msm8953
pmbootstrap build --force --arch aarch64 linux-postmarketos-qcom-msm8953
pmbootstrap install --add openssh,nano,docker
```

4. With the phone in fastboot mode, run on the computer:

```sh
pmbootstrap flasher flash_lk2nd
fastboot reboot
```

Hold Volume Down during boot. Then:

```sh
pmbootstrap flasher flash_rootfs --partition userdata
fastboot reboot
```

> The `flash_lk2nd` command may vary by version. If unavailable, and only after verifying that `lk2nd.img` is correct for your device, an alternative is `fastboot flash boot lk2nd.img`. Do not flash an unverified image.

### 1b. Quick path with a prebuilt kernel (no compilation)

Use the patched `.apk` from the project's **Releases** section to skip patching and compiling in section 1.

1. Run `pmbootstrap init` (`v26.12`, `qcom`, `msm8953`, `console`, `openrc`).
2. Prepare the image with the stock kernel:

   ```sh
   pmbootstrap install --add openssh,nano,docker
   ```

3. With the phone in fastboot mode:

   ```sh
   pmbootstrap flasher flash_lk2nd
   fastboot reboot
   ```

   Hold Volume Down during boot, then:

   ```sh
   pmbootstrap flasher flash_rootfs --partition userdata
   fastboot reboot
   ```

4. Connect over USB:

   ```sh
   ssh USER@172.16.42.1
   ```

5. Copy the downloaded package from the computer:

   ```sh
   scp linux-postmarketos-qcom-msm8953-7.1.3-r5.apk USER@172.16.42.1:
   ```

6. On the phone, open a root shell and install:

   ```sh
   pkexec sh
   apk add --allow-untrusted /home/USER/linux-postmarketos-qcom-msm8953-7.1.3-r5.apk
   reboot
   ```

7. After reboot, continue with **section 3**. The script will not ask for the `.apk` if it detects the patch.

> The package filename is an example; use the actual filename from Releases. Only use `--allow-untrusted` with packages whose source you have verified.

## 2. First connection (USB)

```sh
ssh USER@172.16.42.1
pkexec nmcli --ask device wifi connect "NETWORK_NAME"
```

If `nmcli` reports "Insufficient privileges", run it with `pkexec` or `sudo`.

If your kernel built in section 1 is missing the patch, transfer the built `.apk` using `scp`. On the phone, from the directory containing the package:

```sh
pkexec apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-*.apk
pkexec reboot
```

## 3. Install the server

The installer requires root. If using the prebuilt kernel, complete **section 1b** first.

On your computer:

```sh
scp vince-sunucu-kur.sh USER@172.16.42.1:
```

On the phone:

```sh
pkexec sh
sh /home/USER/vince-sunucu-kur.sh
reboot
```

Enter your password after `pkexec sh`; proceed once you see the `#` prompt. Installer prompts are in Turkish: `e` means yes; Enter means no. The panel address is printed at the end.

### 🌐 Accessing the web panel

After installation, the script displays the panel address and username in the terminal.

**Default panel port: `8790` (fixed for all installations).**

Open your browser and enter:

`http://SERVER_IP:8790`

Example: `http://192.168.1.111:8790`

**Login credentials:**
- **Username:** Your regular Linux username on the server.
- **Password:** The panel password you configured during installation.

To find the server's WiFi IP address:

`ip -4 addr show wlan0`

**Note:** The IP address varies depending on your network. Your computer or phone must be connected to the same local network as the server.

⚠️ **Security:** The panel runs with root privileges and uses unencrypted HTTP. Never expose it directly to the internet or configure port forwarding.

| Prompt | Meaning |
| --- | --- |
| Panel için yeni parola | New panel password: minimum 4 characters, **8+** recommended |
| TÜM portlar | Option to open all ports to the home network |
| Sanal klavye | Install virtual keyboard |
| overclock | Enable experimental overclocking |

> Use a strong, unique password for the root-privileged panel. Only enable the all-ports option if you understand the risks.

### Panel and notifications

- If the panel becomes unreachable after a network/router change, rerun the installer. Check the address with `ip -4 addr show wlan0`.
- Do not disable the entire firewall or run `nft flush` (you may lose SSH access).
- Subscribe to the randomly generated `vince-...` topic in the ntfy app. Keep the topic private.

### Docker

An empty `docker ps` output does not necessarily mean Docker is stopped; there may simply be no running containers. Check the service status. If needed:

```sh
pkexec sh
rc-update add docker default
rc-service docker start
```

### ⏳ Startup delay for optional features

Some optional features enabled during installation become active approximately **1 minute after the phone boots**:

- **Virtual keyboard:** Starts automatically approximately 1 minute after boot.
- **Overclocking (OC):** If enabled, CPU performance settings are applied approximately 1 minute after boot.

**Note:** These delays are normal. Depending on system load, initialization may take slightly longer. Both features are optional.

## 4. SIM and Bluetooth

- If the SIM was inserted later: **Panel → Connections → Mobile data → Re-detect SIM**. Wait about one minute, then enable mobile data.
- Default APN: `internet`. Change it in the panel if required by your carrier.
- Disable the SIM PIN before insertion; the panel has no PIN entry.
- Calls and SMS are not supported by the panel. Mobile data was tested with only one carrier and an eSIM adapter.
- Bluetooth scanning, pairing and connection options are available, but have not been tested with real devices. Keyboards requiring PIN entry may fail to pair.

## 5. Updating

The installer pins the kernel, so `apk upgrade` normally leaves it unchanged. If overclocking is enabled, after upgrading run:

```sh
pkexec sh
/usr/local/bin/oc-uygula
reboot
```

## 6. Troubleshooting

- **No WiFi:** Connect via USB with `ssh USER@172.16.42.1`.
  
### SSH hangs when connecting over USB

If WiFi disconnects, SSH over USB may occasionally hang because the USB network interface changed, its IP address was not assigned, or routing is incorrect.

**1. Check the USB connection on your Linux computer:**

```sh
ip -br addr
ip route get 172.16.42.1
ping -c 3 -W 2 172.16.42.1
```

The USB network interface may appear as `usb0`, `enx...`, or another name.

**2. Connect with an SSH timeout:**

```sh
ssh -o ConnectTimeout=5 -o ConnectionAttempts=1 USER@172.16.42.1
```

This prevents SSH from waiting indefinitely when the connection cannot be established.

**3. Diagnose the connection:**

```sh
ssh -vvv -o ConnectTimeout=5 USER@172.16.42.1
```

- `Connection timed out`: Possible IP connectivity or routing issue.
- `Connection refused`: The SSH service may not be running.
- `Permission denied`: Authentication or username issue.
- `No route to host`: Possible USB networking or routing issue.

**Note:** If the USB interface name changes, configurations tied to the old interface may stop working. Avoid changing IP addresses or default routes until the cause is identified.
- **SIM inserted later:** Use **Re-detect SIM** in the panel.
- **Panel unreachable:** Rerun the installer if the network/router changed; do not run `nft flush`.
- **AI support:** Share this README, but remove IMEI, ntfy topics and tokens from logs.

## Credits

- Charge patch: `hhaa12321`
- System: postmarketOS/Nura and msm8953-mainline
