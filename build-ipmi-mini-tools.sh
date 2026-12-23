#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# IPMI Mini 1.1.3 | Debian 12 amd64 | BIOS | RAM-only
# Run as a normal user on Linux, in a writable directory on a native Linux filesystem.
set -Eeuo pipefail
export LC_ALL=C
umask 022
die() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
help_text() {
    cat <<'HELP'
bash build-ipmi-mini-tools.sh [--offline] [путь/к/jre-8u121-linux-x64.tar.gz]
Debian/Ubuntu amd64. Около 10 ГиБ свободного места для первой сборки.
sudo apt-get install ca-certificates curl xorriso squashfs-tools cpio pigz bzip2 dpkg tar gzip gcc pkg-config libgtk-3-dev
Сборку запускайте обычным пользователем. Готовые образы сохраняются в ./artifacts/.
По умолчанию jre-8u121-linux-x64.tar.gz должен лежать в текущем каталоге.
Кэш: ./cache (переменная CACHE_DIR). --offline запрещает загрузку из сети.
Результат: ./artifacts/IPMI-Mini-1.1.3.iso. OUTPUT задаёт имя без пути. Перезапись запрещена.
ВМ: BIOS, 2 vCPU, 3 ГБ RAM, E1000E, DHCP или статический IPv4 через IPMI, без HDD. Только для изолированной сети BMC.
Исключения Java задаются вручную после загрузки. Ctrl+Alt+J открывает последний JNLP.
HELP
}
offline=0
case ${1:-} in
    --help|-h) help_text; exit 0 ;;
    --offline) offline=1; shift ;;
