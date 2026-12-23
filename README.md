# IPMI Mini 1.1.3

**English** · [Русский](README.ru.md)

IPMI Mini builds a bootable, RAM-only environment for legacy baseboard management controllers (BMCs) that launch a remote KVM console through Java Web Start. A typical example is JViewer on AMI MegaRAC SP. Boot a VM from the ISO, download a JNLP file in Firefox and open it from the top panel. No virtual hard disk is required.

> **Use an isolated management network.** The browser and Java runtime are deliberately old. Restrict connectivity to the BMCs and services you need. Do not use this VM for general browsing. A reboot discards downloads, logs, network settings, browser changes and Java exceptions.

**Source only.** This project does not publish ISOs or provide binary releases on GitHub. [Build the ISO locally](#build-the-iso) on Linux amd64 with your own Oracle JRE archive. The default result is `artifacts/IPMI-Mini-1.1.3.iso` (about 295 MiB).

## What is inside

| Component | Purpose |
| --- | --- |
| Debian Live 12.11.0 amd64, Linux 6.1.0-35-amd64 | Selected files and drivers in an initramfs, BIOS boot with ISOLINUX |
| X.Org, JWM, xterm | Window manager, launcher panel and terminal |
| Firefox 52.8.0 ESR | BMC web interface and JNLP downloads. The interface is in US English (`en-US`) |
| Oracle JRE 8u121 | Java Web Start, Java Control Panel and Java Cache Viewer |
| open-vm-tools 12.2.0 | Guest information, power operations, time synchronization and display resizing |
| IPv4, YAD and GTK 3 | DHCP on boot, optional static address and a live IPv4 button |

The panel and project dialogs are in English. The image uses downloaded JNLP files. It does not configure a browser applet plug-in or ship trusted sites.

## Build the ISO

### 1. Prepare Linux

Use Debian or Ubuntu amd64 with around 10 GiB of free space on a native Linux filesystem supporting symbolic and hard links. The first download includes the roughly 3 GiB Debian Live XFCE image. Only selected components go into the final ISO.

Install the build dependencies once.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl xorriso squashfs-tools cpio pigz bzip2 dpkg tar gzip gcc pkg-config libgtk-3-dev
```

GCC, pkg-config and the GTK 3 headers build the IPv4 panel button. They are only required on the build host.

### 2. Supply Oracle JRE 8u121

Review the [Oracle license terms](https://www.oracle.com/downloads/licenses/binary-code-license.html). If they cover your use, obtain **Java SE Runtime Environment 8u121 → Linux x64** from the [Oracle Java SE 8 archive](https://www.oracle.com/java/technologies/javase/javase8-archive-downloads.html) and accept the applicable terms yourself. Use the original `jre-8u121-linux-x64.tar.gz`, not the Server JRE or JDK. Leave the file compressed.

The builder checks its SHA-256. To check manually, run the following in the archive directory.

```bash
echo '30bf5fbac0cfbc9201cac1d6973dbc96e5f55043ab315eda8c7aeb23df4f2644  jre-8u121-linux-x64.tar.gz' | sha256sum -c -
```

### 3. Run the builder

Keep the **whole repository** together. The script locates `assets/icons/`, `manifests/` and `src/` relative to itself. Paths for the JRE, cache and output are relative to the directory you run it from. Run as a regular user. From the project root, with the JRE archive beside the script, use

```bash
bash build-ipmi-mini-tools.sh
```

If you keep Java outside the project, pass the path explicitly.

```bash
bash build-ipmi-mini-tools.sh "$HOME/Downloads/jre-8u121-linux-x64.tar.gz"
```

The builder fetches Debian Live, Firefox and Debian packages, verifies hashes, assembles the filesystem, compresses it and checks the BIOS entry and 512 MiB limit. It prints the final path, size and SHA-256. The JRE is never downloaded by the script.

### Repeat or offline builds

If your cache contains only the previous Russian Firefox archive, run the builder once without `--offline`. It stores the English build as `firefox-52.8.0esr.en-US.tar.bz2` alongside the original.

Existing images are never overwritten. Choose a new filename and use a fully populated cache to build without network access.

```bash
OUTPUT=IPMI-Mini-1.1.3-v2.iso bash build-ipmi-mini-tools.sh --offline
```

| Argument or variable | Meaning |
| --- | --- |
| `--help` | Print usage without starting a build |
| `--offline` | Fail if a required cache file is missing. Hash checks still apply |
| `CACHE_DIR` | Download directory, default `./cache` |
| `OUTPUT` | Filename ending in `.iso` without a directory, default `IPMI-Mini-1.1.3.iso` inside `./artifacts/` |
| JRE archive | Optional path after the flags. The archive is required for every build |

```bash
CACHE_DIR="$HOME/.cache/ipmi-mini" OUTPUT=IPMI-test.iso \
  bash build-ipmi-mini-tools.sh "$HOME/Downloads/jre-8u121-linux-x64.tar.gz"
```

## Boot on VMware ESXi

Upload the local ISO to a private datastore. Create a diskless VM with the settings below. Select **Datastore ISO file** for the CD/DVD drive and enable **Connect at power on**. Open the console and start the VM. At the `IPMI Mini 1.1.3` prompt, press Enter or wait three seconds. If the graphics session fails, reboot and enter `vesa`.

| Setting | Recommended value |
| --- | --- |
| Guest OS | Debian Linux 64-bit or Other Linux (64-bit) on ESXi 6.5 |
| Firmware | BIOS |
| Display | One monitor, 32 MB video memory |
| CPU and memory | 2 vCPUs and 3 GB RAM. A previous 1 GB test failed while unpacking the initramfs |
| Network | One E1000E on the management network. DHCP is optional |
| CD/DVD | `artifacts/IPMI-Mini-1.1.3.iso` |

On VMware, check the guest IP and VMware Tools status on the host. The image includes the system service and display plug-in. Clipboard sharing and drag and drop are disabled.

### Top panel

| Control | Action |
| --- | --- |
| IPMI | Applications, network and display settings, terminal |
| Firefox | Open the browser |
| Open JNLP | Launch the most recently modified JNLP in `~/Downloads` |
| Java | Open Java Control Panel |
| IPv4, left of the clock | Show the guest address or **No IPv4**. Click to open network settings |
| Power, right of the clock | Restart or shut down the guest |

### Static IPv4

Click the address or **No IPv4**, or choose **IPMI → Network settings...**. The button refreshes every two seconds. Manual configuration requires one network adapter. With multiple adapters, each uses DHCP and the panel shows the first IPv4 address on an active non-loopback interface.

1. Close active JViewer sessions. Changing the network can disconnect them.
2. Enter a free **IPv4 address** for the VM, distinct from the BMC address.
3. Enter **Prefix length (1-32)**. Use **24** for a subnet mask of `255.255.255.0`.
4. Enter a **Gateway** on the same subnet and an IPv4 **DNS server** if needed. Leave both blank to clear them when accessing the BMC by IP on the same subnet.
5. Click **Apply static**, review the values and select **Apply**. **Cancel** returns to the form without changing the network.

Invalid input leaves the previous configuration intact. If applying the configuration fails, the service restarts DHCP. Choose **Use DHCP → Apply** to request a lease manually. A DHCP server is required for a lease. DHCP starts again at every boot.

### Display and VMRC

In VMRC on Windows select **Preferences → Display → VM Window Resize → Autofit Guest**. Boot with Enter, resize the window and allow a few seconds. Use 32 MB of video memory. With 4 MB, the list of modes can be limited.

For manual selection, decline image scaling in the ESXi console and choose **IPMI → Screen resolution**. Look under **More...** for additional modes. Choose **Keep** within 15 seconds. **Revert**, closing the dialog or waiting returns to the previous mode. Selecting the current resolution locks it. **Preferred mode → Keep** resumes automatic resizing.

The menu reads `xrandr --query`. With multiple displays it shows information without reconfiguring them. Run `xrandr --current` to inspect modes or `ipmi-display 1024x768` to request a supported resolution with the same rollback timer. Client-side scaling does not change the guest resolution. If the client keeps resizing the guest, disable automatic fitting in the client.

### Boot modes

Start typing the mode at `boot:` within three seconds, then press Enter. The selection applies to one boot.

| Mode | Behavior |
| --- | --- |
| Enter or `ipmi` | Automatic OS detection, system vmtoolsd with resolutionKMS |
| `esxi65` | Reports Other Linux (64-bit) for older VMware profiles. The guest still runs Debian 12 |
| `x11` | Alternative VMware X.Org driver and user agent with resolutionSet |
| `vesa` | Basic recovery graphics without automatic resizing |

ESXi 6.5 lacks a Debian 12 profile. The `esxi65` mode sets `short-name=otherlinux-64` and `long-name=Other Linux (64-bit)` in the `[guestosinfo]` section of `/etc/vmware-tools/tools.conf`. To make this the default in a custom build, change `DEFAULT ipmi` to `DEFAULT esxi65` in `write_boot_menu` and choose a new output name.

In the default and `esxi65` modes, `ipmi-resize` reads the current XRandR output geometry even if the old mode has disappeared. Only `x11` runs the user agent. Inspect `/proc/cmdline`, `/etc/vmware-tools/tools.conf`, `ps | grep vmtoolsd` and, in `x11`, `~/vmusr.log`.

## Use JViewer

1. Wait for Firefox to start, open the trusted BMC web interface and sign in.
2. Start the remote console on the BMC. Save the JNLP to `~/Downloads`.
3. Check which file is newest if you use more than one BMC. Click **Open JNLP** or press **Ctrl+Alt+J**.
4. If Java blocks the application, verify the guest clock, certificate and **Location**. Only for a trusted BMC, choose **Java → Security → Edit Site List → Add** and enter its exact URL including the scheme and port. Download a fresh JNLP after saving the change. Keep certificate checks enabled.

If the host intercepts shortcuts, use the panel or **IPMI** menu.

| Shortcut | Action |
| --- | --- |
| Ctrl+Alt+J | Open the latest JNLP |
| Ctrl+Alt+V | Java Cache Viewer |
| Ctrl+Alt+T | Terminal |
| Alt+Tab | Switch windows |
| Alt+F4 | Close the active window |

To select a specific file, use its exact filename. Java Web Start requires `-verbose` in this image.

```bash
ls -lt ~/Downloads
javaws -verbose "$HOME/Downloads/jviewer.jnlp"
```

### Shut down

Close JViewer first. Use the power button, select **Restart...** or **Shut down...**, then confirm. The default **Cancel**, closing the dialog or waiting 30 seconds cancels the request. This affects the IPMI Mini VM only. Leave the ISO connected to boot again.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| `SHA-256 mismatch` | Check the source and exact release. Replace a corrupt cache entry or supply the original JRE archive |
| `Too many open files` in unsquashfs | Check `ulimit -Sn` and `ulimit -Hn`. If the hard limit allows, retry with `ulimit -Sn 8192` |
| Initramfs unpacking fails | Increase guest memory to 3 GB |
| BMC unreachable | Adapter connection, VLAN, address, route and DNS |
| JViewer will not start | Fresh JNLP, date, Java exception list and `~/java.log` |
| VMware Tools unavailable | Check vmtoolsd and its console log |

```bash
ip -4 addr
ip route
cat /etc/resolv.conf
date -u
java -version
cat ~/.java/deployment/security/exception.sites
tail -n 50 ~/java.log
pidof vmtoolsd
tail -n 50 /var/log/vmtoolsd-console.log
```

Some files appear only after first use. Never share credentials, session URLs or unredacted logs.

## Verify a local build

Timestamps can change the ISO hash between builds. Record the checksum for the specific copy you intend to use. Check it after transfer with the second command.

```bash
(cd artifacts && sha256sum IPMI-Mini-1.1.3.iso > IPMI-Mini-1.1.3.iso.sha256)
(cd artifacts && sha256sum -c IPMI-Mini-1.1.3.iso.sha256)
```

Optional smoke test from the project root with QEMU installed

```bash
qemu-system-x86_64 -m 3072 -smp 2 -nic user,model=e1000e,restrict=on -boot d -cdrom artifacts/IPMI-Mini-1.1.3.iso
```

Earlier 1.1.x builds were tested in QEMU for diskless boot, DHCP, static IPv4, window focus, guest power actions and Java Control Panel placement. VMRC autofit was confirmed separately on ESXi 6.5 with the Autofit build, 32 MB of video memory and one display. QEMU cannot confirm VMRC requests or compatibility with a specific BMC.

## Changes in 1.1.x

- **1.1.3** keeps the Java Control Panel title bar below the tray.
- **1.1.2** aligns the two power menu icons.
- **1.1.1** changes focus on click or Alt+Tab instead of pointer movement.
- **1.1** adds the live IPv4 button and graphical network settings. An old 1.0 cache needs the YAD package from an online build.

To upgrade, close JViewer, shut down the VM, replace the mounted ISO and start the VM. Session settings are temporary.

## Source layout and license

[MIT](LICENSE) covers the project code, documentation and original icons. See [Third-party notices](THIRD_PARTY_NOTICES.md) for separate terms. The project license does not authorize redistribution of all software in a built ISO.

| Path | Contents |
| --- | --- |
| [build-ipmi-mini-tools.sh](build-ipmi-mini-tools.sh) | Build stages, guest scripts and configuration |
| [assets/icons](assets/icons/) | Editable SVGs and the six corresponding PNGs included in the guest |
| [manifests](manifests/) | Debian packages, selected paths, library mappings and kernel modules |
| [src/ipmi-address.c](src/ipmi-address.c) | GTK 3 IPv4 panel button |

See [project maintenance notes](AGENTS.md) for testing and icon updates. Contribute only source material you have the right to share. Keep ISOs, Java and Firefox archives, cache files, JNLPs, logs and credentials out of commits, releases and issue reports. Use fictional examples.
