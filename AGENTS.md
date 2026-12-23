# IPMI Mini maintenance guide

**English** · [Русский](AGENTS.ru.md)

These instructions apply throughout the repository. Read [README.md](README.md), check `git status --short` and locate the relevant stage in [the builder](build-ipmi-mini-tools.sh) before editing. Preserve existing user changes. Reply in the user's language. Keep code comments, build output, panel labels and project dialogs in English. Update English documents and their Russian counterparts together.

## Scope and distribution

- IPMI Mini is a disposable environment for legacy BMCs such as AMI MegaRAC SP with JViewer. Boot one BIOS ISO on ESXi 6.5 without a hard disk. Keep the system in RAM, discard changes on reboot and stay within 512 MiB. Avoid a full desktop or disk installer.
- Keep Firefox 52.8.0 ESR (`en-US`) and Oracle JRE 8u121 pinned. Verify Java Web Start and JViewer before considering replacements. Use downloaded JNLP files. No embedded applet is required.
- Use only an isolated management network. Preserve certificate checks. Start with an empty Java exception list. Never embed BMC addresses, subnets, trust patterns or a preconfigured trust profile. Operators add exact trusted sites in Java Control Panel.
- Commit source, manifests, icons, documentation, license and ignore rules. Store ISOs and checksums under ignored `artifacts/`. Never commit dependency archives, caches, JNLPs, logs, credentials or session URLs. Use fictional test data. Keep ISO and dependency archives out of releases and CI uploads.
- MIT covers original project materials. Review both READMEs and [third-party notices](THIRD_PARTY_NOTICES.md) when dependencies change. Keep the public history separate from older local branches and tags containing icons of unknown origin. Port changes in separate commits.
- Keep the six SVG and PNG pairs in [assets/icons](assets/icons/) synchronized. For example, run `rsvg-convert assets/icons/menu.svg -o assets/icons/menu.png` after editing the SVG. Normal builds use the PNGs directly. Avoid vendor logos or artwork of uncertain origin.

## Where to make changes

Bash extracts selected files from Debian Live 12.11.0 amd64, packages and archives, generates guest scripts and configuration, packs the initramfs with cpio and pigz and creates an ISOLINUX ISO with xorriso. The temporary directory is removed on exit. Edit the sources and preserve quoted `<<'GUEST_FILE'` delimiters so guest variables expand inside the VM.

| Location | Responsibility |
| --- | --- |
| `verify`, `fetch`, `manifests/packages` | Downloads, SHA-256 and Debian pool paths |
| `manifests/files`, `libraries`, `modules` | SquashFS paths and destination/source pairs for libraries and modules. Numbered modules determine load order. Keep kernel 6.1.0-35-amd64, vmlinuz and module paths in sync |
| `root/init`, `dhcp-hook`, `write_boot_menu` | BusyBox, devices, DHCP, VMware Tools, Xorg and the ipmi session |
| `.jwmrc`, `install_panel`, [src/ipmi-address.c](src/ipmi-address.c) | JWM buttons, icons, spacing, menus, shortcuts and the GTK 3 IPv4 button left of the clock |
| `ipmi-networkd`, `/run/ipmi-net/request`, `ipmi-network` | Privileged network service and unprivileged YAD form |
| `ipmi-firefox`, `latest`, `ipmi-jnlp` | Firefox, newest JNLP in `~/Downloads`, required `javaws -verbose` and `~/java.log` |
| `session`, `ipmi-resize`, `ipmi-display` | VMRC resizing, manual modes and rollback |
| `ipmi-power`, `/run/ipmi-power`, `root/usr/sbin/shutdown` | Confirm two fixed power actions via FIFO. Never execute arbitrary input as root |

Guest `/init` runs BusyBox sh. Guest `/bin/sh` points to dash. BusyBox supplies most commands. Check options, libraries and symlinks for each addition. Do not rely on Bash, apt or a running systemd.

## Networking

