# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit xdg

DESCRIPTION="Claude Desktop — AI assistant by Anthropic"
HOMEPAGE="https://claude.ai"

LICENSE="Anthropic-TOS"
SLOT="0"
IUSE="cowork global-shortcuts"
PROPERTIES="live"
RESTRICT="bindist mirror strip network-sandbox"

QA_PREBUILT="*"

RDEPEND="
	app-accessibility/at-spi2-core:2
	app-crypt/libsecret
	dev-libs/glib:2
	dev-libs/nss
	media-libs/mesa
	sys-apps/dbus
	sys-apps/xdg-desktop-portal
	x11-libs/gtk+:3
	x11-libs/libdrm
	x11-libs/libnotify
	x11-libs/libxcb
	x11-libs/libxkbcommon
	x11-libs/libXtst
	x11-misc/xdg-utils
	|| (
		sys-apps/xdg-desktop-portal-gtk
		gnome-extra/xdg-desktop-portal-gnome
		kde-plasma/xdg-desktop-portal-kde
	)
	cowork? (
		amd64? (
			app-emulation/qemu[qemu_softmmu_targets_x86_64]
			sys-firmware/edk2-ovmf
		)
		arm64? (
			app-emulation/qemu[qemu_softmmu_targets_aarch64]
		)
	)
"
BDEPEND="app-arch/dpkg"

S="${WORKDIR}/data"

src_unpack() {
	local arch
	case ${ARCH} in
		amd64) arch="amd64" ;;
		arm64) arch="arm64" ;;
		*) die "Unsupported architecture: ${ARCH}" ;;
	esac

	# Fetch latest package path from apt repo index
	einfo "Fetching package index for ${arch}..."
	local index_url="https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-${arch}/Packages"
	local pkg_path
	pkg_path=$(curl -sfL "${index_url}" \
		| grep '^Filename: pool/main/c/claude-desktop/claude-desktop_' \
		| sort -V | tail -n 1 | cut -d' ' -f2) \
		|| die "Failed to fetch package index"
	[[ -n ${pkg_path} ]] || die "No package found in repository index"

	einfo "Downloading ${pkg_path##*/}..."
	local deb="${T}/${PN}.deb"
	curl -fL -o "${deb}" \
		"https://downloads.claude.ai/claude-desktop/apt/stable/${pkg_path}" \
		|| die "Failed to download .deb"

	# Extract .deb → data.tar.*
	mkdir -p "${S}" || die
	cd "${T}" || die
	ar x "${deb}" || die "ar failed"
	cd "${S}" || die
	tar xf "${T}"/data.tar.* || die "data extract failed"
}

src_install() {
	# Main application tree (Electron app lives in usr/lib/claude-desktop/)
	if [[ -d usr ]]; then
		insinto /
		doins -r usr

		# Fix executable permissions on all ELF binaries and shared libs
		local f
		for f in usr/bin/*; do
			[[ -f ${f} ]] && fperms 0755 "/${f}"
		done

		local appdir="${ED}/usr/lib/claude-desktop"
		if [[ -d ${appdir} ]]; then
			# Main binary + helpers
			for f in claude-desktop chrome_crashpad_handler; do
				[[ -f ${appdir}/${f} ]] && chmod 0755 "${appdir}/${f}"
			done
			# chrome-sandbox needs suid for Chromium sandboxing
			[[ -f ${appdir}/chrome-sandbox ]] && chmod 4755 "${appdir}/chrome-sandbox"
			# ELF binaries in resources/ (disclaimer, claude-ssh-askpass, etc.)
			find "${appdir}/resources" -maxdepth 1 -type f -exec sh -c \
				'file -b "$1" | grep -q "^ELF " && chmod 0755 "$1"' _ {} \; 2>/dev/null
			# Shared libs
			find "${appdir}" -name '*.so*' -exec chmod 0755 {} + 2>/dev/null
		fi
	fi

	if [[ -d opt ]]; then
		insinto /
		doins -r opt

		local appdir="${ED}/opt"
		for f in claude-desktop chrome_crashpad_handler; do
			find "${appdir}" -name "${f}" -exec chmod 0755 {} + 2>/dev/null
		done
		find "${appdir}" -name 'chrome-sandbox' -exec chmod 4755 {} + 2>/dev/null
		# ELF binaries in resources/
		find "${appdir}" -path '*/resources/*' -maxdepth 4 -type f -exec sh -c \
			'file -b "$1" | grep -q "^ELF " && chmod 0755 "$1"' _ {} \; 2>/dev/null
		find "${appdir}" -name '*.so*' -exec chmod 0755 {} + 2>/dev/null

		# Symlink main binary if not already in /usr/bin
		if [[ ! -f usr/bin/claude-desktop ]]; then
			local bin
			bin=$(find "${ED}"/opt -maxdepth 3 -name 'claude-desktop' -type f | head -1)
			if [[ -n ${bin} ]]; then
				bin=${bin#"${ED}"}
				dosym "${bin}" /usr/bin/claude-desktop
			fi
		fi
	fi

	# Strip Debian apt repo config — not needed on Gentoo
	rm -rf "${ED}"/etc/apt 2>/dev/null
	rm -rf "${ED}"/etc/default 2>/dev/null
	rm -f "${ED}"/usr/share/keyrings/claude-desktop-archive-keyring.asc 2>/dev/null

	# Remove cowork VM binaries when USE=-cowork
	if ! use cowork; then
		local res="${ED}/usr/lib/claude-desktop/resources"
		rm -f "${res}"/cowork-linux-helper "${res}"/virtiofsd 2>/dev/null
		rm -rf "${res}"/cowork-fw 2>/dev/null
	fi

	# Patch .desktop files: disable GlobalShortcutsPortal unless USE=global-shortcuts
	if ! use global-shortcuts; then
		local desktop
		for desktop in "${ED}"/usr/share/applications/*.desktop; do
			[[ -f ${desktop} ]] || continue
			sed -i 's|Exec=claude-desktop|Exec=claude-desktop --disable-features=GlobalShortcutsPortal|g' \
				"${desktop}" || die "Failed to patch ${desktop}"
		done
	fi
}

pkg_postinst() {
	xdg_desktop_database_update
	xdg_icon_cache_update

	if use cowork; then
		elog "For Cowork support, ensure your user is in the 'kvm' group:"
		elog "  usermod -aG kvm \${USER}"
		elog "and that vhost_vsock module is loaded:"
		elog "  modprobe vhost_vsock"
	fi
}

pkg_postrm() {
	xdg_desktop_database_update
	xdg_icon_cache_update
}