esac
(( $# <= 1 )) || die 'См. --help'
(( EUID != 0 )) || die 'Запустите сборку без sudo.'
for tool in base64 curl sha256sum realpath dpkg-deb xorriso unsquashfs cpio pigz bzip2 tar gzip find sort gcc pkg-config; do
    command -v "$tool" >/dev/null || die "Нет $tool. Список зависимостей приведён в --help."
done
pkg-config --exists gtk+-3.0 || die 'Установите libgtk-3-dev для сборки кнопки IPv4.'
[[ $(gcc -dumpmachine) == x86_64-linux-gnu* ]] || die 'Для кнопки IPv4 нужен GCC для Linux amd64.'
out=${OUTPUT:-IPMI-Mini-1.1.3.iso}
[[ $out != */* && $out == *.iso ]] || die 'OUTPUT должен быть именем ISO без пути.'
mkdir -p -- artifacts
out=$PWD/artifacts/$out
[[ ! -e $out && ! -L $out ]] || die "Файл $out уже существует. Выберите другое имя через OUTPUT."
jre=${1:-jre-8u121-linux-x64.tar.gz}
[[ -f $jre ]] || die "Не найден $jre"
jre=$(realpath -- "$jre")
verify() {
    local actual
    actual=$(sha256sum <"$1")
    [[ ${actual%% *} == "$2" ]] || die "SHA-256 не совпадает: $1"
}
verify "$jre" 30bf5fbac0cfbc9201cac1d6973dbc96e5f55043ab315eda8c7aeb23df4f2644
mkdir -p -- "${CACHE_DIR:-cache}"
cache=$(realpath -- "${CACHE_DIR:-cache}")
work=$(mktemp -d "$PWD/.ipmi-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
cd "$work"
mkdir -p iso/{isolinux,live} packages
fetch() {
    local url=$1 hash=$2 file=$cache/${1##*/} tmp=$work/download
    if [[ ! -f $file ]]; then
        (( offline == 0 )) || die "В кэше нет $file"
        echo "Загрузка ${file##*/}"
        if ! curl --proto '=https' --proto-redir '=https' -fL --retry 3 --connect-timeout 30 -o "$tmp" "$url"; then
            [[ $url == *.deb ]] || die "Не удалось получить $url"
            curl --proto '=https' --proto-redir '=https' -fL --retry 2 -o "$tmp" "https://snapshot.debian.org/archive/debian/20261220T000000Z/${url#https://deb.debian.org/debian/}"
        fi
        verify "$tmp" "$hash"
        mv -n -- "$tmp" "$file"
    else
        verify "$file" "$hash"
    fi
    echo "  OK  ${file##*/}"
}
echo '[1/5] Проверка исходных файлов'
debian='debian-live-12.11.0-amd64-xfce.iso'
ff=firefox-52.8.0esr.tar.bz2
fetch "https://cdimage.debian.org/mirror/cdimage/archive/12.11.0-live/amd64/iso-hybrid/$debian" ed3644332d10d8804d58f64e9fd9471bdfa71f60f2c2704f5c9d70531b070f69
fetch "https://archive.mozilla.org/pub/firefox/releases/52.8.0esr/linux-x86_64/ru/$ff" 480a190a707408c0f45274f2cc7d5cf8ba51c2da251d50c41681f103fc5441cc
while read -r hash path; do
    fetch "https://deb.debian.org/debian/pool/main/$path" "$hash"
    dpkg-deb -x "$cache/${path##*/}" packages
done <<'PACKAGES'
4885c83eced8c32e4d98de14f4b129961c272e29803a7a531bfe8d19a8fa7c45 y/yad/yad_0.40.0-1+b1_amd64.deb
598a3fd92bdafc34cd81196b2952ad36e910e47a4ecf162f8ce5e8e262598e53 b/busybox/busybox-static_1.37.0-6+b9_amd64.deb
5751e03e513063c3cf3a163082cc8f0af04670c589978a2c2d3908205b2f9fa5 j/jwm/jwm_2.4.3-1_amd64.deb
4c67c161758a2b0fd9c43eb468dd3b9888924c7474bef747937bb3977915be66 o/open-vm-tools/open-vm-tools-desktop_12.2.0-1+deb12u4_amd64.deb
cb36338da067798cc8653940cb87851aa93303d03e3a1e98cb3c92cd8230c33c o/open-vm-tools/open-vm-tools_12.2.0-1+deb12u4_amd64.deb
d96fefb9b4d563e791346b5d8dee93880891b138326807e3a98bf029f01ea25c s/syslinux/isolinux_6.04~git20190206.bf6db5b4+dfsg1-3.1_all.deb
8138b10dfbca473cc078e5184b9ec527e0e097802a0216e092f87bcbdf69e4ad s/syslinux/syslinux-common_6.04~git20190206.bf6db5b4+dfsg1-3.1_all.deb
PACKAGES
echo '[2/5] Извлечение файлов из Debian Live'
kernel=6.1.0-35-amd64
xorriso -report_about WARNING -osirrox on -indev "$cache/$debian" \
    -extract "/live/vmlinuz-$kernel" iso/live/vmlinuz \
    -extract /live/filesystem.squashfs system.sq
cp packages/usr/lib/ISOLINUX/isolinux.bin packages/usr/lib/syslinux/modules/bios/ldlinux.c32 iso/isolinux/
# Keep only the library files and kernel drivers needed by this specific Live build.
cat >selection <<'SELECTION'
etc
usr/bin/bash
usr/bin/dash
usr/bin/dbus-*
usr/bin/gio
usr/bin/setpriv
usr/bin/setxkbmap
usr/bin/udevadm
usr/bin/xauth
usr/bin/xdg-*
usr/bin/xkbcomp
usr/bin/xprop
usr/bin/xrandr
usr/bin/xmessage
usr/bin/xset
usr/bin/xterm
usr/bin/xwininfo
usr/lib/locale/C.utf8
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/drm.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/drm_kms_helper.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/drm_ttm_helper.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/drm_vram_helper.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/tiny/bochs.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/ttm/ttm.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/gpu/drm/vmwgfx/vmwgfx.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/hid/hid-generic.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/hid/hid-multitouch.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/hid/hid.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/hid/usbhid/usbhid.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/input/evdev.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/input/mouse/psmouse.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/input/serio/serio_raw.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/misc/vmw_vmci/vmw_vmci.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/net/ethernet/intel/e1000/e1000.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/net/ethernet/intel/e1000e/e1000e.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/net/net_failover.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/net/virtio_net.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/net/vmxnet3/vmxnet3.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/common/usb-common.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/core/usbcore.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/ehci-hcd.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/ehci-pci.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/ohci-hcd.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/ohci-pci.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/uhci-hcd.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/xhci-hcd.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/usb/host/xhci-pci.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/virtio/virtio.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/virtio/virtio_pci.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/virtio/virtio_pci_legacy_dev.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/virtio/virtio_pci_modern_dev.ko
usr/lib/modules/6.1.0-35-amd64/kernel/drivers/virtio/virtio_ring.ko
usr/lib/modules/6.1.0-35-amd64/kernel/net/core/failover.ko
usr/lib/modules/6.1.0-35-amd64/kernel/net/vmw_vsock/vmw_vsock_vmci_transport.ko
usr/lib/modules/6.1.0-35-amd64/kernel/net/vmw_vsock/vsock.ko
usr/lib/systemd/systemd-udevd
usr/lib/terminfo
usr/lib/udev
usr/lib/x86_64-linux-gnu/dri/swrast_dri.so
usr/lib/x86_64-linux-gnu/gconv
usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0
usr/lib/x86_64-linux-gnu/gio
usr/lib/x86_64-linux-gnu/gtk-*
usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2
usr/lib/x86_64-linux-gnu/libEGL.so.1.1.0
usr/lib/x86_64-linux-gnu/libEGL_mesa.so.0.0.0
usr/lib/x86_64-linux-gnu/libFLAC.so.12.0.0
usr/lib/x86_64-linux-gnu/libGL.so.1.7.0
usr/lib/x86_64-linux-gnu/libGLESv2.so.2.1.0
usr/lib/x86_64-linux-gnu/libGLX.so.0.0.0
usr/lib/x86_64-linux-gnu/libGLX_mesa.so.0.0.0
usr/lib/x86_64-linux-gnu/libGLdispatch.so.0.0.0
usr/lib/x86_64-linux-gnu/libICE.so.6.3.0
usr/lib/x86_64-linux-gnu/libLLVM-15.so.1
usr/lib/x86_64-linux-gnu/libLerc.so.4
usr/lib/x86_64-linux-gnu/libSM.so.6.0.1
usr/lib/x86_64-linux-gnu/libX11-xcb.so.1.0.0
usr/lib/x86_64-linux-gnu/libX11.so.6.4.0
usr/lib/x86_64-linux-gnu/libXau.so.6.0.0
usr/lib/x86_64-linux-gnu/libXaw7.so.7.0.0
usr/lib/x86_64-linux-gnu/libXcomposite.so.1.0.0
usr/lib/x86_64-linux-gnu/libXcursor.so.1.0.2
usr/lib/x86_64-linux-gnu/libXdamage.so.1.1.0
usr/lib/x86_64-linux-gnu/libXdmcp.so.6.0.0
usr/lib/x86_64-linux-gnu/libXext.so.6.4.0
usr/lib/x86_64-linux-gnu/libXfixes.so.3.1.0
usr/lib/x86_64-linux-gnu/libXfont2.so.2.0.0
usr/lib/x86_64-linux-gnu/libXft.so.2.3.6
usr/lib/x86_64-linux-gnu/libXi.so.6.1.0
usr/lib/x86_64-linux-gnu/libXinerama.so.1.0.0
usr/lib/x86_64-linux-gnu/libXmu.so.6.2.0
usr/lib/x86_64-linux-gnu/libXmuu.so.1.0.0
usr/lib/x86_64-linux-gnu/libXpm.so.4.11.0
usr/lib/x86_64-linux-gnu/libXrandr.so.2.2.0
usr/lib/x86_64-linux-gnu/libXrender.so.1.3.0
usr/lib/x86_64-linux-gnu/libXss.so.1.0.0
usr/lib/x86_64-linux-gnu/libXt.so.6.0.0
usr/lib/x86_64-linux-gnu/libXtst.so.6.1.0
usr/lib/x86_64-linux-gnu/libXxf86vm.so.1.0.0
usr/lib/x86_64-linux-gnu/libacl.so.1.1.2301
usr/lib/x86_64-linux-gnu/libapparmor.so.1.8.4
usr/lib/x86_64-linux-gnu/libasound.so.2.0.0
usr/lib/x86_64-linux-gnu/libasyncns.so.0.3.1
usr/lib/x86_64-linux-gnu/libatk-1.0.so.0.24609.1
usr/lib/x86_64-linux-gnu/libatk-bridge-2.0.so.0.0.0
usr/lib/x86_64-linux-gnu/libatspi.so.0.0.1
usr/lib/x86_64-linux-gnu/libaudit.so.1.0.0
usr/lib/x86_64-linux-gnu/libavahi-client.so.3.2.9
usr/lib/x86_64-linux-gnu/libavahi-common.so.3.5.4
usr/lib/x86_64-linux-gnu/libblkid.so.1.1.0
usr/lib/x86_64-linux-gnu/libbrotlicommon.so.1.0.9
usr/lib/x86_64-linux-gnu/libbrotlidec.so.1.0.9
usr/lib/x86_64-linux-gnu/libbsd.so.0.11.7
usr/lib/x86_64-linux-gnu/libbz2.so.1.0.4
usr/lib/x86_64-linux-gnu/libc.so.6
usr/lib/x86_64-linux-gnu/libcairo-gobject.so.2.11600.0
usr/lib/x86_64-linux-gnu/libcairo-script-interpreter.so.2.11600.0
usr/lib/x86_64-linux-gnu/libcairo.so.2.11600.0
usr/lib/x86_64-linux-gnu/libcanberra-gtk3.so.0.1.9
usr/lib/x86_64-linux-gnu/libcanberra.so.0.2.5
usr/lib/x86_64-linux-gnu/libcap-ng.so.0.0.0
usr/lib/x86_64-linux-gnu/libcap.so.2.66
usr/lib/x86_64-linux-gnu/libcloudproviders.so.0.3.1
usr/lib/x86_64-linux-gnu/libcolord.so.2.0.5
usr/lib/x86_64-linux-gnu/libcom_err.so.2.1
usr/lib/x86_64-linux-gnu/libcrypto.so.3
usr/lib/x86_64-linux-gnu/libcups.so.2
usr/lib/x86_64-linux-gnu/libdatrie.so.1.4.0
usr/lib/x86_64-linux-gnu/libdbus-1.so.3.32.4
usr/lib/x86_64-linux-gnu/libdbus-glib-1.so.2.3.5
usr/lib/x86_64-linux-gnu/libdeflate.so.0
usr/lib/x86_64-linux-gnu/libdl.so.2
usr/lib/x86_64-linux-gnu/libdrm.so.2.4.0
usr/lib/x86_64-linux-gnu/libdrm_amdgpu.so.1.0.0
usr/lib/x86_64-linux-gnu/libdrm_intel.so.1.0.0
usr/lib/x86_64-linux-gnu/libdrm_nouveau.so.2.0.0
usr/lib/x86_64-linux-gnu/libdrm_radeon.so.1.0.1
usr/lib/x86_64-linux-gnu/libedit.so.2.0.70
usr/lib/x86_64-linux-gnu/libelf-0.188.so
usr/lib/x86_64-linux-gnu/libepoxy.so.0.0.0
usr/lib/x86_64-linux-gnu/libevdev.so.2.3.0
usr/lib/x86_64-linux-gnu/libexpat.so.1.8.10
usr/lib/x86_64-linux-gnu/libfcitx-gclient.so.0.2
usr/lib/x86_64-linux-gnu/libfcitx-utils.so.0.1
usr/lib/x86_64-linux-gnu/libffi.so.8.1.2
usr/lib/x86_64-linux-gnu/libfontconfig.so.1.12.0
usr/lib/x86_64-linux-gnu/libfontenc.so.1.0.0
usr/lib/x86_64-linux-gnu/libfreeblpriv3.so
usr/lib/x86_64-linux-gnu/libfreetype.so.6.18.3
usr/lib/x86_64-linux-gnu/libfribidi.so.0.4.0
usr/lib/x86_64-linux-gnu/libgailutil.so.18.0.1
usr/lib/x86_64-linux-gnu/libgbm.so.1.0.0
usr/lib/x86_64-linux-gnu/libgcc_s.so.1
usr/lib/x86_64-linux-gnu/libgcroots.so.0.1.0
usr/lib/x86_64-linux-gnu/libgcrypt.so.20.4.1
usr/lib/x86_64-linux-gnu/libgdk-3.so.0.2406.32
usr/lib/x86_64-linux-gnu/libgdk-x11-2.0.so.0.2400.33
usr/lib/x86_64-linux-gnu/libgdk_pixbuf-2.0.so.0.4200.10
usr/lib/x86_64-linux-gnu/libgio-2.0.so.0.7400.6
usr/lib/x86_64-linux-gnu/libglapi.so.0.0.0
usr/lib/x86_64-linux-gnu/libglib-2.0.so.0.7400.6
usr/lib/x86_64-linux-gnu/libgmodule-2.0.so.0.7400.6
usr/lib/x86_64-linux-gnu/libgmp.so.10.4.1
usr/lib/x86_64-linux-gnu/libgnutls.so.30.34.3
usr/lib/x86_64-linux-gnu/libgobject-2.0.so.0.7400.6
usr/lib/x86_64-linux-gnu/libgomp.so.1.0.0
usr/lib/x86_64-linux-gnu/libgpg-error.so.0.33.1
usr/lib/x86_64-linux-gnu/libgraphene-1.0.so.0.1000.8
usr/lib/x86_64-linux-gnu/libgraphite2.so.3.2.1
usr/lib/x86_64-linux-gnu/libgssapi_krb5.so.2.2
usr/lib/x86_64-linux-gnu/libgthread-2.0.so.0.7400.6
usr/lib/x86_64-linux-gnu/libgtk-3.so.0.2406.32
usr/lib/x86_64-linux-gnu/libgtk-4.so.1.800.3
usr/lib/x86_64-linux-gnu/libgtk-x11-2.0.so.0.2400.33
usr/lib/x86_64-linux-gnu/libgudev-1.0.so.0.3.0
usr/lib/x86_64-linux-gnu/libharfbuzz.so.0.60000.0
usr/lib/x86_64-linux-gnu/libhogweed.so.6.6
usr/lib/x86_64-linux-gnu/libibus-1.0.so.5.0.527
usr/lib/x86_64-linux-gnu/libicudata.so.72.1
usr/lib/x86_64-linux-gnu/libicuuc.so.72.1
usr/lib/x86_64-linux-gnu/libidn2.so.0.3.8
usr/lib/x86_64-linux-gnu/libinput.so.10.13.0
usr/lib/x86_64-linux-gnu/libjbig.so.0
usr/lib/x86_64-linux-gnu/libjpeg.so.62.3.0
usr/lib/x86_64-linux-gnu/libk5crypto.so.3.1
usr/lib/x86_64-linux-gnu/libkeyutils.so.1.10
usr/lib/x86_64-linux-gnu/libkmod.so.2.4.0
usr/lib/x86_64-linux-gnu/libkrb5.so.3.3
usr/lib/x86_64-linux-gnu/libkrb5support.so.0.1
usr/lib/x86_64-linux-gnu/liblcms2.so.2.0.14
usr/lib/x86_64-linux-gnu/libltdl.so.7.3.2
usr/lib/x86_64-linux-gnu/liblz4.so.1.9.4
usr/lib/x86_64-linux-gnu/liblzma.so.5.4.1
usr/lib/x86_64-linux-gnu/liblzo2.so.2.0.0
usr/lib/x86_64-linux-gnu/libm.so.6
usr/lib/x86_64-linux-gnu/libmd.so.0.0.5
usr/lib/x86_64-linux-gnu/libmount.so.1.1.0
usr/lib/x86_64-linux-gnu/libmp3lame.so.0.0.0
usr/lib/x86_64-linux-gnu/libmpg123.so.0.47.0
usr/lib/x86_64-linux-gnu/libmtdev.so.1.0.0
usr/lib/x86_64-linux-gnu/libnettle.so.8.6
usr/lib/x86_64-linux-gnu/libnotify.so.4.0.0
usr/lib/x86_64-linux-gnu/libnsl.so.1
usr/lib/x86_64-linux-gnu/libnsl.so.2.0.1
usr/lib/x86_64-linux-gnu/libnspr4.so
usr/lib/x86_64-linux-gnu/libnss3.so
usr/lib/x86_64-linux-gnu/libnss_compat.so.2
usr/lib/x86_64-linux-gnu/libnss_dns.so.2
usr/lib/x86_64-linux-gnu/libnss_files.so.2
usr/lib/x86_64-linux-gnu/libnssckbi.so
usr/lib/x86_64-linux-gnu/libnssutil3.so
usr/lib/x86_64-linux-gnu/libogg.so.0.8.5
usr/lib/x86_64-linux-gnu/libopus.so.0.8.0
usr/lib/x86_64-linux-gnu/liborc-0.4.so.0.33.0
usr/lib/x86_64-linux-gnu/libp11-kit.so.0.3.0
usr/lib/x86_64-linux-gnu/libpango-1.0.so.0.5000.12
usr/lib/x86_64-linux-gnu/libpangocairo-1.0.so.0.5000.12
usr/lib/x86_64-linux-gnu/libpangoft2-1.0.so.0.5000.12
usr/lib/x86_64-linux-gnu/libpangoxft-1.0.so.0.5000.12
usr/lib/x86_64-linux-gnu/libpciaccess.so.0.11.1
usr/lib/x86_64-linux-gnu/libpcre2-8.so.0.11.2
usr/lib/x86_64-linux-gnu/libpixman-1.so.0.42.2
usr/lib/x86_64-linux-gnu/libplc4.so
usr/lib/x86_64-linux-gnu/libplds4.so
usr/lib/x86_64-linux-gnu/libpng16.so.16.39.0
usr/lib/x86_64-linux-gnu/libproxy.so.1.0.0
usr/lib/x86_64-linux-gnu/libpthread.so.0
usr/lib/x86_64-linux-gnu/libpulse.so.0.24.2
usr/lib/x86_64-linux-gnu/libresolv.so.2
usr/lib/x86_64-linux-gnu/librsvg-2.so.2.48.0
usr/lib/x86_64-linux-gnu/librt.so.1
usr/lib/x86_64-linux-gnu/libselinux.so.1
usr/lib/x86_64-linux-gnu/libsensors.so.5.0.0
usr/lib/x86_64-linux-gnu/libsmime3.so
usr/lib/x86_64-linux-gnu/libsndfile.so.1.0.35
usr/lib/x86_64-linux-gnu/libsoftokn3.so
usr/lib/x86_64-linux-gnu/libsoxr.so.0.1.2
usr/lib/x86_64-linux-gnu/libspeexdsp.so.1.5.2
usr/lib/x86_64-linux-gnu/libsqlite3.so.0.8.6
usr/lib/x86_64-linux-gnu/libssl3.so
usr/lib/x86_64-linux-gnu/libstdc++.so.6.0.30
usr/lib/x86_64-linux-gnu/libsystemd.so.0.35.0
usr/lib/x86_64-linux-gnu/libtasn1.so.6.6.3
usr/lib/x86_64-linux-gnu/libtdb.so.1.4.8
usr/lib/x86_64-linux-gnu/libthai.so.0.3.1
usr/lib/x86_64-linux-gnu/libtiff.so.6.0.0
usr/lib/x86_64-linux-gnu/libtinfo.so.6.4
usr/lib/x86_64-linux-gnu/libtirpc.so.3.0.0
usr/lib/x86_64-linux-gnu/libudev.so.1.7.5
usr/lib/x86_64-linux-gnu/libuim-scm.so.0.1.0
usr/lib/x86_64-linux-gnu/libuim.so.8.0.0
usr/lib/x86_64-linux-gnu/libunistring.so.2.2.0
usr/lib/x86_64-linux-gnu/libunwind.so.8.0.1
usr/lib/x86_64-linux-gnu/libusb-1.0.so.0.3.0
usr/lib/x86_64-linux-gnu/libutempter.so.1.2.1
usr/lib/x86_64-linux-gnu/libuuid.so.1.3.0
usr/lib/x86_64-linux-gnu/libvorbis.so.0.4.9
usr/lib/x86_64-linux-gnu/libvorbisenc.so.2.0.12
usr/lib/x86_64-linux-gnu/libvorbisfile.so.3.3.8
usr/lib/x86_64-linux-gnu/libwacom.so.9.0.0
usr/lib/x86_64-linux-gnu/libwayland-client.so.0.21.0
usr/lib/x86_64-linux-gnu/libwayland-cursor.so.0.21.0
usr/lib/x86_64-linux-gnu/libwayland-egl.so.1.21.0
usr/lib/x86_64-linux-gnu/libwayland-server.so.0.21.0
usr/lib/x86_64-linux-gnu/libwebp.so.7.1.5
usr/lib/x86_64-linux-gnu/libwrap.so.0.7.6
usr/lib/x86_64-linux-gnu/libxatracker.so.2.5.0
usr/lib/x86_64-linux-gnu/libxcb-dri2.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-dri3.so.0.1.0
usr/lib/x86_64-linux-gnu/libxcb-glx.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-present.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-randr.so.0.1.0
usr/lib/x86_64-linux-gnu/libxcb-render.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-shape.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-shm.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb-sync.so.1.0.0
usr/lib/x86_64-linux-gnu/libxcb-xfixes.so.0.0.0
usr/lib/x86_64-linux-gnu/libxcb.so.1.1.0
usr/lib/x86_64-linux-gnu/libxcvt.so.0.1.2
usr/lib/x86_64-linux-gnu/libxkbcommon.so.0.0.0
usr/lib/x86_64-linux-gnu/libxkbfile.so.1.0.2
usr/lib/x86_64-linux-gnu/libxml2.so.2.9.14
usr/lib/x86_64-linux-gnu/libxshmfence.so.1.0.0
usr/lib/x86_64-linux-gnu/libxslt.so.1.1.35
usr/lib/x86_64-linux-gnu/libz.so.1.2.13
usr/lib/x86_64-linux-gnu/libz3.so.4
usr/lib/x86_64-linux-gnu/libzstd.so.1.5.4
usr/lib/x86_64-linux-gnu/pulseaudio
usr/lib/xorg
usr/lib64
usr/share/X11
usr/share/ca-certificates
usr/share/dbus-1
usr/share/fontconfig
usr/share/fonts/X11/misc
usr/share/fonts/truetype/dejavu
usr/share/glib-2.0/schemas
usr/share/glvnd
usr/share/icons/Adwaita
usr/share/icons/hicolor
usr/share/libinput
usr/share/mime
usr/share/terminfo
usr/share/themes/Default
usr/share/vulkan/icd.d
usr/share/zoneinfo/Etc/UTC
SELECTION
unsquashfs -processors 4 -no-progress -no-xattrs -d src -extract-file selection system.sq
rm -f system.sq
echo '[3/5] Сборка минимальной файловой системы'
d=usr/lib/x86_64-linux-gnu
mkdir -p root/{dev,proc,sys,tmp,run,root,mods,opt,home/ipmi/{Downloads,.config,.ff},usr/{local/bin,sbin},var/{lib/dbus,lib/xkb,tmp,log,cache,run}} root/"$d"
mv src/etc root/
mv src/usr/{bin,share,lib64} root/usr/
mkdir -p root/usr/share/applications
mv src/usr/lib/{udev,systemd,xorg,locale,terminfo} root/usr/lib/
mv src/"$d"/{dri,gconv,gdk-pixbuf-2.0,gio,gtk-2.0,gtk-3.0,gtk-4.0,pulseaudio} root/"$d"/
while read -r dest source; do
    install -m 0644 "src/$d/$source" "root/$d/$dest"
done <<'LIBS'
ld-linux-x86-64.so.2 ld-linux-x86-64.so.2
libEGL_mesa.so.0 libEGL_mesa.so.0.0.0
libFLAC.so.12 libFLAC.so.12.0.0
libGL.so.1 libGL.so.1.7.0
libGLX.so.0 libGLX.so.0.0.0
libGLX_mesa.so.0 libGLX_mesa.so.0.0.0
libGLdispatch.so.0 libGLdispatch.so.0.0.0
libICE.so.6 libICE.so.6.3.0
libLLVM-15.so.1 libLLVM-15.so.1
libLerc.so.4 libLerc.so.4
libSM.so.6 libSM.so.6.0.1
libX11-xcb.so.1 libX11-xcb.so.1.0.0
libX11.so.6 libX11.so.6.4.0
libXau.so.6 libXau.so.6.0.0
libXaw.so.7 libXaw7.so.7.0.0
libXcomposite.so.1 libXcomposite.so.1.0.0
libXcursor.so.1 libXcursor.so.1.0.2
libXdamage.so.1 libXdamage.so.1.1.0
libXdmcp.so.6 libXdmcp.so.6.0.0
libXext.so.6 libXext.so.6.4.0
libXfixes.so.3 libXfixes.so.3.1.0
libXfont2.so.2 libXfont2.so.2.0.0
libXft.so.2 libXft.so.2.3.6
libXi.so.6 libXi.so.6.1.0
libXinerama.so.1 libXinerama.so.1.0.0
libXmu.so.6 libXmu.so.6.2.0
libXmuu.so.1 libXmuu.so.1.0.0
libXpm.so.4 libXpm.so.4.11.0
libXrandr.so.2 libXrandr.so.2.2.0
libXrender.so.1 libXrender.so.1.3.0
libXss.so.1 libXss.so.1.0.0
libXt.so.6 libXt.so.6.0.0
libXtst.so.6 libXtst.so.6.1.0
libXxf86vm.so.1 libXxf86vm.so.1.0.0
libacl.so.1 libacl.so.1.1.2301
libapparmor.so.1 libapparmor.so.1.8.4
libasound.so.2 libasound.so.2.0.0
libasyncns.so.0 libasyncns.so.0.3.1
libatk-1.0.so.0 libatk-1.0.so.0.24609.1
libatk-bridge-2.0.so.0 libatk-bridge-2.0.so.0.0.0
libatspi.so.0 libatspi.so.0.0.1
libaudit.so.1 libaudit.so.1.0.0
libavahi-client.so.3 libavahi-client.so.3.2.9
libavahi-common.so.3 libavahi-common.so.3.5.4
libblkid.so.1 libblkid.so.1.1.0
libbrotlicommon.so.1 libbrotlicommon.so.1.0.9
libbrotlidec.so.1 libbrotlidec.so.1.0.9
libbsd.so.0 libbsd.so.0.11.7
libbz2.so.1.0 libbz2.so.1.0.4
libc.so.6 libc.so.6
libcairo-gobject.so.2 libcairo-gobject.so.2.11600.0
libcairo-script-interpreter.so.2 libcairo-script-interpreter.so.2.11600.0
libcairo.so.2 libcairo.so.2.11600.0
libcanberra-gtk3.so.0 libcanberra-gtk3.so.0.1.9
libcanberra.so.0 libcanberra.so.0.2.5
libcap-ng.so.0 libcap-ng.so.0.0.0
libcap.so.2 libcap.so.2.66
libcloudproviders.so.0 libcloudproviders.so.0.3.1
libcolord.so.2 libcolord.so.2.0.5
libcom_err.so.2 libcom_err.so.2.1
libcrypto.so.3 libcrypto.so.3
libcups.so.2 libcups.so.2
libdatrie.so.1 libdatrie.so.1.4.0
libdbus-1.so.3 libdbus-1.so.3.32.4
libdbus-glib-1.so.2 libdbus-glib-1.so.2.3.5
libdeflate.so.0 libdeflate.so.0
libdl.so.2 libdl.so.2
libdrm.so.2 libdrm.so.2.4.0
libdrm_amdgpu.so.1 libdrm_amdgpu.so.1.0.0
libdrm_intel.so.1 libdrm_intel.so.1.0.0
libdrm_nouveau.so.2 libdrm_nouveau.so.2.0.0
libdrm_radeon.so.1 libdrm_radeon.so.1.0.1
libedit.so.2 libedit.so.2.0.70
libelf.so.1 libelf-0.188.so
libepoxy.so.0 libepoxy.so.0.0.0
libevdev.so.2 libevdev.so.2.3.0
libexpat.so.1 libexpat.so.1.8.10
libfcitx-gclient.so.1 libfcitx-gclient.so.0.2
libfcitx-utils.so.0 libfcitx-utils.so.0.1
libffi.so.8 libffi.so.8.1.2
libfontconfig.so.1 libfontconfig.so.1.12.0
libfontenc.so.1 libfontenc.so.1.0.0
libfreeblpriv3.so libfreeblpriv3.so
libfreetype.so.6 libfreetype.so.6.18.3
libfribidi.so.0 libfribidi.so.0.4.0
libgailutil.so.18 libgailutil.so.18.0.1
libgbm.so.1 libgbm.so.1.0.0
libgcc_s.so.1 libgcc_s.so.1
libgcroots.so.0 libgcroots.so.0.1.0
libgcrypt.so.20 libgcrypt.so.20.4.1
libgdk-3.so.0 libgdk-3.so.0.2406.32
libgdk-x11-2.0.so.0 libgdk-x11-2.0.so.0.2400.33
libgdk_pixbuf-2.0.so.0 libgdk_pixbuf-2.0.so.0.4200.10
libgio-2.0.so.0 libgio-2.0.so.0.7400.6
libglapi.so.0 libglapi.so.0.0.0
libglib-2.0.so.0 libglib-2.0.so.0.7400.6
libgmodule-2.0.so.0 libgmodule-2.0.so.0.7400.6
libgmp.so.10 libgmp.so.10.4.1
libgnutls.so.30 libgnutls.so.30.34.3
libgobject-2.0.so.0 libgobject-2.0.so.0.7400.6
libgomp.so.1 libgomp.so.1.0.0
libgpg-error.so.0 libgpg-error.so.0.33.1
libgraphene-1.0.so.0 libgraphene-1.0.so.0.1000.8
libgraphite2.so.3 libgraphite2.so.3.2.1
libgssapi_krb5.so.2 libgssapi_krb5.so.2.2
libgthread-2.0.so.0 libgthread-2.0.so.0.7400.6
libgtk-3.so.0 libgtk-3.so.0.2406.32
libgtk-4.so.1 libgtk-4.so.1.800.3
libgtk-x11-2.0.so.0 libgtk-x11-2.0.so.0.2400.33
libgudev-1.0.so.0 libgudev-1.0.so.0.3.0
libharfbuzz.so.0 libharfbuzz.so.0.60000.0
libhogweed.so.6 libhogweed.so.6.6
libibus-1.0.so.5 libibus-1.0.so.5.0.527
libicudata.so.72 libicudata.so.72.1
libicuuc.so.72 libicuuc.so.72.1
libidn2.so.0 libidn2.so.0.3.8
libinput.so.10 libinput.so.10.13.0
libjbig.so.0 libjbig.so.0
libjpeg.so.62 libjpeg.so.62.3.0
libk5crypto.so.3 libk5crypto.so.3.1
libkeyutils.so.1 libkeyutils.so.1.10
libkmod.so.2 libkmod.so.2.4.0
libkrb5.so.3 libkrb5.so.3.3
libkrb5support.so.0 libkrb5support.so.0.1
liblcms2.so.2 liblcms2.so.2.0.14
libltdl.so.7 libltdl.so.7.3.2
liblz4.so.1 liblz4.so.1.9.4
liblzma.so.5 liblzma.so.5.4.1
liblzo2.so.2 liblzo2.so.2.0.0
libm.so.6 libm.so.6
libmd.so.0 libmd.so.0.0.5
libmount.so.1 libmount.so.1.1.0
libmp3lame.so.0 libmp3lame.so.0.0.0
libmpg123.so.0 libmpg123.so.0.47.0
libmtdev.so.1 libmtdev.so.1.0.0
libnettle.so.8 libnettle.so.8.6
libnotify.so.4 libnotify.so.4.0.0
libnsl.so.1 libnsl.so.1
libnsl.so.2 libnsl.so.2.0.1
libnspr4.so libnspr4.so
libnss3.so libnss3.so
libnss_compat.so.2 libnss_compat.so.2
libnss_dns.so.2 libnss_dns.so.2
libnss_files.so.2 libnss_files.so.2
libnssckbi.so libnssckbi.so
libnssutil3.so libnssutil3.so
libogg.so.0 libogg.so.0.8.5
libopus.so.0 libopus.so.0.8.0
liborc-0.4.so.0 liborc-0.4.so.0.33.0
libp11-kit.so.0 libp11-kit.so.0.3.0
libpango-1.0.so.0 libpango-1.0.so.0.5000.12
libpangocairo-1.0.so.0 libpangocairo-1.0.so.0.5000.12
libpangoft2-1.0.so.0 libpangoft2-1.0.so.0.5000.12
libpangoxft-1.0.so.0 libpangoxft-1.0.so.0.5000.12
libpciaccess.so.0 libpciaccess.so.0.11.1
libpcre2-8.so.0 libpcre2-8.so.0.11.2
libpixman-1.so.0 libpixman-1.so.0.42.2
libplc4.so libplc4.so
libplds4.so libplds4.so
libpng16.so.16 libpng16.so.16.39.0
libproxy.so.1 libproxy.so.1.0.0
libpthread.so.0 libpthread.so.0
libpulse.so.0 libpulse.so.0.24.2
libresolv.so.2 libresolv.so.2
librsvg-2.so.2 librsvg-2.so.2.48.0
librt.so.1 librt.so.1
libselinux.so.1 libselinux.so.1
libsensors.so.5 libsensors.so.5.0.0
libsmime3.so libsmime3.so
libsndfile.so.1 libsndfile.so.1.0.35
libsoftokn3.so libsoftokn3.so
libsoxr.so.0 libsoxr.so.0.1.2
libspeexdsp.so.1 libspeexdsp.so.1.5.2
libsqlite3.so.0 libsqlite3.so.0.8.6
libssl3.so libssl3.so
libstdc++.so.6 libstdc++.so.6.0.30
libsystemd.so.0 libsystemd.so.0.35.0
libtasn1.so.6 libtasn1.so.6.6.3
libtdb.so.1 libtdb.so.1.4.8
libthai.so.0 libthai.so.0.3.1
libtiff.so.6 libtiff.so.6.0.0
libtinfo.so.6 libtinfo.so.6.4
libtirpc.so.3 libtirpc.so.3.0.0
libudev.so.1 libudev.so.1.7.5
libuim-scm.so.0 libuim-scm.so.0.1.0
libuim.so.8 libuim.so.8.0.0
libunistring.so.2 libunistring.so.2.2.0
libunwind.so.8 libunwind.so.8.0.1
libusb-1.0.so.0 libusb-1.0.so.0.3.0
libutempter.so.0 libutempter.so.1.2.1
libuuid.so.1 libuuid.so.1.3.0
libvorbis.so.0 libvorbis.so.0.4.9
libvorbisenc.so.2 libvorbisenc.so.2.0.12
libvorbisfile.so.3 libvorbisfile.so.3.3.8
libwacom.so.9 libwacom.so.9.0.0
libwayland-client.so.0 libwayland-client.so.0.21.0
libwayland-cursor.so.0 libwayland-cursor.so.0.21.0
libwayland-egl.so.1 libwayland-egl.so.1.21.0
libwayland-server.so.0 libwayland-server.so.0.21.0
libwebp.so.7 libwebp.so.7.1.5
libwrap.so.0 libwrap.so.0.7.6
libxatracker.so.2 libxatracker.so.2.5.0
libxcb-dri2.so.0 libxcb-dri2.so.0.0.0
libxcb-dri3.so.0 libxcb-dri3.so.0.1.0
libxcb-glx.so.0 libxcb-glx.so.0.0.0
libxcb-present.so.0 libxcb-present.so.0.0.0
libxcb-randr.so.0 libxcb-randr.so.0.1.0
libxcb-render.so.0 libxcb-render.so.0.0.0
libxcb-shape.so.0 libxcb-shape.so.0.0.0
libxcb-shm.so.0 libxcb-shm.so.0.0.0
libxcb-sync.so.1 libxcb-sync.so.1.0.0
libxcb-xfixes.so.0 libxcb-xfixes.so.0.0.0
libxcb.so.1 libxcb.so.1.1.0
libxcvt.so.0 libxcvt.so.0.1.2
libxkbcommon.so.0 libxkbcommon.so.0.0.0
libxkbfile.so.1 libxkbfile.so.1.0.2
libxml2.so.2 libxml2.so.2.9.14
libxshmfence.so.1 libxshmfence.so.1.0.0
libxslt.so.1 libxslt.so.1.1.35
libz.so.1 libz.so.1.2.13
libz3.so.4 libz3.so.4
libzstd.so.1 libzstd.so.1.5.4
libEGL.so.1 libEGL.so.1.1.0
libGLESv2.so.2 libGLESv2.so.2.1.0
LIBS
chmod 0755 root/"$d"/ld-linux-x86-64.so.2
while read -r name path; do
    cp "src/usr/lib/modules/$kernel/$path" "root/mods/$name"
done <<'MODULES'
001-serio_raw.ko kernel/drivers/input/serio/serio_raw.ko
002-psmouse.ko kernel/drivers/input/mouse/psmouse.ko
003-evdev.ko kernel/drivers/input/evdev.ko
004-hid.ko kernel/drivers/hid/hid.ko
005-hid-generic.ko kernel/drivers/hid/hid-generic.ko
006-hid-multitouch.ko kernel/drivers/hid/hid-multitouch.ko
007-usb-common.ko kernel/drivers/usb/common/usb-common.ko
008-usbcore.ko kernel/drivers/usb/core/usbcore.ko
009-uhci-hcd.ko kernel/drivers/usb/host/uhci-hcd.ko
010-ehci-hcd.ko kernel/drivers/usb/host/ehci-hcd.ko
011-ehci-pci.ko kernel/drivers/usb/host/ehci-pci.ko
012-xhci-hcd.ko kernel/drivers/usb/host/xhci-hcd.ko
013-xhci-pci.ko kernel/drivers/usb/host/xhci-pci.ko
014-ohci-hcd.ko kernel/drivers/usb/host/ohci-hcd.ko
015-ohci-pci.ko kernel/drivers/usb/host/ohci-pci.ko
016-usbhid.ko kernel/drivers/hid/usbhid/usbhid.ko
017-e1000.ko kernel/drivers/net/ethernet/intel/e1000/e1000.ko
018-e1000e.ko kernel/drivers/net/ethernet/intel/e1000e/e1000e.ko
019-vmxnet3.ko kernel/drivers/net/vmxnet3/vmxnet3.ko
020-virtio_pci_legacy_dev.ko kernel/drivers/virtio/virtio_pci_legacy_dev.ko
021-virtio_pci_modern_dev.ko kernel/drivers/virtio/virtio_pci_modern_dev.ko
022-virtio_ring.ko kernel/drivers/virtio/virtio_ring.ko
023-virtio.ko kernel/drivers/virtio/virtio.ko
024-virtio_pci.ko kernel/drivers/virtio/virtio_pci.ko
025-failover.ko kernel/net/core/failover.ko
026-net_failover.ko kernel/drivers/net/net_failover.ko
027-virtio_net.ko kernel/drivers/net/virtio_net.ko
028-vmw_vmci.ko kernel/drivers/misc/vmw_vmci/vmw_vmci.ko
029-drm.ko kernel/drivers/gpu/drm/drm.ko
030-ttm.ko kernel/drivers/gpu/drm/ttm/ttm.ko
031-drm_ttm_helper.ko kernel/drivers/gpu/drm/drm_ttm_helper.ko
032-drm_kms_helper.ko kernel/drivers/gpu/drm/drm_kms_helper.ko
033-drm_vram_helper.ko kernel/drivers/gpu/drm/drm_vram_helper.ko
034-bochs.ko kernel/drivers/gpu/drm/tiny/bochs.ko
035-vmwgfx.ko kernel/drivers/gpu/drm/vmwgfx/vmwgfx.ko
036-vsock.ko kernel/net/vmw_vsock/vsock.ko
037-vmw_vsock_vmci_transport.ko kernel/net/vmw_vsock/vmw_vsock_vmci_transport.ko
MODULES
cp packages/usr/bin/{busybox,jwm,yad} root/usr/bin/
tar -xzf "$jre" -C root/opt
tar -xjf "$cache/$ff" -C root/opt
(
    cd root
    ln -s usr/bin bin
    ln -s usr/lib lib
    ln -s usr/lib64 lib64
    ln -s usr/sbin sbin
    ln -s dash usr/bin/sh
    rm -f etc/ld.so.cache etc/localtime etc/resolv.conf
    : >etc/resolv.conf
    ln -s /usr/share/zoneinfo/Etc/UTC etc/localtime
    echo 'ipmi:x:1000:1000:IPMI:/home/ipmi:/bin/bash' >>etc/passwd
    echo 'ipmi:x:1000:' >>etc/group
    printf '127.0.0.1 localhost ipmi\n::1 localhost\n' >etc/hosts
    sed -i 's/^hosts:.*/hosts: files dns/' etc/nsswitch.conf
)
# VMware system service and guest-info, power, time and KMS/X11 display plugins.
plugins=$d/open-vm-tools/plugins
mkdir -p root/"$plugins"/{common,vmsvc,vmusr} root/etc/vmware-tools root/usr/share/doc
cp -a packages/usr/bin/{vmtoolsd,vmware-checkvm,vmware-toolbox-cmd} root/usr/bin/
cp -a packages/etc/vmware-tools/{tools.conf,*-default,statechange.subr} root/etc/vmware-tools/
cp -a packages/"$d"/{libvmtools,libguestlib,libhgfs}.so.* root/"$d"/
cp -a packages/"$plugins"/vmsvc/{libpowerOps,libguestInfo,libtimeSync,libresolutionKMS}.so root/"$plugins"/vmsvc/
cp -a packages/"$plugins"/vmusr/libresolutionSet.so root/"$plugins"/vmusr/
cp -a packages/usr/share/doc/open-vm-tools-desktop root/usr/share/doc/
[[ -x root/usr/bin/xrandr ]] || die 'Missing xrandr'
for lib in libdrm.so.2 libudev.so.1 libXrandr.so.2 libXinerama.so.1 libXext.so.6; do
    [[ -s root/$d/$lib ]] || die "Missing $lib"
done
cp -a packages/usr/share/doc/open-vm-tools root/usr/share/doc/
cp root/usr/bin/setpriv root/usr/local/bin/droppriv
# Boot and session files. No Java exception sites are provisioned.
mkdir -p root/etc/X11/xorg.conf.d
cat >root/etc/X11/xorg.conf.d/20-ipmi.conf <<'GUEST_FILE'
Section "Device"
 Identifier "Console"
 Driver "modesetting"
 Option "AccelMethod" "none"
EndSection
GUEST_FILE
mkdir -p root/home/ipmi/.config
cat >root/home/ipmi/.config/mimeapps.list <<'GUEST_FILE'
[Default Applications]
application/x-java-jnlp-file=ipmi-java.desktop
GUEST_FILE
mkdir -p root/home/ipmi/.config
cat >root/home/ipmi/.config/user-dirs.dirs <<'GUEST_FILE'
XDG_DOWNLOAD_DIR="$HOME/Downloads"
GUEST_FILE
mkdir -p root/home/ipmi/.ff
cat >root/home/ipmi/.ff/user.js <<'GUEST_FILE'
user_pref("app.update.enabled", false);
user_pref("app.update.auto", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.startup.homepage", "about:blank");
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.newtabpage.enabled", false);
user_pref("browser.download.folderList", 1);
user_pref("browser.helperApps.neverAsk.saveToDisk", "application/x-java-jnlp-file");
user_pref("toolkit.telemetry.enabled", false);
GUEST_FILE
mkdir -p root/home/ipmi
mkdir -p root/usr/share/ipmi
# Original IPMI Mini icons (MIT). SVG sources precede the PNGs rendered with rsvg-convert.
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" stroke="#51dfcd" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none">
# <path d="M6 8H26 M6 16H21 M6 24H26"/><circle cx="26" cy="16" r="1.6" fill="#51dfcd" stroke="none"/>
# </svg>
base64 -d >root/usr/share/ipmi/menu.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAAA0ElE
QVRYhe2WQQrCMBBFf0uoIVhPILhqNzmJB8g99BTirp6jB/Ak2bQrwQtIpaQlNG5rLYglUtB5yyHM
/+QPkwAE8e8EY0WlddQt67VPofAurrmU7VsDSuvIClMA2Pg0AODCap4OTYSeRT5m9ggI4itD2B+4
bVkuOLvtgdAZG2fnJGn6Z9mYuBWmQBdO3gOdMBeldZpL2XJW7YDgADhwVgHA8cnsVJEpODg3rL3c
QC5lq7ROfUVgbJxxVsHBucauTlN7Er/L7I8R/Qdmj4AgiAffoGrKZ6UcRAAAAABJRU5ErkJggg==
ICON
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" stroke="#ffa83e" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none">
# <circle cx="16" cy="16" r="10.9"/><ellipse cx="16" cy="16" rx="4.7" ry="10.9"/><path d="M5.2 16H26.8"/>
# </svg>
base64 -d >root/usr/share/ipmi/web.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAAD6ElE
QVRYhe2WT2hcVRTGf+fN2NKSaN1YTFLSWg3BhYp/kBIzGeJGq2Yi0plME6W06K6WElDQhdOFggii
LrUg6DSZSdEmaYMuRJJJxyKFIhZKtTZRtDG60ToFmWbmHhf3znOSedMktjtz4PHu++537vnuOee9
+2DN/u8mqyFrOtpCyMTwiKE8CGxyM3+CnEYZp+yNycDkLzdUgKajLYRNCtgDhJahl1D9EExKkvm5
6xag2c5eVD4GGhxUABoRiqDvoggqBxDWgRZAGn2eSL8kpo5fa33vmsEzkQOofGKD60U8GQQ22kn2
SWL6ZembfgmPF9x+NoIMArNAI6qjmunc/58EaLazF3jbcT7DW/8AxmzFluAMidyQT47nPgK+sXO6
hQ3le4Ex6yvv6HCkZ1UCNB1tcWn3gOOczz3JuS8KiCQc5X0RtMK3Y/nAPpCgJ38Fb/MzCBOAh5DW
4Y6mlWfANpxN+4Zyv6QwtEfvRrkNUK6WjtX4LBiLKbeTjbRL/GiZheJuKuWQ0GsrEqDDkS3YbgeR
VySWL9ix7nCUC/LcV78v9ZNnp38FfnBZ2AEgA1//hcirjrJXR7qbl8+AaAxb51niuaNV0tqcqG+D
duICn3WjNh+LT2VAfwLCmHJseQHITjcYq64zyjZ3n60rQJlx9zv81QRFZMwRnljqEg5Y5k7LNbN6
5BF/IZQmBBA1i/BqM2rwBNCmRRyjPyICyPalLjUfIs12LaAaJOz6TaQkiambqqHaEmgNcuMsYO2A
HlBbR6MHKZvt/qWcAkB4cxFefRl9y62RX4RjBh1+YWm0oFRfBNrwpFX6pmd8WZmIPVhUPOk/ORPg
h2YibkMyJ/1VvtlIKwoINX5BJZhwo17Vqh4R1/3i3oYgE9f9VYE0hYdqzImfWOpSKyAUHgVKwFay
nQkfV/3O3e+pK+Dfue99rD2SBGkFSmhpbFkBEv/ykj3PAeQNTT98MwDGnHKUu3To0c01sUe6m/3X
zPWLHotuAn3dYYeD/g/qnIYmhT33txFeP6wju0Ik8+eAeUAIXX261mWhgs2RyJ3XkV0himbI7f4y
Ie9QUKRAAZLMz2G8OFAGdqLzJxiN3gJk7W7k+er+sGPZZ50ly3hHA/rbp8DjgAEzIPHJ+RULAJDd
k5+DHgQMKo9RNGcQfnai7ifTNeCTs117gPuAEugl/vbOovRYX16UvpMn6sapN+HvLtv1FKpHgMqv
1hWgAaGIynsgHmr2I6xDKKA+7zKq/ZKcrun8VQkA0OGOJnee7yX421FtJZTDhLxD9dK+agG+kJHu
Zky5BzSG6EOo3Oqm/gBOIzqKMeMr+RteszWr2D/gG5Boby2XuAAAAABJRU5ErkJggg==
ICON
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" stroke="#79caff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none">
# <path d="M7 5H19L25 11V27H7Z M18 5V12H25"/><path d="M13 14L20 18.5L13 23Z" fill="#79caff" stroke="none"/>
# </svg>
base64 -d >root/usr/share/ipmi/jnlp.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAAB8UlE
QVRYhe2XTWsTURSGnzNTJzUIbsTSIkqjqOhOWtsuurDL4kIo+guKoAjuxBShI0gDXQmC/8CNgpvu
+0EX/Ujpyogt2BIpddNNocQmNnNcJIFUM07m3mBc9IWBy9zz8dxz597DwInaLAmb8HPqHRa4ECfY
123yHx5I2RrAz6lXPGAT4VKcYMCWK4y+6peNZh2cRi8LRc4ZJAdIlZW5F1m9ZgVwzCBgSIXLYY8T
MFRnvg90x4HoiDL46fFt+pbshs0/W9dD96gyVuGeKO+AnrKykF7WkcygfP7rApuhbFaByybKHWAX
6MJhNr2sN/4ZAEBmQGJBtBTgVImLz7OaUocjEcZRDqoQM/ffq9vIJ/IbiKPAYUm0MlaoP+Sp3it0
UanKMVlXIJlgDyVv6m8N4N+UUuIMV5s4og1ltAXpVZ0pBzyaHpSdGgSw9btd/RENk2kF7roOnyZW
9amvalVFG+ezCq+LWebTa3q9HQA1DROwPrGivp9Trx0AAKdVmCwWeNsugB+ivEwkeRzXsRUX0SIO
D6f65IuJsw3AvsCk188bXyQwDWIK8FEcnkz1yXfTxFYAmdsyZpu4ppa347iKrEC1xXaaBHdLnA8i
lhgJUN9i4yoqOYRsgW2L/UNKPplgr9FUS39MwtSZZKfaMU/0/+kXam+ts2KTp/wAAAAASUVORK5C
YII=
ICON
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" stroke="#ffd267" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none">
# <path d="M6 9H9 M15 9H26 M6 16H18 M24 16H26 M6 23H11 M17 23H26"/><circle cx="12" cy="9" r="2.6"/><circle cx="21" cy="16" r="2.6"/><circle cx="14" cy="23" r="2.6"/>
# </svg>
base64 -d >root/usr/share/ipmi/java.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAABQUlE
QVRYhe2VvUoDURCFv9lIesFSsLORmLdQbMUUxr/OVZ/HIrGMro2IrfEtEkljJ1gK9mIciwXRNZvM
vXtXLfZ09+7emQMzHwcqVfpjifVHHcRbCGvpQfrS7Fz/mgEdxhfAzvdLPZfm2X4pBnTUqjNeWExP
4w2QU+Ad1QQRAdpAhOgJWuubOtWen2Tl6nWmAR216rzNPyCylPmUyGp3F0CHRwlo29T4s7A+Mvey
nDUR2SvIF7Nq3p2ZVSdd5oxAgcvUiG4DgkTHKHemTtYRTDQ0OOwhspd52ZNG98DUfIrsGN7Hmyjr
6Su5lUbn5qdRd1SDzdIXVcMOWGRANQCGFuWjWhxDi9xRDT2CfFSLYGiRL6rOBqahZkG1kIEyUtFh
BwqmYkAM/VIxHIZhU9FnBH6pGALDMlLRHUMP1CpV+tf6AESD1SD+ccYxAAAAAElFTkSuQmCC
ICON
# Both menu glyphs occupy 22x22 within a transparent 32x32 SVG viewport.
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
#   <path d="M10.45 8.76 A9.5 9.5 0 1 0 21.55 8.76 M16 6.1 V15.5" stroke="#ff805b" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none"/>
# </svg>
base64 -d >root/usr/share/ipmi/power.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAACqElE
QVRYhe2WTUhUYRSGn3N1zP4LSYrAsiBoURQVtLEJqkWLqI1mpmYbc+miFIP0G4uiok073RSaY+Ei
hCgoqRRDF0UQ/UBlm0gkMG0xA47OPS3m6weamTtzpYLw3dxz7nfO+z73wgwX5jSnfyzxu6hmdy6s
Hk50n3aKeTzjxyfXLwCsLAS2/VKP/jEANbULkEiQlQv75ET7dNrZttoAY5G96MJ+Me1RL2/HM/xc
xRqIDKPcZSxa70k7Fq1HuQvRITXVRbMCUFNVyIw8AjYBETQ+5AmQmImAbgb3oZ4vXeELQEHADQPF
wDhOvERM96BXvpjuQRwNAhOg64kFunwBEKosB/YALqKl0nzzuVf4D4jm8DPQMvsc+9RUlmUPoJyy
dtekJfwo0/AfECbcB3RYs5NZAejZqo2gWwHIkSvZhv90dy/baoea6g0ZAxCPl1iUt3Km843ffGnu
fgUykujcXZkD4KyzFi9SuuflTSWtf5NaD7c4CwCWWICvqWzldMc4InWI1MnpjvE0AJN2Y2my0xT/
hN+XdHlqY5CWG23pzq2+e0wmO0z+BkTe2WprBgEeki2Jq77PHMCZHrBVsbaW+4awu2ttO5BsJimA
nLk1AjwBwM1t8AuAm9NoHQfFhD9kDJDYUfsb1nINHTmQbbaGKg4Ch213MdVcSgBpCfcCvYl9p0tb
K0syDm89EkTlhm1vi+m6kzVAQoEa4DWwGNd9oKGKRm2rDaQMNqV5GjrahOvcBxYBL8mPHU+X4PlJ
pqaqENxeYKe9NQrSiWg/6nxM3IoXgQSBKmCVnRsC55CYzs+zAgDQq/vnMVHQgGoTMN9jPAp6AaYv
iemJeXln9VGq56sLiLnHQPcD24Fl9mgSeApyD6aui+n5ko2vb6mpyVdTk/9Xwub03+obvrffA/kx
U6YAAAAASUVORK5CYII=
ICON
# <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
#   <path d="M24.87 19.55 A9.65 9.65 0 1 1 22.62 9.43 L25.9 12.71 H19.29 M25.9 12.71 V6.1" stroke="#74c9f5" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none"/>
# </svg>
base64 -d >root/usr/share/ipmi/restart.png <<'ICON'
iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAADFElE
QVRYhe2WS2hcVRjHf9+5qakzqRHrxqqNjxaJFRFsk7hwISo+QHFR68ZFF6JWQUkyzVgQmYqv4CCo
RVCsr5UkWHdibVUQqcnMIFKKiO9kERCkNI+5M8S55+8iNxLSedxpkWzyhwuHc7/v+/8+7jn3HFjX
utZY1m5C7mt1zKUrfU7qBV0q3KIzZoLIJl+55cI/V8dnS6e7o6izhPglP5C+d/X7jqTG2VJlq/fR
0ILCvU50L/MbQoKaE5nJ8g/Aoamp1AfjeywCUNS5HdiGsa1eXdfSWbJMIXwqivyPkj0NdAM14CTi
OOgbjJk4+ibg3Z6esJgtzO9I0ljTT5CT3EIhfAt4LJ76VTC6qOrYmwOb51bGjnw33xs5t8/gcWAD
MIvTbuftjIciQL4/fZZfU4DhifBlMz0DgPRGVyWdzd1m1eY589ebBUdA1wFV4IX4aQ9gqLBwu5Md
i2MO5vvTuWbGKzV4YvaSIOj4Arh55Xw9gPqLUDJXCPOx+Wf5vtTBVqYjE+EV3nSXRBAXGQe7Aehs
llcXYLhYvZWlBRV5gkHM1ArAo/eBO+y/Hs9q1icGQH53PPrytf6NP7cyj/0+Bi6u5xwHHE8MYNAX
j44mMgfy/enDwOGk8ctq9B/oWQJRsu7PQ40ALgCQU9Mt9z8C6G8ARVy2JgBm9lM82HVe1SXbP1F+
crhYvqctAA9HAQweeLSkDefqn5kM75dxyDwftgVQ8/oEqABXXuTDvedi/uCYAoxnAVDj3VQX4PWB
rr8wvb2UzKv7S9Vr2wXYelV4ANgJ1Aii0bYAANxi5TngN6BbUXQsM1m5Oqn5cKH8hInnAcx4Kb9r
06lGsU1Pw8zEwo2YfQVsBs4gDU1Npz9avmys1si35S2+w0YxPQyAODI1ndrTKL4lwDKEmX0quCae
+gNszETRO01b5NMEbjviTuA+YOOSN+9t6krty+2wxWb1E90Js6XT3TXf+aKJR2hxuhn8LrMD+b7U
WJLabV1KB0+ElwcBD5npboleYAswK5gx7HtM43Mu9fk7O+2fduqua11rqn8BsVsepdTudQIAAAAA
SUVORK5CYII=
ICON
# JWM embeds this GTK button by its WM_CLASS instance. No X11 session restart
# is needed when DHCP renews or the operator changes the address.
cat >ipmi-address.c <<'PANEL'
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <gtk/gtk.h>

static gboolean refresh(gpointer data)
{
    GtkButton *button = GTK_BUTTON(data);
    struct ifaddrs *list;
    char address[INET_ADDRSTRLEN] = "No IPv4";

    if (getifaddrs(&list) != 0)
        return G_SOURCE_CONTINUE;
    for (struct ifaddrs *it = list; it; it = it->ifa_next) {
        if (!it->ifa_addr || it->ifa_addr->sa_family != AF_INET ||
            !(it->ifa_flags & IFF_UP) || (it->ifa_flags & IFF_LOOPBACK))
            continue;
        const struct sockaddr_in *ip = (const struct sockaddr_in *)it->ifa_addr;
        if (ip->sin_addr.s_addr != INADDR_ANY &&
            inet_ntop(AF_INET, &ip->sin_addr, address, sizeof address))
            break;
    }
    freeifaddrs(list);
    if (g_strcmp0(gtk_button_get_label(button), address) != 0)
        gtk_button_set_label(button, address);
    return G_SOURCE_CONTINUE;
}

static void settings(void)
{
    g_spawn_command_line_async("/usr/local/bin/ipmi-network", NULL);
}

int main(int argc, char **argv)
{
    gtk_init(&argc, &argv);
    GtkWidget *window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(window), "ipmi-address");
    gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
    gtk_window_set_accept_focus(GTK_WINDOW(window), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);

    GtkWidget *button = gtk_button_new_with_label("No IPv4");
    gtk_widget_set_tooltip_text(button, "Network settings");
    GtkCssProvider *style = gtk_css_provider_new();
    gtk_css_provider_load_from_data(style,
        "button { background: #243950; color: #f6faff; font: bold 10pt DejaVu Sans;"
        " border: none; border-radius: 0; padding: 0; min-height: 0;"
        " box-shadow: none; text-shadow: none; }"
        "button:hover { background: #126b93; }", -1, NULL);
    gtk_style_context_add_provider(gtk_widget_get_style_context(button),
        GTK_STYLE_PROVIDER(style), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(style);
    gtk_container_add(GTK_CONTAINER(window), button);
    g_signal_connect(button, "clicked", G_CALLBACK(settings), NULL);
    g_signal_connect(window, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    refresh(button);
    g_timeout_add_seconds(2, refresh, button);
    gtk_widget_show_all(window);
    gtk_main();
    return 0;
}
PANEL
read -r -a gtk_flags <<<"$(pkg-config --cflags --libs gtk+-3.0)"
gcc -Os -Wall -Wextra -s -o root/usr/local/bin/ipmi-address ipmi-address.c "${gtk_flags[@]}"
cat >root/home/ipmi/.jwmrc <<'GUEST_FILE'
<JWM>
<FocusModel>click</FocusModel>
<!-- Keep the title bar below the tray when jcontrol repositions its window. -->
<Group>
  <Title>^Java Control Panel$</Title>
  <Option>constrain</Option>
</Group>
<IconPath>/usr/share/ipmi</IconPath>
<RootMenu onroot="123" height="28">
<Program label="Network settings...">ipmi-network</Program>
<Dynamic label="Screen resolution" timeout="5000">exec:ipmi-display menu</Dynamic>
<Separator/>
<Program label="Firefox 52 ESR">ipmi-firefox</Program>
<Program label="Open latest JNLP">latest</Program>
<Separator/>
<Program label="Java Control Panel">jcontrol</Program>
<Program label="Java Cache Viewer">javaws -viewer</Program>
<Separator/>
<Program label="Terminal">xterm</Program>
</RootMenu>
<RootMenu onroot="p" height="34">
<Program icon="restart.png" label="Restart...">ipmi-power restart</Program>
<Separator/>
<Program icon="power.png" label="Shut down...">ipmi-power off</Program>
</RootMenu>
<Desktops width="1" height="1"><Background type="solid">#173348</Background></Desktops>
<TrayStyle decorations="flat"><Font>DejaVu Sans-10</Font><Background>#101c2a</Background><Foreground>#edf5ff</Foreground></TrayStyle>
<TrayButtonStyle>
<Font>DejaVu Sans-10:bold</Font><Foreground>#f6faff</Foreground><Background>#243950</Background><Outline>#243950</Outline>
<Active><Foreground>#ffffff</Foreground><Background>#126b93</Background></Active>
</TrayButtonStyle>
<TaskListStyle><Font>DejaVu Sans-10</Font><Foreground>#bfd0e1</Foreground><Background>#101c2a</Background>
<Active><Foreground>#ffffff</Foreground><Background>#185678</Background></Active></TaskListStyle>
<MenuStyle decorations="flat"><Font>DejaVu Sans-10</Font><Background>#192c40</Background><Foreground>#f0f7ff</Foreground>
<Active><Background>#126b93</Background><Foreground>#ffffff</Foreground></Active></MenuStyle>
<Tray x="0" y="0" height="34">
<TrayButton icon="menu.png" label="IPMI  " popup="Applications, network and display">root:1</TrayButton>
<Spacer width="4"/>
<TrayButton icon="web.png" label="Firefox  " popup="Firefox 52 ESR">exec:ipmi-firefox</TrayButton>
<Spacer width="4"/>
<TrayButton icon="jnlp.png" label="Open JNLP  " popup="Open latest JNLP (Ctrl+Alt+J)">exec:latest</TrayButton>
<Spacer width="4"/>
<TrayButton icon="java.png" label="Java  " popup="Java Control Panel">exec:jcontrol</TrayButton>
<Spacer width="8"/>
<TaskList/>
<Spacer width="6"/>
<Swallow name="ipmi-address" width="140" height="32">ipmi-address</Swallow>
<Spacer width="6"/>
<Clock format=" %H:%M "/>
<Spacer width="6"/>
<TrayButton icon="power.png" popup="Restart or shut down">root:p</TrayButton>
</Tray>
<Key mask="A" key="Tab">nextstacked</Key>
<Key mask="A" key="F4">close</Key>
<Key mask="CA" key="t">exec:xterm</Key>
<Key mask="CA" key="j">exec:latest</Key>
<Key mask="CA" key="v">exec:javaws -viewer</Key>
</JWM>
GUEST_FILE
mkdir -p root/.
cat >root/init <<'GUEST_FILE'
#!/bin/busybox sh
export PATH=/usr/local/bin:/usr/bin:/usr/sbin:/bin:/sbin
/bin/busybox --install -s /usr/bin 2>/dev/null
mount -t devtmpfs devtmpfs /dev
exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc
mount -t sysfs sys /sys
mkdir -p /dev/pts /dev/shm /run/user/1000 /run/dbus
mount -t devpts devpts /dev/pts -o mode=620,gid=5
mount -t tmpfs tmpfs /dev/shm
ln -s /proc/self/fd /dev/fd
chmod 1777 /tmp /var/tmp /dev/shm
chmod 700 /run/user/1000 /home/ipmi
chown -R 1000:1000 /home/ipmi /run/user/1000
hostname ipmi
export LANG=C.UTF-8
rm -f /usr/lib/x86_64-linux-gnu/gio/modules/libgioremote-volume-monitor.so /usr/lib/x86_64-linux-gnu/gio/modules/libgvfsdbus.so /usr/lib/x86_64-linux-gnu/gio/modules/giomodule.cache
cat /proc/sys/kernel/random/uuid | tr -d '-' >/etc/machine-id
echo 'IPMI Live - loading drivers'
for i in /mods/*; do
 case "$i" in *vmwgfx*|*bochs*) grep -qw vesa /proc/cmdline && continue;; esac
 insmod "$i"
done
# The X11 plugin expects VMware's Virtual1 output and VMWARE_CTRL.
if grep -qw ipmi_x11 /proc/cmdline; then
    sed -i 's/"modesetting"/"vmware"/; s/"AccelMethod" "none"/"RenderAccel" "false"/' /etc/X11/xorg.conf.d/20-ipmi.conf
elif [ ! -e /dev/dri/card0 ]; then
    sed -i s/modesetting/vesa/ /etc/X11/xorg.conf.d/20-ipmi.conf
fi
/lib/systemd/systemd-udevd --daemon
udevadm trigger --action=add --type=subsystems
udevadm trigger --action=add --type=devices
udevadm settle --timeout=6
ip link set lo up
set --
for dev in /sys/class/net/*; do
 iface=${dev##*/}
 [ "$iface" = lo ] && continue
 ip link set "$iface" up
 set -- "$@" "$iface"
done
if [ "$#" = 1 ]; then
 /usr/local/bin/ipmi-networkd "$1" &
else
 for iface do
  udhcpc -i "$iface" -s /usr/local/bin/dhcp-hook -T 3 -t 4 -A 15 -f &
 done
fi
dbus-daemon --system --fork
if grep -qi vmware /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name || /usr/bin/vmware-checkvm >/dev/null 2>&1; then
 touch /run/ipmi-vmware
 # Optional legacy ESXi profile. Default boot still reports the detected OS.
 if grep -qw ipmi_esxi65 /proc/cmdline; then
   printf '\n[guestosinfo]\nshort-name=otherlinux-64\nlong-name=Other Linux (64-bit)\n' >>/etc/vmware-tools/tools.conf
 fi
 if grep -qw ipmi_x11 /proc/cmdline; then
   printf '\n[resolutionKMS]\nenable=false\n' >>/etc/vmware-tools/tools.conf
   touch /run/ipmi-x11
 fi
 /usr/bin/vmtoolsd >/var/log/vmtoolsd-console.log 2>&1 &
fi
# The session may request exactly two fixed actions. No shell command is parsed.
mkfifo -m 600 /run/ipmi-power
chown 0:1000 /run/ipmi-power
chmod 620 /run/ipmi-power
(
 while :; do
    if IFS= read -r request </run/ipmi-power; then
        case "$request" in
            restart) exec /usr/sbin/shutdown -r now ;;
            off) exec /usr/sbin/shutdown -h now ;;
        esac
    fi
 done
) &
export DISPLAY=:0
echo 'IPMI Live - starting graphics'
/usr/lib/xorg/Xorg :0 -extension GLX vt1 -nolisten tcp -noreset -s 0 -dpms &
xp=$!
while [ ! -S /tmp/.X11-unix/X0 ]; do kill -0 "$xp" || break; sleep 1; done
export HOME=/home/ipmi USER=ipmi LOGNAME=ipmi XDG_RUNTIME_DIR=/run/user/1000
cd /home/ipmi
while [ ! -d /run/ipmi-shutting-down ] && kill -0 "$xp"; do
 /usr/local/bin/droppriv --reuid=1000 --regid=1000 --clear-groups --no-new-privs dbus-run-session -- /usr/local/bin/session
 sleep 3
done
tail -40 /var/log/Xorg.0.log
while :; do sleep 60; done
GUEST_FILE
mkdir -p root/usr/local/bin
cat >root/usr/local/bin/ipmi-networkd <<'GUEST_FILE'
#!/bin/sh
# Only init selects the device. The client can request DHCP or four IPv4 fields.
iface=$1
dir=/run/ipmi-net
mkdir "$dir" || exit 1
mkfifo -m 600 "$dir/request" || exit 1
chown 0:1000 "$dir/request"
chmod 620 "$dir/request"
echo "$iface" >"$dir/device"

start_dhcp() {
    udhcpc -i "$iface" -s /usr/local/bin/dhcp-hook -T 3 -t 4 -A 15 -f >/dev/console 2>&1 &
    client=$!
    echo DHCP >"$dir/mode"
}

validate() {
    printf '%s\n' "$1" | LC_ALL=C awk '
    function ipv4(s,    a,i,n) {
        if (split(s,a,"[.]") != 4) return -1
        for (i=1;i<=4;i++) {
            if (a[i] !~ /^(0|[1-9][0-9]?[0-9]?)$/ || a[i]+0>255) return -1
            n=n*256+a[i]
        }
        if (a[1]==0 || a[1]==127 || a[1]>=224) return -1
        return n
    }
    function fail(msg) { print "retry " msg; exit 1 }
    {
        if ($0 !~ "^static [0-9.]+/[0-9]+ [-0-9.]+ [-0-9.]+$") fail("Invalid request.")
        if (split($2,p,"/")!=2 || (ip=ipv4(p[1]))<0) fail("Invalid IPv4 address.")
        if (p[2] !~ /^([1-9]|[12][0-9]|3[0-2])$/) fail("Expected prefix length 1-32.")
        size=1
        for (i=p[2];i<32;i++) size*=2
        net=int(ip/size)*size
        end=net+size-1
        if (size>2 && (ip==net || ip==end)) fail("Network or broadcast address.")
        if ($3!="-") {
            gw=ipv4($3)
            if (gw<net || gw>end || gw==ip || (size>2 && (gw==net || gw==end)))
                fail("Gateway must be another host in the same subnet.")
        }
        if ($4!="-" && ipv4($4)<0) fail("Invalid DNS server.")
    }'
}

configure() {
    if [ "$request" != dhcp ]; then
        if [ "${#request}" -gt 64 ]; then echo "retry Invalid request."; return 0; fi
        validate "$request" || return 0
        read -r _ address gateway dns <<FIELDS
$request
FIELDS
    fi
    # Wait for the foreground client and its synchronous hook before changing IP.
    if [ -n "$client" ]; then
        kill "$client" 2>/dev/null
        wait "$client" 2>/dev/null
        client=
    fi
    ip -4 addr flush dev "$iface" || return 1
    : >/etc/resolv.conf || return 1
    if [ "$request" = dhcp ]; then
        start_dhcp
        echo "DHCP started. Waiting for a lease."
        return
    fi
    ip -4 addr add "$address" dev "$iface" || return 1
    if [ "$gateway" != - ]; then
        ip route replace default via "$gateway" dev "$iface" || return 1
    fi
    if [ "$dns" != - ]; then
        echo "nameserver $dns" >/etc/resolv.conf || return 1
    fi
    echo Static >"$dir/mode"
    echo "Static IPv4 applied."
}

start_dhcp
serial=0
echo "$serial" >"$dir/serial"
while :; do
    IFS= read -r request <"$dir/request" || continue
    if ! configure >"$dir/result"; then
        start_dhcp
        echo "Configuration failed. Restarting DHCP." >"$dir/result"
    fi
    serial=$((serial+1))
    echo "$serial" >"$dir/next"
    mv "$dir/next" "$dir/serial"
done
GUEST_FILE
cat >root/usr/local/bin/ipmi-network <<'GUEST_FILE'
#!/bin/sh
dir=/run/ipmi-net
dialog() {
    yad --center --title="IPMI Mini | Network settings" --window-icon=/usr/share/ipmi/menu.png \
        --width=420 --borders=14 --no-markup "$@"
}
if [ ! -p "$dir/request" ]; then
    dialog --text="Network settings require one network adapter." --button=Close:0
    exit
fi
mkdir "$HOME/.network-dialog" 2>/dev/null || exit
trap 'rmdir "$HOME/.network-dialog"' EXIT
trap 'exit' HUP INT TERM
iface=$(cat "$dir/device")
current=$(ip -4 addr show dev "$iface" | awk '/inet / { print $2; exit }')
addr=${current%/*}
prefix=${current#*/}
gw=$(ip route | awk '/^default via / { print $3; exit }')
ns=$(awk '/^nameserver / { print $2; exit }' /etc/resolv.conf)
status="$iface   |   $(cat "$dir/mode")   |   ${current:-No IPv4 address}"
notice="Changes last until reboot."
while :; do
    fields=$(dialog --form --text="$status

$notice" --separator='|' \
        --field="IPv4 address" --field="Prefix length (1-32)" \
        --field="Gateway (optional)" --field="DNS server (optional)" \
        --button="Use _DHCP:2" --button="_Cancel:1" --button="Apply _static:0" \
        -- "$addr" "${prefix:-24}" "$gw" "$ns")
    case $? in
        0)
            # Reject extra separators and line breaks before writing the FIFO.
            case "$fields" in
                *[!0-9.\|]*|*'|'*'|'*'|'*'|'*'|'*)
                    notice="Use only digits and dots in the address fields."
                    continue ;;
            esac
            IFS='|' read -r addr prefix gw ns <<FIELDS
