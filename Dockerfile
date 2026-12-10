# Two stages: "gems" has compilers and builds the gems; the final stage copies
# only the finished gems, so no compiler ships in the image you actually run.
#
# The digest pins exact image content. It was taken from the official Docker
# library's records on 9 Dec 2026; Dependabot opens a PR when a newer build
# exists. Check it yourself with:
#   docker buildx imagetools inspect ruby:3.4.13-slim-trixie
# Both FROM lines must use the same tag and digest.

# ---------- Stage 1: build the gems ----------
FROM ruby:3.4.13-slim-trixie@sha256:d1495ff8630c2f86d61f9bda1b8951851f90274aa840c7e62e97876f7c4b3130 AS gems

RUN apt-get update -qq \
 && apt-get install -y --no-install-recommends build-essential \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /build
COPY Gemfile Gemfile.lock ./

# Frozen = install exactly what Gemfile.lock says; never re-resolve during a build.
ENV BUNDLE_FROZEN=true
RUN BUNDLER_VERSION="$(awk '/^BUNDLED WITH/{getline; gsub(/ /, ""); print}' Gemfile.lock)" \
 && test -n "$BUNDLER_VERSION" \
 && gem install bundler -v "$BUNDLER_VERSION" --no-document \
 && bundle install --jobs 4 \
 && rm -rf /usr/local/bundle/cache

# ---------- Stage 2: the image you run ----------
FROM ruby:3.4.13-slim-trixie@sha256:d1495ff8630c2f86d61f9bda1b8951851f90274aa840c7e62e97876f7c4b3130

# git: Chirpy's "last modified" hook reads git history.
# curl: pulls in libcurl, which html-proofer needs at runtime.
RUN apt-get update -qq \
 && apt-get install -y --no-install-recommends git curl \
 && rm -rf /var/lib/apt/lists/*

# Gems arrive owned by root: your user can run them but not modify them.
COPY --from=gems /usr/local/bundle /usr/local/bundle

ARG UID=1000
ARG GID=1000
RUN groupadd --non-unique --gid "$GID" jekyll \
 && useradd --non-unique --uid "$UID" --gid "$GID" --create-home jekyll

ENV BUNDLE_FROZEN=true \
    BUNDLE_GEMFILE=/srv/jekyll/Gemfile
USER jekyll
WORKDIR /srv/jekyll

EXPOSE 4000 35729
CMD ["bundle", "exec", "jekyll", "serve", "--host", "0.0.0.0", "--livereload"]
