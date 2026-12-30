#!/bin/sh
# Configure No Problem OS on an existing Alpine/postmarketOS installation.
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sh install.sh"; exit 1; }
command -v apk >/dev/null 2>&1 || { echo "This installer requires Alpine Linux or postmarketOS (apk)."; exit 1; }
cd "$(dirname "$0")"

# Keep the bootable base small. Chromium is optional and can be installed later.
apk update
apk add cage foot python3 polkit seatd doas networkmanager bluez modemmanager greetd font-dejavu
apk add seatd-openrc networkmanager-openrc bluez-openrc modemmanager-openrc greetd-openrc || true

id np >/dev/null 2>&1 || adduser -D np
for g in video input seat audio plugdev bluetooth; do
  if grep -q "^${g}:" /etc/group; then addgroup np "$g" || true; fi
done
install -d -m755 /usr/share/noproblem
install -m644 index.html helper.py /usr/share/noproblem/
[ ! -f icon-192.png ] || install -m644 icon-192.png /usr/share/noproblem/

install -d -m750 /etc/doas.d
echo 'permit nopass np as root cmd apk args add *' > /etc/doas.d/noproblem.conf
chmod 600 /etc/doas.d/noproblem.conf

install -d -m755 /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/50-noproblem.rules <<'PK'
polkit.addRule(function(action, subject) {
  if (subject.user == "np" && (
      action.id.indexOf("org.freedesktop.NetworkManager.") === 0 ||
      action.id.indexOf("org.freedesktop.ModemManager1.") === 0)) {
    return polkit.Result.YES;
  }
});
PK

cat > /usr/bin/noproblem <<'RUN'
#!/bin/sh
set -eu
export XDG_RUNTIME_DIR=/tmp/np-run
install -d -m700 "$XDG_RUNTIME_DIR"
python3 /usr/share/noproblem/helper.py &
if command -v chromium >/dev/null 2>&1; then
  exec cage -- chromium --ozone-platform=wayland --kiosk --no-first-run http://127.0.0.1:8123/index.html
else
  exec cage -- foot
fi
RUN
chmod 755 /usr/bin/noproblem

install -d -m755 /etc/greetd
[ ! -f /etc/greetd/config.toml ] || cp /etc/greetd/config.toml /etc/greetd/config.toml.noproblem-backup
cat > /etc/greetd/config.toml <<'CFG'
[terminal]
vt = 7
[default_session]
command = "/usr/bin/noproblem"
user = "np"
CFG

if command -v rc-update >/dev/null 2>&1; then
  for s in seatd networkmanager bluetooth modemmanager greetd; do rc-update add "$s" default || true; done
fi
if command -v systemctl >/dev/null 2>&1; then
  for s in NetworkManager bluetooth ModemManager greetd; do systemctl enable "$s" || true; done
fi
cat <<'DONE'
No Problem OS desktop configuration installed.
Chromium is optional: install it later with `doas apk add chromium`.
Reboot to start the desktop. Without Chromium, the system opens a terminal.
DONE