$fields
FIELDS
            if [ -z "$addr" ] || [ -z "$prefix" ]; then
                notice="Enter an IPv4 address and prefix length."
                continue
            fi
            request="static $addr/$prefix ${gw:--} ${ns:--}"
            summary="IPv4 address: $addr/$prefix
Gateway: ${gw:-None}
DNS server: ${ns:-None}"
            ;;
        2) request=dhcp; summary="Obtain IPv4 settings automatically via DHCP?" ;;
        *) exit ;;
    esac
    dialog --text="$summary

Changing the network may disconnect active sessions." \
        --button="_Cancel:1" --button="_Apply:0" --response=1 || continue
    before=$(cat "$dir/serial")
    printf '%s\n' "$request" >"$dir/request" || exit
    notice="No response. Check the current address."
    for _ in 1 2 3 4 5; do
        sleep 1
        if [ "$(cat "$dir/serial")" != "$before" ]; then
            notice=$(cat "$dir/result")
            break
        fi
    done
    case "$notice" in
        "retry "*) notice=${notice#retry } ;;
        *) dialog --text="$notice" --button=Close:0; exit ;;
    esac
done
GUEST_FILE
cat >root/usr/local/bin/dhcp-hook <<'GUEST_FILE'
#!/bin/sh
case "$1" in
 deconfig) ip -4 addr flush dev "$interface" ;;
 bound|renew)
  ifconfig "$interface" "$ip" netmask "${subnet:-255.255.255.0}" up
  for r in $router; do ip route replace default via "$r" dev "$interface"; break; done
  { for ns in $dns; do echo "nameserver $ns"; done; } >/etc/resolv.conf
  ip -4 addr show dev "$interface"
 ;;
