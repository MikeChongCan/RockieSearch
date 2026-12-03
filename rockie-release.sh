#!/bin/bash
# Builds, signs, notarises and publishes RockieSearch (fork-only; see
# FORK.md). Upstream releases with ./build.sh release ship and ./publish.sh
# by hand; this does the whole thing for the fork, including a Sparkle
# appcast and a GitHub release.
#
#   ./rockie-release.sh              build both chips, notarise, publish
#   ./rockie-release.sh --skip-build use what is already in build/ and
#                                    build/intel/ (the appcasts are remade)
#
# The DMG and the ZIP hold RockieSearch.app (build.sh copies the signed
# build/Search.app under the brand's name), so it never replaces an
# installed upstream Search.app. build/Search.app stays for the tests.
#
# Needs, once: a Developer ID Application certificate for the team in
# brand.env, `asc` signed in with the profile brand.env names, `gh`
# authenticated as a user who can push MikeChongCan/RockieSearch, and the
# Sparkle signing key in the login keychain (sign_update finds it).
set -euo pipefail

cd "$(dirname "$0")"
[ -f brand.env ] || { echo "brand.env is missing — this is the fork's own release script" >&2; exit 1; }
# shellcheck disable=SC1091
. ./brand.env

SKIP_BUILD=0
[ "${1:-}" = "--skip-build" ] && SKIP_BUILD=1
[ $# -gt 1 ] && { echo "usage: ./rockie-release.sh [--skip-build]" >&2; exit 1; }

REPO="MikeChongCan/RockieSearch"
VERSION="$(tr -d '[:space:]' < VERSION)"
SPARKLE_TOOLS=".build/sparkle-tools"
SIGN_UPDATE="$SPARKLE_TOOLS/bin/sign_update"

# 1. Sparkle's tools, for sign_update. Downloaded once, under .build/, which
#    is git-ignored. The version matches Package.swift's binary target.
if [ ! -x "$SIGN_UPDATE" ]; then
  echo "== Sparkle 2.10.1 tools"
  mkdir -p "$SPARKLE_TOOLS"
  TARBALL="$SPARKLE_TOOLS/Sparkle-2.10.1.tar.xz"
  [ -f "$TARBALL" ] || curl -fsSL -o "$TARBALL" \
    "https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz"
  tar -xJf "$TARBALL" -C "$SPARKLE_TOOLS"
fi
[ -x "$SIGN_UPDATE" ] || { echo "sign_update is not in $SPARKLE_TOOLS" >&2; exit 1; }

# 2. Both chips. `ship` makes the DMG, the ZIP, build/<chip>/appcast.json and
#    the notarised devtools packages, in one run each.
if [ "$SKIP_BUILD" = 0 ]; then
  echo "== building arm64"
  ROCKIE=1 SEARCH_ALLOW_NO_PASSKEYS=1 ./build.sh release ship
  echo "== building x86_64"
  ROCKIE=1 SEARCH_ARCH=x86_64 SEARCH_ALLOW_NO_PASSKEYS=1 ./build.sh release ship
fi

# 3. The site: the files themselves, by chip, into build/site and
#    build/site/intel. publish.sh checks each against the signed appcast
#    before copying anything.
echo "== assembling build/site"
rm -rf build/site
ROCKIE=1 ./publish.sh build/site
ROCKIE=1 SEARCH_ARCH=x86_64 ./publish.sh build/site

# 4. A Sparkle appcast per chip, from the ZIP's own signature and the notes
#    build.sh already wrote into appcast.json.
write_appcast() {
  local FROM="$1" SUB="$2" NOTES SIGNATURE LENGTH BUILD MINIMUM
  local APPCAST="$FROM/appcast.xml"
  local ZIP="$FROM/Search.zip"
  [ -f "$ZIP" ] || { echo "$ZIP is missing — build it first" >&2; exit 1; }
  NOTES="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("notes",""))' "$FROM/appcast.json")"
  MINIMUM="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("minimumSystemVersion","14.0"))' "$FROM/appcast.json")"
  # CFBundleVersion out of the ZIP's own Info.plist, so the appcast names the
  # build the archive really holds.
  local UNPACK
  UNPACK="$(mktemp -d)"
  ditto -x -k "$ZIP" "$UNPACK"
  BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$UNPACK/$BRAND_NAME.app/Contents/Info.plist")"
  rm -rf "$UNPACK"
  # sign_update prints: sparkle:edSignature="…" length="…"
  SIGNATURE="$("$SIGN_UPDATE" "$ZIP")"
  LENGTH="$(printf '%s' "$SIGNATURE" | sed -n 's/.*length="\([0-9]*\)".*/\1/p')"
  SIGNATURE="$(printf '%s' "$SIGNATURE" | sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p')"
  [ -n "$SIGNATURE" ] && [ -n "$LENGTH" ] || { echo "sign_update said nothing useful for $ZIP" >&2; exit 1; }
  cat > "$APPCAST" <<XML
<?xml version="1.0" standalone="yes"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$BRAND_NAME</title>
    <link>$BRAND_SITE</link>
    <description>Most recent changes to $BRAND_NAME.</description>
    <language>en</language>
    <item>
      <title>$BRAND_NAME $VERSION</title>
      <pubDate>$(date -R)</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MINIMUM</sparkle:minimumSystemVersion>
      <description><![CDATA[$NOTES]]></description>
      <enclosure url="$BRAND_SITE$SUB/Search.zip"
                 sparkle:edSignature="$SIGNATURE"
                 length="$LENGTH"
                 type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
  cp "$APPCAST" "build/site$SUB/appcast.xml"
  echo "wrote: build/site$SUB/appcast.xml ($VERSION, build $BUILD)"
}
echo "== writing appcasts"
write_appcast build ""
write_appcast build/intel "/intel"

# 5. The DMG under the name people download, and a page with two links.
cp build/Search.dmg build/site/RockieSearch.dmg
cp build/intel/Search.dmg build/site/intel/RockieSearch.dmg
cat > build/site/index.html <<HTML
<!doctype html>
<meta charset="utf-8">
<title>$BRAND_NAME</title>
<style>
  body { font: 16px -apple-system, system-ui, sans-serif; max-width: 34em;
         margin: 12vh auto; padding: 0 1.5em; color: #1c1c1e; }
  h1 { font-size: 2em; margin-bottom: 0.2em; }
  p  { color: #48484a; }
  a  { display: inline-block; margin: 0.4em 0.6em 0.4em 0; padding: 0.6em 1.1em;
       background: #1c1c1e; color: #fff; border-radius: 8px; text-decoration: none; }
  small { color: #8e8e93; }
</style>
<h1>$BRAND_NAME</h1>
<p>Version $VERSION. $BRAND_NAME is a fork of Search, re-released by $BRAND_MAKER.</p>
<p>
  <a href="RockieSearch.dmg">Download for Apple Silicon</a>
  <a href="intel/RockieSearch.dmg">Download for Intel</a>
</p>
<p><small>Updates are delivered by Sparkle. <a href="appcast.xml" style="background:none;color:#48484a;padding:0;margin:0;text-decoration:underline">Appcast</a>.</small></p>
HTML

# 6. The site, as one commit on an orphan gh-pages branch, force-pushed: the
#    history of a folder of binaries is worth nothing and weighs a lot.
echo "== publishing gh-pages"
export GH_TOKEN="$(gh auth token -u MikeChongCan)"
SITE="$(mktemp -d)"
cp -R build/site/. "$SITE/"
(
  cd "$SITE"
  git init -q
  git checkout -q -b gh-pages
  git add -A
  git -c user.name="RockieStar" -c user.email="rockie@rockiestar.local" \
      commit -q -m "$BRAND_NAME $VERSION"
  git remote add origin "https://github.com/$REPO.git"
  git -c credential.helper= \
      -c "credential.helper=!f(){ echo username=x-access-token; echo password=\$GH_TOKEN; }; f" \
      push -q --force origin gh-pages
)
rm -rf "$SITE"

# 7. A GitHub release, so there is a place people land that is not the site.
echo "== GitHub release"
ASSETS="$(mktemp -d)"
cp build/site/RockieSearch.dmg "$ASSETS/RockieSearch-$VERSION-arm64.dmg"
cp build/site/intel/RockieSearch.dmg "$ASSETS/RockieSearch-$VERSION-intel.dmg"
gh release create "rockie-v$VERSION" \
  "$ASSETS/RockieSearch-$VERSION-arm64.dmg" \
  "$ASSETS/RockieSearch-$VERSION-intel.dmg" \
  --repo "$REPO" --title "$BRAND_NAME $VERSION" --notes "$(cat NOTES.md 2>/dev/null | head -40 || true)" \
  || gh release upload "rockie-v$VERSION" \
       "$ASSETS/RockieSearch-$VERSION-arm64.dmg" \
       "$ASSETS/RockieSearch-$VERSION-intel.dmg" \
       --repo "$REPO" --clobber
rm -rf "$ASSETS"

# 8. Pages, from gh-pages, the first time only. "already exists" is fine.
echo "== GitHub Pages"
gh api "repos/$REPO/pages" -X POST -f "source[branch]=gh-pages" -f "source[path]=/" \
  >/dev/null 2>&1 || echo "note: Pages is already on, or could not be turned on here"

echo "released: $BRAND_NAME $VERSION — $BRAND_SITE"
