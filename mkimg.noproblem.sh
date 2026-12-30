profile_noproblem() {
	profile_standard
	profile_abbrev="np"
	title="No Problem OS"
	arch="x86_64"
	apks="$apks alpine-base cage chromium python3 foot polkit seatd doas networkmanager networkmanager-cli networkmanager-wifi wpa_supplicant bluez modemmanager greetd font-dejavu dbus eudev udev-init-scripts mesa-dri-gallium mesa-vulkan-ati linux-firmware-amdgpu linux-firmware-radeon linux-firmware-nvidia seatd-openrc networkmanager-openrc bluez-openrc modemmanager-openrc greetd-openrc dbus-openrc"
	apkovl="genapkovl-noproblem.sh"
}
