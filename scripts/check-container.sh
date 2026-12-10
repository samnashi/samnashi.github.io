#!/usr/bin/env bash
# scripts/check-container.sh — inspect an existing Jekyll image or container
# and say what needs updating. Reads only; changes nothing.
#
#   scripts/check-container.sh <container-or-image>
#   scripts/check-container.sh old-blog-jekyll-1
#   scripts/check-container.sh blog-jekyll:local
set -uo pipefail
target="${1:?usage: scripts/check-container.sh <container-or-image>}"

say() { printf '%-9s %s\n' "$1" "$2"; }
line() { printf '%s\n' "------------------------------------------------------------"; }

# 1. Container or image? A container also tells us how it was started.
if docker container inspect "$target" >/dev/null 2>&1; then
  image="$(docker container inspect --format '{{.Image}}' "$target")"
  line; echo "CONTAINER $target  (image: $(docker container inspect --format '{{.Config.Image}}' "$target"))"

  ports="$(docker container inspect --format '{{range $p, $b := .HostConfig.PortBindings}}{{range $b}}{{$p}}->{{if .HostIp}}{{.HostIp}}{{else}}0.0.0.0{{end}}:{{.HostPort}} {{end}}{{end}}' "$target")"
  say "Ports:" "${ports:-none}"
  case "$ports" in
    *"0.0.0.0"*|*"::"*) say "  FIX" "a port is open to your whole network; bind it to 127.0.0.1" ;;
  esac

  mounts="$(docker container inspect --format '{{range .Mounts}}{{.Source}} {{end}}' "$target")"
  case "$mounts" in
    *docker.sock*) say "  FIX" "the Docker socket is mounted: that is root on your PC" ;;
  esac
  case "$mounts" in
    *.ssh*|*.gitconfig*|*.git-credentials*|*.config/gh*) say "  CHECK" "credentials are mounted: $mounts" ;;
  esac

  # Names only, never values.
  secrets="$(docker container inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$target" \
             | cut -d= -f1 | grep -iE 'token|secret|passw|key|cred|auth' | tr '\n' ' ')"
  [ -n "$secrets" ] && say "  CHECK" "secret-like variables: $secrets(rotate them if this image was ever shared)"
else
  image="$target"
  line; echo "IMAGE $target"
fi

say "Built:" "$(docker image inspect --format '{{.Created}}' "$image" | cut -c1-10)"
leaks="$(docker image history --no-trunc --format '{{.CreatedBy}}' "$image" 2>/dev/null \
         | grep -cE 'ghp_|github_pat_|gho_|ghs_|glpat-|AKIA[0-9A-Z]{16}' || true)"
[ "${leaks:-0}" -gt 0 ] && say "  FIX" "$leaks build step(s) contain what looks like a token; revoke it on GitHub"

# 2. Look inside, with no network and no privileges.
line
docker run --rm --network none --cap-drop ALL --entrypoint sh "$image" -c '
  . /etc/os-release 2>/dev/null; printf "%-9s %s\n" "OS:" "${PRETTY_NAME:-unknown}"
  case "${VERSION_CODENAME:-}" in
    buster|bullseye) printf "%-9s %s\n" "  FIX" "this Debian release no longer gets security updates" ;;
  esac
  command -v ruby >/dev/null || { echo "No ruby in this image."; exit 0; }
  ruby -e "
    v = Gem::Version.new(RUBY_VERSION)
    series = RUBY_VERSION.split(%q(.))[0, 2].join(%q(.))
    fixed = { %q(4.0) => %q(4.0.10), %q(3.4) => %q(3.4.13), %q(3.3) => %q(3.3.14) }
    printf(%q(%-9s %s%s), %q(Ruby:), RUBY_VERSION, 10.chr)
    if !fixed.key?(series)
      puts %q(  FIX      this Ruby series gets no fixes; rebuild on ruby:3.4)
    elsif v < Gem::Version.new(fixed[series])
      puts %q(  FIX      older than ) + fixed[series] + %q( (Nov 2026 security fixes); rebuild)
    end
    puts %q(  NOTE     3.3 is security-only and ends ~March 2027; move to 3.4) if series == %q(3.3)
    begin
      require %q(bundler)
      printf(%q(%-9s %s%s), %q(Bundler:), Bundler::VERSION, 10.chr)
      puts %q(  NOTE     no cooldown support before 4.0.13) if Gem::Version.new(Bundler::VERSION) < Gem::Version.new(%q(4.0.13))
    rescue LoadError
      puts %q(Bundler:  not installed)
    end
    begin
      require %q(resolv)
      rv = defined?(Resolv::VERSION) ? Resolv::VERSION : %q(unknown)
      printf(%q(%-9s %s%s), %q(resolv:), rv, 10.chr)
    rescue LoadError
    end
  "
  jekyll_v="$(jekyll -v 2>/dev/null)"; printf "%-9s %s\n" "Jekyll:" "${jekyll_v:-not on PATH}"
'

# 3. Pending OS security updates (needs network; reads package lists only).
line
pending="$(docker run --rm --user 0 --entrypoint sh "$image" -c '
  if command -v apt-get >/dev/null; then
    apt-get update -qq >/dev/null 2>&1 && apt list --upgradable 2>/dev/null | grep -c upgradable
  elif command -v apk >/dev/null; then
    apk update -q >/dev/null 2>&1 && apk list -u 2>/dev/null | wc -l
  fi' 2>/dev/null)"
say "OS pkgs:" "${pending:-?} package(s) have newer versions"
if [ "${pending:-0}" -gt 0 ] 2>/dev/null; then
  say "  FIX" "rebuild on a newer base image: if the Dockerfile pins a digest, update it"
  say "" "first (merge Dependabot's Docker PR), then: docker compose build --pull --no-cache jekyll"
fi
line
