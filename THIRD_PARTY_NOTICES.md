# IPMI Mini and third-party software

**English** · [Русский](THIRD_PARTY_NOTICES.ru.md)

The [MIT license](LICENSE) covers IPMI Mini's own code, configuration, documentation and panel icons. Third-party software used to build or run the local ISO has separate copyright holders and terms. The project license grants no rights to distribute that software or use third-party trademarks.

## What the repository provides

The repository includes a builder, manifests, the IPv4 button source, guest scripts and six icons. Users obtain Oracle JRE separately. The builder downloads Debian Live, Firefox and Debian packages or reads them from the local cache. The BMC supplies JViewer and JNLP files at runtime.

The project does not publish ISOs, software archives or caches. Before sharing an image, review each component's terms, including notice and corresponding source requirements. This overview of major dependencies is insufficient as a license bundle for image distribution.

## Oracle Java and JViewer

- Oracle lists **Oracle JRE 8u121** in the [Java SE 8 archive under the Binary Code License](https://www.oracle.com/java/technologies/javase/javase8-archive-downloads.html). Review the applicable [Oracle BCL](https://www.oracle.com/downloads/licenses/binary-code-license.html), including the definition of Programs and supplemental distribution terms C and D, before downloading or using it. Obtaining the JRE yourself does not automatically authorize distribution of an image containing Java.
- **JViewer and other BMC applications** are subject to their vendors' terms. IPMI Mini launches the selected file through Java Web Start.

## Firefox

Local builds use [Firefox 52.8.0 ESR for Linux x86-64 (en-US)](https://archive.mozilla.org/pub/firefox/releases/52.8.0esr/linux-x86_64/en-US/). Most Firefox code is covered by the [Mozilla Public License 2.0](https://www.mozilla.org/MPL/2.0/). See `about:license` in Firefox for additional components.

[Mozilla's distribution policy](https://www.mozilla.org/en-US/foundation/trademarks/distribution-policy/) separately addresses software bearing Mozilla trademarks. Consider the age of this ESR version and the profile settings, including disabled automatic updates.

## Debian and system components

The builder selects files from [Debian Live 12.11.0 amd64](https://cdimage.debian.org/mirror/cdimage/archive/12.11.0-live/amd64/iso-hybrid/) and individual packages. See the [builder](build-ipmi-mini-tools.sh) and [package manifest](manifests/packages) for versions and SHA-256 digests. Licenses vary by package and file.

| Component | Terms and references |
| --- | --- |
| Linux 6.1 and modules | [Kernel licensing rules](https://docs.kernel.org/process/license-rules.html), GPL-2.0-only with the syscall exception. Individual files may have additional terms |
| BusyBox 1.37.0 | [GPL version 2 and source availability](https://busybox.net/license.html) |
| ISOLINUX and SYSLINUX 6.04 | [syslinux package](https://tracker.debian.org/pkg/syslinux), including GPL-2.0-or-later and Expat |
| JWM 2.4.3 | [jwm package](https://tracker.debian.org/pkg/jwm). Main code under Expat (MIT), Debian packaging under GPL-2.0-or-later |
| YAD 0.40.0 | [yad package](https://tracker.debian.org/pkg/yad). Main code under GPL-3.0, other licenses for some files |
| open-vm-tools 12.2.0 and plugins | [open-vm-tools package](https://tracker.debian.org/pkg/open-vm-tools). LGPL-2.1, GPL, BSD and other terms depending on the file |
| X.Org, xterm, GTK 3, libraries, fonts and themes | Check individual packages and files, including [X.Org licenses](https://www.x.org/releases/current/doc/xorg-docs/License.html) |

Debian provides copyright and licensing details in `/usr/share/doc/<package>/copyright`. Consult the matching package versions because the minimal image includes only selected files. To inspect JWM in the local cache, run

```bash
dpkg-deb --fsys-tarfile cache/jwm_2.4.3-1_amd64.deb | tar -xOf - ./usr/share/doc/jwm/copyright
```

## Icons and names

The six panel and menu icons were drawn for IPMI Mini using basic shapes and lines. [assets/icons](assets/icons/) contains the SVG sources and PNGs. You can regenerate them with `rsvg-convert`. Normal builds use the PNGs directly. A globe represents the browser and sliders represent Java settings. Neither button uses an official product logo.

Applications may supply their own window and task list icons under their respective terms. Third-party product names identify compatibility. The project claims no endorsement or sponsorship by their owners.
