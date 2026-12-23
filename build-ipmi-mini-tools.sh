#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# IPMI Mini | Debian 12 amd64 | BIOS | RAM-only
set -Eeuo pipefail
export LC_ALL=C
umask 022

readonly VERSION=1.1.3
readonly KERNEL=6.1.0-35-amd64
readonly JRE_ARCHIVE=jre-8u121-linux-x64.tar.gz
readonly JRE_SHA256=30bf5fbac0cfbc9201cac1d6973dbc96e5f55043ab315eda8c7aeb23df4f2644
readonly DEBIAN_ISO=debian-live-12.11.0-amd64-xfce.iso
readonly FIREFOX_VERSION=52.8.0esr
readonly FIREFOX_LOCALE=en-US
# Mozilla uses the same archive name for every locale. Keep cached copies distinct.
readonly FIREFOX_ARCHIVE=firefox-$FIREFOX_VERSION.$FIREFOX_LOCALE.tar.bz2
readonly LIB_DIR=usr/lib/x86_64-linux-gnu
readonly -a ICONS=(menu web jnlp java power restart)

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

help_text() {
    cat <<HELP
IPMI Mini $VERSION — build a RAM-only BIOS ISO on Debian or Ubuntu amd64.
Usage: bash build-ipmi-mini-tools.sh [--offline] [path/to/$JRE_ARCHIVE]

Run as an ordinary user with about 10 GiB of free space. Install dependencies:
sudo apt-get install ca-certificates curl xorriso squashfs-tools cpio pigz bzip2 dpkg tar gzip gcc pkg-config libgtk-3-dev

Paths are relative to the working directory. Supply the original Oracle JRE.
  JRE         ./$JRE_ARCHIVE
  CACHE_DIR   ./cache (use --offline to prevent downloads)
  OUTPUT      IPMI-Mini-$VERSION.iso (filename only, saved in ./artifacts/)
Existing images are never overwritten. Keep assets, manifests and src beside the script.

VM: BIOS, 2 vCPUs, 3 GB RAM, E1000E, no disk. Use an isolated management network.
DHCP starts automatically. Open IPMI > Network settings for static IPv4.
The Java exception list starts empty. Ctrl+Alt+J opens the latest JNLP.
HELP
}

