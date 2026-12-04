# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Node.js JavaScript runtime (prebuilt binary)"
HOMEPAGE="https://nodejs.org/"
LICENSE="MIT"

SRC_URI="
	amd64? ( https://nodejs.org/dist/v${PV}/node-v${PV}-linux-x64.tar.xz )
	arm64? ( https://nodejs.org/dist/v${PV}/node-v${PV}-linux-arm64.tar.xz )
"

RESTRICT="primaryuri strip"

QA_PRESTRIPPED="
	/usr/lib/node-v${PV}/bin/node
"

SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE=""

S="${WORKDIR}"

src_unpack() {
	default
	local node_arch
	case ${ARCH} in
		amd64) node_arch="x64" ;;
		arm64) node_arch="arm64" ;;
		*) die "Unsupported ARCH: ${ARCH}" ;;
	esac
	mv "node-v${PV}-linux-${node_arch}" "node-v${PV}" || die
}

src_install() {
	local nd="node-v${PV}"

	# install into a versioned libdir to avoid collisions
	insinto "/usr/lib/node-v${PV}"
	doins -r "${nd}"/include
	doins -r "${nd}"/lib
	doins -r "${nd}"/share

	exeinto "/usr/lib/node-v${PV}/bin"
	doexe "${nd}"/bin/node

	# symlinks into /usr/bin
	dosym "../lib/node-v${PV}/bin/node" "/usr/bin/node"
	dosym "../lib/node-v${PV}/bin/node" "/usr/bin/nodejs"

	# npm / npx / corepack ship as JS scripts — just symlink them
	local script
	for script in npm npx corepack; do
		if [[ -f "${nd}/bin/${script}" ]]; then
			dosym "../lib/node-v${PV}/bin/${script}" "/usr/bin/${script}"
			insinto "/usr/lib/node-v${PV}/bin"
			doins "${nd}/bin/${script}"
			fperms 0755 "/usr/lib/node-v${PV}/bin/${script}"
		fi
	done
}

pkg_postinst() {
	einfo "node $(node --version 2>/dev/null) installed."
	einfo "npm, npx and corepack are available if bundled in this release."
}
