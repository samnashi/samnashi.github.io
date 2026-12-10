#!/usr/bin/env bash
# scripts/update-lock.sh — create or refresh Gemfile.lock in a throwaway container.
#
#   scripts/update-lock.sh            # first run: create the lock; later: refresh every gem
#   scripts/update-lock.sh jekyll     # refresh only the gems you name
#   scripts/update-lock.sh --sync     # after adding or removing a gem in Gemfile:
#                                     # lock just that change, keep every other version
#
# Only versions published at least COOLDOWN_DAYS ago are considered.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLER_VERSION="4.0.25"   # >= 4.0.13 (first version with cooldown)
COOLDOWN_DAYS=7

# Use exactly the Ruby image the Dockerfile uses (first "FROM ruby:..." line).
RUBY_IMAGE="$(awk '$1 == "FROM" && $2 ~ /^ruby:/ {print $2; exit}' Dockerfile)"
case "$RUBY_IMAGE" in
  *"<"*|"") echo "Fill in the ruby image digest in Dockerfile first." >&2; exit 1 ;;
esac

if [ ! -f Gemfile.lock ] || [ "${1:-}" = "--sync" ]; then
  # Resolve only what the Gemfile changed; locked versions stay as they are.
  # (--update can't name a gem that isn't in the lockfile yet.)
  set -- lock --cooldown "$COOLDOWN_DAYS"
else
  set -- lock --update "$@" --bundler "$BUNDLER_VERSION" --cooldown "$COOLDOWN_DAYS"
fi

docker run --rm \
  --user "$(id -u):$(id -g)" \
  --cap-drop ALL --security-opt no-new-privileges:true \
  --env HOME=/tmp --env GEM_HOME=/tmp/gems --env BUNDLE_APP_CONFIG=/tmp/bundle \
  --volume "$PWD:/srv/jekyll" --workdir /srv/jekyll \
  "$RUBY_IMAGE" \
  sh -c 'gem install bundler -v "$0" --no-document --silent && exec /tmp/gems/bin/bundle "$@"' \
  "$BUNDLER_VERSION" "$@"

echo "Gemfile.lock updated. Next: docker compose build jekyll"