parse_args() {
    offline=0
    while (( $# )); do
        case $1 in
            -h|--help) help_text; exit 0 ;;
            --offline) offline=1 ;;
            --) shift; break ;;
            -*) die "Unknown option: $1. See --help." ;;
            *) break ;;
        esac
        shift
    done
    (( $# <= 1 )) || die 'Expected at most one JRE archive. See --help.'
    jre=${1:-$JRE_ARCHIVE}
    local name=${OUTPUT:-IPMI-Mini-$VERSION.iso}
    [[ $name != */* && $name == *.iso ]] || die 'OUTPUT must be an .iso filename without a path.'
    out=$PWD/artifacts/$name
    [[ ! -e $out && ! -L $out ]] || die "$out already exists. Choose another OUTPUT."
}

verify() {
    local actual
    actual=$(sha256sum <"$1")
    [[ ${actual%% *} == "$2" ]] || die "SHA-256 mismatch: $1"
}

check_inputs() {
    local tool file icon
    local tools=(sha256sum realpath dpkg-deb xorriso unsquashfs cpio pigz bzip2 tar gzip
                 find sort gcc pkg-config install mktemp stat sed grep awk)
    (( offline )) || tools+=(curl)
    (( EUID != 0 )) || die 'Run the builder as a regular user without sudo.'
    for tool in "${tools[@]}"; do
        command -v "$tool" >/dev/null || die "Missing $tool. See --help for dependencies."
    done
    pkg-config --exists gtk+-3.0 || die 'Install libgtk-3-dev to build the IPv4 button.'
    [[ $(gcc -dumpmachine) == x86_64-linux-gnu* ]] || die 'GCC must target Linux amd64.'
    for file in manifests/{packages,files,libraries,modules} src/ipmi-address.c; do
        [[ -s $project/$file ]] || die "Missing project file: $project/$file"
    done
    for icon in "${ICONS[@]}"; do
        file=$project/assets/icons/$icon.png
        [[ -s $file ]] || die "Missing icon: $file"
    done
    [[ -f $jre ]] || die "JRE archive not found: $jre"
    jre=$(realpath -- "$jre")
    verify "$jre" "$JRE_SHA256"
}

cleanup() {
    if [[ -n ${download:-} ]]; then rm -f -- "$download"; fi
    if [[ -n ${work:-} ]]; then rm -rf -- "$work"; fi
}

prepare_workspace() {
    mkdir -p -- artifacts "${CACHE_DIR:-cache}"
    cache=$(realpath -- "${CACHE_DIR:-cache}")
    download=
    work=$(mktemp -d "$PWD/.ipmi-build.XXXXXXXX")
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    cd "$work"
    mkdir -p iso/{isolinux,live} packages
}

download_file() {
    curl --proto '=https' --proto-redir '=https' -fL --retry 3 --connect-timeout 30 -o "$download" "$1"
}

fetch() {
    local url=$1 hash=$2 file=$cache/${3:-${1##*/}}
    if [[ ! -f $file ]]; then
        (( offline == 0 )) || die "Offline cache miss: $file"
        printf 'Downloading %s\n' "${file##*/}"
        # Stage on the cache filesystem, even if it is on another volume.
        download=$(mktemp "$cache/.ipmi-download.XXXXXXXX")
        if ! download_file "$url"; then
            [[ $url == https://deb.debian.org/debian/*.deb ]] || die "Download failed: $url"
            download_file "https://snapshot.debian.org/archive/debian/20261220T000000Z/${url#https://deb.debian.org/debian/}" ||
                die "Download failed: $url"
        fi
        verify "$download" "$hash"
        mv -nT -- "$download" "$file"
        # Another build may have populated the cache during the download.
        if [[ -e $download ]]; then
            rm -f -- "$download"
            verify "$file" "$hash"
        fi
        download=
    else
        verify "$file" "$hash"
    fi
    printf '  OK  %s\n' "${file##*/}"
}

prepare_sources() {
    local hash path
    fetch "https://cdimage.debian.org/mirror/cdimage/archive/12.11.0-live/amd64/iso-hybrid/$DEBIAN_ISO" \
        ed3644332d10d8804d58f64e9fd9471bdfa71f60f2c2704f5c9d70531b070f69
    fetch "https://archive.mozilla.org/pub/firefox/releases/$FIREFOX_VERSION/linux-x86_64/$FIREFOX_LOCALE/firefox-$FIREFOX_VERSION.tar.bz2" \
        107f5dd1c257f59a3890e64242d37051b919f49feeda3048ed5a1cb2791515f6 "$FIREFOX_ARCHIVE"
    while read -r hash path; do
        fetch "https://deb.debian.org/debian/pool/main/$path" "$hash"
        dpkg-deb -x "$cache/${path##*/}" packages
    done < "$project/manifests/packages"
}

extract_live() {
    xorriso -report_about WARNING -osirrox on -indev "$cache/$DEBIAN_ISO" \
        -extract "/live/vmlinuz-$KERNEL" iso/live/vmlinuz \
        -extract /live/filesystem.squashfs system.sq
    cp packages/usr/lib/ISOLINUX/isolinux.bin packages/usr/lib/syslinux/modules/bios/ldlinux.c32 iso/isolinux/

    # Derive the extraction paths from the same mappings used to install files.
    cat "$project/manifests/files" >selection
    awk -v prefix="$LIB_DIR/" '{print prefix $2}' "$project/manifests/libraries" >>selection
    awk -v prefix="usr/lib/modules/$KERNEL/" '{print prefix $2}' "$project/manifests/modules" >>selection
    unsquashfs -processors 4 -no-progress -no-xattrs -d src -extract-file selection system.sq
    rm -f system.sq
}

assemble_root() {
    local d=$LIB_DIR dest source name path
    mkdir -p root/{dev,proc,sys,tmp,run,root,mods,opt,home/ipmi/{Downloads,.config,.ff},usr/{local/bin,sbin},var/{lib/dbus,lib/xkb,tmp,log,cache,run}} root/"$d"
    mv src/etc root/
    mv src/usr/{bin,share,lib64} root/usr/
    mkdir -p root/usr/share/applications
    mv src/usr/lib/{udev,systemd,xorg,locale,terminfo} root/usr/lib/
    mv src/"$d"/{dri,gconv,gdk-pixbuf-2.0,gio,gtk-2.0,gtk-3.0,gtk-4.0,pulseaudio} root/"$d"/
    while read -r dest source; do
        mv -- "src/$d/$source" "root/$d/$dest"
    done < "$project/manifests/libraries"
    chmod 0644 root/"$d"/{lib*.so*,ld-linux-x86-64.so.2}
    chmod 0755 root/"$d"/ld-linux-x86-64.so.2
    while read -r name path; do
        mv "src/usr/lib/modules/$KERNEL/$path" "root/mods/$name"
    done < "$project/manifests/modules"
    cp packages/usr/bin/{busybox,jwm,yad} root/usr/bin/
    tar -xzf "$jre" -C root/opt
    tar -xjf "$cache/$FIREFOX_ARCHIVE" -C root/opt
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
}

install_vmware_tools() {
    local d=$LIB_DIR lib
    local plugins=$d/open-vm-tools/plugins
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
}

install_panel() {
    local icon flags
    local -a gtk_flags
    mkdir -p root/usr/share/ipmi
    for icon in "${ICONS[@]}"; do
        install -m 0644 "$project/assets/icons/$icon.png" root/usr/share/ipmi/
    done
    flags=$(pkg-config --cflags --libs gtk+-3.0)
    read -r -a gtk_flags <<<"$flags"
    gcc -Os -Wall -Wextra -s -o root/usr/local/bin/ipmi-address "$project/src/ipmi-address.c" "${gtk_flags[@]}"
}

# Keep the heredocs quoted so guest variables are expanded only inside the VM.
write_guest_files() {
    mkdir -p root/etc/X11/xorg.conf.d
    cat >root/etc/X11/xorg.conf.d/20-ipmi.conf <<'GUEST_FILE'
Section "Device"
 Identifier "Console"
 Driver "modesetting"
 Option "AccelMethod" "none"
EndSection
GUEST_FILE
    cat >root/home/ipmi/.config/mimeapps.list <<'GUEST_FILE'
[Default Applications]
application/x-java-jnlp-file=ipmi-java.desktop
GUEST_FILE
    cat >root/home/ipmi/.config/user-dirs.dirs <<'GUEST_FILE'
XDG_DOWNLOAD_DIR="$HOME/Downloads"
GUEST_FILE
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
    cat >root/usr/local/bin/ipmi-firefox <<'GUEST_FILE'
#!/bin/sh
exec /opt/firefox/firefox -profile "$HOME/.ff" about:blank
GUEST_FILE
    cat >root/usr/local/bin/ipmi-jnlp <<'GUEST_FILE'
#!/bin/sh
exec /opt/jre1.8.0_121/bin/javaws -verbose "$@" >>"$HOME/java.log" 2>&1
GUEST_FILE
    cat >root/usr/local/bin/latest <<'GUEST_FILE'
#!/bin/sh
cd "$HOME/Downloads" || exit
f=$(ls -t ./*.[jJ][nN][lL][pP] 2>/dev/null | head -1)
if [ -n "$f" ]; then exec ipmi-jnlp "$f"; fi
exec xterm -geometry 58x5 -e sh -c 'echo "Save a .jnlp file in Downloads first."; sleep 5'
GUEST_FILE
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
    cat >root/usr/share/applications/ipmi-java.desktop <<'GUEST_FILE'
[Desktop Entry]
Type=Application
Name=Java Web Start
Exec=/usr/local/bin/ipmi-jnlp %f
MimeType=application/x-java-jnlp-file;
GUEST_FILE
}

write_boot_menu() {
    local mode option
    {
        printf 'DEFAULT ipmi\nPROMPT 1\n'
        printf 'SAY IPMI Mini %s | Enter: normal | esxi65: Other Linux 64-bit | x11 | vesa\n' "$VERSION"
        printf 'TIMEOUT 30\n'
        for mode in ipmi esxi65 x11 vesa; do
            case $mode in
                ipmi)   option= ;;
                esxi65) option=' ipmi_esxi65' ;;
                x11)    option=' ipmi_x11' ;;
                vesa)   option=' vesa' ;;
            esac
            printf 'LABEL %s\n KERNEL /live/vmlinuz\n' "$mode"
            printf ' APPEND initrd=/live/ipmi.gz console=tty0 console=ttyS0,115200 net.ifnames=0 quiet loglevel=3%s\n' "$option"
        done
    } >iso/isolinux/isolinux.cfg
}

validate_root() {
    local file exceptions
    chmod 755 root/init root/usr/local/bin/* root/usr/sbin/shutdown
    for file in root/init root/usr/local/bin/* root/usr/sbin/shutdown; do
        case ${file##*/} in droppriv|ipmi-address) continue ;; esac
        sh -n "$file"
    done
    for file in root/usr/local/bin/{droppriv,ipmi-address} root/usr/bin/{busybox,jwm,yad,xterm,xmessage,vmtoolsd} \
                root/opt/jre1.8.0_121/bin/{java,javaws,jcontrol} root/opt/firefox/firefox root/usr/lib/xorg/Xorg root/init; do
        [[ -x $file ]] || die "Missing executable: $file"
    done
    exceptions=$(find root -name exception.sites -print -quit)
    [[ -z $exceptions ]] || die "Unexpected Java exception list: $exceptions"
}

pack_initramfs() {
    (
        cd root
        find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0 --quiet | pigz -n -4 -p 4
    ) >iso/live/ipmi.gz
    gzip -t iso/live/ipmi.gz
}

create_iso() {
    xorriso -as mkisofs -quiet -R -V IPMI_MINI -b isolinux/isolinux.bin -c isolinux/boot.cat \
        -no-emul-boot -boot-load-size 4 -boot-info-table -o result.iso iso
    xorriso -report_about WARNING -indev result.iso -report_el_torito plain >boot.txt
    grep -Eq 'BIOS[[:space:]]+y' boot.txt || die 'Missing bootable BIOS entry.'
    local size
    size=$(stat -c %s result.iso)
    (( size <= 512 * 1024 * 1024 )) || die 'ISO exceeds 512 MiB.'
    # Publish only a verified file. A competing build must never be overwritten.
    ln -T result.iso "$out"
    printf 'Built %s (%s bytes)\n' "$out" "$size"
    sha256sum "$out"
}

main() {
    parse_args "$@"
    project=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
    check_inputs
    prepare_workspace
    echo '[1/5] Verifying source files'
    prepare_sources
    echo '[2/5] Extracting Debian Live'
    extract_live
    echo '[3/5] Assembling the guest filesystem'
    assemble_root
    install_vmware_tools
    install_panel
    write_guest_files
    write_boot_menu
    validate_root
    echo '[4/5] Packing the initramfs'
    pack_initramfs
    echo '[5/5] Creating and verifying the ISO'
    create_iso
}

main "$@"
