# T3 Code's glibc check after packaging fails on any readelf warning, and Ubuntu 22.04's readelf warns that it can't load
# the split debug info of the bundled libvulkan. Only that warning goes; the check still reads the glibc each file needs.
cat > /usr/local/bin/readelf <<'WRAPPER'
#!/bin/bash
exec 3>&1
/usr/bin/readelf "$@" 2>&1 >&3 3>&- | grep -v 'Warning: Unable to load dwo file' >&2
exit "${PIPESTATUS[0]}"
WRAPPER
chmod +x /usr/local/bin/readelf

cp .env.example .env   # the public addresses and ids for signing in and the relay; without them the app has neither
pnpm install --frozen-lockfile
# The source of a release still has the version before it.
node scripts/update-release-package-versions.ts "$VERSION"
pnpm exec node scripts/build-desktop-artifact.ts --platform linux --target deb --arch "$ARCH" \
  --build-version "$VERSION" --output-dir "$PWD/packages-out"
cp packages-out/*.deb "$OUT/"
