# Installing PNimRP

## 1. Debian / antiX / MX Linux (`.deb`)
Download `pnimrp_<version>_amd64.deb` from [GitHub Releases](https://github.com/antonl-dev/pnimrp/releases):

```bash
sudo dpkg -i pnimrp_*.deb
sudo apt-get install -f
pnimrp
```

## 2. Standalone Single-File Binary (Any Linux x86_64)
Download `pnimrp-linux-x86_64` from [GitHub Releases](https://github.com/antonl-dev/pnimrp/releases) (all curated stations and configs are compiled inside):

```bash
chmod +x pnimrp-linux-x86_64
./pnimrp-linux-x86_64
```

*(Requires `libmpv2` or `libmpv1` installed on your system.)*

## 3. Build from Source
Requirements: Nim >= 2.0, `libmpv-dev` (or `libvlc-dev` for `-d:vlc`).

```bash
git clone https://github.com/antonl-dev/pnimrp.git
cd pnimrp

# Standard build (uses external assets/)
make build

# Single-file binary with embedded assets
make embedded

# System-wide install (/usr/bin/pnimrp + /usr/share/pnimrp/assets)
sudo make install

# Build a .deb package locally
make deb

# Show all build targets and -d: flags
make help
```

### Build Flags
| Flag | Effect |
| :--- | :--- |
| *(default)* | Full build (`libmpv`, status cache, SSL, online search, volume fade) |
| `-d:vlc` | Use `libvlc` backend instead of `libmpv` |
| `-d:embedAssets` | Bake `assets/` into a single standalone binary |
| `-d:simple` | Minimal build (`jsmn`, no SSL/cache/metadata/online search) |
| `-d:noEmoji` | Force ASCII indicators instead of emojis |
| `-d:dev` | Debug build (disables `-d:release`) |