esac
GUEST_FILE
mkdir -p root/usr/local/bin
cat >root/usr/local/bin/ipmi-firefox <<'GUEST_FILE'
#!/bin/sh
exec /opt/firefox/firefox -profile "$HOME/.ff" about:blank
GUEST_FILE
mkdir -p root/usr/local/bin
cat >root/usr/local/bin/ipmi-jnlp <<'GUEST_FILE'
#!/bin/sh
exec /opt/jre1.8.0_121/bin/javaws -verbose "$@" >>"$HOME/java.log" 2>&1
GUEST_FILE
mkdir -p root/usr/local/bin
cat >root/usr/local/bin/latest <<'GUEST_FILE'
#!/bin/sh
cd "$HOME/Downloads" || exit
f=$(ls -t ./*.[jJ][nN][lL][pP] 2>/dev/null | head -1)
if [ -n "$f" ]; then exec ipmi-jnlp "$f"; fi
exec xterm -geometry 58x5 -e sh -c 'echo "Save a .jnlp file in Downloads first."; sleep 5'
GUEST_FILE
mkdir -p root/usr/local/bin
cat >root/usr/local/bin/session <<'GUEST_FILE'
#!/bin/sh
export JAVA_HOME=/opt/jre1.8.0_121
export PATH=$JAVA_HOME/bin:$PATH
export GSETTINGS_BACKEND=memory GIO_USE_VFS=local
export NO_AT_BRIDGE=1 GTK_IM_MODULE=xim LIBGL_ALWAYS_SOFTWARE=1
xset s off
jwm &
wm=$!
if [ -e /run/ipmi-vmware ]; then
    if [ -e /run/ipmi-x11 ]; then
        /usr/bin/vmtoolsd -n vmusr >"$HOME/vmusr.log" 2>&1 &
        agent=$!
    elif [ -e /dev/dri/card0 ]; then
        ipmi-resize >/dev/null 2>&1 &
        watcher=$!
    fi
fi
java -version
/opt/firefox/firefox --version
xdg-mime query default application/x-java-jnlp-file
ipmi-firefox &
wait "$wm"
[ -z "${watcher:-}" ] || kill "$watcher" 2>/dev/null
[ -z "${agent:-}" ] || kill "$agent" 2>/dev/null
GUEST_FILE
cat >root/usr/local/bin/ipmi-display <<'GUEST_FILE'
#!/bin/sh
# Only pass numeric modes reported by RandR to JWM.
export LC_ALL=C
flag=$HOME/.manual-display
modes() {
    xrandr --query | awk '
        $2 == "connected" {
            active=1; n++; out=$1
            # The active mode can vanish from the list on DRM hotplug.
            for (i=3; i<=NF; i++) {
                if ($i ~ /^[0-9]+x[0-9]+[+-][0-9]+[+-][0-9]+$/) {
                    cur=$i; sub(/[+-].*$/, "", cur); break
                }
            }
            next
        }
        /^[^[:space:]]/ { active=0 }
        active && $1 ~ /^[0-9]+x[0-9]+$/ && $2 ~ /^[0-9]/ {
            if (!seen[$1]++) a[++count]=$1
            if (index($0,"*")) cur=$1
        }
        END {
            if (n != 1 || cur == "") exit 1
            print cur
            for (i=1; i<=count; i++) if (a[i]!=cur) print a[i]
        }'
}
menu() {
    echo '<JWM>'
    modes | awk '
        NR==1 { print "<Program label=\"Current: " $1 "\">ipmi-display " $1 "</Program><Separator/>"; next }
        (NR-2)%12==0 && NR>2 {print "<Menu label=\"More...\">"; depth++}
        {print "<Program label=\"" $1 "\">ipmi-display " $1 "</Program>"}
        END {
            if (!NR) print "<Program label=\"Show XRandR info\">ipmi-display info</Program>"
            while (depth>0) {print "</Menu>"; depth--}
        }'
    echo '<Separator/><Program label="Preferred mode">ipmi-display auto</Program>'
    echo '</JWM>'
}
info() { xmessage -center -buttons OK -file -; }
case "${1:-}" in
    menu) menu; exit ;;
    info) xrandr --current | info; exit ;;
esac
lock=$HOME/.display-dialog
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock"' EXIT
old=$(modes | head -n 1)
if [ -z "$old" ]; then echo 'One active display is required.' | info; exit 1; fi
new=$1
if [ "$new" != auto ]; then
    modes | grep -Fxq -- "$new" || { echo 'Mode unavailable.' | info; exit 1; }
    [ "$new" != "$old" ] || { touch "$flag"; exit 0; }
fi
manual=0
[ ! -e "$flag" ] || manual=1
touch "$flag"
restore() {
    xrandr -s "$old" || xrandr --auto
    if [ "$manual" = 0 ]; then rm -f "$flag"; fi
}
trap 'restore; exit 1' HUP INT TERM
apply() {
    if [ "$new" = auto ]; then
        xrandr --auto
    else
        xrandr -s "$new"
    fi
}
if ! apply; then
    restore
    echo "Cannot apply $new. Restored $old." | info
    exit 1
fi
current=$(modes | head -n 1)
xmessage -center -title 'IPMI display' -buttons 'Keep:10,Revert:11' -default Keep -timeout 15 \
    "Keep $current? Reverting to $old in 15 seconds."
if [ "$?" = 10 ]; then
    if [ "$new" = auto ]; then rm -f "$flag"; fi
else
    restore
fi
GUEST_FILE
cat >root/usr/local/bin/ipmi-power <<'GUEST_FILE'
#!/bin/sh
case "$1" in
    restart) title="Restart"; button="Restart" ;;
    off) title="Shut down"; button="Shut down" ;;
    *) exit 2 ;;
esac
mkdir "$HOME/.power-dialog" 2>/dev/null || exit 0
trap 'rmdir "$HOME/.power-dialog"' EXIT
xmessage -center -title "IPMI Mini | $title" -buttons "Cancel:10,$button:11" -default Cancel -timeout 30 \
    "$title IPMI Mini?

This closes all sessions in this virtual machine.
Downloads and temporary settings will be lost."
[ "$?" = 11 ] || exit 0
[ -p /run/ipmi-power ] && printf '%s\n' "$1" >/run/ipmi-power
GUEST_FILE
cat >root/usr/local/bin/ipmi-resize <<'GUEST_FILE'
#!/bin/sh
# A minimal JWM session has no desktop display-settings daemon.
# Track preferred-mode changes for a single output. Respect manual changes
# until a new preference arrives. Never rearrange a multi-monitor session.
last=
while :; do
    if [ -e "$HOME/.manual-display" ]; then
        last=
        sleep 1
        continue
    fi
    state=$(xrandr --query 2>/dev/null | awk '
        $2 == "connected" {
            active=1; n++; out=$1
            # The active mode can vanish from the list on DRM hotplug.
            for (i=3; i<=NF; i++) {
                if ($i ~ /^[0-9]+x[0-9]+[+-][0-9]+[+-][0-9]+$/) {
                    cur=$i; sub(/[+-].*$/, "", cur); break
                }
            }
            next
        }
        /^[^[:space:]]/ { active=0 }
        active && $1 ~ /^[0-9]+x[0-9]+$/ && $2 ~ /^[0-9]/ {
            if (index($0, "*")) cur=$1
            if (pref == "" && index($0, "+")) pref=$1
        }
        END { if (n == 1 && pref != "" && cur != "") print out, pref, cur }
    ')
    if [ -n "$state" ]; then
        read -r output preferred current <<STATE
$state
STATE
        if [ "$last" != "$state" ]; then
            tries=0
            last=$state
            echo "current=$current preferred=$preferred"
        fi
        if [ "$preferred" != "$current" ] && [ "$tries" -lt 3 ] && [ ! -e "$HOME/.manual-display" ]; then
                tries=$((tries+1))
                echo "$output: $current -> $preferred"
                xrandr --output "$output" --mode "$preferred" 2>&1 || echo 'Mode change failed'

        fi
    else
        last=
    fi
    sleep 1
done
GUEST_FILE
mkdir -p root/usr/sbin
cat >root/usr/sbin/shutdown <<'GUEST_FILE'
#!/bin/sh
[ "$(id -u)" = 0 ] || exit 1
case "$1" in
 -h|-P) action=poweroff ;;
 -r) action=reboot ;;
 *) exit 2 ;;
esac
mkdir /run/ipmi-shutting-down || exit 0
echo "IPMI Live: $action requested" >/dev/console
/bin/busybox killall -TERM firefox java javaws jwm 2>/dev/null || :
sleep 2
/bin/busybox sync
exec /bin/busybox "$action" -f
GUEST_FILE
mkdir -p root/usr/share/applications
cat >root/usr/share/applications/ipmi-java.desktop <<'GUEST_FILE'
[Desktop Entry]
Type=Application
Name=Java Web Start
Exec=/usr/local/bin/ipmi-jnlp %f
MimeType=application/x-java-jnlp-file;
GUEST_FILE
cat >iso/isolinux/isolinux.cfg <<'BOOT'
DEFAULT ipmi
PROMPT 1
SAY IPMI Mini 1.1.3 | Enter: normal | esxi65: Other Linux 64-bit | x11 | vesa
TIMEOUT 30
LABEL ipmi
 KERNEL /live/vmlinuz
 APPEND initrd=/live/ipmi.gz console=tty0 console=ttyS0,115200 net.ifnames=0 quiet loglevel=3
LABEL esxi65
 KERNEL /live/vmlinuz
 APPEND initrd=/live/ipmi.gz console=tty0 console=ttyS0,115200 net.ifnames=0 quiet loglevel=3 ipmi_esxi65
LABEL x11
 KERNEL /live/vmlinuz
 APPEND initrd=/live/ipmi.gz console=tty0 console=ttyS0,115200 net.ifnames=0 quiet loglevel=3 ipmi_x11
LABEL vesa
 KERNEL /live/vmlinuz
 APPEND initrd=/live/ipmi.gz console=tty0 console=ttyS0,115200 net.ifnames=0 quiet loglevel=3 vesa
BOOT
chmod 755 root/init root/usr/local/bin/* root/usr/sbin/shutdown
for f in root/init root/usr/local/bin/{session,ipmi-network,ipmi-networkd,ipmi-display,ipmi-power,ipmi-resize,ipmi-jnlp,latest,dhcp-hook,ipmi-firefox} root/usr/sbin/shutdown; do
    sh -n "$f"
done
for f in root/usr/local/bin/ipmi-address root/usr/bin/yad root/usr/bin/xterm root/usr/bin/xmessage root/usr/bin/vmtoolsd root/opt/jre1.8.0_121/bin/javaws root/opt/firefox/firefox root/usr/lib/xorg/Xorg root/init; do
    [[ -x $f ]] || die "Отсутствует исполняемый файл $f"
done
[[ -z $(find root -name exception.sites -print -quit) ]] || die 'Обнаружен неожиданный список исключений Java'
echo '[4/5] Упаковка initramfs'
(
    cd root
    find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0 --quiet | pigz -n -4 -p 4
) >iso/live/ipmi.gz
gzip -t iso/live/ipmi.gz
echo '[5/5] Создание и проверка ISO'
xorriso -as mkisofs -quiet -R -V IPMI_MINI -b isolinux/isolinux.bin -c isolinux/boot.cat \
    -no-emul-boot -boot-load-size 4 -boot-info-table -o result.iso iso
xorriso -report_about WARNING -indev result.iso -report_el_torito plain >boot.txt
grep -Eq 'BIOS[[:space:]]+y' boot.txt || die 'Нет загрузочной записи BIOS'
(( $(stat -c %s result.iso) <= 536870912 )) || die 'ISO превышает 512 МиБ'
ln -T result.iso "$out"
printf 'Готово: %s\n' "$out"
du -h "$out"
sha256sum "$out"
