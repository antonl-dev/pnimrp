PREFIX ?= /usr
DESTDIR ?=
VERSION ?= 0.3.1
ARCH ?= $(shell dpkg --print-architecture 2>/dev/null || uname -m)
DEB_STAGE = build-deb/pnimrp_$(VERSION)_$(ARCH)

.PHONY: all build vlc simple embedded install uninstall deb clean help

all: build

help:
	@echo "PNimRP Build Targets:"
	@echo "  make build     - Default release build (libmpv + external assets)"
	@echo "  make vlc       - Build with libvlc backend (-d:vlc)"
	@echo "  make simple    - Minimal build without cache/SSL/online search (-d:simple)"
	@echo "  make embedded  - Single-file binary with compiled-in assets (-d:embedAssets)"
	@echo "  make install   - Install to PREFIX (default: /usr)"
	@echo "  make deb       - Build Debian/antiX .deb package"
	@echo "  make clean     - Remove build artifacts"
	@echo ""
	@echo "Optional Nim -d: flags:"
	@echo "  -d:vlc         Use libvlc instead of libmpv"
	@echo "  -d:embedAssets Embed assets/ inside the binary"
	@echo "  -d:simple      Minimal build (jsmn, no SSL/statuscache/metadata)"
	@echo "  -d:noEmoji     Force ASCII indicators instead of emojis"
	@echo "  -d:dev         Debug build (disables -d:release)"

build:
	nim c pnimrp.nim

vlc:
	nim c -d:vlc pnimrp.nim

simple:
	nim c -d:simple pnimrp.nim

embedded:
	nim c -d:embedAssets pnimrp.nim

install: build
	install -Dm755 pnimrp $(DESTDIR)$(PREFIX)/bin/pnimrp
	install -d $(DESTDIR)$(PREFIX)/share/pnimrp/assets
	cp -r assets/* $(DESTDIR)$(PREFIX)/share/pnimrp/assets/
	rm -rf $(DESTDIR)$(PREFIX)/share/pnimrp/assets/stations/deadStation
	install -Dm644 pnimrp.desktop $(DESTDIR)$(PREFIX)/share/applications/pnimrp.desktop

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/pnimrp
	rm -rf $(DESTDIR)$(PREFIX)/share/pnimrp
	rm -f $(DESTDIR)$(PREFIX)/share/applications/pnimrp.desktop

deb: build
	rm -rf build-deb
	$(MAKE) install DESTDIR=$(CURDIR)/$(DEB_STAGE) PREFIX=/usr
	install -d $(DEB_STAGE)/DEBIAN
	printf 'Package: pnimrp\n' > $(DEB_STAGE)/DEBIAN/control
	printf 'Version: %s\n' "$(VERSION)" >> $(DEB_STAGE)/DEBIAN/control
	printf 'Section: sound\n' >> $(DEB_STAGE)/DEBIAN/control
	printf 'Priority: optional\n' >> $(DEB_STAGE)/DEBIAN/control
	printf 'Architecture: %s\n' "$(ARCH)" >> $(DEB_STAGE)/DEBIAN/control
	printf 'Maintainer: antonl-dev\n' >> $(DEB_STAGE)/DEBIAN/control
	printf 'Depends: libmpv2 | libmpv1\n' >> $(DEB_STAGE)/DEBIAN/control
	printf 'Description: Poor Man'\''s Radio Player in Nim\n' >> $(DEB_STAGE)/DEBIAN/control
	printf ' Lightweight, fast terminal internet radio player inspired by pmrp,\n' >> $(DEB_STAGE)/DEBIAN/control
	printf ' featuring 2200+ curated stations, 10-band EQ, bitrate switching,\n' >> $(DEB_STAGE)/DEBIAN/control
	printf ' favorites, and non-blocking live status checks.\n' >> $(DEB_STAGE)/DEBIAN/control
	dpkg-deb --build --root-owner-group $(DEB_STAGE) pnimrp_$(VERSION)_$(ARCH).deb
	rm -rf build-deb

clean:
	rm -rf pnimrp build-deb *.deb
