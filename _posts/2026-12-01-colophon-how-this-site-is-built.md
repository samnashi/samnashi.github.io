---
title: 'Colophon: How This Site Is Built'
date: 2026-12-01 09:00:00 +0000
categories: [Meta]
tags: [jekyll, github-pages, docker, ci-cd]
description: 'The engineering behind this site: a static build, a pinned and tested supply chain, and least-privilege deployment.'
image:        # e.g. /assets/img/posts/colophon/cover.png once the file exists
---

A short note on how this site is built, because how something is built is
itself a small data point about how I work.

## Stack

- **Static site generator:** [Jekyll](https://jekyllrb.com/) with the
  [Chirpy](https://github.com/cotes2020/jekyll-theme-chirpy) theme. Every page
  is plain HTML built ahead of time, so no code runs when you visit.
- **Hosting:** [GitHub Pages](https://pages.github.com/), served over HTTPS.
- **Local development:** fully containerized with Docker. My machine has no
  Ruby install for this project; the preview server runs in a read-only,
  unprivileged container that only my own machine can reach.

## Supply chain

- The Ruby base image is pinned by content digest, every GitHub Action by
  commit SHA, and every gem by a committed lockfile.
- New gem versions are only considered once they are at least a week old,
  which gives the community time to catch malicious releases.
- [Dependabot](https://docs.github.com/en/code-security/dependabot) proposes
  updates as pull requests, and each one is fully tested before I merge it.

## What runs before anything goes live

- **`markdownlint`** and **`codespell`** check formatting and spelling.
- **`bundle-audit`** checks every gem against known security advisories.
- **`html-proofer`** checks the built site for broken links and images.

If any check fails, the deploy never runs. The build job can only read the
repository; a separate, minimal job holds the right to publish, using a
short-lived token instead of a stored password.

## Content structure

Each project is one file with a stable id, and each write-up names the
project it belongs to, so project pages list their posts automatically.
Notes on non-data-science projects live in a separate collection that never
appears in the main feed.

<!--
Once you enable comments (giscus) or analytics (GoatCounter), add a line
here saying so. Keep this post accurate to what the site actually does.
-->
