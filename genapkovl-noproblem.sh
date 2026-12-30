#!/bin/sh -e
# Creates the overlay that configures No Problem OS on first boot.
T=$(mktemp -d)
mkdir -p "$T/etc/apk" "$T/etc/local.d" "$T/opt/np"
printf '%s\n' alpine-base cage foot python3 polkit seatd doas networkmanager networkmanager-cli networkmanager-wifi wpa_supplicant bluez modemmanager greetd font-dejavu dbus eudev udev-init-scripts mesa-dri-gallium linux-firmware-radeon linux-firmware-i915 seatd-openrc networkmanager-openrc bluez-openrc modemmanager-openrc greetd-openrc dbus-openrc > "$T/etc/apk/world"
echo noproblem > "$T/etc/hostname"
cp "$NP_DIR/index.html" "$NP_DIR/helper.py" "$NP_DIR/install.sh" "$T/opt/np/"
[ ! -f "$NP_DIR/icon-192.png" ] || cp "$NP_DIR/icon-192.png" "$T/opt/np/"
cat > "$T/etc/local.d/noproblem.start" <<'BOOT'
#!/bin/sh
exec >/var/log/noproblem.log 2>&1
# Let the App Store reach Alpine's online package repositories.
V=$(cut -d. -f1,2 /etc/alpine-release)
for r in main community; do echo "https://dl-cdn.alpinelinux.org/alpine/v$V/$r" >> /etc/apk/repositories; done
(until apk update; do sleep 15; done) &
# Install the local desktop/API configuration without repeating package installs.
sed '/^apk /d' /opt/np/install.sh > /opt/np/offline.sh
sh /opt/np/offline.sh
# Start hardware services; greetd launches the desktop as the unprivileged np user.
for s in dbus seatd networkmanager bluetooth modemmanager; do rc-service "$s" start || true; done
rc-service greetd start || true
BOOT
chmod 755 "$T/etc/local.d/noproblem.start"
add() { mkdir -p "$T/etc/runlevels/$2"; ln -sf "/etc/init.d/$1" "$T/etc/runlevels/$2/$1"; }
for s in devfs dmesg mdev hwdrivers modloop; do add "$s" sysinit; done
for s in hwclock modules sysctl hostname bootmisc syslog; do add "$s" boot; done
for s in mount-ro killprocs savecache; do add "$s" shutdown; done
add local default
tar -c -C "$T" etc opt | gzip -9n > "$1.apkovl.tar.gz"