- Start DHCP on boot. For a single adapter, init passes the interface name to ipmi-networkd. With multiple adapters keep DHCP on each and disable manual changes to shared routes and DNS.
- Every two seconds ipmi-address uses getifaddrs to show the first IPv4 address on an active non-loopback interface or **No IPv4**. Match the JWM Swallow name. Clicking the address and choosing **IPMI → Network settings...** must launch the same form.
- Run the form as ipmi. Validate requests in the service before making changes. Accept only `dhcp` or `static IPv4/prefix gateway DNS`, with `-` for omitted fields. Never take the interface name from the form or execute FIFO contents.
- Stop the managed udhcpc and wait for its hook before assigning addresses. Preserve connectivity on invalid input and reopen the form with an explanation. Restart DHCP on system failures. Keep the `retry ` prefix and serial, result and mode files consistent with the client.

## Build

Use the complete checkout as a regular Linux amd64 user. Release 1.1 used Debian 12 amd64. Allow about 10 GiB and install the README dependencies. Compile the button with GCC, pkg-config and libgtk-3-dev. Include only its executable. Populate a 1.0 cache with YAD through a normal verified online build before working offline. The user supplies the original Oracle archive. If missing, run available checks and report that the build was skipped. Never bypass hash verification.

```bash
bash -n build-ipmi-mini-tools.sh
bash build-ipmi-mini-tools.sh --help
bash build-ipmi-mini-tools.sh ./jre-8u121-linux-x64.tar.gz
```

The default output is `artifacts/IPMI-Mini-1.1.3.iso`. For another build with a populated cache, use a unique filename.

```bash
OUTPUT=IPMI-Mini-check.iso bash build-ipmi-mini-tools.sh --offline ./jre-8u121-linux-x64.tar.gz
sha256sum artifacts/IPMI-Mini-check.iso
xorriso -indev artifacts/IPMI-Mini-check.iso -report_el_torito plain
```

JRE, cache (default `./cache`) and artifacts paths resolve from the working directory. OUTPUT accepts a filename only. Existing images are protected. Documentation-only edits require no rebuild.

## Preserve display resizing

The owner verified Autofit in VMRC on ESXi 6.5 with the Autofit build. Version 1.1 kept that handler. Increasing video RAM from 4 to 32 MB enabled more modes. Automatic switching also required correcting the XRandR parser.

1. In default and esxi65 modes, system vmtoolsd uses resolutionKMS. vmwgfx signals modes via DRM. Xorg uses modesetting. The ipmi-resize script polls XRandR once a second because JWM does not handle this itself.
2. Run user `vmtoolsd -n vmusr` with resolutionSet only in x11 fallback mode. Never enable both handlers together. VESA has no autofit. The esxi65 mode reports Other Linux (64-bit) while running Debian 12.
3. Read geometry from the connected output line even if the current mode disappears or lacks an asterisk. Only a plus on the refresh rate marks a preferred mode. Ignore coordinate signs and +VSync.
4. Handle one connected output. Try at most three times for an unchanged size pair. Suspend on `~/.manual-display`. **Preferred mode → Keep** resumes automation. Revert unconfirmed changes after 15 seconds.

Mock `xrandr --query` with this sample.

```text
Virtual-1 connected primary 1280x800+0+0 (normal left inverted right x axis y axis) 0mm x 0mm
   1297x1186     60.00 +
Virtual-2 disconnected
  1280x800 (0x4f) 81.510MHz -HSync +VSync
```

Expect `xrandr --output Virtual-1 --mode 1297x1186`. Expect no call for equal sizes, manual lock or two connected outputs. Display diagnostics, VMware Tools debug output and resize logs were removed.

## Release checks

- Run `bash -n`, ShellCheck when available and `sh -n` on guest scripts. Check the ISO size, BIOS entry, SHA-256 and absence of exception.sites.
- Boot with BIOS, two vCPUs, 3 GB RAM, E1000E, DHCP and no hard disk. Unpacking failed with 1 GB. Use `qemu-system-x86_64 -m 3072 -smp 2 -nic user,model=e1000e,restrict=on -boot d -cdrom artifacts/IPMI-Mini-check.iso`.
- Check both network form entry points, IPv4 and **No IPv4**, cancellation, invalid input, static IPv4, optional gateway and DNS, clearing fields, panel refresh, **Use DHCP** and DHCP after reboot.
- Check that Firefox starts with English menus and launch Java Control Panel. Test Open JNLP and Ctrl+Alt+J with empty Downloads. Expect a message. Use a trusted BMC for real JViewer tests.
- In VMRC enable **Preferences → Display → VM Window Resize → Autofit Guest**. Use 32 MB video RAM. Test repeated resizing, manual mode, rollback and resuming autofit. QEMU cannot verify VMRC requests.
- Limit JWM constrain to `^Java Control Panel$`. At 800×600 check the entire title, close button and bottom controls. Avoid affecting JViewer or other Java windows.
- Preserve `<FocusModel>click</FocusModel>`. Type in a terminal over Firefox and move the pointer over Firefox. Input must stay in the terminal until clicking or using Alt+Tab.
- Compare restart.png and power.png in JWM. Each drawing occupies 22×22 pixels centered on a transparent 32×32 canvas with 5 px margins and a 2.2 px stroke.
- Test Restart and Shut down right of the clock in an idle test VM. Enter, closing the dialog and a 30-second timeout must cancel. Confirmation affects only the guest.
- Match ISO names across the builder and both READMEs. Report actual tests separately for QEMU, mocked XRandR and ESXi.

## Historical local builds

These checks predate preparation for publication and replacement of four icons. Images and digests are not shipped. Timestamps may change hashes on rebuilds.

### IPMI-Mini-1.0.iso

309,248,000 bytes, SHA-256 `2e6d930a0ae3cd9f3203d8af272c9b1841520162ef67cf16eeda5f90d04058ac`. Diskless boot, panel, cancellation, restart and shutdown passed in QEMU. No separate final ESXi record.

### artifacts/IPMI-Mini-1.1.iso

309,321,728 bytes, SHA-256 `98462ec7787ad537ef3849f3f58148efa93fdf35bdbc8782091058e9b0763604`. Built offline on Debian 12 amd64 as a regular user. Raising the open file limit from 1024 to 8192 resolved an unsquashfs error. Preserve the original .iso.sha256 alongside the image. Earlier test images are in artifacts/previous/. Syntax, ShellCheck, BIOS, size, hash, empty exception list, repeat build and overwrite protection passed. QEMU covered DHCP and missing DHCP, network settings, reboot reset, Firefox, Java settings, both empty-download launch paths and power actions. Five mocked XRandR cases passed. No final ESXi or live JViewer test.

### artifacts/IPMI-Mini-1.1.1.iso

309,319,680 bytes, SHA-256 `87e203cae4652a379272024ea14140efecb17bb9e3256b06e83935e6a0cfb241`. Reproduced hover focus loss in 1.1. Verified click focus, Alt+Tab, the replacement Restart icon and cancellation in QEMU. No ESXi test.

### artifacts/IPMI-Mini-1.1.2.iso

309,319,680 bytes, SHA-256 `b15a6302cd3f115e780953f3f6e95beb5ed3c2a1ef37d14b1d9e4246847b70f5`. Checked both PNG dimensions and the QEMU menu. Local screenshot in artifacts/IPMI-Mini-1.1.2-menu.png. No ESXi test.

### artifacts/IPMI-Mini-1.1.3.iso

309,319,680 bytes, SHA-256 `655df04b02445431a75f7b8d8140c94afc106ca2f2c0d895d1ae9495035b9b3a`. Checked Java Control Panel positioning at 800×600, 1024×768 and 1280×800 in QEMU. Local screenshot in artifacts/IPMI-Mini-1.1.3-java.png. No ESXi test.
